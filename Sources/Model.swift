import AppKit
import UserNotifications
import Carbon

let alertNames = ["Timer completed", "Battery protection activated", "App rule activated", "App rule deactivated", "Five minutes remaining"]
let keyNames = ["Toggle Brew", "Start favorite timer", "Open popover"]
let letters = Array("ASDFHGZXCVBQWERTY")
let codes = [0,1,2,3,4,5,6,7,8,9,11,12,13,14,15,16,17]
func clockText(_ s: Int) -> String {
    String(format: "%02d:%02d", s / 60, s % 60)
}

final class Model: ObservableObject {
    @Published var prefs: Preferences {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: "preferences")
            if oldValue.keys != prefs.keys { registerKeys() }
            if oldValue.appearance != prefs.appearance { setAppearance() }
            refresh()
        }
    }
    @Published var session = Session()
    @Published var now = Date()
    @Published var running = Set<String>()
    @Published var blocked = false
    @Published var warning: String?
    @Published var conflicts = [String]()
    let power = Power()
    var changed: () -> Void = {}
    var open: () -> Void = {}
    var hotkeys = [EventHotKeyRef]()
    var previous = [Rule]()
    var warned = false
    var initialized = false
    var source = powerSource()
    var rules: [Rule] { session.active(prefs, running) }
    var seconds: Int { session.remaining(now) }
    var active: Bool { !power.held.isEmpty }
    var reasons: [String] {
        (session.indefinite ? ["Until stopped"] : session.deadline != nil ? ["Timer"] : []) + rules.map(\.name)
    }
    var status: String {
        if blocked { return "Paused by battery protection" }
        if active { return "Keeping Mac awake" }
        if session.paused != nil { return "Timer paused" }
        return "Ready to brew"
    }
    init() {
        prefs = UserDefaults.standard.data(forKey: "preferences").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    }
    func setAppearance() {
        NSApp.appearance = prefs.appearance == "System" ? nil : NSAppearance(named: prefs.appearance == "Dark" ? .darkAqua : .aqua)
    }
    func start(_ minutes: Int? = nil) {
        warned = (minutes ?? 0) <= 5
        session.start(minutes.map { $0 * 60 }, now: Date())
        refresh()
    }
    func extend(_ minutes: Int) {
        let duration = session.duration + minutes * 60
        let total = session.remaining(Date()) + minutes * 60
        if session.paused != nil { session.paused = total }
        else { session.start(total, now: Date()) }
        session.duration = duration
        warned = total <= 300
        refresh()
    }
    func pause() { session.pauseOrResume(Date()); refresh() }
    func stop() { session.stop(); refresh() }
    func toggle() {
        if !reasons.isEmpty {
            let ids = rules.map(\.id)
            session.suppressed.formUnion(ids)
            stop()
        } else if session.paused != nil { pause() }
        else { start() }
    }
    func resumeRules() { session.suppressed.removeAll(); refresh() }
    func scan() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        session.suppressed.formIntersection(running)
        source = powerSource()
        refresh()
    }
    func refresh() {
        now = Date()
        if session.expire(now) { notify(0) }
        if session.deadline != nil && seconds <= 300 && !warned { warned = true; notify(4) }
        let current = rules
        if initialized {
            for r in current where !previous.contains(where: { $0.id == r.id }) { notify(2, r.name) }
            for r in previous where !current.contains(where: { $0.id == r.id }) { notify(3, r.name) }
        }
        initialized = true
        previous = current
        let request = session.protections(prefs, rules: current, ac: source.0, battery: source.1)
        let protection = request == nil && !reasons.isEmpty
        if protection && !blocked { notify(1) }
        blocked = protection
        warning = power.apply(request)
        changed()
    }
    func notify(_ index: Int, _ detail: String = "") {
        guard prefs.alerts[index] else { return }
        let center = UNUserNotificationCenter.current()
        let message = UNMutableNotificationContent()
        message.title = alertNames[index]
        message.body = detail
        message.sound = .default
        center.requestAuthorization(options: [.alert,.sound]) { allowed, _ in
            if allowed { center.add(UNNotificationRequest(identifier: UUID().uuidString, content: message, trigger: nil)) }
        }
    }
    func add(_ url: URL) {
        guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
              !prefs.rules.contains(where: { $0.id == id }) else { return }
        prefs.rules.append(Rule(id: id, name: url.deletingPathExtension().lastPathComponent, path: url.path, options: prefs.options))
    }
    func installKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return noErr }
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard key.signature == 0x42726577 else { return OSStatus(eventNotHandledErr) }
            let model = Unmanaged<Model>.fromOpaque(context).takeUnretainedValue()
            switch key.id {
            case 1: model.toggle()
            case 2: model.start(model.prefs.favorite)
            case 3: model.open()
            default: break
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        registerKeys()
    }
    func registerKeys() {
        for key in hotkeys { UnregisterEventHotKey(key) }
        hotkeys.removeAll()
        conflicts.removeAll()
        for (i, value) in prefs.keys.enumerated() {
            guard let c = value.first, let n = letters.firstIndex(of: c) else { continue }
            var key: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x42726577, id: UInt32(i+1))
            if RegisterEventHotKey(UInt32(codes[n]), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &key) == noErr, let key {
                hotkeys.append(key)
            } else { conflicts.append(keyNames[i]) }
        }
    }
}
