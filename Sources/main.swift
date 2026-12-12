import SwiftUI
import UserNotifications

final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let model = Model()
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popover = NSPopover()
    let cups = [cupImage(steaming: false), cupImage(steaming: true)]
    let settingsState = SettingsViewState()
    lazy var window: NSWindow = {
        let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(state: settingsState, m: model)))
        w.title = "Brew Settings"
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }()
    func applicationDidFinishLaunching(_ notification: Notification) {
        model.setAppearance()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let button = item.button!
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp,.rightMouseUp])
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        popover.behavior = .transient
        let host = NSHostingController(rootView: Panel(m: model) { [weak self] in self?.settings($0) })
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        model.changed = { [weak self] in self?.update() }
        model.open = { [weak self] in self?.show() }
        model.installKeys()
        if !UserDefaults.standard.bool(forKey: "introduced") {
            UserDefaults.standard.set(true, forKey: "introduced")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.show() }
        }
        model.scan()
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(scan), name: name, object: nil)
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if model.session.deadline != nil { model.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.scan() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { show() }
        return true
    }
    @objc func scan() { model.scan() }
    func update() {
        let b = item.button!
        b.image = cups[model.active ? 1 : 0]
        let time = model.session.timed ? " " + (model.session.paused == nil ? "" : "Ⅱ ") + clockText(model.seconds) : ""
        b.title = model.prefs.countdown ? time : ""
        b.toolTip = ([model.status + time] + model.reasons).joined(separator: " · ")
        if let view = popover.contentViewController?.view, popover.contentSize != view.fittingSize {
            popover.contentSize = view.fittingSize
        }
    }
    func show() {
        NSApp.activate(ignoringOtherApps: true)
        let b = item.button!
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    }
    @objc func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            popover.performClose(nil)
            let menu = NSMenu()
            for (i, title) in [model.reasons.isEmpty ? "Keep Awake" : "Stop All", "Start \(model.prefs.favorite)m Timer", "Settings…", "Quit Brew"].enumerated() {
                let entry = menu.addItem(withTitle: title, action: #selector(quick(_:)), keyEquivalent: "")
                entry.tag = i
                entry.target = self
            }
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else if event?.modifierFlags.contains(.option) == true { model.toggle() }
        else if popover.isShown { popover.performClose(nil) }
        else { show() }
    }
    @objc func quick(_ sender: NSMenuItem) {
        switch sender.tag {
        case 0: model.toggle()
        case 1: model.start(model.prefs.favorite)
        case 2: settings(0)
        default: NSApp.terminate(nil)
        }
    }
    func settings(_ tab: Int) {
        popover.performClose(nil)
        settingsState.tab = tab
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        completion([.banner,.sound])
    }
    func applicationWillTerminate(_ notification: Notification) { _ = model.power.apply(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
app.run()
