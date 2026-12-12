import CoreAudio
import SwiftUI
import ServiceManagement

let mint = Color.mint
let midnight = Color.black
let name = "Roast"
let settings = UserDefaults.standard
func importTools() {
    for (app, key) in [("Scratch","note"),("Grove","favorites"),("Beacon","ping"),("Chord","letter"),("Steep","alarms"),("Brew","preferences")] {
        if settings.object(forKey: key) == nil,
           let value = settings.persistentDomain(forName: "local.jaymorris." + app)?[key] {
            settings.set(value, forKey: key)
        }
    }
}

struct Tile: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(12).frame(maxWidth: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.08)))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct TimerBadge: View {
    let icon: String
    let tint: Color
    var body: some View {
        Image(systemName:icon)
            .font(.system(size:icon == "cup.and.saucer.fill" ? 19 : 17, weight:.medium))
            .foregroundStyle(tint)
            .frame(width:40, height:40)
            .background(tint.opacity(0.17), in: Circle())
            .fixedSize()
    }
}

struct SteepTile: View {
    let countdown: String?
    let title: String?
    let count: Int
    let height: CGFloat
    private var tint: Color { countdown == "Due" ? .orange : .teal }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing: 7) {
                TimerBadge(icon:countdown == "Due" ? "bell.badge.fill" : "hourglass", tint:tint)
                Text("Steep").bold()
                Spacer(minLength:0)
                if count > 1 {
                    Text("+\(count-1)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal,6).frame(height:18).background(.primary.opacity(0.08),in:Capsule())
                } else {
                    Image(systemName:countdown == nil ? "plus" : "chevron.right")
                        .font(.system(size:12,weight:.semibold)).foregroundStyle(.secondary)
                }
            }.frame(height:40)
            if let countdown {
                HStack(spacing:6) {
                    Text(verbatim:countdown).font(.system(size:16,weight:.semibold,design:.rounded))
                        .monospacedDigit().foregroundStyle(tint).layoutPriority(1)
                    Text(verbatim:title ?? "").font(.callout).lineLimit(1).truncationMode(.tail)
                }.frame(maxWidth:.infinity,minHeight:22,alignment:.leading)
            } else if height > 40 {
                Text("Set a reminder").font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth:.infinity,minHeight:22,alignment:.leading)
            }
        }.frame(maxWidth:.infinity).frame(height:height).contentShape(Rectangle())
    }
}

