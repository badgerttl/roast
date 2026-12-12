import SwiftUI

func verifyCenter() {
    if ProcessInfo.processInfo.environment["TILE_PREVIEW"] != nil {
        let center = CenterView(host:delegate,monitor:delegate.monitor,timer:delegate.timer,brew:delegate.brew)
        let apps = ["Mail","Calendar","Music","Notes"].map { Rule(id:$0,name:$0,path:"/System/Applications/" + $0 + ".app") }
        let view = NSHostingView(rootView: VStack(spacing:10) {
            center.timerTiles(apps:apps,active:true,brewDetail:"",nextReminder:Alarm(date:delegate.timer.now.addingTimeInterval(255),text:"Tea break"),count:1)
            center.timerTiles(apps:apps,active:true,brewDetail:"",nextReminder:nil,count:0)
            center.timerTiles(apps:[],active:false,brewDetail:"Off",nextReminder:nil,count:0)
        }.buttonStyle(Tile()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).padding(12).frame(width:340).background(Color(nsColor:.windowBackgroundColor)))
        view.appearance = NSAppearance(named:.darkAqua)
        view.frame.size = view.fittingSize
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:rep)
        try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/tiles.png"))
    }
    for name in ReminderChimes.options { precondition((ReminderChimes.load(name)?.duration ?? 0) > 0) }
    var chimes = ReminderChimes()
    let start = Date()
    let old = Alarm(date:start.addingTimeInterval(-2),text:"Old")
    let fresh = Alarm(date:start.addingTimeInterval(1),text:"Fresh")
    let silent = Alarm(date:start.addingTimeInterval(3),text:"Silent")
    let queue = [old,fresh,silent]
    precondition(!chimes.shouldPlay(queue,at:start,muted:false))
    precondition(chimes.shouldPlay(queue,at:start.addingTimeInterval(1),muted:false))
    precondition(!chimes.shouldPlay(queue,at:start.addingTimeInterval(2),muted:false))
    precondition(!chimes.shouldPlay(queue,at:start.addingTimeInterval(3),muted:true))
    precondition(!chimes.shouldPlay(queue,at:start.addingTimeInterval(4),muted:false))
    print("Six sound files and reminder chime checks passed")
    let draft = SteepView.UI()
    draft.input = "Tea"
    draft.preset(10)
    draft.toggleCustom()
    precondition(draft.duration == 600 && draft.input == "Tea")
    draft.hours = 1
    draft.seconds = 30
    let fixed = Date()
    precondition(draft.reminder(now: fixed)?.date.timeIntervalSince(fixed) == 4230)
    draft.toggleCustom()
    precondition(draft.reminder(now: fixed)?.text == "Tea")
    if ProcessInfo.processInfo.environment["STEEP_PREVIEW"] != nil {
        for custom in [false,true] {
            let state = SteepView.UI()
            state.input = "15m Tea"
            if custom { state.toggleCustom(); state.seconds = 25 }
            let view = NSHostingView(rootView: VStack(spacing:12) {
                HStack {
                    Image(systemName:"chevron.left.circle.fill").font(.title2)
                    Text("Steep").font(.headline)
                    Spacer()
                    ReminderSoundMenu(tool:delegate.timer)
                    Image(systemName:"xmark.circle.fill").font(.title2)
                }
                SteepView(ui:state,tool:delegate.timer)
            }.padding(12).frame(width:410).background(Color(nsColor:.windowBackgroundColor)))
            view.appearance = NSAppearance(named:.darkAqua)
            view.frame.size = view.fittingSize
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/steep-\(custom).png"))
        }
    }
    for kind in ActivityMode.allCases {
        let readings = ActivitySampler.sample(kind)
        print(kind.rawValue,readings?.count ?? -1)
        precondition(readings != nil)
    }
    let initial = ActivitySampler.processes()
    let connections = "Editor.10,,120,70,\ntcp one,en0,100,50,\ntcp two,en1,20,20,\nBrowser.11,,5,5,\ntcp three,en1,5,5,\n"
    let selected = ActivitySampler.adapterTraffic(connections, interface:"en0")
    precondition(selected.count == 1 && selected[0].pid == 10 && selected[0].flows.count == 1)
    let next = ActivitySampler.adapterTraffic(connections.replacingOccurrences(of:"100,50",with:"160,90"),interface:"en0")
    let rates = ActivitySampler.rates(next, previous:[10:selected[0]],elapsed:2,mode:.traffic)
    precondition(rates[0].values[.download] == 30 && rates[0].values[.upload] == 20)
    let ports = "p2\ncTest\ntIPv4\nn*:1234\nn192.0.2.1:5000\nn192.0.2.2:5001\ntIPv6\nn[fe80::1%en2]:5002\nn[fe80::1%en0]:5003\n"
    let filtered = ActivitySampler.listeners(ports,interface:"en0",addresses:["192.0.2.1","fe80::1"])
    precondition(Set(filtered.map(\.address)) == ["All interfaces","192.0.2.1","[fe80::1%en0]"])
    precondition(ActivitySampler.listeners(ports,interface:"missing").isEmpty)
    var snapshot = Metrics()
    snapshot.sampleNetwork()
    for device in snapshot.interfaces where !ActivitySampler.addresses(device).isEmpty {
        let active = ActivitySampler.sample(.traffic,interface:device)!
        let bound = ActivitySampler.sample(.ports,interface:device)!
        print("Adapter counts",active.count,bound.count)
        precondition(Set(active.map(\.pid)).count == active.count)
    }
    let pid = getpid()
    let before = initial.first { $0.pid == pid }!
    let measured = ActivitySampler.processes().first { $0.pid == pid }!
    precondition(measured.values[.memory]! > 0 && measured.values[.cpu]! > before.values[.cpu]!)
    if ProcessInfo.processInfo.environment["ACTIVITY_LIFECYCLE"] != nil {
        let source = ActivityList(.pulse)
        func content(_ open: Bool) -> ActivityTable { ActivityTable(list:source, open:open) }
        let host = NSHostingView(rootView:content(true))
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:520,height:320),styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = host
        window.orderFront(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.6))
        precondition(!source.rows.isEmpty)
        host.rootView = content(false)
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        source.rows = []
        RunLoop.main.run(until:Date().addingTimeInterval(2.4))
        precondition(source.rows.isEmpty)
        host.rootView = content(true)
        RunLoop.main.run(until:Date().addingTimeInterval(0.6))
        precondition(!source.rows.isEmpty)
        window.close()
        print("Activity pause and resume passed")
    }
    let menu = NSMenu()
    let demo = [("Safari",31.6), ("Safari Web Content",22.4), ("Finder",12.1), ("Terminal",7.8), ("Preview",3.4), ("Mail",1.7), ("Roast",0.4)]
    let samples = demo.enumerated().map { index, item in
        ProcessReading(pid:Int32([13021,503,42,9821,331,1045,81492][index]), name:item.0, values:[.cpu:item.1,.memory:item.1 * 45000000,.read:item.1*70000,.write:item.1*5400,.download:item.1*40000,.upload:item.1*2300])
    }
    precondition(samples[0].display(.pid) == "13021")
    precondition(samples[0].tooltip == "Safari · PID 13021")
    let table = ActivityList(.pulse)
    table.rows = samples
    precondition(table.visible.first?.name == "Safari")
    table.order(.cpu)
    precondition(table.visible.first?.name == "Roast")
    for mode in ActivityMode.allCases {
        precondition(mode.columns.contains(.pid))
        let byPID = ActivityList(mode)
        byPID.rows = samples
        byPID.order(.pid)
        precondition(byPID.visible.first?.pid == 42)
        byPID.order(.pid)
        precondition(byPID.visible.first?.pid == 81492)
        byPID.query = "13021"
        precondition(byPID.visible.map(\.pid) == [13021])
    }
    table.query = "mail"
    precondition(table.visible.count == 1)
    let parsed = ActivitySampler.traffic("app.helper.22,400,200,\n")
    let previous = ActivitySampler.traffic("app.helper.22,100,50,\n")
    let delta = ActivitySampler.rates(parsed, previous:[22:previous[0]], elapsed:2, mode:.traffic)
    precondition(delta.first?.values[.download] == 150 && delta.first?.values[.upload] == 75)
    let local = ActivitySampler.listeners("p10\ncSample\nn[::1]:1234\nn[::1]:1234\n")
    precondition(local.count == 1 && local[0].address == "[::1]" && local[0].values[.port] == 1234)
    if ProcessInfo.processInfo.environment["ACTIVITY_PREVIEW"] != nil {
        for kind in [ActivityMode.pulse, .traffic] {
            let source = ActivityList(kind)
            source.rows = samples
            let tool = MonitorTool()
            let graph = MonitorView(tool: tool)
            let history: [Double] = (0..<60).map { i in
                let wave = 11.0 * sin(Double(i) * 0.39)
                return 17.0 + wave + Double(i * 47 % 15)
            }
            tool.data.down = history.map { $0 * 80000 }
            tool.data.up = history.reversed().map { $0 * 5100 }
            tool.latency = 18
            let preview = NSHostingView(rootView: VStack(spacing:12) {
                HStack {
                    Image(systemName:"chevron.left.circle.fill").font(.title2)
                    Text(kind == .pulse ? "Pulse" : "Beacon").font(.headline)
                    Spacer()
                    Image(systemName:"xmark.circle.fill").font(.title2)
                }
                if kind == .pulse {
                    HStack(spacing:10) {
                        graph.graph("CPU",history,.mint,load:true)
                        graph.graph("Memory",history.map { 58 + $0/15 },.cyan,load:true)
                    }
                } else { graph }
                ActivityTable(list:source,open:false)
            }.padding(12).frame(width:544).background(Color(nsColor:.windowBackgroundColor)))
            preview.appearance = NSAppearance(named:.darkAqua)
            preview.frame.size = preview.fittingSize
            preview.layoutSubtreeIfNeeded()
            let rep = preview.bitmapImageRepForCachingDisplay(in:preview.bounds)!
            preview.cacheDisplay(in:preview.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/\(kind.rawValue).png"))
        }
    }
    delegate.addAudio(menu)
    precondition(menu.items.prefix(2).allSatisfy { ($0.submenu?.numberOfItems ?? 0) > 0 })
    let scratch = delegate.scratch
    let rules = ["Mail", "Music", "Notes"].map { Rule(id: $0, name: $0, path: "") }
    precondition(CenterView.orderedApps(rules, priority: []) == rules)
    precondition(CenterView.orderedApps(rules, priority: ["Notes"]) == [rules[2], rules[0], rules[1]])
    delegate.page = "Scratch"
    delegate.panelOpen = true
    scratch.tab = .tools
    scratch.conversions.mode = .jwt
    precondition(scratch.clipboardPaused)
    delegate.panelOpen = false
    precondition(!scratch.clipboardPaused)
    delegate.panelOpen = true
    precondition(scratch.clipboardPaused)
    delegate.page = ""
    precondition(!scratch.clipboardPaused)
    delegate.panelOpen = false
    scratch.tab = .note
    scratch.conversions.mode = .base64
    precondition(!scratch.capture)
    scratch.remember("ignored")
    precondition(scratch.clips.isEmpty)
    scratch.capture = true
    for index in 1...35 { scratch.remember(String(index)) }
    scratch.remember("29")
    precondition(scratch.clips.count == 30 && scratch.clips.first == "29")
    scratch.capture = false
    precondition(scratch.clips.isEmpty)
    verifyConversions()
    if ProcessInfo.processInfo.environment["ROW_PREVIEW"] != nil {
        for dark in [true,false] {
            let row = NSHostingView(rootView: VStack(spacing:12) {
                ScratchView(tool: scratch).tabs(.constant(.note))
                ScratchView(tool: scratch).noteSelector
            }.padding(14).frame(width: 390).background(Color(nsColor: .windowBackgroundColor)))
            row.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            row.frame.size = row.fittingSize
            row.layoutSubtreeIfNeeded()
            let rep = row.bitmapImageRepForCachingDisplay(in: row.bounds)!
            row.cacheDisplay(in: row.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/row-\(dark).png"))
        }
    }
    let originalID = scratch.current, originalText = scratch.note
    let edit = NoteTitleEdit()
    let handler = NoteTitleField(edit: edit, tool: scratch).makeCoordinator()
    let field = NSTextField()
    let text = NSTextView()
    edit.begin(scratch, create: false)
    let originalTitle = edit.draft
    edit.draft = "discard"
    precondition(handler.control(field, textView: text, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
    handler.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
    precondition(scratch.titles[originalID] == originalTitle && !edit.editing)
    edit.begin(scratch, create: true)
    edit.draft = originalTitle
    edit.save(scratch)
    precondition(!edit.error.isEmpty && edit.editing)
    edit.draft = "  "
    edit.save(scratch)
    precondition(!edit.error.isEmpty && edit.editing)
    edit.draft = "Temporary"
    precondition(handler.control(field, textView: text, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    precondition(!edit.editing && scratch.titles[scratch.current] == "Temporary")
    edit.begin(scratch, create: false)
    field.stringValue = "Edited inline"
    handler.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
    handler.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification))
    precondition(!edit.editing && scratch.titles[scratch.current] == "Edited inline")
    scratch.deleteCurrent()
    let sampleTitle = UUID().uuidString
    precondition(scratch.nameNote(sampleTitle, create: true))
    let extraID = scratch.current
    scratch.note = "second note"
    precondition(scratch.nameNote(sampleTitle + " renamed", create: false))
    precondition(!scratch.nameNote(sampleTitle + " renamed", create: true))
    precondition(ScratchTool().note == "second note")
    scratch.select(originalID)
    precondition(scratch.note == originalText)
    scratch.select(extraID)
    scratch.deleteCurrent()
    precondition(scratch.current == originalID && scratch.note == originalText)
    precondition(settings.object(forKey: extraID) == nil && ScratchTool().titles[extraID] == nil)
    scratch.note = "test-only last note"
    scratch.deleteCurrent()
    let restored = ScratchTool()
    precondition(restored.titles.count == 1 && restored.current != originalID && restored.note.isEmpty)
    precondition(restored.titles[restored.current] == "Scratch")
    let floating = ScratchWindow(tool: scratch)
    precondition(floating.styleMask.contains(.resizable))
    floating.setContentSize(NSSize(width: 510, height: 390))
    floating.contentView?.layoutSubtreeIfNeeded()
    precondition(floating.contentView!.bounds.width == 510)
    let initialLevel = floating.level
    let pin = floating.titlebarAccessoryViewControllers.first!.view.subviews.first as! NSButton
    pin.performClick(nil)
    precondition(floating.level != initialLevel)
    pin.performClick(nil)
    precondition(floating.level == initialLevel)
    for tab in [ScratchTool.Tab.clipboard, .note, .tools] {
        scratch.windowTab = tab
        floating.contentView!.layoutSubtreeIfNeeded()
        precondition(scratch.tab == .note && floating.contentView!.bounds.width == 510)
    }
    scratch.windowConversions.mode = .jwt
    scratch.windowConversions.secret = "fixture"
    floating.close()
    precondition(scratch.windowConversions.secret.isEmpty)
    scratch.windowTab = .note
    scratch.showWindow()
    precondition(NSApp.activationPolicy() == .regular)
    scratch.noteWindow?.close()
    precondition(NSApp.activationPolicy() == .accessory)
    let editor = CodeNoteView(frame: NSRect(x: 0, y: 0, width: 360, height: 300))
    editor.isRichText = false
    let renderer = LiveNote.Coordinator(scratch)
    for (tag, sample) in ["Swift":"let x = 1", "js":"const x = 1", "ts":"interface Sample {}", "py":"def main():", "SQL":"SELECT 1", "yaml":"field: true", "json":"true", "bash":"echo test", "ps1":"Get-Date", "html":"<p>", "xml":"<root/>", "unknown":"let x = 1"] {
        let original = "```" + tag + "\n" + sample + "\n```\n"
        editor.string = original
        renderer.render(editor)
        let start = editor.blocks[0].body.location
        let color = editor.textStorage!.attribute(.foregroundColor, at: start, effectiveRange: nil) as! NSColor
        precondition((color == NSColor.labelColor) == (tag == "unknown"), tag)
        precondition(editor.string == original && editor.code(at: 0) == sample)
    }
    editor.string = "```bash\n  ls -la | sort --reverse\nprintf '--literal' # --comment\n```\n"
    renderer.render(editor)
    for (word, expected) in [("ls", NSColor.systemBlue), ("-la", .systemOrange), ("sort", .systemBlue),
                             ("--reverse", .systemOrange), ("--literal", .systemGreen), ("--comment", .secondaryLabelColor)] {
        let offset = (editor.string as NSString).range(of: word).location
        precondition(editor.textStorage!.attribute(.foregroundColor, at: offset, effectiveRange: nil) as? NSColor == expected, word)
    }
    for (tag, sample, expected) in [("", "git status --short", "bash"), ("", "{\"ok\": true}", "json"), ("", "enabled: true", "yaml"), ("", "ordinary words", ""), ("text", "git status", "text")] {
        editor.string = "```" + tag + "\n" + sample + "\n```\n"
        renderer.render(editor)
        precondition(editor.blocks.first?.language == expected && editor.code(at: 0) == sample)
    }
    for marker in ["```", "~~~~", "  ````"] {
        let source = marker + "swift\n# literal\n\n**literal**\n" + marker + "\n# Heading\n"
        editor.string = source
        let offset = (source as NSString).range(of: "# literal").location
        editor.setSelectedRange(NSRange(location: offset, length: 0))
        renderer.render(editor)
        precondition(editor.string == source)
        precondition(editor.blocks.count == 1 && editor.blocks[0].language == "swift")
        precondition(editor.code(at: 0) == "# literal\n\n**literal**")
        let font = editor.textStorage!.attribute(.font, at: offset, effectiveRange: nil) as! NSFont
        precondition(font.isFixedPitch)
        let heading = (source as NSString).range(of: "Heading").location
        precondition((editor.textStorage!.attribute(.font, at: heading, effectiveRange: nil) as! NSFont).pointSize == 25)
    }
    editor.string = "```swift\nlet name = \"Roast\"\n  print(name)\n```\nA second example\n```json\n{\"active\": true}\n```\n"
    editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
    editor.drawsBackground = true
    renderer.render(editor)
    editor.layoutSubtreeIfNeeded()
    precondition(editor.code(at: 0) == "let name = \"Roast\"\n  print(name)")
    precondition(editor.code(at: 1) == "{\"active\": true}")
    if ProcessInfo.processInfo.environment["SHELL_PREVIEW"] != nil {
        editor.string = "```bash\nls -la | sort --reverse\ngit status --short\n```\n"
        renderer.render(editor)
        editor.layoutSubtreeIfNeeded()
        let area = NSRect(x: 0, y: 0, width: 360, height: 95)
        let rep = editor.bitmapImageRepForCachingDisplay(in: area)!
        editor.cacheDisplay(in: area, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/shell.png"))
    }
    if ProcessInfo.processInfo.environment["BLOCK_PREVIEW"] != nil {
        let rep = editor.bitmapImageRepForCachingDisplay(in: editor.bounds)!
        editor.cacheDisplay(in: editor.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/block.png"))
    }
    scratch.tab = .tools
    scratch.conversions.mode = .jwt
    scratch.conversions.input = "e30.e30."
    let monitor = delegate.monitor
    monitor.data.sampleNetwork()
    if let id = monitor.data.interfaces.first {
        monitor.interface = id
        precondition(monitor.data.up.isEmpty)
        monitor.data.sampleNetwork(interface: id)
        precondition(monitor.data.up.count == 1)
    }
    monitor.interface = "missing"
    precondition(monitor.data.network == nil && monitor.data.down.isEmpty)
    monitor.interface = ""
    let chord = delegate.chord
    chord.extra = [Entry(title: "App action", hint: "⌘ N", source: "Sample")]
    precondition(chord.matches.first?.source == "Sample")
    chord.clear()
    precondition(chord.extra.isEmpty)
    precondition(ChordTool.namedKeys(["Grove":"J","Scratch":"S"]) == ["Stash":"J","Scratch":"S"])
    precondition(ChordTool.namedKeys(["Grove":"J","Stash":"T"]) == ["Stash":"T"])
    precondition(chord.letter("Press") == chord.key)
    chord.toolKeys = ["Stash":"J"]
    precondition(chord.hint("Stash").contains("⌃⌥J"))
    precondition(chord.entries.contains { $0.title == "Open Stash" } == (chord.toolRefs["Stash"] != nil))
    chord.toolKeys = [:]
    precondition(chord.letter("Floating Scratch") == "F")
    chord.toolKeys["Floating Scratch"] = ""
    precondition(chord.toolRefs.isEmpty)
    chord.toolKeys = [:]
    chord.homeKey = chord.key
    precondition(chord.homeConflict)
    chord.homeKey = "R"
    print("Shortcut available", !chord.homeConflict, "Accessibility", AXIsProcessTrusted())
    for scheme in [ColorScheme.light, .dark] {
    for page in ["","Pulse","Beacon","Scratch","Stash","Steep","Press","Brew"] {
        delegate.page = page
        let host = NSHostingController(rootView: CenterView(host: delegate, monitor: monitor, timer: delegate.timer, brew: delegate.brew).environment(\.colorScheme, scheme))
        let size = host.view.fittingSize
        print(scheme,page,size)
        precondition(size.width <= (["Pulse","Beacon"].contains(page) ? 544 : 470) && size.height < 650)
    }
}
}

import CryptoKit
import Security

func verifyConversions() {
    precondition(Conversion.base32.transform("foobar", reverse: false) == "MZXW6YTBOI======")
    precondition(Conversion.base32.transform("mzxw6ytboi", reverse: true) == "foobar")
    precondition(Conversion.base32.transform("AB", reverse: true) == nil)
    precondition(Conversion.base64.transform("???", reverse: false, urlSafe: true) == "Pz8_")
    precondition(Conversion.base64.transform("YQ==", reverse: true, urlSafe: true) == "a")
    precondition(Conversion.html.transform("&copy; &#x1F600; &amp;lt;", reverse: true) == "© 😀 &lt;")
    precondition(Conversion.unicode.transform("é", reverse: false) == "\\u00E9")
    precondition(Conversion.sha256.transform("abc", reverse: false) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    precondition(Conversion.sha512.transform("abc", reverse: false) == "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")
    for mode in [Conversion.base64, .hex, .url, .base32, .html, .unicode] {
        let sample = "café / & 😀 <tag> \" \\ \n"
        let encoded = mode.transform(sample, reverse: false)!
        precondition(mode.transform(encoded, reverse: true) == sample)
    }
    precondition(Conversion.json.transform("{ }", reverse: true) == "{}")
    precondition(Conversion.time.transform("0", reverse: false) == "1970-01-01T00:00:00.000Z")
    let model = ConversionModel()
    model.input = "???a"
    precondition(model.output == "Pz8/YQ==")
    model.urlSafe = true
    precondition(model.input == "???a" && model.output == "Pz8_YQ")
    model.input = model.output
    model.reverse = true
    precondition(model.output == "???a")
    model.urlSafe = false
    precondition(model.output.isEmpty && model.input == "Pz8_YQ")
    model.mode = .sha256
    model.input = "abc"
    let output = NSTextView(frame: NSRect(x: 0, y: 0, width: 220, height: 120))
    output.isRichText = false
    ConversionOutput(value: model.output).apply(to: output)
    let layout = output.layoutManager!
    let container = output.textContainer!
    for width in [220, 700, 310] {
        container.containerSize = NSSize(width: width, height: 1000)
        layout.ensureLayout(for: container)
        var rows = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, _, _ in rows += 1 }
        precondition(width == 700 ? rows == 1 : rows > 1)
        precondition(output.string == model.output && layout.numberOfGlyphs == 64)
        print("Hash width", width, "lines", rows)
    }
    let outputHost = NSHostingView(rootView: ConversionOutput(value: model.output))
    for width in [220, 700] {
        outputHost.frame = NSRect(x: 0, y: 0, width: width, height: 100)
        outputHost.layoutSubtreeIfNeeded()
        let rep = outputHost.bitmapImageRepForCachingDisplay(in: outputHost.bounds)!
        outputHost.cacheDisplay(in: outputHost.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/wrap-\(width).png"))
    }
    let literal = "real-hyphen\n  next line"
    ConversionOutput(value: literal).apply(to: output)
    precondition(output.string == literal)
    model.mode = .uuid
    precondition(UUID(uuidString: model.output) != nil)
    func part(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    }
    model.mode = .jwt
    for alg in ["HS256", "HS384", "HS512"] {
        let message = Data((part(Data(#"{"alg":"\#(alg)"}"#.utf8)) + ".e30").utf8)
        let fixture = String(repeating: "test ", count: 16)
        let key = SymmetricKey(data: Data(fixture.utf8))
        let tag: Data
        switch alg {
        case "HS256": tag = Data(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case "HS384": tag = Data(HMAC<SHA384>.authenticationCode(for: message, using: key))
        default: tag = Data(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        model.algorithm = alg
        model.input = String(decoding: message, as: UTF8.self) + "." + part(tag)
        model.secret = fixture
        precondition(model.status.hasPrefix("Signature verified"))
        model.secret = fixture + "x"
        precondition(model.status == "Invalid signature")
        model.algorithm = "RS256"
        precondition(model.secret.isEmpty && model.status.hasPrefix("Unverified"))
        model.clear()
        precondition(model.input.isEmpty && model.output.isEmpty)
        print(alg, "verification passed")
    }
    for alg in ["ES256", "RS256"] {
        let head = part(Data(#"{"alg":"\#(alg)"}"#.utf8))
        let message = Data((head + ".e30").utf8)
        let pem: String
        let signature: Data
        if alg == "ES256" {
            let key = P256.Signing.PrivateKey()
            pem = key.publicKey.pemRepresentation
            signature = try! key.signature(for: message).rawRepresentation
        } else {
            let key = SecKeyCreateRandomKey([kSecAttrKeyType:kSecAttrKeyTypeRSA,kSecAttrKeySizeInBits:2048] as CFDictionary,nil)!
            let der = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!,nil)! as Data
            pem = "-----BEGIN RSA PUBLIC KEY-----\n" + der.base64EncodedString() + "\n-----END RSA PUBLIC KEY-----"
            signature = SecKeyCreateSignature(key,.rsaSignatureMessagePKCS1v15SHA256,message as CFData,nil)! as Data
        }
        let valid = TokenViewData(head + ".e30." + part(signature))!
        precondition(valid.verify(pem,expected: alg) == true)
        precondition(valid.verify(pem,expected: "other") == nil)
        let changed = TokenViewData(head + "." + part(Data("{ }".utf8)) + "." + part(signature))!
        precondition(changed.verify(pem,expected: alg) == false)
        print(alg, "signature checks passed")
    }
}
