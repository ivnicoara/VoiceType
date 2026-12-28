import AVFoundation

/// Records the default mic and converts it to 16 kHz mono Float32, the format Whisper expects.
final class AudioRecorder {
    /// Loudest chunk of the current recording, used to skip silent recordings.
    private(set) var peakLevel: Float = 0

    private let engine = AVAudioEngine()
    private var samples: [Float] = []
    private let lock = NSLock()
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
    )!

    func start() throws {
        lock.lock(); samples.removeAll(keepingCapacity: true); peakLevel = 0; lock.unlock()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw NSError(domain: "VoiceType", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "unsupported mic format"])
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let ratio = self.targetFormat.sampleRate / inputFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
            guard let out = AVAudioPCMBuffer(pcmFormat: self.targetFormat, frameCapacity: capacity) else { return }

            var consumed = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if consumed {
                    status.pointee = .noDataNow
                    return nil
                }
                consumed = true
                status.pointee = .haveData
                return buffer
            }
            guard error == nil, let channel = out.floatChannelData?[0] else { return }
            let chunk = Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
            guard !chunk.isEmpty else { return }
            let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
            let level = min(1, rms * 12)
            self.lock.lock()
            self.samples.append(contentsOf: chunk)
            // Skip the first 0.3 s so the start chime leaking into the mic doesn't count as speech.
            if self.samples.count > 4_800 { self.peakLevel = max(self.peakLevel, level) }
            self.lock.unlock()
        }

        engine.prepare()
        try engine.start()
    }

    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.lock(); defer { lock.unlock() }
        return samples
    }
}
