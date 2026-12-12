import CoreAudio
import CoreWLAN
import ServiceManagement
import SwiftUI

final class Fields: ObservableObject {
  @Published var reminder = ""
  @Published var text = ""
  @Published var filter = ""
  @Published var title = ""
  @Published var zone = ""
  @Published var chord = ""
  @Published var route = ""
  @Published var preview = false
  @Published var repeatTimer = false
  @Published var keepAwake = false
  @Published var offset = 0
  @Published var terminalFolder = NSHomeDirectory()
  @Published var command = ""
  @Published var appKeys = [String: String]()
  @Published var keySource = ""
  @Published var confirm = ""
}
struct Workspace: View {
  @ObservedObject var h: Hub
  @ObservedObject var brew: Model
  @ObservedObject var f: Fields
  let preferences: (Int) -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      switch h.page {
      case .Brew:
        if h.external {
          Text("Brew is already running. Your current session stays in that app until you quit it.")
          Button("Show Brew") { h.revealBrew() }
        } else {
          Panel(m: brew, settings: preferences, embedded: true).clipShape(
            RoundedRectangle(cornerRadius: 20)
          ).frame(maxWidth: .infinity)
        }
      case .Pulse: pulse
      case .Switchboard: switches
      case .Spaces: spaces
      case .Steep: steep
      case .Mixer: mixer
      case .Stash: stash
      case .Chord: chord
      case .Unplug: unplug
      case .Beacon: beacon
      case .Dockyard: dock
      case .Branch: branch
      case .Shelf: shelf
      case .Peek: peek
      case .Shade: shade
      case .Palette: palette
      case .Scratch: scratch
      case .Clockwork: clocks
      case .Settings: settings
      case .Home: EmptyView()
      }
    }.textFieldStyle(.roundedBorder).controlSize(.large)
  }
  func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 13) {
      Text(title.uppercased()).eyebrow()
      content()
    }.frame(maxWidth: .infinity, alignment: .leading).tile()
  }
  func console(_ key: String, empty: String = "No results") -> some View {
    let s = h.output[key] ?? "Loading…"
    return Text(s.isEmpty ? empty : s).font(.system(size: 12, design: .monospaced)).textSelection(
      .enabled
    ).lineSpacing(4).fixedSize(horizontal: false, vertical: true).frame(
      maxWidth: .infinity, alignment: .leading)
  }
  var pulse: some View {
    VStack(alignment: .leading, spacing: 14) {
      MetricsRow(h: h)
      card("System") {
        LabeledContent("GPU", value: h.output["gpu"] ?? "—")
        LabeledContent("Free storage", value: bytes(h.data.free) + " of " + bytes(h.data.disk))
        LabeledContent("Swap used", value: bytes(h.data.swap))
        LabeledContent("Upload", value: bytes(h.data.up.last ?? 0) + "/s")
        Toggle("Show CPU in menu bar", isOn: $h.config.showCPU)
        Stepper("CPU warning at \(h.config.cpuLimit)%", value: $h.config.cpuLimit, in: 1...100)
      }
      card("Top processes  /  CPU % · RSS KB · name") { console("procs") }
    }
  }
  var unplug: some View {
    let power = powerSource()
    return Group {
      card(power.0 ? "External power" : "On battery") {
        Text("\(power.1)%").font(.system(size: 52, weight: .bold, design: .rounded))
          .foregroundStyle(leaf)
        ProgressView(value: Double(power.1), total: 100)
        console("battery")
      }
      card("Battery telemetry") {
        LabeledContent("Battery current", value: h.output["current"] ?? "Reading…")
        console("health", empty: "No battery telemetry reported by this Mac.")
        Button("Refresh") { h.battery() }
      }
    }
  }
  var beacon: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(h.connectivity).font(.title).foregroundStyle(leaf)
      HStack {
        MetricTile(
          name: "RECEIVE", value: bytes(h.data.down.last ?? 0) + "/s", color: leaf,
          samples: h.data.down, ceiling: h.data.down.max() ?? 1)
        MetricTile(
          name: "SEND", value: bytes(h.data.up.last ?? 0) + "/s", color: Tool.Pulse.tint,
          samples: h.data.up, ceiling: h.data.up.max() ?? 1)
      }
      card("Connection quality") {
        if h.connectivity == "Wi-Fi", let wifi = CWWiFiClient.shared().interface() {
          LabeledContent("Signal", value: "\(wifi.rssiValue()) dBm")
          LabeledContent("Link speed", value: "\(Int(wifi.transmitRate())) Mbps")
        }
        Button("Check latency to 1.1.1.1") {
          h.run("ping", "/sbin/ping", ["-c", "3", "-W", "1500", "1.1.1.1"])
        }
        if h.output["ping"] != nil { console("ping") }
      }
      card("Connection history") {
        ForEach(h.transitions.indices, id: \.self) { Text(h.transitions[$0]).monospacedDigit() }
      }
    }
  }
  func changeAudio(_ input: Bool, _ id: UInt32) {
    if !h.audio.set(
      input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
      id)
    {
      h.say("Device unavailable")
    }
    h.audio = Sound()
  }
  func route(_ input: Bool) -> some View {
    let list = input ? h.audio.inputs : h.audio.outputs
    return card(input ? "Input" : "Output") {
      ForEach(list.keys.sorted(), id: \.self) { id in
        Button {
          changeAudio(input, id)
        } label: {
          HStack {
            Image(systemName: input ? "mic" : "speaker.wave.2")
            Text(list[id] ?? "Device")
            Spacer()
            if id == (input ? h.audio.input : h.audio.output) {
              Image(systemName: "checkmark.circle.fill").foregroundStyle(leaf)
            }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      if list.isEmpty { Text("No devices detected") }
    }
  }
  var mixer: some View {
    Group {
      route(false)
      Picker(
        "Switch when connected",
        selection: Binding(get: { h.config.preferred ?? "" }, set: { h.config.preferred = $0 })
      ) {
        Text("Off").tag("")
        ForEach(Array(Set(h.audio.outputs.values)).sorted(), id: \.self) { Text($0).tag($0) }
        if let name = h.config.preferred, !name.isEmpty, !h.audio.outputs.values.contains(name) {
          Text(name + " (offline)").tag(name)
        }
      }
      route(true)
      if let muted = h.audio.muted {
        Button(muted ? "Unmute microphone" : "Mute microphone") { h.mute() }
      } else {
        Text("This input doesn’t expose hardware mute.").foregroundStyle(.secondary)
      }
      card("Device pairs") {
        HStack {
          TextField("Profile name", text: $f.route)
          Button("Save current pair") {
            h.config.routes[f.route] = [
              h.audio.inputs[h.audio.input] ?? "", h.audio.outputs[h.audio.output] ?? "",
            ]
            f.route = ""
          }.disabled(f.route.isEmpty)
        }
        ForEach(h.config.routes.keys.sorted(), id: \.self) { name in
          HStack {
            Button(name) {
              if let pair = h.config.routes[name], pair.count == 2,
                let mic = h.audio.inputs.first(where: { $0.value == pair[0] }),
                let speakers = h.audio.outputs.first(where: { $0.value == pair[1] })
              {
                changeAudio(true, mic.key)
                changeAudio(false, speakers.key)
              } else {
                h.say("Reconnect both devices to use this pair")
              }
            }
            Spacer()
            Button("Remove") { h.config.routes.removeValue(forKey: name) }
          }
        }
      }
    }
  }
  var spaces: some View {
    Group {
      card("Capture visible windows") {
        Text(
          "Arrange your apps, then save their positions. Restoring opens missing apps and scales the layout to connected displays."
        )
        if !AXIsProcessTrusted() {
          Button("Open Accessibility settings") {
            openSettings("com.apple.preference.security?Privacy_Accessibility")
          }
        }
        HStack {
          TextField("Layout name", text: $f.title)
          Button("Save layout") {
            guard AXIsProcessTrusted() else {
              h.say("Allow Roast in Accessibility first")
              return
            }
            let layout = Layout.capture(f.title)
            if layout.windows.isEmpty {
              h.say("No accessible windows found")
            } else {
              h.config.layouts.append(layout)
              f.title = ""
            }
          }.disabled(f.title.isEmpty)
        }
      }
      if !h.config.layouts.isEmpty {
        Picker(
          "Restore on external display connection",
          selection: Binding(
            get: { h.config.autoLayout?.uuidString ?? "" },
            set: { h.config.autoLayout = UUID(uuidString: $0) })
        ) {
          Text("Off").tag("")
          ForEach(h.config.layouts) { layout in Text(layout.name).tag(layout.id.uuidString) }
        }
      }
      ForEach(h.config.layouts) { layout in
        card(layout.name) {
          Text("\(layout.windows.count) windows  ·  \(Set(layout.windows.map(\.app)).count) apps")
          HStack {
            Button("Restore") {
              if layout.brew && !brew.active && !h.external && h.enabled.contains(.Brew) {
                brew.start()
              }
              layout.restore(h.say)
            }
            Toggle(
              "Start Brew",
              isOn: Binding(
                get: { layout.brew },
                set: { value in
                  if let i = h.config.layouts.firstIndex(where: { $0.id == layout.id }) {
                    h.config.layouts[i].brew = value
                  }
                }))
            Spacer()
            Button("Remove") {
              if h.config.autoLayout == layout.id { h.config.autoLayout = nil }
              h.config.layouts.removeAll { $0.id == layout.id }
            }
          }
        }
      }
    }
  }
  func addAlarm() {
    guard var alarm = Alarm.parse(f.reminder, now: Date()) else {
      h.say("Try 15m Take a break or 4:30pm Call")
      return
    }
    if f.repeatTimer { alarm.interval = max(1, Int(alarm.date.timeIntervalSinceNow.rounded())) }
    h.schedule(alarm)
    if f.keepAwake && !h.external && !brew.session.manual && !brew.session.timed
      && h.enabled.contains(.Brew)
    {
      brew.start(max(1, Int(ceil(alarm.date.timeIntervalSinceNow / 60))))
    }
    f.reminder = ""
  }
  var steep: some View {
    Group {
      card("New reminder") {
        HStack {
          ForEach([5, 15, 25, 45, 60], id: \.self) { minutes in
            Button("\(minutes)m") {
              f.reminder =
                "\(minutes)m "
                + f.reminder.split(separator: " ", maxSplits: 1).dropFirst().joined(separator: " ")
            }
          }
        }
        HStack {
          TextField("15m Check deployment  ·  4:30pm Leave", text: $f.reminder).onSubmit {
            addAlarm()
          }
          Button("Set reminder") { addAlarm() }.buttonStyle(.borderedProminent)
        }
        Toggle("Repeat at this interval while Roast runs", isOn: $f.repeatTimer)
        if !h.external && h.enabled.contains(.Brew) {
          Toggle("Start a matching Brew timer if idle", isOn: $f.keepAwake)
        }
        Toggle("Show next countdown in menu bar", isOn: $h.config.showTime)
      }
      if h.config.timers.isEmpty {
        Label(
          "No reminders yet. Add a duration or a time, followed by a message.", systemImage: "bell"
        ).foregroundStyle(.secondary)
      }
      ForEach(h.config.timers) { a in
        HStack {
          VStack(alignment: .leading) {
            Text(a.text).font(.headline)
            Text(a.date, style: .relative).foregroundStyle(.secondary)
          }
          Spacer()
          Text(a.date <= h.now ? "Due" : clockText(Int(ceil(a.date.timeIntervalSince(h.now)))))
            .font(.title2).monospacedDigit().foregroundStyle(leaf)
          Button("Snooze 5m") {
            var b = a
            b.date = Date().addingTimeInterval(300)
            h.schedule(b)
          }
          Button("Dismiss") { h.cancel(a.id) }
        }.tile()
      }
    }
  }
  func openSettings(_ pane: String) {
    if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
  }
  var switches: some View {
    Group {
      card("Quick actions") {
        HStack {
          if h.enabled.contains(.Brew) && !h.external {
            Button(brew.active ? "Stop Brew" : "Start Brew") { brew.toggle() }
          }
          if h.enabled.contains(.Mixer) { Button("Toggle microphone") { h.mute() } }
          Button("Clear clipboard") {
            NSPasteboard.general.clearContents()
            h.say("Clipboard cleared")
          }
          Button("Screenshot tools") {
            NSWorkspace.shared.open(
              URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"))
          }
        }
        Button("Open Weather") {
          NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Weather.app"))
        }
        Button("Toggle hidden files & relaunch Finder") { h.finder("AppleShowAllFiles") }
      }
      card("System settings") {
        ForEach(
          ["Displays", "Sound", "Bluetooth", "Wi-Fi", "Focus", "Battery", "Notifications"],
          id: \.self
        ) { pane in
          Button {
            let special = ["Wi-Fi": "wifi-settings-extension", "Bluetooth": "BluetoothSettings"]
            openSettings("com.apple." + (special[pane] ?? pane + "-Settings.extension"))
          } label: {
            HStack {
              Text(pane)
              Spacer()
              Image(systemName: "arrow.up.right")
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
    }
  }
  var shade: some View {
    Group {
      card("Clear the desktop") {
        Text("Toggling desktop icons relaunches Finder. Files remain in place.")
        Button("Toggle desktop icons") { h.finder("CreateDesktop", fallback: true) }
        Button("Hide other applications") { NSApp.hideOtherApplications(nil) }
        Button("Show all applications") { NSApp.unhideAllApplications(nil) }
      }
      card("Presentation controls") {
        TextField(
          "Optional shortcut name for presentation mode",
          text: Binding(get: { h.config.presentation ?? "" }, set: { h.config.presentation = $0 }))
        if let name = h.config.presentation, !name.isEmpty {
          Button("Run “" + name + "” in Shortcuts") {
            h.run("presentation", "/usr/bin/shortcuts", ["run", name]) { s, code in
              h.say(code == 0 ? "Shortcut completed" : String(s.prefix(120)))
            }
          }
        }
        Button("Open Focus settings") { openSettings("com.apple.Focus-Settings.extension") }
        if h.enabled.contains(.Brew) && !h.external {
          Button("Keep awake for 1 hour") { brew.start(60) }
        }
      }
    }
  }
}
extension Hub {
  func mute() {
    audio = Sound()
    guard let old = audio.muted, audio.set(kAudioDevicePropertyMute, old ? 0 : 1, mic: true) else {
      say("Mute unavailable on this microphone")
      return
    }
    audio = Sound()
    say(audio.muted == true ? "Microphone muted" : "Microphone live")
  }
  func finder(_ key: String, fallback: Bool = false) {
    let value =
      (defaults.persistentDomain(forName: "com.apple.finder")?[key] as? NSNumber)?.boolValue
      ?? fallback
    run(
      "finder", "/usr/bin/defaults",
      ["write", "com.apple.finder", key, "-bool", value ? "false" : "true"]
    ) { _, code in
      if code == 0 {
        self.run("restart", "/usr/bin/killall", ["Finder"])
      } else {
        self.say("Finder preference unavailable")
      }
    }
  }
}