struct CenterView: View {
    @ObservedObject var host: Delegate
    @ObservedObject var monitor: MonitorTool
    @ObservedObject var timer: SteepTool
    @ObservedObject var brew: Model
    @StateObject private var disclosure = Disclosure()
    final class Disclosure: ObservableObject {
        @Published var expanded = false
    }
    static func orderedApps(_ rules: [Rule], priority: [String]) -> [Rule] {
        guard !priority.isEmpty else { return rules }
        func rank(_ rule: Rule) -> Int { priority.firstIndex(of: rule.name) ?? priority.count }
        return rules.sorted { rank($0) < rank($1) }
    }
    var apps: [Rule] {
        guard brew.active && !host.external else { return [] }
        return Self.orderedApps(brew.rules, priority: UserDefaults.standard.stringArray(forKey: "BrewPriority") ?? [])
    }
    func appIcon(_ rule: Rule) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: rule.path))
            .resizable().frame(width: 20, height: 20).help(rule.name).accessibilityLabel(rule.name)
    }
    var brewDetail: String {
        if host.external { return "Open Brew" }
        if brew.blocked { return "Paused" }
        if brew.session.timed {
            return (brew.session.paused == nil ? "" : "Ⅱ ") + clockText(brew.seconds)
        }
        return brew.active ? "" : "Off"
    }
    var nextReminder: Alarm? {
        timer.alarms.first { $0.date > timer.now } ?? timer.alarms.first
    }

    func metric(_ label: String, _ samples: [Double], _ tint: Color, _ peak: Double? = nil) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Text(label).foregroundStyle(tint).font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                Text(peak == nil ? percent(samples.last) : rate(samples.last)).font(.system(size: 13, weight: .semibold))
            }
            ActivityLine(values: samples, ceiling: peak ?? 100, color: tint, isRate: peak != nil)
                .frame(height: 21).accessibilityHidden(true)
        }.frame(maxWidth: .infinity)
    }
    func timerTiles(apps: [Rule], active: Bool, brewDetail: String, nextReminder: Alarm?, count: Int) -> some View {
        let tileHeight: CGFloat = apps.isEmpty && nextReminder == nil ? 40 : 72
        return HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        Button { host.toggleBrew() } label: {
                            TimerBadge(icon:"cup.and.saucer.fill", tint:active ? .green : .orange)
                                .contentShape(Circle())
                        }.help("Toggle keep awake").accessibilityLabel("Toggle keep awake")
                         .accessibilityValue(active ? "On" : "Off")
                        Button { host.go("Brew") } label: {
                            HStack(spacing: 3) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Brew").bold()
                                    if !brewDetail.isEmpty {
                                        Text(brewDetail).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                             .contentShape(Rectangle())
                        }.help(host.chord.hint("Brew")).accessibilityLabel("Open Brew")
                    }.frame(height:40)
                    if !apps.isEmpty {
                        Button { disclosure.expanded.toggle() } label: {
                            HStack(spacing: 5) {
                                ForEach(Array(apps.prefix(3))) { appIcon($0) }
                                if apps.count > 3 {
                                    Text("+\(apps.count - 3)").font(.caption.bold())
                                        .padding(.horizontal, 6).frame(height: 19)
                                        .background(.primary.opacity(0.1), in: Capsule())
                                }
                                Spacer(minLength: 0)
                                Image(systemName: disclosure.expanded ? "chevron.up" : "chevron.down")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }.frame(height: 22).contentShape(Rectangle())
                        }.accessibilityLabel("Keeping awake: " + apps.map(\.name).joined(separator: ", "))
                    } else if tileHeight > 40 {
                        Color.clear.frame(height:22).allowsHitTesting(false)
                    }
                }.buttonStyle(.plain).frame(height: tileHeight).padding(12).frame(maxWidth: .infinity)
                    .background {
                        Button { host.go("Brew") } label: {
                            Color.clear.contentShape(RoundedRectangle(cornerRadius: 17))
                        }.buttonStyle(.plain).accessibilityHidden(true)
                    }
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false))
                Button { host.go("Steep") } label: {
                    SteepTile(countdown:nextReminder.map(timer.clock),title:nextReminder?.text,
                              count:count,height:tileHeight)
                }.help(host.chord.hint("Steep") + (nextReminder.map { " · " + $0.text } ?? ""))
            }
    }
    var home: some View {
        VStack(spacing: 10) {
            Button { host.go("Pulse") } label: {
                HStack(spacing: 12) {
                    metric("CPU", monitor.data.cpu, .mint)
                    Divider().frame(height: 38)
                    metric("Memory", monitor.data.ram, .blue)
                }
            }.help(host.chord.hint("Pulse"))
            Button { host.go("Beacon") } label: {
                let peak = max(1, monitor.data.up.max() ?? 0, monitor.data.down.max() ?? 0)
                HStack(spacing: 10) {
                    metric("↑", monitor.data.up, .orange, peak)
                    metric("↓", monitor.data.down, .cyan, peak)
                    if monitor.enabled {
                        Divider().frame(height: 38)
                        VStack(spacing: 4) {
                            Text("Ping").font(.caption).foregroundStyle(.secondary)
                            Text(monitor.ping).font(.callout.bold())
                        }.frame(width: 56)
                    }
                }
            }.help(host.chord.hint("Beacon"))
            timerTiles(apps:apps,active:brew.active,brewDetail:brewDetail,nextReminder:nextReminder,count:timer.alarms.count)
            if disclosure.expanded && !apps.isEmpty {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(apps) { rule in
                            HStack {
                                appIcon(rule)
                                Text(rule.name)
                                Spacer()
                            }.frame(height: 24)
                        }
                    }
                }.frame(height: CGFloat(min(7, apps.count)) * 28)
                    .padding(10).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
            }
            HStack(spacing: 10) {
                shortcut("Scratch","square.and.pencil",.yellow)
                shortcut("Stash","folder.fill",.blue)
                shortcut("Press","keyboard",.purple)
            }
        }.buttonStyle(Tile()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
    }
    func badge(_ icon: String, _ color: Color) -> some View {
        Image(systemName: icon).font(.system(size: 16,weight: .medium))
            .foregroundStyle(color).frame(width: 36,height: 36).background(color.opacity(0.17),in: Circle())
    }
    func shortcut(_ title: String,_ icon: String,_ color: Color) -> some View {
        Button { host.go(title) } label: {
            VStack(spacing: 6) { badge(icon,color); Text(title).font(.callout.weight(.medium)) }.frame(maxWidth: .infinity)
        }.help(host.chord.hint(title))
    }
    var body: some View {
        VStack(spacing: 12) {
            if host.page == "Brew" {
                Panel(m: brew, settings: host.preferences, embedded: true,
                      back: { host.go("") }, close: { host.popover.performClose(nil) })
            } else if host.page.isEmpty { home }
            else {
                HStack {
                    Button { host.go("") } label: { Image(systemName:"chevron.left.circle.fill").font(.title2) }.help("Back")
                    Text(host.page).font(.headline)
                    Spacer()
                    if host.page == "Steep" { ReminderSoundMenu(tool: timer) }
                    if host.page == "Scratch" {
                        Button {
                            host.scratch.windowTab = host.scratch.tab
                            host.popover.performClose(nil)
                            host.scratch.showWindow()
                        } label: { Image(systemName: "arrow.up.right.square").font(.title3) }
                        .help("Open floating Scratch").accessibilityLabel("Open floating Scratch")
                    }
                    Button { host.popover.performClose(nil) } label: { Image(systemName:"xmark.circle.fill").font(.title2) }
                }.buttonStyle(.plain)
                switch host.page {
                case "Pulse":
                    let graph = MonitorView(tool: monitor)
                    HStack(spacing:10) {
                    graph.graph("CPU", monitor.data.cpu, .mint, load: true)
                    graph.graph("Memory", monitor.data.ram, .cyan, load: true)
                    }
                    ActivityTable(list: ActivityList(.pulse), open: host.panelOpen).id("Pulse")
                case "Beacon":
                    MonitorView(tool: monitor)
                    ActivityTable(list: ActivityList(.traffic), open: host.panelOpen, interface: monitor.interface).id("Beacon")
                case "Stash": GroveView(tool: host.grove)
                case "Steep": SteepView(tool: timer)
                case "Scratch": ScratchView(tool: host.scratch)
                case "Press": ChordView(tool: host.chord)
                default: EmptyView()
                }
            }
        }.padding(host.page == "Brew" ? 0 : 12).frame(width: host.page == "Brew" ? 350 : host.page.isEmpty ? 340 : host.page == "Press" ? 470 : ["Pulse","Beacon"].contains(host.page) ? 544 : 410)
        .background(.ultraThinMaterial).tint(.accentColor)
    }
}

