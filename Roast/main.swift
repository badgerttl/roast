import Carbon
import SwiftUI
import UserNotifications

let hotLetters = Array("ASDFHGZXCVBQWERTYUIOPLJKMN").map(String.init)
let hotCodes: [UInt32] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 32, 34, 31, 35, 37, 38, 40, 46, 45,
]
extension Hub {
  var commands: [String] { ([Tool.Home] + Tool.modules).map(\.id) + ["Toggle microphone"] }
  func install() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let context else { return OSStatus(eventNotHandledErr) }
        var key = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &key)
        guard key.signature == 0x526f_6173 else { return OSStatus(eventNotHandledErr) }
        let h = Unmanaged<Hub>.fromOpaque(context).takeUnretainedValue()
        let name = h.commands[Int(key.id)]
        if let t = Tool(rawValue: name) { h.open(t) } else { h.mute() }
        return noErr
      }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
  }
  func register() {
    for ref in keys { UnregisterEventHotKey(ref) }
    keys = []
    conflicts = []
    for (i, name) in commands.enumerated() {
      guard let key = config.shortcuts[name], let n = hotLetters.firstIndex(of: key) else {
        continue
      }
      let tool = Tool(rawValue: name) ?? .Mixer
      if config.disabled.contains(tool) { continue }
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x526f_6173, id: UInt32(i))
      if RegisterEventHotKey(
        hotCodes[n], UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
        == noErr, let ref
      {
        keys.append(ref)
      } else {
        conflicts.insert(name)
      }
    }
  }
}
final class RoastDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
  let h = Hub(), brew = Model(), fields = Fields(), prefs = SettingsViewState()
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  var pins = [Tool: NSStatusItem]()
  var brewReady = false
  var installed = false
  var displays = NSScreen.screens.count
  lazy var win: NSWindow = {
    let view = Dashboard(h: h, brew: brew, preferences: self.settings, fields: fields)
    let host = NSHostingController(rootView: view)
    host.sizingOptions = [.minSize]
    let w = NSWindow(contentViewController: host)
    w.title = "Roast"
    w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
    w.appearance = NSAppearance(named: .darkAqua)
    w.backgroundColor = NSColor(ink)
    w.isReleasedWhenClosed = false
    let area = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1152, height: 880)
    w.setContentSize(NSSize(width: min(1100, area.width - 40), height: min(810, area.height - 64)))
    w.center()
    w.setFrameAutosaveName("RoastDashboard")
    return w
  }()
  lazy var options: NSWindow = {
    let w = NSWindow(
      contentViewController: NSHostingController(rootView: SettingsView(state: prefs, m: brew)))
    w.title = "Brew Preferences"
    w.isReleasedWhenClosed = false
    w.center()
    return w
  }()
  func settings(_ tab: Int) {
    prefs.tab = tab
    options.makeKeyAndOrderFront(nil)
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    UNUserNotificationCenter.current().delegate = self
    let menu = NSMenu()
    let appMenu = NSMenu()
    appMenu.addItem(
      withTitle: "Roast Settings…", action: #selector(configureView), keyEquivalent: ","
    ).target = self
    appMenu.addItem(
      withTitle: "Quit Roast", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    menu.addItem(withTitle: "Roast", action: nil, keyEquivalent: "").submenu = appMenu
    let edit = NSMenu(title: "Edit")
    for (name, action, key) in [
      ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
    }
    menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
    NSApp.mainMenu = menu
    item.button?.image = cupImage(steaming: false)
    item.button?.toolTip = "Roast"
    item.button?.target = self
    item.button?.action = #selector(click(_:))
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    item.button?.imagePosition = .imageLeading
    item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    h.open = { [weak self] tool in
      guard let self else { return }
      if self.win.isKeyWindow && self.h.page == tool && self.h.query.isEmpty {
        self.win.orderOut(nil)
      } else {
        self.show(tool)
      }
    }
    h.refreshMenu = { [weak self] in self?.update() }
    h.configure = { [weak self] in DispatchQueue.main.async { self?.configure() } }
    brew.open = { [weak self] in self?.show(.Brew) }
    brew.changed = { [weak self] in self?.menuTitle() }
    h.isVisible = { [weak self] in self?.win.isVisible == true }
    NotificationCenter.default.addObserver(
      self, selector: #selector(screenChange),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    h.install()
    configure()
    h.start()
    for name in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(scan), name: name, object: nil)
    }
    show(.Home)
    #if ROAST_TEST
      runChecks()
    #endif
  }
  @objc func screenChange() {
    let count = NSScreen.screens.count
    defer { displays = count }
    guard count > displays, h.enabled.contains(.Spaces), AXIsProcessTrusted(),
      let layout = h.config.layouts.first(where: { $0.id == h.config.autoLayout })
    else { return }
    if layout.brew && brewReady && !brew.session.manual && !brew.session.timed { brew.start() }
    layout.restore(h.say)
  }
  @objc func configureView() { show(.Settings) }
  func configure() {
    h.register()
    for (t, p) in pins where !h.config.pinned.contains(t) || !h.enabled.contains(t) {
      NSStatusBar.system.removeStatusItem(p)
      pins.removeValue(forKey: t)
    }
    for t in h.enabled where h.config.pinned.contains(t) && pins[t] == nil {
      let pin = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      pin.button?.image = NSImage(systemSymbolName: t.info.0, accessibilityDescription: t.id)
      pin.button?.toolTip = t.id
      pin.button?.target = self
      pin.button?.action = #selector(click(_:))
      pins[t] = pin
    }
    scan()
  }
  @objc func scan() {
    #if ROAST_TEST
      let other = true
    #else
      let other = !NSRunningApplication.runningApplications(
        withBundleIdentifier: "local.jaymorris.Brew"
      ).isEmpty
    #endif
    if h.external != other { h.external = other }
    let ready = !other && h.enabled.contains(.Brew)
    if ready != brewReady {
      brewReady = ready
      if ready {
        if !defaults.bool(forKey: "importedBrew") {
          defaults.set(true, forKey: "importedBrew")
          if let data = defaults.persistentDomain(forName: "local.jaymorris.Brew")?["preferences"]
            as? Data, let original = try? JSONDecoder().decode(Preferences.self, from: data)
          {
            brew.prefs = original
          }
        }
        if !installed {
          brew.installKeys()
          installed = true
        } else {
          brew.registerKeys()
        }
      } else {
        options.close()
        brew.session = Session()
        brew.running = []
        for ref in brew.hotkeys { UnregisterEventHotKey(ref) }
        brew.hotkeys = []
        _ = brew.power.apply(nil)
      }
    }
    if ready { brew.scan() }
    menuTitle()
  }
  func update() {
    if h.count % 10 == 0 {
      scan()
    } else if brewReady && brew.session.deadline != nil {
      brew.refresh()
    }
    menuTitle()
  }
  func menuTitle() {
    let b = item.button
    var labels = [String]()
    if h.config.showCPU && h.enabled.contains(.Pulse) { labels.append(percent(h.data.cpu.last)) }
    if brewReady && brew.session.timed && brew.prefs.countdown {
      labels.append(clockText(brew.seconds))
    }
    if h.config.showTime && h.enabled.contains(.Steep),
      let alarm = h.config.timers.first(where: { $0.date > h.now })
    {
      labels.append("◷ " + clockText(Int(ceil(alarm.date.timeIntervalSince(h.now)))))
    }
    let title = labels.isEmpty ? "" : " " + labels.joined(separator: " · ")
    if b?.title != title { b?.title = title }
    let active = brewReady && brew.active
    if b?.tag != (active ? 2 : 1) {
      b?.tag = active ? 2 : 1
      b?.image =
        active
        ? cupImage(steaming: true)
        : NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: "Roast")
    }
    if let cpu = pins[.Pulse]?.button {
      cpu.imagePosition = .imageLeading
      cpu.title = " " + percent(h.data.cpu.last)
      cpu.contentTintColor =
        (h.data.cpu.last ?? 0) >= Double(h.config.cpuLimit) ? .systemOrange : nil
    }
    if let mic = pins[.Mixer]?.button {
      mic.toolTip = h.audio.muted == true ? "Mixer · Microphone muted" : "Mixer"
    }
    b?.toolTip = brewReady ? "Roast · " + brew.status : "Roast"
  }
  func show(_ t: Tool) {
    h.go(t)
    NSApp.activate(ignoringOtherApps: true)
    win.makeKeyAndOrderFront(nil)
  }
  @objc func click(_ sender: NSStatusBarButton) {
    if NSApp.currentEvent?.type == .rightMouseUp {
      let menu = NSMenu()
      for t in [.Home] + h.enabled + [.Settings] {
        let entry = menu.addItem(
          withTitle: t.id, action: #selector(selectTool(_:)), keyEquivalent: "")
        entry.target = self
        entry.image = NSImage(systemSymbolName: t.info.0, accessibilityDescription: nil)
      }
      menu.addItem(.separator())
      menu.addItem(
        withTitle: "Quit Roast", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
      menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
    } else if NSApp.currentEvent?.modifierFlags.contains(.option) == true && brewReady {
      brew.toggle()
    } else {
      show(pins.first(where: { $0.value.button === sender })?.key ?? .Home)
    }
  }
  @objc func selectTool(_ sender: NSMenuItem) { show(Tool(rawValue: sender.title) ?? .Home) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show(.Home)
    return true
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void
  ) { completion([.banner, .sound]) }
  func applicationWillTerminate(_ note: Notification) { _ = brew.power.apply(nil) }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = RoastDelegate()
app.delegate = delegate
app.run()
