import ServiceManagement
import SwiftUI

func transform(_ name: String, _ value: String) -> String? {
  switch name {
  case "JSON":
    guard let obj = try? JSONSerialization.jsonObject(with: Data(value.utf8)),
      let out = try? JSONSerialization.data(
        withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
    else { return nil }
    return String(decoding: out, as: UTF8.self)
  case "Encode": return Data(value.utf8).base64EncodedString()
  case "Decode": return Data(base64Encoded: value).flatMap { String(data: $0, encoding: .utf8) }
  case "Timestamp":
    if value.isEmpty { return String(Int(Date().timeIntervalSince1970)) }
    guard let n = Double(value), n.isFinite, abs(n) < 1e14 else { return nil }
    return ISO8601DateFormatter().string(
      from: Date(timeIntervalSince1970: abs(n) > 1e11 ? n / 1000 : n))
  case "UUID": return UUID().uuidString
  default: return nil
  }
}
extension Workspace {
  var stash: some View {
    Group {
      card("Text tools") {
        TextEditor(text: $f.text).font(.system(.body, design: .monospaced)).frame(height: 125)
        HStack {
          ForEach(["JSON", "Encode", "Decode", "Timestamp", "UUID"], id: \.self) { name in
            Button(name) {
              if let result = transform(name, f.text) {
                f.text = result
              } else {
                h.say("Invalid input for " + name)
              }
            }
          }
        }
        HStack {
          Button("Paste") { f.text = NSPasteboard.general.string(forType: .string) ?? "" }
          Button("Copy plain text") { h.copy(f.text) }
          Button("Pin to disk") { h.config.snippets.insert(f.text, at: 0) }.disabled(
            f.text.isEmpty || h.config.snippets.contains(f.text))
          Spacer()
          Button("Clear") { f.text = "" }
        }
      }
      card("Clipboard history") {
        Toggle(
          "Remember new text clips for one hour in memory",
          isOn: Binding(
            get: { h.capture },
            set: { value in
              h.clipCount = NSPasteboard.general.changeCount
              h.capture = value
              if !value {
                h.history = []
                h.clips = [:]
              }
            }))
        if h.capture {
          Text(
            "Exclusions use the foreground app and can miss sensitive content. Turn history off to clear it."
          )
          TextField("Excluded apps, comma separated", text: $h.config.excluded)
        }
        TextField("Search clips and pins", text: $f.filter)
        ForEach(
          (h.config.snippets + h.history.filter { !h.config.snippets.contains($0) }).filter {
            f.filter.isEmpty || $0.localizedCaseInsensitiveContains(f.filter)
          }, id: \.self
        ) { s in
          HStack {
            Text(String(s.prefix(100))).lineLimit(1)
            Spacer()
            Button("Edit") { f.text = s }
            Button("Copy") { h.copy(s) }
            if h.config.snippets.contains(s) {
              Button("Unpin") { h.config.snippets.removeAll { $0 == s } }
            }
          }
        }
      }
    }
  }
  var scratch: some View {
    card("Saved locally") {
      HStack {
        Toggle("Preview", isOn: $f.preview).toggleStyle(.switch)
        Spacer()
        Text("\(h.config.note.split(whereSeparator:{$0.isWhitespace}).count) words")
        Button("Copy") { h.copy(h.config.note) }
        Button("Export…") {
          let panel = NSSavePanel()
          panel.nameFieldStringValue = "Scratch.md"
          if panel.runModal() == .OK, let url = panel.url {
            do { try h.config.note.write(to: url, atomically: true, encoding: .utf8) } catch {
              h.say(error.localizedDescription)
            }
          }
        }
      }
      if f.preview {
        Text(
          (try? AttributedString(
            markdown: h.config.note,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(h.config.note)
        ).textSelection(.enabled).frame(maxWidth: .infinity, minHeight: 340, alignment: .topLeading)
      } else {
        TextEditor(text: $h.config.note).font(.system(size: 15, design: .monospaced)).lineSpacing(5)
          .frame(minHeight: 370).scrollContentBackground(.hidden)
      }
    }
  }
  var shelf: some View {
    Group {
      VStack(spacing: 12) {
        Image(systemName: "tray.and.arrow.down").font(.largeTitle).foregroundStyle(leaf)
        Text("Drop files or folders here").font(.headline)
        Text("Roast stores references. Removing a reference leaves the file untouched.")
          .foregroundStyle(.secondary)
        Button("Choose files…") { h.selectFiles() }
      }.frame(maxWidth: .infinity).tile(30).dropDestination(for: URL.self) { urls, _ in
        for url in urls where url.isFileURL && !h.config.files.contains(url.path) {
          h.config.files.append(url.path)
        }
        return true
      }
      ForEach(h.config.files, id: \.self) { path in
        HStack {
          Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(
            width: 32, height: 32)
          Text(URL(fileURLWithPath: path).lastPathComponent).help(path).lineLimit(1)
          Spacer()
          Button("Reveal") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
          }
          Button("Copy path") { h.copy(path) }
          Button("Remove") { h.config.files.removeAll { $0 == path } }
        }.tile(12).onDrag {
          NSItemProvider(contentsOf: URL(fileURLWithPath: path)) ?? NSItemProvider()
        }
      }
    }
  }
  var branch: some View {
    Group {
      HStack {
        Button("Add repositories…") { h.selectFiles(folders: true) }
        Button("Refresh") { h.repositories() }
      }
      ForEach(h.config.repos, id: \.self) { path in
        card(URL(fileURLWithPath: path).lastPathComponent) {
          Text(path).foregroundStyle(.secondary)
          console(path)
          HStack {
            Button("Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
            Button("Terminal") { terminal(path) }
            Spacer()
            Button("Remove") { h.config.repos.removeAll { $0 == path } }
          }
        }
      }
    }
  }
  func terminal(_ folder: String) {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
    else {
      h.say("Terminal unavailable")
      return
    }
    NSWorkspace.shared.open(
      [URL(fileURLWithPath: folder)], withApplicationAt: url,
      configuration: NSWorkspace.OpenConfiguration()
    ) { _, error in
      if let error { DispatchQueue.main.async { h.say(error.localizedDescription) } }
    }
  }
  var peek: some View {
    Group {
      card("Terminal launcher") {
        HStack {
          TextField("Folder", text: $f.terminalFolder)
          Button("Browse…") {
            let p = NSOpenPanel()
            p.canChooseDirectories = true
            p.canChooseFiles = false
            if p.runModal() == .OK, let u = p.url { f.terminalFolder = u.path }
          }
          Button("Open Terminal") { terminal(f.terminalFolder) }
        }
        Text(
          "Interactive shells open in Terminal."
        )
      }
      card("Quick command  /  zsh") {
        HStack {
          TextField("Enter a noninteractive command", text: $f.command).onSubmit { execute() }
          Button("Run") { execute() }.disabled(f.command.isEmpty || h.running.contains("shell"))
        }
        Text(
          "Runs locally in the selected folder with a 15-second timeout. Each command starts a fresh shell."
        ).foregroundStyle(.secondary)
        if h.output["shell"] != nil { console("shell", empty: "Finished without output") }
      }
    }
  }
  func execute() {
    guard !f.command.isEmpty else { return }
    h.output["shell"] = "Running…"
    h.run(
      "shell", "/bin/zsh",
      ["-fc", "cd -- \"$1\" || exit 1\n" + f.command, "roast", f.terminalFolder]
    ) { s, code in
      h.output["shell"] = s + "\n\nExit \(code)"
    }
    f.command = ""
  }
  var dock: some View {
    Group {
      HStack {
        Button("Refresh") { h.containers() }
        Button("Open Docker Desktop") {
          NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Docker.app"))
        }
      }
      let text = h.output["docker"] ?? "Loading…"
      if !text.contains("\t") { card("Docker") { console("docker", empty: "No containers found") } }
      ForEach(text.split(separator: "\n").map(String.init), id: \.self) { row in
        let cols = row.components(separatedBy: "\t")
        if cols.count == 4 {
          card(cols[1]) {
            Text(cols[3])
            HStack {
              Button("Logs") { h.run("logs", h.docker, ["logs", "--tail", "60", cols[0]]) }
              ForEach(cols[2] == "running" ? ["stop", "restart"] : ["start"], id: \.self) {
                action in
                let key = action + " " + cols[0]
                Button(f.confirm == key ? "Confirm " + action : action.capitalized) {
                  if f.confirm != key {
                    f.confirm = key
                    return
                  }
                  f.confirm = ""
                  h.run("change", h.docker, [action, cols[0]]) { s, code in
                    h.say(code == 0 ? "Container updated" : String(s.prefix(150)))
                    h.containers()
                  }
                }
              }
            }
          }
        }
      }
      if h.output["stats"] != nil {
        card("Resource usage") { console("stats", empty: "No running containers") }
      }
      if h.output["logs"] != nil {
        card("Recent logs") {
          Button("Clear") { h.output["logs"] = nil }
          console("logs")
        }
      }
    }
  }
  var palette: some View {
    Group {
      Button("Pick a color from the screen") {
        NSColorSampler().show { c in
          guard let c = c?.usingColorSpace(.sRGB) else { return }
          let hex = String(
            format: "#%02X%02X%02X", Int(round(c.redComponent * 255)),
            Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
          h.config.colors.removeAll { $0 == hex }
          h.config.colors.insert(hex, at: 0)
          h.copy(hex)
        }
      }.buttonStyle(.borderedProminent)
      ForEach(h.config.colors, id: \.self) { hex in
        let n = Int(hex.dropFirst(), radix: 16) ?? 0
        let r = n >> 16
        let g = (n >> 8) & 255
        let b = n & 255
        let rgb = "rgb(\(r), \(g), \(b))"
        HStack {
          RoundedRectangle(cornerRadius: 10).fill(
            Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
          ).frame(width: 90, height: 55)
          Text(hex).monospaced()
          Spacer()
          Button("Copy HEX") { h.copy(hex) }
          Button(rgb) { h.copy(rgb) }
          Button("Remove") { h.config.colors.removeAll { $0 == hex } }
        }.tile()
      }
    }
  }
  var clocks: some View {
    let date = h.now.addingTimeInterval(Double(f.offset) * 3600)
    let overlap = (0..<24).first { hour in
      h.config.zones.allSatisfy { id in
        var c = Calendar.current
        c.timeZone = TimeZone(identifier: id) ?? .current
        return (9..<17).contains(
          c.component(.hour, from: h.now.addingTimeInterval(Double(hour) * 3600)))
      }
    }
    return Group {
      card("Meeting planner") {
        Stepper("Preview \(f.offset) hours from now", value: $f.offset, in: 0...48)
        if let overlap {
          Button("Next shared work hour · +\(overlap)h") { f.offset = overlap }
        } else {
          Text("No shared 9–5 window in the next 24 hours.")
        }
        Button("Reset to now") { f.offset = 0 }
      }
      ForEach(h.config.zones, id: \.self) { id in
        let tz = TimeZone(identifier: id) ?? .current
        HStack {
          Text(id.replacingOccurrences(of: "_", with: " ")).font(.headline)
          Spacer()
          Text(date, format: .dateTime.weekday().hour().minute()).environment(\.timeZone, tz).font(
            .title2
          ).monospacedDigit()
          Button("Remove") { h.config.zones.removeAll { $0 == id } }
        }.tile()
      }
      TextField("Add city or time zone", text: $f.zone)
      if !f.zone.isEmpty {
        ForEach(
          TimeZone.knownTimeZoneIdentifiers.filter {
            $0.localizedCaseInsensitiveContains(f.zone.replacingOccurrences(of: " ", with: "_"))
              && !h.config.zones.contains($0)
          }.prefix(10), id: \.self
        ) { id in
          Button("+ " + id) {
            h.config.zones.append(id)
            f.zone = ""
          }
        }
      }
    }
  }
  var chord: some View {
    let pairs = systemKeys
    return Group {
      TextField("Filter shortcuts", text: $f.chord)
      card("Application shortcuts") {
        Menu(f.keySource.isEmpty ? "Choose a running application…" : f.keySource) {
          ForEach(
            NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular },
            id: \.processIdentifier
          ) { app in
            Button(app.localizedName ?? "App") {
              guard AXIsProcessTrusted() else {
                h.say("Allow Roast in Accessibility to read app menu shortcuts")
                openSettings("com.apple.preference.security?Privacy_Accessibility")
                return
              }
              f.keySource = app.localizedName ?? "App"
              f.appKeys = [:]
              DispatchQueue.global(qos: .userInitiated).async {
                let result = applicationShortcuts(app)
                DispatchQueue.main.async {
                  f.appKeys = result
                  if result.isEmpty { h.say("No menu shortcuts available") }
                }
              }
            }
          }
        }
        ForEach(
          f.appKeys.keys.sorted().filter {
            f.chord.isEmpty || $0.localizedCaseInsensitiveContains(f.chord)
          }, id: \.self
        ) { title in
          LabeledContent(title, value: f.appKeys[title] ?? "")
        }
      }
      card("Roast") {
        ForEach(
          h.commands.filter { $0.localizedCaseInsensitiveContains(f.chord) || f.chord.isEmpty },
          id: \.self
        ) { name in
          LabeledContent(
            name,
            value: h.config.shortcuts[name].flatMap { $0.isEmpty ? nil : "⌃ ⌥ " + $0 }
              ?? "Unassigned")
        }
        Button("Customize") { h.go(.Settings) }
      }
      card("macOS defaults") {
        ForEach(
          pairs.keys.sorted().filter {
            f.chord.isEmpty || $0.localizedCaseInsensitiveContains(f.chord)
          }, id: \.self
        ) { key in
          LabeledContent(key, value: pairs[key] ?? "")
        }
      }
    }
  }
  var settings: some View {
    Group {
      card("Roast") {
        Picker(
          "Dashboard theme",
          selection: Binding(get: { h.config.theme ?? "Evergreen" }, set: { h.config.theme = $0 })
        ) {
          ForEach(["Evergreen", "Espresso", "Midnight"], id: \.self) { Text($0) }
        }.pickerStyle(.segmented)
        Toggle(
          "Launch Roast at login",
          isOn: Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
              do {
                if on {
                  try SMAppService.mainApp.register()
                } else {
                  try SMAppService.mainApp.unregister()
                }
              } catch { h.say(error.localizedDescription) }
            }))
        if !h.external { Button("Brew preferences…") { preferences(0) } }
        Button("Quit Roast") { NSApp.terminate(nil) }
      }
      card("Modules  /  menu bar  /  global shortcuts") {
        ForEach([Tool.Home] + Tool.modules) { t in
          HStack {
            if t != .Home {
              Text(t.id).frame(width: 110, alignment: .leading)
              Toggle(
                t.id,
                isOn: Binding(
                  get: { h.enabled.contains(t) },
                  set: { on in
                    if on {
                      h.config.disabled.remove(t)
                    } else {
                      if t == .Brew { brew.stop() }
                      if t == .Stash {
                        h.capture = false
                        h.history = []
                        h.clips = [:]
                      }
                      if t == .Steep { for a in h.config.timers { h.cancel(a.id) } }
                      h.config.disabled.insert(t)
                    }
                  })
              ).labelsHidden().toggleStyle(.switch)
            } else {
              Text("Overview")
            }
            Spacer()
            if t != .Home {
              Button(h.config.pinned.contains(t) ? "Unpin" : "Pin") { h.pin(t) }.disabled(
                !h.enabled.contains(t))
            }
            shortcut(t.id)
          }
        }
        shortcut("Toggle microphone")
        Text("Turning off Steep cancels reminders. Turning off Brew ends Roast’s manual session.")
          .font(.caption).foregroundStyle(.secondary)
      }
    }
  }
  func shortcut(_ name: String) -> some View {
    HStack {
      if name == "Toggle microphone" {
        Text(name)
        Spacer()
      }
      if h.conflicts.contains(name) { Text("In use").foregroundStyle(.orange) }
      Picker(
        name,
        selection: Binding(
          get: { h.config.shortcuts[name] ?? "" }, set: { h.config.shortcuts[name] = $0 })
      ) {
        Text("None").tag("")
        ForEach(hotLetters.sorted(), id: \.self) { Text("⌃ ⌥ " + $0).tag($0) }
      }.labelsHidden().frame(width: 120)
    }
  }
}
