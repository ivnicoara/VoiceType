import SwiftUI

enum DashboardPage: Hashable {
    case dashboard
    case settings
}

@MainActor
final class DashboardNavigation: ObservableObject {
    static let shared = DashboardNavigation()
    @Published var page: DashboardPage? = .dashboard
}

/// Brand colors, matching the app icon (scripts/make_icon.swift).
private enum Palette {
    static let indigo = Color(red: 0.31, green: 0.27, blue: 0.90)      // #4F46E5
    static let indigoLight = Color(red: 0.39, green: 0.40, blue: 0.95) // #6366F1
    static let violet = Color(red: 0.49, green: 0.23, blue: 0.93)      // #7C3AED
    static let ink = Color(red: 0.12, green: 0.11, blue: 0.29)         // #1E1B4B
}

struct DashboardView: View {
    @ObservedObject private var nav = DashboardNavigation.shared
    @AppStorage(Shortcut.defaultsKey) private var shortcutData = Data()

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.page) {
                Label("Dashboard", systemImage: "square.grid.2x2").tag(DashboardPage.dashboard)
                Label("Settings", systemImage: "gearshape").tag(DashboardPage.settings)
            }
            .safeAreaInset(edge: .top) { brand }
            .safeAreaInset(edge: .bottom) { shortcutsCard }
            .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } detail: {
            switch nav.page ?? .dashboard {
            case .dashboard: HomePage()
            case .settings: SettingsView()
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .tint(Palette.indigo)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
            Text("VoiceType")
                .font(.system(size: 22, weight: .regular, design: .serif))
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var shortcutsCard: some View {
        let key = (Shortcut.decode(shortcutData) ?? .current).displayName
        return VStack(alignment: .leading, spacing: 4) {
            Text("Shortcut").font(.system(size: 12, weight: .semibold))
            (Text("Press ") + Text(key).bold() + Text(" for dictation"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
        .padding(12)
    }
}

// MARK: - Home page

private struct HomePage: View {
    @ObservedObject private var history = HistoryStore.shared
    @AppStorage(Shortcut.defaultsKey) private var shortcutData = Data()
    @AppStorage(HotkeyMode.defaultsKey) private var hotkeyMode = HotkeyMode.hold.rawValue
    @State private var confirmClear = false
    @ObservedObject private var permissions = PermissionMonitor.shared

    private var hotkey: Shortcut { Shortcut.decode(shortcutData) ?? .current }

    private var permissionBanner: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("VoiceType can't hear your shortcut or paste yet.")
                    .font(.system(size: 15, weight: .semibold))
                Text("In Accessibility, remove VoiceType with −, add it again with +, and turn it on. This box disappears once it works.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Open Accessibility Settings") {
                permissions.openAccessibilitySettings()
            }
            .controlSize(.large)
        }
        .padding(18)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.orange.opacity(0.35)))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if !permissions.accessibilityGranted { permissionBanner }
                header
                hero
                historySection
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 36)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    // Greeting and stats

    private var header: some View {
        // Side by side on wide windows; stats drop under the greeting when there's no room.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 0) {
                greetingText
                Spacer(minLength: 24)
                stats
            }
            VStack(alignment: .leading, spacing: 20) {
                greetingText
                stats
            }
        }
    }

    private var greetingText: some View {
        Text(greeting)
            .font(.system(size: 34, weight: .medium, design: .serif))
            .lineLimit(1)
            .fixedSize()
    }

    private var stats: some View {
        HStack(spacing: 0) {
            StatView(value: formatDuration(history.timeSaved), label: "TIME SAVED")
            StatView(value: history.totalWords.formatted(), label: "WORDS WRITTEN")
            StatView(value: history.entries.count.formatted(), label: "DICTATIONS")
            StatView(value: history.productivity.map { String(format: "%.1f×", $0) } ?? "—",
                     label: "PRODUCTIVITY")
        }
        .fixedSize()
    }

    private var greeting: String {
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        let hour = Calendar.current.component(.hour, from: Date())
        let phrase: String
        switch hour {
        case 5..<12: phrase = "Good morning"
        case 12..<18: phrase = "Good afternoon"
        case 18..<23: phrase = "Good evening"
        default: phrase = "Midnight oil"
        }
        return first.isEmpty ? "\(phrase)." : "\(phrase), \(first)."
    }

    // Banner explaining the shortcut

    private var hero: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(hotkey.displayName) is for dictation.")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                Text(heroSubtitle)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    DashboardNavigation.shared.page = .settings
                } label: {
                    Label("Change shortcut", systemImage: "keyboard")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.indigo)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            Spacer()
            KeyCap(label: hotkey.displayName)
        }
        .padding(40)
        .background(
            ZStack {
                LinearGradient(
                    colors: [Palette.indigoLight, Palette.indigo, Palette.violet],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(colors: [.white.opacity(0.28), .clear], center: .topLeading, startRadius: 10, endRadius: 460)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Palette.indigo.opacity(0.3), radius: 24, y: 10)
    }

    private var heroSubtitle: String {
        hotkeyMode == HotkeyMode.toggle.rawValue
            ? "Press \(hotkey.displayName), speak, and press it again. Your words land as clean text in whatever app you're in."
            : "Hold \(hotkey.displayName) and speak. Let go and your words land as clean text in whatever app you're in."
    }

    // History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("HISTORY")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .tracking(1.5)
                Spacer()
                Button {
                    confirmClear = true
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(history.entries.isEmpty)
                .confirmationDialog("Delete all dictation history?", isPresented: $confirmClear) {
                    Button("Delete All", role: .destructive) { history.clear() }
                } message: {
                    Text("This can't be undone.")
                }
            }
            .padding(.bottom, 12)
            Divider()

            if history.entries.isEmpty {
                Text("Nothing yet. Your dictations will show up here.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(groupedEntries, id: \.day) { group in
                    Text(dayTitle(group.day))
                        .font(.system(size: 20, weight: .medium, design: .serif))
                        .padding(.top, 28)
                        .padding(.bottom, 4)
                    ForEach(group.entries) { entry in
                        HistoryRow(entry: entry)
                        Divider()
                    }
                }
            }
        }
    }

    private var groupedEntries: [(day: Date, entries: [DictationEntry])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: history.entries) { calendar.startOfDay(for: $0.date) }
        return groups
            .map { (day: $0.key, entries: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(total)s"
    }
}

private struct StatView: View {
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 0) {
            Divider().frame(height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.system(size: 22, weight: .medium, design: .serif))
                Text(label)
                    .font(.system(size: 10, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 18)
        }
    }
}

private struct KeyCap: View {
    let label: String

    var body: some View {
        VStack(alignment: .leading) {
            Image(systemName: "keyboard")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
            HStack {
                Spacer()
                Text(label)
                    .font(.system(size: 20, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(14)
        .frame(width: max(120, CGFloat(label.count) * 13 + 44), height: 112)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white, lineWidth: 1)
        )
    }
}

private struct HistoryRow: View {
    let entry: DictationEntry
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(entry.app ?? "Unknown app")  ·  Dictation")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                if hovering {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(entry.text, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .help("Copy")
                }
                Text(entry.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text(entry.text)
                .font(.system(size: 15))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 16)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}
