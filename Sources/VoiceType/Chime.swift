import AppKit

/// The sound set picked in Settings. Each has a start sound and a stop sound.
enum SoundStyle: String, CaseIterable, Identifiable {
    case chime
    case bubble
    case marimba
    case glass
    case tick
    case digital
    case macPop
    case macTink
    case off

    static let defaultsKey = "soundStyle"
    static var current: SoundStyle {
        SoundStyle(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .chime
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .chime: return "Chime"
        case .bubble: return "Bubble"
        case .marimba: return "Marimba"
        case .glass: return "Glass"
        case .tick: return "Soft tick"
        case .digital: return "Digital"
        case .macPop: return "macOS Pop"
        case .macTink: return "macOS Tink"
        case .off: return "No sound"
        }
    }
}

/// Plays the start and stop sounds. Most styles are synthesized in memory, so there are no sound files to ship.
@MainActor
enum Chime {
    enum Kind {
        case start
        case stop
    }

    private static var cache: [String: NSSound] = [:]

    static func play(_ kind: Kind, style: SoundStyle = .current) {
        guard let sound = sound(for: style, kind: kind) else { return }
        sound.stop()
        sound.play()
    }

    /// Start, then stop a moment later, so the user hears the pair when picking a style.
    static func preview(_ style: SoundStyle) {
        play(.start, style: style)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { play(.stop, style: style) }
    }

    private static func sound(for style: SoundStyle, kind: Kind) -> NSSound? {
        let key = "\(style.rawValue)-\(kind == .start ? "start" : "stop")"
        if let cached = cache[key] { return cached }
        let sound = makeSound(style: style, start: kind == .start)
        cache[key] = sound
        return sound
    }

    private static func makeSound(style: SoundStyle, start: Bool) -> NSSound? {
        switch style {
        case .off:
            return nil
        case .macPop:
            return NSSound(named: "Pop")?.copy() as? NSSound
        case .macTink:
            return NSSound(named: "Tink")?.copy() as? NSSound
        case .chime:
            // E5 → A5 rising, A5 → D5 falling
            return synth(notes: start ? [659.25, 880.0] : [880.0, 587.33],
                         partials: [(1, 1), (2, 0.25)], decay: 16, spacing: 0.075, ring: 0.22)
        case .bubble:
            // One quick pitch sweep: up to start, down to stop
            return synth(notes: [start ? 420 : 900], partials: [(1, 1)], decay: 22, spacing: 0, ring: 0.14,
                         sweepRatio: start ? 2.1 : 0.47, sweepTime: 0.09, volume: 0.22)
        case .marimba:
            // C6 → G6, G6 → C6 with the bright overtones of a wooden bar
            return synth(notes: start ? [1046.5, 1568.0] : [1568.0, 1046.5],
                         partials: [(1, 1), (4, 0.3), (10, 0.05)], decay: 30, spacing: 0.06, ring: 0.18)
        case .glass:
            // A single bell-like ping with inharmonic partials
            return synth(notes: [start ? 1760 : 1318.5], partials: [(1, 1), (2.76, 0.4), (5.4, 0.2)],
                         decay: 9, spacing: 0, ring: 0.5, volume: 0.13)
        case .tick:
            return synth(notes: [start ? 1800 : 1200], partials: [(1, 1)], decay: 90, spacing: 0, ring: 0.06,
                         volume: 0.3)
        case .digital:
            // Two short square-ish beeps
            return synth(notes: start ? [1000, 1500] : [1500, 1000], partials: [(1, 1), (3, 0.33), (5, 0.2)],
                         decay: 6, spacing: 0.07, ring: 0.12, noteLength: 0.05, volume: 0.1)
        }
    }

    /// Additive synthesis: each note is a sum of sine partials with a fast attack and exponential decay.
    private static func synth(
        notes: [Double],
        partials: [(multiplier: Double, amplitude: Double)],
        decay: Double,
        spacing: Double,
        ring: Double,
        sweepRatio: Double = 1,
        sweepTime: Double = 0.1,
        noteLength: Double? = nil,
        volume: Double = 0.18
    ) -> NSSound? {
        let sampleRate = 44_100.0
        let total = spacing * Double(notes.count - 1) + ring
        let frameCount = Int(total * sampleRate)
        var samples = [Double](repeating: 0, count: frameCount)

        for (index, frequency) in notes.enumerated() {
            let startFrame = Int(Double(index) * spacing * sampleRate)
            var phases = [Double](repeating: 0, count: partials.count)
            for frame in startFrame..<frameCount {
                let t = Double(frame - startFrame) / sampleRate
                if let noteLength, t > noteLength { break }
                let attack = min(1, t / 0.004)
                let envelope = attack * exp(-t * decay)
                let current = frequency * pow(sweepRatio, min(1, t / sweepTime))
                var value = 0.0
                for (p, partial) in partials.enumerated() {
                    phases[p] += 2 * Double.pi * current * partial.multiplier / sampleRate
                    value += partial.amplitude * sin(phases[p])
                }
                samples[frame] += envelope * value
            }
        }

        var pcm = Data(capacity: frameCount * 2)
        for sample in samples {
            var value = Int16(max(-1, min(1, sample * volume)) * Double(Int16.max)).littleEndian
            withUnsafeBytes(of: &value) { pcm.append(contentsOf: $0) }
        }
        return NSSound(data: wavHeader(dataSize: pcm.count, sampleRate: Int(sampleRate)) + pcm)
    }

    /// 16-bit mono PCM WAV header.
    private static func wavHeader(dataSize: Int, sampleRate: Int) -> Data {
        var header = Data()
        func append(_ string: String) { header.append(contentsOf: Array(string.utf8)) }
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { header.append(contentsOf: $0) }
        }
        append("RIFF"); append(UInt32(36 + dataSize)); append("WAVE")
        append("fmt "); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        append("data"); append(UInt32(dataSize))
        return header
    }
}
