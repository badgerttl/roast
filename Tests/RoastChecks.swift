import SwiftUI

extension RoastDelegate {
  func runChecks() {
    let now = Date()
    precondition(Alarm.parse("15m Tea", now: now)?.date.timeIntervalSince(now) == 900)
    precondition(Alarm.parse("4:30pm Leave", now: now) != nil)
    precondition(Alarm.parse("0m", now: now) == nil)
    precondition(transform("Decode", transform("Encode", "coffee")!) == "coffee")
    precondition(transform("JSON", "invalid") == nil)
    precondition(h.enabled.count == 18)
    precondition(
      Tool.allCases.allSatisfy {
        NSImage(systemSymbolName: $0.info.0, accessibilityDescription: nil) != nil
      })
    h.query = "audio"
    precondition(h.results.contains(.Mixer))
    h.query = ""
    h.pin(.Pulse)
    h.config.shortcuts["Scratch"] = "J"
    h.data.sample()
    let snapshot = try! JSONEncoder().encode(h.config)
    let copy = try! JSONDecoder().decode(Config.self, from: snapshot)
    precondition(copy.pinned.contains(.Pulse))
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try! FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    h.run("test-git", "/usr/bin/git", ["init", "-q", tmp.path]) { _, code in
      precondition(code == 0)
      self.h.config.repos = [tmp.path]
      self.h.repositories()
    }
    h.run("test-shell", "/bin/zsh", ["-fc", "printf roast"])
    precondition(h.enabled.contains(.Steep))
    h.config.disabled.insert(.Steep)
    precondition(!h.enabled.contains(.Steep))
    h.config.disabled.remove(.Steep)

    brew.running = []
    win.setContentSize(NSSize(width:1100,height:810))
    let pages = Tool.allCases
    func inspect(_ i: Int) {
      guard i < pages.count else {
        precondition(self.h.data.cpu.count > 1 && !self.h.data.ram.isEmpty)
        precondition(self.pins[.Pulse] != nil)
        precondition(self.h.output[tmp.path]?.hasPrefix("##") == true)
        precondition(self.h.output["test-shell"] == "roast")
        precondition(!self.h.keys.isEmpty || self.h.conflicts.contains("Scratch"))
        try? FileManager.default.removeItem(at: tmp)
        print(
          "All views rendered. Audio devices", self.h.audio.outputs.count, "GPU",
          self.h.output["gpu"] ?? "unknown", "Docker status",
          self.h.output["docker"]?.contains("\t") == true)
        self.h.config = Config()
        NSApp.terminate(nil)
        return
      }
      let t = pages[i]
      if i == 1 { self.win.setContentSize(NSSize(width: 890, height: 620)) }
      if t == .Brew { self.h.external = false }
      self.h.go(t)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
        let v = self.win.contentView!
        let rect = v.bounds
        let bitmap = v.bitmapImageRepForCachingDisplay(in: rect)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSColor(ink).setFill()
        rect.fill()
        v.displayIgnoringOpacity(rect, in: NSGraphicsContext.current!)
        NSGraphicsContext.restoreGraphicsState()
        if [
          .Home, .Settings, .Steep, .Scratch, .Clockwork, .Stash, .Brew, .Switchboard, .Unplug,
          .Mixer, .Shade,
        ].contains(t) {
          try! bitmap.representation(using: .png, properties: [:])!.write(
            to: Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(
              t.id + ".png"))
        }
        inspect(i + 1)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { inspect(0) }
  }
}
