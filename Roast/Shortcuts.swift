import AppKit

let systemKeys = [
      "Spotlight": "⌘ Space", "Switch apps": "⌘ Tab", "Lock screen": "⌃ ⌘ Q",
      "Screenshot toolbar": "⇧ ⌘ 5", "Force quit dialog": "⌥ ⌘ Esc", "Show desktop": "Fn F11",
      "Hide app": "⌘ H", "Finder search": "⌥ ⌘ Space", "Mission Control": "⌃ ↑",
       "Emoji & symbols": "⌃ ⌘ Space",
      "New folder": "⇧ ⌘ N",
    ]

// Read only visible menu titles with keyboard equivalents, on request.
func applicationShortcuts(_ app: NSRunningApplication) -> [String: String] {
  let element = AXUIElementCreateApplication(app.processIdentifier)
  AXUIElementSetMessagingTimeout(element, 0.3)
  func attr(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(node, key as CFString, &value)
    return value
  }
  guard let bar = attr(element, kAXMenuBarAttribute) else { return [:] }
  var found = [String: String]()
  let stop = Date().addingTimeInterval(3)
  func walk(_ node: AXUIElement, _ section: String, _ depth: Int) {
    guard depth < 6, Date() < stop else { return }
    let children = attr(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
    for child in children where Date() < stop {
      let title = attr(child, kAXTitleAttribute) as? String ?? ""
      if let key = attr(child, kAXMenuItemCmdCharAttribute) as? String, !key.isEmpty, !title.isEmpty
      {
        let flags = attr(child, kAXMenuItemCmdModifiersAttribute) as? Int ?? 0
        var combo = ""
        if flags & 4 != 0 { combo += "⌃ " }
        if flags & 2 != 0 { combo += "⌥ " }
        if flags & 1 != 0 { combo += "⇧ " }
        if flags & 8 == 0 { combo += "⌘ " }
        found[section + "  /  " + title] = combo + key.uppercased()
      }
      if depth < 2 || title.isEmpty { walk(child, depth == 0 ? title : section, depth + 1) }
    }
  }
  walk(bar as! AXUIElement, "", 0)
  return found
}
