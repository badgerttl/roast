import AppKit
import CoreAudio
import CoreWLAN
import IOKit.ps

func bytes(_ value: Double) -> String {
  ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .decimal)
}
extension Hub {
  func run(_ key: String, _ path: String, _ args: [String], done: ((String, Int32) -> Void)? = nil)
  {
    guard !running.contains(key) else { return }
    running.insert(key)
    if output[key] == nil { output[key] = "Loading…" }
    DispatchQueue.global(qos: .utility).async {
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: path)
      p.arguments = args
      p.standardOutput = pipe
      p.standardError = pipe
      p.standardInput = FileHandle.nullDevice
      var env = ProcessInfo.processInfo.environment
      env["PATH"] =
        "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:" + NSHomeDirectory()
        + "/.docker/bin"
      env["GIT_OPTIONAL_LOCKS"] = "0"
      p.environment = env
      var result = ""
      var code: Int32 = -1
      do {
        try p.run()
        DispatchQueue.global().asyncAfter(deadline: .now() + 15) {
          if p.isRunning { p.terminate() }
        }
        var bytes = Data()
        while true {
          let chunk = pipe.fileHandleForReading.availableData
          if chunk.isEmpty { break }
          if bytes.count < 80000 { bytes.append(chunk.prefix(80000 - bytes.count)) }
        }
        p.waitUntilExit()
        result = String(decoding: bytes.prefix(80000), as: UTF8.self).trimmingCharacters(
          in: .whitespacesAndNewlines)
        code = p.terminationStatus
      } catch { result = error.localizedDescription }
      let text = result
      let exitCode = code
      DispatchQueue.main.async {
        self.running.remove(key)
        self.output[key] = text
        done?(text, exitCode)
      }
    }
  }
  func processes() {
    run("procs", "/bin/ps", ["-A", "-r", "-o", "%cpu=,rss=,ucomm="]) { s, _ in
      self.output["procs"] = s.split(separator: "\n").prefix(8).joined(separator: "\n")
    }
    run("gpu", "/usr/sbin/ioreg", ["-r", "-c", "IOAccelerator", "-d", "1"]) { s, _ in
      let number = s.components(separatedBy: "\"Device Utilization %\"=").dropFirst().first?.prefix(
        while: { $0.isNumber })
      self.output["gpu"] = number.flatMap { $0.isEmpty ? nil : String($0) + "%" } ?? "Unavailable"
    }
  }
  func battery() {
    run("battery", "/usr/bin/pmset", ["-g", "batt"])
    run("health", "/usr/sbin/system_profiler", ["SPPowerDataType", "-json"]) { text, _ in
      guard let report = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
        let entries = report["SPPowerDataType"] as? [[String: Any]],
        let stats = entries.compactMap({ $0["sppower_battery_health_info"] as? [String: Any] })
          .first
      else {
        self.output["health"] = ""
        return
      }
      let values = [
        ("Health", "health"), ("Maximum capacity", "health_maximum_capacity"),
        ("Cycles", "cycle_count"),
      ]
      self.output["health"] = values.compactMap { label, key in
        stats["sppower_battery_" + key].map { label + "    " + String(describing: $0) }
      }.joined(separator: "\n")
    }
    run("current", "/usr/sbin/ioreg", ["-rc", "AppleSmartBattery"]) { text, _ in
      let amps = text.split(separator: "\n").first { $0.contains("\"InstantAmperage\" = ") }?.split(
        separator: " "
      ).last
      if let amps, let raw = UInt64(amps) {
        let value = Int64(bitPattern: raw)
        self.output["current"] = value == 0 ? "No current draw" : "\(value) mA"
      } else {
        self.output["current"] = "Unavailable"
      }
    }
  }
  var docker: String {
    [
      NSHomeDirectory() + "/.docker/bin/docker", "/usr/local/bin/docker",
      "/opt/homebrew/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker",
    ].first(where: FileManager.default.isExecutableFile) ?? "/usr/local/bin/docker"
  }
  func containers() {
    run("docker", docker, ["ps", "-a", "--format", "{{.ID}}\t{{.Names}}\t{{.State}}\t{{.Status}}"])
    { _, code in
      if code == 0 {
        self.run(
          "stats", self.docker,
          ["stats", "--no-stream", "--format", "{{.Name}}  {{.CPUPerc}} CPU   {{.MemUsage}}"])
      }
    }
  }
  func repositories() {
    for path in config.repos {
      run(path, "/usr/bin/git", ["-C", path, "status", "--short", "--branch"])
    }
  }
  func selectFiles(folders: Bool = false) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = !folders
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    if panel.runModal() == .OK {
      for u in panel.urls {
        if folders {
          if !config.repos.contains(u.path) { config.repos.append(u.path) }
        } else if !config.files.contains(u.path) {
          config.files.append(u.path)
        }
      }
      if folders { repositories() }
    }
  }
}