func roastBean() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        guard let context = NSGraphicsContext.current?.cgContext else { return false }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: 9, y: 9)
        context.rotate(by: -.pi / 5)
        context.setFillColor(NSColor.black.cgColor)
        context.fillEllipse(in: CGRect(x: -6.6, y: -9, width: 13.2, height: 18))
        context.setBlendMode(.clear)
        context.setLineWidth(1.8)
        context.move(to: CGPoint(x: 0.7, y: -10))
        context.addCurve(to: CGPoint(x: -0.7, y: 10),
                         control1: CGPoint(x: -6, y: -2),
                         control2: CGPoint(x: 6, y: 2))
        context.strokePath()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Roast"
    return image
}

final class Delegate: NSObject, NSApplicationDelegate, ObservableObject, NSPopoverDelegate {
    @Published var panelOpen = false { didSet { scratch.panelVisible = panelOpen && page == "Scratch" } }
    func popoverDidShow(_ notification: Notification) { panelOpen = true }
    func popoverDidClose(_ notification: Notification) { panelOpen = false }
    @Published var page = "" { didSet { scratch.panelVisible = panelOpen && page == "Scratch" } }
    @Published var external = false
    let monitor = MonitorTool(), timer = SteepTool(), brew = Model()
    let scratch = ScratchTool(), grove = GroveTool(), chord = ChordTool()
    let prefs = SettingsViewState()
    var installed = false
    lazy var options = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(state: prefs, m: brew)))
    func preferences(_ tab: Int) {
        popover.performClose(nil)
        prefs.tab = tab
        options.isReleasedWhenClosed = false
        options.title = "Brew Settings"
        NSApp.activate(ignoringOtherApps: true)
        options.makeKeyAndOrderFront(nil)
    }
    func toggleBrew() {
        if external { go("Brew") } else { brew.toggle() }
    }
    private var pencil: NSStatusItem?
    func syncPencil() {
        guard settings.bool(forKey: "showScratchIcon") else {
            if let pencil { NSStatusBar.system.removeStatusItem(pencil); self.pencil = nil }
            return
        }
        if pencil == nil {
            let entry = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            entry.autosaveName = "RoastScratch"
            entry.button?.image = NSImage(systemSymbolName: ScratchTool.icon, accessibilityDescription: "Scratch")
            entry.button?.target = self
            entry.button?.action = #selector(pencilClicked)
            entry.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            pencil = entry
        }
        pencil?.button?.toolTip = chord.hint("Floating Scratch")
    }
    @objc func togglePencil() {
        settings.set(!settings.bool(forKey: "showScratchIcon"), forKey: "showScratchIcon")
        syncPencil()
    }
    @objc func pencilClicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { toggleScratchWindow(); return }
        let menu = NSMenu()
        for (index,title) in ["Note","Clipboard","Tools"].enumerated() {
            let row = menu.addItem(withTitle: title, action: #selector(scratchTab(_:)), keyEquivalent: "")
            row.tag = index
            row.target = self
        }
        pencil?.menu = menu
        pencil?.button?.performClick(nil)
        pencil?.menu = nil
    }
    @objc func scratchTab(_ row: NSMenuItem) {
        popover.performClose(nil)
        scratch.windowTab = [ScratchTool.Tab.note, .clipboard, .tools][row.tag]
        scratch.showWindow()
    }
    func toggleScratchWindow() {
        if let window = scratch.noteWindow, window.isKeyWindow && window.isVisible {
            window.close()
        } else {
            popover.performClose(nil)
            scratch.showWindow()
        }
    }
    var cup: NSStatusItem?
    let cupImages = [cupImage(steaming: false), cupImage(steaming: true)]
    func syncCup() {
        if external || settings.bool(forKey: "hideCup") {
            if let cup { NSStatusBar.system.removeStatusItem(cup); self.cup = nil }
            return
        }
        if cup == nil {
            let entry = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            entry.autosaveName = "RoastBrew"
            entry.button?.target = self
            entry.button?.action = #selector(cupClicked)
            entry.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            cup = entry
        }
        cup?.button?.image = cupImages[brew.active ? 1 : 0]
        cup?.button?.toolTip = (["Brew", brew.status] + brew.reasons).joined(separator: " · ")
    }
    @objc func cupClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { preferences(0); return }
        if NSApp.currentEvent?.modifierFlags.contains(.option) == true { toggleBrew(); return }
        if popover.isShown {
            popover.performClose(nil)
            if page == "Brew" { return }
        }
        page = "Brew"
        show(anchor: cup?.button)
    }
    @objc func toggleCup() {
        settings.set(!settings.bool(forKey: "hideCup"), forKey: "hideCup")
        syncCup()
    }
    @objc func scan() {
        external = !NSRunningApplication.runningApplications(withBundleIdentifier:"local.jaymorris.Brew").isEmpty
        syncCup()
        guard !external else { return }
        if !installed { installed = true; brew.installKeys() }
        brew.scan()
    }
    func go(_ target: String) {
        if target == "Brew", external, let url = NSRunningApplication.runningApplications(withBundleIdentifier:"local.jaymorris.Brew").first?.bundleURL {
            popover.performClose(nil)
            NSWorkspace.shared.open(url)
            return
        }
        page = target
        if !popover.isShown { show() }
    }
    func applicationWillTerminate(_ notification: Notification) { _ = brew.power.apply(nil) }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popover = NSPopover()


    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        let edit = NSMenu(title: "Edit")
        for (title, selector, key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        main.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        main.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windowMenu
        NSApp.mainMenu = main
        item.autosaveName = name
        let button = item.button!
        button.image = roastBean()
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        button.toolTip = name
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.delegate = self
        popover.behavior = .transient
        popover.animates = false
        monitor.start(button)
        timer.start(button)
        scratch.start(button)
        chord.start(button)
        syncPencil()
        button.toolTip = chord.hint("Roast")
        brew.changed = { [weak self] in self?.syncCup() }
        brew.open = { [weak self] in self?.go("Brew") }
        scan()
        for event in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(scan), name: event, object: nil)
        }
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.scan() }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, !external else { return }
            if brew.session.deadline != nil { brew.refresh() }
        }
        if CommandLine.arguments.contains("--scratch") {
            scratch.showWindow()
        } else { go("") }
    }
    func toggle() {
        if popover.isShown && page == "Press" { popover.performClose(nil) } else { go("Press") }
    }
    func show(anchor: NSStatusBarButton? = nil) {
        guard !popover.isShown, let b = anchor ?? item.button else { return }
        let host = NSHostingController(rootView: CenterView(host: self, monitor: monitor, timer: timer, brew: brew))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
    func addAudio(_ menu: NSMenu) {
        let devices = Sound()
        for input in [false, true] {
            let options = input ? devices.inputs : devices.outputs
            let current = input ? devices.input : devices.output
            let root = menu.addItem(withTitle: input ? "Audio Input" : "Audio Output", action: nil, keyEquivalent: "")
            root.image = NSImage(systemSymbolName: input ? "mic" : "speaker.wave.2", accessibilityDescription: nil)
            let submenu = NSMenu()
            for (id, title) in options.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
                let row = submenu.addItem(withTitle: title, action: #selector(changeAudio(_:)), keyEquivalent: "")
                row.target = self
                row.tag = Int(id)
                row.representedObject = input
                row.state = current == id ? .on : .off
            }
            if options.isEmpty { submenu.addItem(withTitle: "No devices", action: nil, keyEquivalent: "") }
            root.submenu = submenu
        }
        menu.addItem(.separator())
    }
    @objc func changeAudio(_ row: NSMenuItem) {
        guard let input = row.representedObject as? Bool else { return }
        let devices = Sound()
        let id = UInt32(row.tag)
        guard (input ? devices.inputs : devices.outputs)[id] == row.title,
              devices.set(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice, id) else {
            let alert = NSAlert()
            alert.messageText = "Couldn’t switch audio device"
            alert.informativeText = "Check the connection and try again."
            alert.runModal()
            return
        }
    }
    @objc func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { if popover.isShown { popover.performClose(nil) } else { go("") }; return }
        popover.performClose(nil)
        let menu = NSMenu()
        addAudio(menu)
        let shortcuts = menu.addItem(withTitle: "Keyboard Shortcuts", action: nil, keyEquivalent: "")
        let groups = NSMenu()
        let titles = ["Roast","Press"] + chord.tools
        for title in titles {
            let group = groups.addItem(withTitle: chord.letter(title).isEmpty ? title : chord.hint(title), action: nil, keyEquivalent: "")
            let choices = NSMenu()
            choices.autoenablesItems = false
            for letter in [""] + chord.letters.sorted() {
                let other = titles.first { $0 != title && !letter.isEmpty && chord.letter($0) == letter }
                let label = letter.isEmpty ? "Off" : "⌃⌥" + letter + (other.map { " · " + $0 } ?? "")
                let option = choices.addItem(withTitle: label, action: #selector(setKey(_:)), keyEquivalent: "")
                option.target = self
                option.representedObject = [title,letter]
                option.isEnabled = other == nil
                option.state = chord.letter(title) == letter ? .on : .off
            }
            group.submenu = choices
        }
        shortcuts.submenu = groups
        let pin = menu.addItem(withTitle: "Show Brew in Menu Bar", action: #selector(toggleCup), keyEquivalent: "")
        pin.target = self
        pin.state = settings.bool(forKey: "hideCup") ? .off : .on
        let pencilItem = menu.addItem(withTitle: "Show Scratch in Menu Bar", action: #selector(togglePencil), keyEquivalent: "")
        pencilItem.target = self
        pencilItem.state = pencil == nil ? .off : .on
        let startup = menu.addItem(withTitle: "Launch at Login", action: #selector(login), keyEquivalent: "")
        startup.target = self
        startup.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit " + name, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }
    @objc func setKey(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String], pair.count == 2 else { return }
        switch pair[0] {
        case "Roast": chord.homeKey = pair[1]
        case "Press": chord.key = pair[1]
        default: chord.toolKeys[pair[0]] = pair[1]
        }
        syncPencil()
        item.button?.toolTip = chord.hint("Roast")
        objectWillChange.send()
    }
    func toggleHome() {
        if popover.isShown && page.isEmpty { popover.performClose(nil) } else { go("") }
    }
    @objc func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let window = scratch.noteWindow, window.isVisible || window.isMiniaturized {
            scratch.showWindow()
            return false
        }
        go("")
        return true
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
importTools()
let delegate = Delegate()
app.delegate = delegate
app.run()
