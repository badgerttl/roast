import SwiftUI

func checkUtility() throws {
    let tool = delegate.tool
    #if GROVE
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: base.appendingPathComponent("Folder/Nested"), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: base) }
    try Data().write(to: base.appendingPathComponent("ignored.txt"))
    let listing = try Utility.contents(base.path)
    precondition(listing.files.count == 1 && listing.files[0].hasSuffix("ignored.txt"))
    let results = listing.folders
    precondition(results.count == 1 && results[0].hasSuffix("/Folder"))
    let children = try Utility.contents(results[0]).folders
    precondition(children.count == 1 && children[0].hasSuffix("/Nested"))
    let newer = base.appendingPathComponent("Zoom")
    try FileManager.default.createDirectory(at: newer, withIntermediateDirectories: false)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: results[0])
    let byName = try Utility.contents(base.path)
    let byDate = try Utility.contents(base.path, recent: true)
    precondition(byName.folders.first == results[0] && byDate.folders.first?.hasSuffix("/Zoom") == true)
    let original = tool.paths
    tool.paths = ["A","B","C"]
    tool.moveFavorites(IndexSet(integer: 2), to: 0)
    precondition(Utility().paths == ["C","A","B"])
    tool.moveFavorites(IndexSet(integer: 0), to: 3)
    precondition(tool.paths == ["A","B","C"])
    tool.paths = original
    tool.toggle(children[0])
    precondition(tool.paths.last == children[0])
    tool.toggle(children[0])
    precondition(tool.paths == original)
    #elseif CHORD
    precondition(tool.entries.allSatisfy { !$0.hint.isEmpty && !$0.hint.contains("Open") })
    tool.query = "switch apps"
    precondition(tool.matches.first?.hint == "⌘ Tab")
    tool.query = "no-such-key"
    precondition(tool.matches.isEmpty)
    tool.query = ""
    #elseif STEEP
    let alarm = Alarm.parse("15m Tea", now: tool.now)!
    precondition(alarm.text == "Tea" && tool.clock(alarm) == "15:00")
    let button = delegate.item.button!
    button.image = NSImage(systemSymbolName: Utility.icon, accessibilityDescription: "Steep")
    tool.start(button)
    tool.alarms = [alarm, Alarm.parse("20m Later", now: tool.now)!]
    precondition(button.image != nil && button.imagePosition == .imageLeading && button.title == " 15:00")
    tool.now.addTimeInterval(1)
    tool.update()
    precondition(button.title == " 14:59")
    tool.now = alarm.date
    tool.update()
    precondition(button.title == " 05:00")
    precondition(tool.alertPanel?.isVisible == true)
    let originalPanel = tool.alertPanel
    tool.update()
    precondition(tool.alertPanel === originalPanel)
    tool.alarms = []
    precondition(originalPanel?.isVisible == false)
    precondition(button.title.isEmpty && button.imagePosition == .imageOnly)
    #elseif SCRATCH
    tool.note = "A short **note**"
    precondition(Utility().note == tool.note)
    let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 360, height: 300))
    view.isRichText = false
    let editor = LiveNote.Coordinator(tool)
    view.delegate = editor
    view.insertText("# Hello 🌿", replacementRange: view.selectedRange())
    let storage = view.textStorage!
    func font(_ index: Int) -> NSFont { storage.attribute(.font, at: index, effectiveRange: nil) as! NSFont }
    precondition(font(0).pointSize == 15)
    view.insertNewline(nil)
    precondition(font(0).pointSize < 1 && font(2).pointSize == 25)
    view.insertText("**Test**\n- Item\n## Second\n", replacementRange: view.selectedRange())
    let raw = "# Hello 🌿\n**Test**\n- Item\n## Second\n"
    precondition(tool.note == raw && storage.string == raw && Utility().note == raw)
    let bold = (raw as NSString).range(of: "Test").location
    precondition(NSFontManager.shared.traits(of: font(bold)).contains(.boldFontMask))
    precondition(font((raw as NSString).range(of: "Second").location).pointSize == 22)
    view.setSelectedRange(NSRange(location: 3, length: 0))
    precondition(font(0).pointSize == 15 && storage.string == raw)
    #else
    precondition(latencyValue("64 bytes time=10.56 ms") == 10.56)
    precondition(latencyValue("timeout") == nil && rate(1200000) == "1.2 MB/s")
    var metrics = Metrics()
    metrics.sampleLoad()
    metrics.sampleNetwork()
    Thread.sleep(forTimeInterval: 0.25)
    metrics.sampleLoad()
    metrics.sampleNetwork()
    precondition(!metrics.ram.isEmpty && !metrics.cpu.isEmpty && !metrics.down.isEmpty && !metrics.up.isEmpty)
    tool.data = metrics
    #endif
    let host = NSHostingController(rootView: Surface(icon: Utility.icon) { Content(tool: tool) })
    let size = host.view.fittingSize
    precondition(size.width == Utility.width && size.height > 80)
    print(name, size)
}
