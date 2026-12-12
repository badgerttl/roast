import Carbon
import CoreAudio
import Network
import SwiftUI
import UserNotifications

enum Tool: String, CaseIterable, Codable, Identifiable {
  case Home, Brew, Pulse, Switchboard, Spaces, Steep, Mixer, Stash, Chord, Unplug, Beacon, Dockyard,
    Branch, Shelf, Peek, Shade, Palette, Scratch, Clockwork, Settings
  var id: String { rawValue }
  var group: String {
    switch self {
    case .Brew, .Steep, .Shade, .Clockwork, .Scratch: return "Focus"
    case .Pulse, .Mixer, .Unplug, .Beacon, .Switchboard: return "System"
    case .Spaces, .Chord, .Palette, .Stash, .Shelf: return "Workspace"
    case .Dockyard, .Branch, .Peek: return "Developer"
    default: return ""
    }
  }
  var info: (String, String) {
    switch self {
    case .Home: return ("square.grid.2x2.fill", "Overview")
    case .Brew: return ("cup.and.saucer.fill", "Keep your Mac awake")
    case .Pulse: return ("waveform.path.ecg", "Live system activity")
    case .Switchboard: return ("switch.2", "Quick controls")
    case .Spaces: return ("rectangle.3.group", "Window layouts")
    case .Steep: return ("timer", "Named reminders")
    case .Mixer: return ("headphones", "Audio routing")
    case .Stash: return ("doc.on.clipboard", "Clips & text tools")
    case .Chord: return ("keyboard", "Shortcut guide")
    case .Unplug: return ("battery.75percent", "Battery & charging")
    case .Beacon: return ("antenna.radiowaves.left.and.right", "Network quality")
    case .Dockyard: return ("shippingbox", "Docker containers")
    case .Branch: return ("arrow.triangle.branch", "Git repositories")
    case .Shelf: return ("tray.full", "File drop zone")
    case .Peek: return ("terminal", "Quick terminal")
    case .Shade: return ("moon.stars.fill", "Presentation mode")
    case .Palette: return ("eyedropper", "Screen colors")
    case .Scratch: return ("square.and.pencil", "Markdown notebook")
    case .Clockwork: return ("globe", "World clocks")
    case .Settings: return ("gearshape", "Customize Roast")
    }
  }
  static var modules: [Tool] { allCases.filter { !$0.group.isEmpty } }
  var tint: Color {
    switch group {
    case "Focus": return leaf
    case "System": return .init(red: 0.48, green: 0.81, blue: 1)
    case "Workspace": return .init(red: 1, green: 0.76, blue: 0.49)
    default: return .init(red: 0.79, green: 0.69, blue: 1)
    }
  }
}
struct Config: Codable {
  var disabled = Set<Tool>(), pinned = Set<Tool>()
  var shortcuts = [String: String]()
  var timers = [Alarm]()
  var zones = ["America/New_York", "Europe/London", "Asia/Tokyo"]
  var files = [String](), repos = [String](), colors = [String](), snippets = [String]()
  var layouts = [Layout]()
  var note = ""
  var autoLayout: UUID?
  var preferred: String?
  var presentation: String?
  var theme: String?
  var cpuLimit = 85
  var excluded = "1Password,Passwords,Keychain Access,Bitwarden"
  var showCPU = false
  var showTime = true
  var routes = [String: [String]]()
}
let defaults = UserDefaults.standard
final class Hub: NSObject, ObservableObject {
  @Published var config =
    defaults.data(forKey: "suite").flatMap { try? JSONDecoder().decode(Config.self, from: $0) }
    ?? Config()
  {
    didSet {
      defaults.set(try? JSONEncoder().encode(config), forKey: "suite")
      if oldValue.pinned != config.pinned || oldValue.disabled != config.disabled
        || oldValue.shortcuts != config.shortcuts
      {
        configure()
      }
    }
  }
  @Published var page = Tool.Home
  @Published var floating = false
  @Published var query = ""
  @Published var now = Date()
  @Published var status = ""
  @Published var external = true
  @Published var data = Metrics()
  @Published var output = [String: String]()
  @Published var audio = Sound()
  @Published var history = [String]()
  @Published var capture = false
  @Published var connectivity = "Checking connection"
  @Published var transitions = [String]()
  @Published var conflicts = Set<String>()
  var clips = [String: Date]()
  var clipCount = NSPasteboard.general.changeCount
  var open: (Tool) -> Void = { _ in }
  var refreshMenu: () -> Void = {}
  var configure: () -> Void = {}
  var running = Set<String>()
  let monitor = NWPathMonitor()
  var isVisible: () -> Bool = { true }
  var keys = [EventHotKeyRef]()
  var toast: DispatchWorkItem?
  var enabled: [Tool] { Tool.modules.filter { !config.disabled.contains($0) } }
  var results: [Tool] {
    enabled.filter {
      query.isEmpty
        || ($0.id + " " + $0.info.1 + " " + $0.group).localizedCaseInsensitiveContains(query)
    }
  }
  func say(_ text: String) {
    status = text
    toast?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.status = "" }
    toast = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
  }
  func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    say("Copied to clipboard")
  }
  func revealBrew() {
    if let url = NSRunningApplication.runningApplications(
      withBundleIdentifier: "local.jaymorris.Brew"
    ).first?.bundleURL {
      NSWorkspace.shared.open(url)
    }
  }
  func go(_ t: Tool) {
    query = ""
    page = t
    if t == .Mixer { audio = Sound() }
    if t == .Dockyard { containers() }
    if t == .Branch { repositories() }
    if t == .Unplug { battery() }
    if t == .Pulse { processes() }
  }
  func start() {
    monitor.pathUpdateHandler = { [weak self] path in
      DispatchQueue.main.async {
        guard let self, self.enabled.contains(.Beacon) else { return }
        let name =
          path.status != .satisfied
          ? "Offline"
          : path.usesInterfaceType(.wifi)
            ? "Wi-Fi" : path.usesInterfaceType(.wiredEthernet) ? "Ethernet" : "Connected"
        if name != self.connectivity {
          self.connectivity = name
          self.transitions = Array(
            ([Date().formatted(date: .omitted, time: .standard) + "   " + name] + self.transitions)
              .prefix(20))
        }
      }
    }
    monitor.start(queue: .global(qos: .utility))
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(timer, forMode: .common)
    tick()
  }
  var count = 0
  func tick() {
    now = Date()
    if count % 2 == 0 && (enabled.contains(.Pulse) || enabled.contains(.Beacon)) { data.sample() }
    if isVisible() && count % 10 == 0 && page == .Pulse { processes() }
    if isVisible() && count % 10 == 0 && page == .Dockyard { containers() }
    if isVisible() && count % 15 == 0 && page == .Unplug { battery() }
    if count % 3 == 0 && enabled.contains(.Mixer)
      && ((isVisible() && page == .Mixer) || config.pinned.contains(.Mixer)
        || !(config.preferred ?? "").isEmpty)
    {
      let current = Sound()
      if let name = config.preferred, !audio.outputs.values.contains(name),
        let id = current.outputs.first(where: { $0.value == name })?.key
      {
        if !current.set(kAudioHardwarePropertyDefaultOutputDevice, id) {
          say("Couldn’t switch audio output")
        }
      }
      audio = current
    }
    count += 1
    if capture && enabled.contains(.Stash) { pollClips() }
    if enabled.contains(.Steep) {
      for var alarm in config.timers where alarm.date <= now && alarm.interval > 0 {
        let step = Double(alarm.interval)
        alarm.date.addTimeInterval((floor(now.timeIntervalSince(alarm.date) / step) + 1) * step)
        schedule(alarm)
      }
    }
    refreshMenu()
  }
  func pollClips() {
    let paste = NSPasteboard.general
    clips = clips.filter { now.timeIntervalSince($0.value) < 3600 }
    history.removeAll { clips[$0] == nil }
    guard clipCount != paste.changeCount else { return }
    clipCount = paste.changeCount
    let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
    guard
      !config.excluded.split(separator: ",").contains(where: {
        app.localizedCaseInsensitiveContains($0.trimmingCharacters(in: .whitespaces))
      }),
      !(paste.types ?? []).contains(where: {
        $0.rawValue.contains("Concealed") || $0.rawValue.contains("Transient")
      }),
      let s = paste.string(forType: .string), !s.isEmpty, s.utf8.count <= 64000
    else { return }
    history = Array(([s] + history.filter { $0 != s }).prefix(30))
    clips[s] = now
    clips = clips.filter { history.contains($0.key) }
  }
  func cancel(_ id: UUID) {
    config.timers.removeAll { $0.id == id }
    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
      id.uuidString
    ])
  }
  func schedule(_ alarm: Alarm) {
    cancel(alarm.id)
    config.timers.append(alarm)
    config.timers.sort { $0.date < $1.date }
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
      DispatchQueue.main.async {
        guard allowed else {
          self.say("Alerts disabled. Check Notifications in System Settings.")
          return
        }
        guard self.config.timers.contains(where: { $0.id == alarm.id && $0.date == alarm.date })
        else { return }
        let message = UNMutableNotificationContent()
        message.title = "Steep"
        message.body = alarm.text
        message.sound = .default
        center.add(
          UNNotificationRequest(
            identifier: alarm.id.uuidString, content: message,
            trigger: UNTimeIntervalNotificationTrigger(
              timeInterval: max(1, alarm.date.timeIntervalSinceNow), repeats: false)))
      }
    }
  }
}
