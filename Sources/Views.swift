import SwiftUI
import ServiceManagement

private let evergreen = Color(red: 0, green: 0.38, blue: 0.255)
private let cream = Color(red: 0.98, green: 0.965, blue: 0.935)
private let brewMint = Color(red: 0.65, green: 0.91, blue: 0.79)
private let forest = Color(red: 0.075, green: 0.21, blue: 0.175)
private let dialAccent = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? NSColor(srgbRed: 0.35, green: 0.84, blue: 0.65, alpha: 1)
        : NSColor(srgbRed: 0, green: 0.38, blue: 0.255, alpha: 1)
})
#if CENTER
private let accent = Color.accentColor
#else
private let accent = dialAccent
#endif

private struct BrewButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
    }
}

final class PanelState: ObservableObject {
    @Published var custom = false
    @Published var minutes = 45
}
struct Panel: View {
    @StateObject var state = PanelState()
    @ObservedObject var m: Model
    var settings: (Int) -> Void
    var embedded = false
    #if CENTER
    var back: () -> Void
    var close: () -> Void
    #endif
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.colorScheme) var scheme
    private var dialFill: Color { m.active ? evergreen : (scheme == .dark ? forest : cream) }
    private var dialText: Color { m.active ? cream : dialAccent }
    private var dialStroke: Color { m.active ? brewMint : dialAccent }
    private var action: String {
        if !m.reasons.isEmpty { return "Stop Brew" }
        return m.session.paused == nil ? "Brew" : "Resume"
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                #if CENTER
                Button(action: back) { Image(systemName: "chevron.left.circle.fill").font(.title2) }.help("Back to Roast")
                #endif
                Text("Brew").font(.system(size: 23, weight: .bold, design: .serif))
                Spacer()
                Button { settings(0) } label: { Image(systemName: "gearshape") }.help("Settings")
                #if CENTER
                Button(action: close) { Image(systemName: "xmark.circle.fill").font(.title2) }.help("Close")
                #endif
                if !embedded { Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }.help("Quit Brew") }
            }.buttonStyle(.plain)
            Button { m.toggle() } label: {
                ZStack {
                    Circle().fill(dialFill)
                    Circle().stroke(dialAccent.opacity(0.35), lineWidth: 4)
                    Circle().trim(from: 0, to: m.session.timed ? min(1, CGFloat(m.seconds) / CGFloat(max(1, m.session.duration))) : m.active ? 1 : 0)
                        .stroke(dialStroke, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 5) {
                        Image(systemName: m.active ? "cup.and.saucer.fill" : "cup.and.saucer")
                            .font(.system(size: m.session.timed ? 22 : 42))
                            .symbolEffect(.pulse, options: .repeating, isActive: m.active && !reduce)
                        if m.session.timed {
                            Text(clockText(m.seconds)).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.65)
                            if let end = m.session.deadline {
                                Text("Ends " + end.formatted(date: .omitted, time: .shortened)).font(.caption)
                            } else { Text("Paused").font(.caption) }
                        }
                        Text(action).font(.headline)
                    }.frame(width: 124)
                }
                .frame(width: 150, height: 150)
                .foregroundStyle(dialText)
                .contentShape(Circle())
            }
            .buttonStyle(BrewButtonStyle())
            .accessibilityLabel(action)
            .accessibilityValue(m.status + (m.session.timed ? " " + clockText(m.seconds) : ""))
            .help(m.reasons.isEmpty ? action : "Stop all sessions and suppress active app rules")
            Text(m.status).font(.headline)
            if let warning = m.warning { Text(warning).foregroundStyle(.orange) }
            if !m.reasons.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach(Array(m.reasons.enumerated()), id: \.offset) { _, reason in
                        Text(reason).font(.caption).padding(.horizontal, 9).padding(.vertical, 4).background(accent.opacity(0.14), in: Capsule())
                    } }
                }.fixedSize(horizontal: false, vertical: true)
            }
            if m.session.timed {
                HStack {
                    Button(m.session.paused == nil ? "Pause" : "Resume") { m.pause() }
                    Button("+5m") { m.extend(5) }
                    Button("+15m") { m.extend(15) }
                    if m.session.paused != nil || !m.rules.isEmpty { Button("Stop timer") { m.stop() } }
                }
            } else if m.session.indefinite && !m.rules.isEmpty {
                Button("Stop manual session") { m.stop() }
            }
            HStack {
                ForEach([15,30,60,120,240], id: \.self) { value in
                    Button { m.start(value) } label: {
                        Text(value < 60 ? "\(value)m" : "\(value/60)h").frame(maxWidth: .infinity)
                    }
                }
            }.controlSize(.large)
            Button("Custom duration…") { state.custom.toggle() }.buttonStyle(.plain).foregroundStyle(accent)
                .popover(isPresented: $state.custom) {
                    VStack {
                        TextField("Minutes", value: $state.minutes, format: .number).frame(width: 160)
                        HStack {
                            if m.session.timed { Button("Add") { m.extend(state.minutes); state.custom = false } }
                            Button("Start timer") { m.start(state.minutes); state.custom = false }.keyboardShortcut(.defaultAction)
                        }.disabled(!(1...10080).contains(state.minutes))
                    }.padding()
                }
            Divider()
            Toggle("Keep Display On", isOn: $m.prefs.options.display).toggleStyle(.switch)
            if !m.session.suppressed.isEmpty { Button("Resume Automation") { m.resumeRules() } }
            HStack {
                Button("App Rules (\(m.prefs.rules.count))") { settings(1) }
                Spacer()
                Button("Advanced") { settings(2) }
            }.buttonStyle(.plain).foregroundStyle(accent)
        }.padding(20).frame(width: 350).fixedSize(horizontal: false, vertical: true)
        #if !CENTER
        .background(LinearGradient(colors: scheme == .dark ? [forest, .black.opacity(0.35)] : [cream, brewMint.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
        #endif
        .background(.regularMaterial).tint(accent)
    }
}

struct Controls: View {
    @Binding var o: Options
    var body: some View {
        Toggle("Prevent idle system sleep", isOn: $o.idle)
        Toggle("Keep Display On", isOn: $o.display)
        Toggle("Prevent disk sleep", isOn: $o.disk)
        Toggle("Prevent system sleep on AC power", isOn: $o.system)
        Toggle("Wake display on activation", isOn: $o.wake)
    }
}

final class SettingsViewState: ObservableObject {
    @Published var tab = 0
    @Published var search = ""
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var error = ""
}
struct SettingsView: View {
    @ObservedObject var state: SettingsViewState
    @ObservedObject var m: Model
    var apps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular && app.bundleURL != nil && app.bundleIdentifier != Bundle.main.bundleIdentifier &&
            !m.prefs.rules.contains { $0.id == app.bundleIdentifier } &&
            (state.search.isEmpty || (app.localizedName ?? "").localizedCaseInsensitiveContains(state.search))
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
    var body: some View {
        VStack {
            SettingsTabs(selection: $state.tab)
                .padding(.horizontal, 20)
                .padding(.top, 16)
            Form {
                switch state.tab {
                case 0:
                    Section("General") {
                        Toggle("Launch at login", isOn: Binding(get: { state.login }, set: { value in
                            do {
                                if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                                state.login = SMAppService.mainApp.status == .enabled
                                state.error = value && !state.login ? "Allow Brew in System Settings → Login Items." : ""
                            } catch { state.error = error.localizedDescription }
                        }))
                        if !state.error.isEmpty { Text(state.error).foregroundStyle(.red) }
                        #if !CENTER
                        Picker("Appearance", selection: $m.prefs.appearance) {
                            ForEach(["System","Light","Dark"], id: \.self) { Text($0) }
                        }
                        #endif
                        Toggle("Show menu bar countdown", isOn: $m.prefs.countdown)
                        Stepper("Favorite timer · \(m.prefs.favorite) minutes", value: $m.prefs.favorite, in: 1...1440)
                    }
                case 1:
                    Section("App rules") {
                        if m.prefs.rules.isEmpty { Text("Choose an app below to keep your Mac awake while it runs.").foregroundStyle(.secondary) }
                        ForEach($m.prefs.rules) { $rule in
                            DisclosureGroup {
                                Toggle("Override global settings", isOn: $rule.custom)
                                if rule.custom { Controls(o: $rule.options) }
                                Button("Remove rule", role: .destructive) {
                                    let id = rule.id
                                    m.session.suppressed.remove(id)
                                    m.prefs.rules.removeAll { $0.id == id }
                                }
                            } label: {
                                HStack {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: rule.path)).resizable().frame(width: 24,height: 24)
                                    Toggle(rule.name, isOn: $rule.enabled).toggleStyle(.switch)
                                }
                            }
                        }
                    }
                    Section("Add an application") {
                        HStack {
                            TextField("Search running apps", text: $state.search)
                            Button("Browse…") {
                                let panel = NSOpenPanel()
                                panel.allowedContentTypes = [.applicationBundle]
                                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                                if panel.runModal() == .OK, let url = panel.url { m.add(url) }
                            }
                        }
                        ForEach(apps, id: \.processIdentifier) { app in
                            HStack {
                                if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 24,height: 24) }
                                Text(app.localizedName ?? "Application")
                                Spacer()
                                Button("Add") { if let url = app.bundleURL { m.add(url) } }
                            }
                        }
                    }
                case 2:
                    Section("Battery protection") {
                        Picker("Policy", selection: $m.prefs.policy) {
                            ForEach(Policy.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        if m.prefs.policy == .threshold { Stepper("Pause below \(m.prefs.threshold)%", value: $m.prefs.threshold, in: 1...100) }
                    }
                    Section("Global settings") { Controls(o: $m.prefs.options) }
                default:
                    Section("Global shortcuts") {
                        ForEach(keyNames.indices, id: \.self) { i in
                            Picker(keyNames[i], selection: $m.prefs.keys[i]) {
                                Text("None").tag("")
                                ForEach(letters.sorted().map { String($0) }, id: \.self) { Text("⌥⌘" + $0) }
                            }
                        }
                        ForEach(m.conflicts, id: \.self) { Text("Shortcut unavailable for " + $0).foregroundStyle(.red) }
                    }
                    Section("Notifications") {
                        ForEach(alertNames.indices, id: \.self) { i in Toggle(alertNames[i], isOn: $m.prefs.alerts[i]) }
                    }
                }
            }.formStyle(.grouped)
        }.frame(width: 580, height: 500).tint(accent)
    }
}

// The last label needs more space than an equal-width segment can give it.
private struct SettingsTabs: NSViewRepresentable {
    @Binding var selection: Int

    class Coordinator: NSObject {
        var selection: Binding<Int>
        init(_ selection: Binding<Int>) { self.selection = selection }
        @objc func selectTab(_ sender: NSSegmentedControl) {
            selection.wrappedValue = sender.selectedSegment
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($selection) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: ["General", "Automation", "Power", "Shortcuts & Notifications"],
            trackingMode: .selectOne, target: context.coordinator,
            action: #selector(Coordinator.selectTab(_:)))
        control.segmentDistribution = .fillProportionally
        #if !CENTER
        control.selectedSegmentBezelColor = NSColor(evergreen)
        #endif
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return control
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width,
               height: nsView.intrinsicContentSize.height)
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        control.selectedSegment = selection
    }
}
