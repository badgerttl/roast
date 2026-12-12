import AppKit

struct Layout: Codable, Identifiable {
  struct Window: Codable {
    var app: String
    var index: Int
    var frame: CGRect
    var screen: Int
  }
  var id = UUID()
  var name: String
  var windows = [Window]()
  var brew = false
  static func list(_ app: NSRunningApplication) -> [AXUIElement] {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(
      AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute as CFString, &value)
    return value as? [AXUIElement] ?? []
  }
  static func screens() -> [CGRect] {
    NSScreen.screens.map { s in
      let r = s.visibleFrame
      return CGRect(
        x: r.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - r.maxY, width: r.width,
        height: r.height)
    }
  }
  static func capture(_ name: String) -> Layout {
    var result = Layout(name: name)
    let displays = screens()
    for app in NSWorkspace.shared.runningApplications
    where app.activationPolicy == .regular && !app.isHidden {
      guard let id = app.bundleIdentifier else { continue }
      for (i, w) in list(app).enumerated() {
        var p: CFTypeRef?
        var s: CFTypeRef?
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success,
          AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success,
          AXValueGetValue(p as! AXValue, .cgPoint, &origin),
          AXValueGetValue(s as! AXValue, .cgSize, &size),
          size.width > 100, size.height > 80
        else { continue }
        let r = CGRect(origin: origin, size: size)
        guard let index = displays.firstIndex(where: { $0.contains(CGPoint(x: r.midX, y: r.midY)) })
        else { continue }
        let d = displays[index]
        result.windows.append(
          Window(
            app: id, index: i,
            frame: CGRect(
              x: (origin.x - d.minX) / d.width, y: (origin.y - d.minY) / d.height,
              width: size.width / d.width, height: size.height / d.height), screen: index))
      }
    }
    return result
  }
  func restore(_ report: @escaping (String) -> Void) {
    for id in Set(windows.map(\.app))
    where NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
      if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
        NSWorkspace.shared.open(url)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      let displays = Self.screens()
      var applied = 0
      guard !displays.isEmpty else { return }
      for saved in windows {
        guard
          let app = NSRunningApplication.runningApplications(withBundleIdentifier: saved.app).first
        else { continue }
        let list = Self.list(app)
        guard list.indices.contains(saved.index) else { continue }
        let w = list[saved.index]
        let r = saved.frame
        let d = displays[displays.indices.contains(saved.screen) ? saved.screen : 0]
        var size = CGSize(width: min(1, r.width) * d.width, height: min(1, r.height) * d.height)
        var p = CGPoint(
          x: d.minX + max(0, min(1 - r.width, r.minX)) * d.width,
          y: d.minY + max(0, min(1 - r.height, r.minY)) * d.height)
        let origin = AXValueCreate(.cgPoint, &p)!
        AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, origin)
        let ok = AXUIElementSetAttributeValue(
          w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
        if AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, origin) == .success
          && ok == .success
        {
          applied += 1
        }
      }
      report("Restored \(applied) of \(windows.count) windows")
    }
  }
}
