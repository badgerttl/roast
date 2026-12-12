import SwiftUI

final class ScratchTool: ObservableObject {
    static let icon = "square.and.pencil"
    static let width: CGFloat = 415
    @Published private(set) var titles = settings.dictionary(forKey: "scratchTitles") as? [String:String] ?? ["note":"Scratch"]
    @Published private(set) var current = settings.string(forKey: "scratchCurrent") ?? "note"
    @Published var note = "" {
        didSet { settings.set(note, forKey: current) }
    }
    init() {
        if titles.isEmpty { titles = ["note":"Scratch"] }
        if titles[current] == nil { current = titles.keys.sorted().first ?? "note" }
        note = settings.string(forKey: current) ?? ""
    }
    func select(_ id: String) {
        guard titles[id] != nil, id != current else { return }
        current = id
        settings.set(id, forKey: "scratchCurrent")
        note = settings.string(forKey: id) ?? ""
    }
    @discardableResult func nameNote(_ value: String, create: Bool) -> Bool {
        let title = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !titles.contains(where: { (create || $0.key != current) && $0.value.localizedCaseInsensitiveCompare(title) == .orderedSame }) else { return false }
        let id = create ? "scratch." + UUID().uuidString : current
        titles[id] = title
        settings.set(titles, forKey: "scratchTitles")
        select(id)
        return true
    }
    func confirmDeletion() {
        let id = current
        guard let title = titles[id] else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete “\(title)”?"
        alert.informativeText = titles.count == 1
            ? "This permanently deletes the note and opens a blank one."
            : "This permanently deletes the note and its contents."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        let previous = delegate.popover.behavior
        delegate.popover.behavior = .applicationDefined
        defer { delegate.popover.behavior = previous }
        if alert.runModal() == .alertSecondButtonReturn, current == id { deleteCurrent() }
    }
    func deleteCurrent() {
        let removed = current
        var remaining = titles
        remaining.removeValue(forKey: removed)
        if remaining.isEmpty { remaining["scratch." + UUID().uuidString] = "Scratch" }
        guard let next = remaining.keys.min(by: {
            remaining[$0]!.localizedStandardCompare(remaining[$1]!) == .orderedAscending
        }) else { return }
        titles = remaining
        settings.set(remaining, forKey: "scratchTitles")
        select(next)
        // Keep the legacy import marker so a deleted note cannot return on launch.
        if removed == "note" { settings.set("", forKey: removed) }
        else { settings.removeObject(forKey: removed) }
    }
    private(set) var noteWindow: ScratchWindow?
    func showWindow() {
        if noteWindow == nil { noteWindow = ScratchWindow(tool: self) }
        if NSApp.activationPolicy() == .accessory { NSApp.setActivationPolicy(.regular) }
        if noteWindow?.isMiniaturized == true { noteWindow?.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        noteWindow?.makeKeyAndOrderFront(nil)
    }
    enum Tab { case note, clipboard, tools }
    @Published var tab = Tab.note
    @Published var windowTab = Tab.note
    let windowConversions = ConversionModel()
    let conversions = ConversionModel()
    func copyResult(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        lastChange = board.changeCount
    }
    @Published var clips = [String]()
    private var lastChange = 0
    private var poller: Timer?
    @Published var capture = false {
        didSet {
            poller?.invalidate()
            poller = nil
            clips = []
            guard capture else { return }
            lastChange = NSPasteboard.general.changeCount
            let timer = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in self?.poll() }
            poller = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
    var panelVisible = false {
        didSet {
            if oldValue && !panelVisible && tab == .tools && conversions.mode == .jwt {
                // Skip anything copied during the last polling interval in JWT.
                lastChange = NSPasteboard.general.changeCount
            }
        }
    }
    var clipboardPaused: Bool {
        (panelVisible && tab == .tools && conversions.mode == .jwt) ||
        (noteWindow?.isVisible == true && windowTab == .tools && windowConversions.mode == .jwt)
    }
    func poll() {
        let board = NSPasteboard.general
        guard capture, board.changeCount != lastChange else { return }
        lastChange = board.changeCount
        guard !clipboardPaused else { return }
        let source = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        guard !["1Password", "Bitwarden", "Passwords", "Keychain Access"].contains(source),
              !(board.types ?? []).contains(where: { $0.rawValue.contains("Concealed") || $0.rawValue.contains("Transient") || $0.rawValue.contains("AutoGenerated") }),
              let value = board.string(forType: .string) else { return }
        remember(value)
    }
    func remember(_ value: String) {
        guard capture, !value.isEmpty, value.utf8.count <= 64000 else { return }
        clips = Array(([value] + clips.filter { $0 != value }).prefix(30))
    }
    func start(_ button: NSStatusBarButton) {
        guard current == "note", settings.object(forKey: "note") == nil,
              let data = settings.persistentDomain(forName: "local.jaymorris.Roast")?["suite"] as? Data,
              let old = try? JSONDecoder().decode(OldNote.self, from: data) else { return }
        note = old.note
    }
    struct OldNote: Decodable { let note: String }
}

struct ScratchView: View {
    @ObservedObject var tool: ScratchTool
    var body: some View {
        tabs($tool.tab)
        if tool.tab == .tools {
            ConversionPanel(model: tool.conversions, copy: tool.copyResult)
                .onReceive(NotificationCenter.default.publisher(for: NSPopover.didCloseNotification)) { _ in tool.conversions.clear() }
                .onDisappear { tool.conversions.clear() }
        } else if tool.tab == .clipboard {
            clipboard(floating: false)
        } else { noteEditor }
    }
    func tabs(_ selection: Binding<ScratchTool.Tab>) -> some View {
        Picker("Scratch", selection: selection) {
            Text("Note").tag(ScratchTool.Tab.note)
            Text("Clipboard").tag(ScratchTool.Tab.clipboard)
            Text("Tools").tag(ScratchTool.Tab.tools)
        }.labelsHidden().pickerStyle(.segmented)
    }
    @ViewBuilder func clipboard(floating: Bool) -> some View {
            HStack {
                Toggle("Keep copied text this session", isOn: $tool.capture).toggleStyle(.switch)
                Spacer()
                Button("Clear") { tool.clips = [] }.disabled(tool.clips.isEmpty)
            }
            Text("Last 30 text copies in memory. Sensitive text may be included. Turning this off clears history.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                if tool.clips.isEmpty { Text("No clips yet").foregroundStyle(.secondary).padding() }
                ForEach(tool.clips, id: \.self) { value in
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(value, forType: .string)
                        tool.remember(value)
                    } label: {
                        HStack {
                            Text(verbatim: String(value.prefix(200))).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "doc.on.doc").foregroundStyle(.secondary)
                        }.padding(10).background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain).help("Copy again")
                }
            }.frame(height: floating ? nil : 260)
    }
    var floatingBody: some View {
        VStack(spacing: 12) {
            tabs($tool.windowTab)
            switch tool.windowTab {
            case .note:
                noteSelector
                LiveNote(tool: tool).id(tool.current).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .clipboard:
                clipboard(floating: true)
            case .tools:
                ScrollView {
                    ConversionPanel(model: tool.windowConversions, copy: tool.copyResult)
                        .padding(.horizontal, 2)
                }
                .onDisappear { tool.windowConversions.clear() }
            }
        }.padding(14)
    }
    var noteSelector: some View { NoteBar(tool: tool) }
    @ViewBuilder var noteEditor: some View {
        noteSelector
        LiveNote(tool: tool).id(tool.current)
            .frame(height: 300).padding(10)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        HStack {
            Text("\(tool.note.split(whereSeparator: { $0.isWhitespace }).count) words").foregroundStyle(.secondary)
            Spacer()
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(tool.note, forType: .string)
            }
            Button("Export…") {
                let dialog = NSSavePanel()
                dialog.nameFieldStringValue = "Scratch.md"
                delegate.popover.behavior = .applicationDefined
                defer { delegate.popover.behavior = .transient }
                if dialog.runModal() == .OK, let url = dialog.url {
                    do { try tool.note.write(to: url, atomically: true, encoding: .utf8) }
                    catch { NSAlert(error: error).runModal() }
                }
            }
        }
    }
}

// Only attributes change. The editor, pasteboard, undo history and disk share the Markdown source.
struct LiveNote: NSViewRepresentable {
    @ObservedObject var tool: ScratchTool
    func makeCoordinator() -> Coordinator { Coordinator(tool) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = CodeNoteView(frame: NSRect(x: 0, y: 0, width: 360, height: 300))
        view.isRichText = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.drawsBackground = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.containerSize = NSSize(width: 360, height: CGFloat.greatestFiniteMagnitude)
        view.string = tool.note
        view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
        scroll.documentView = view
        view.delegate = context.coordinator
        context.coordinator.render(view)
        DispatchQueue.main.async {
            view.window?.makeFirstResponder(view)
            view.scrollRangeToVisible(view.selectedRange())
        }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, !view.hasMarkedText(),
              view.string.utf8.elementsEqual(tool.note.utf8) == false else { return }
        context.coordinator.sync(view)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let tool: ScratchTool
        var rendering = false
        var active: NSRange?
        let noteID: String
        init(_ tool: ScratchTool) { self.tool = tool; noteID = tool.current }
        func sync(_ view: NSTextView) {
            let cursor = view.selectedRange()
            rendering = true
            view.string = tool.note
            let count = (tool.note as NSString).length
            let position = min(cursor.location, count)
            view.setSelectedRange(NSRange(location: position, length: min(cursor.length, count - position)))
            rendering = false
            render(view)
        }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, !rendering, !view.hasMarkedText() else { return }
            guard noteID == tool.current else { return }
            tool.note = view.string
            render(view)
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, !rendering, !view.hasMarkedText() else { return }
            if active != (view.string as NSString).lineRange(for: view.selectedRange()) { render(view) }
        }

        func render(_ view: NSTextView) {
            guard !rendering, let storage = view.textStorage else { return }
            rendering = true
            defer { rendering = false }
            let text = storage.string as NSString
            let editing = text.lineRange(for: view.selectedRange())
            active = editing
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            style.paragraphSpacing = 5
            let base: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor,
                .paragraphStyle: style
            ]
            storage.beginEditing()
            storage.setAttributes(base, range: NSRange(location: 0, length: text.length))
            var start = 0
            var fence: String?
            var blocks = [CodeNoteView.Block]()
            var openingStart = 0, bodyStart = 0
            var language = ""
            func finish(_ stop: Int, _ end: Int) {
                let body = NSRange(location: bodyStart, length: stop - bodyStart)
                let tag = language.isEmpty ? NoteSyntax.detect(text.substring(with: body)) : language
                blocks.append(.init(start: openingStart, end: end, body: body, language: tag))
            }
            func header(_ line: NSRange) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.paragraphSpacingBefore = 36
                paragraph.paragraphSpacing = 4
                paragraph.firstLineHeadIndent = 8
                storage.addAttribute(.paragraphStyle, value: paragraph, range: line)
            }
            var typing = base
            let codeStyle = NSMutableParagraphStyle()
            codeStyle.headIndent = 8
            codeStyle.firstLineHeadIndent = 8
            codeStyle.lineSpacing = 2
            codeStyle.lineBreakMode = .byCharWrapping
            var codeBlock = Self.code
            codeBlock.removeValue(forKey: .backgroundColor)
            codeStyle.tailIndent = -8
            codeBlock[.paragraphStyle] = codeStyle
            codeBlock[.foregroundColor] = NSColor.labelColor
            while start < text.length {
                var end = 0, limit = 0
                text.getLineStart(nil, end: &end, contentsEnd: &limit, for: NSRange(location: start, length: 0))
                let line = NSRange(location: start, length: limit-start)
                let raw = text.substring(with: line)
                let content = raw.drop(while: { $0 == " " })
                let editingLine = NSLocationInRange(start, editing)
                var marker = false
                if raw.utf8.count - content.utf8.count <= 3,
                   let first = content.first, first == "`" || first == "~" {
                    let run = content.prefix(while: { $0 == first })
                    let rest = content.dropFirst(run.count)
                    if let opening = fence {
                        if run.hasPrefix(opening), rest.allSatisfy({ $0.isWhitespace }) {
                            marker = true
                            finish(start, end)
                            fence = nil
                        }
                    } else if run.count >= 3, first != "`" || !rest.contains("`") {
                        marker = true
                        openingStart = start
                        bodyStart = end
                        language = rest.split(whereSeparator: { $0.isWhitespace }).first.map { String($0.prefix(24)) } ?? ""
                        fence = String(run)
                    }
                }
                if marker {
                    if !editingLine { Self.hide(storage, line) }
                    if fence != nil { header(line) }
                } else if fence != nil {
                    storage.addAttributes(codeBlock, range: NSRange(location: start, length: end-start))
                    if editingLine { typing = codeBlock }
                } else if line.length > 0 {
                    if content.hasPrefix("```"), content.hasSuffix("```"), content.count > 6 {
                        let left = start + raw.utf8.count - content.utf8.count
                        storage.addAttributes(codeBlock, range: line)
                        let body = NSRange(location: left+3, length: limit-left-6)
                        blocks.append(.init(start: start, end: end, body: body, language: NoteSyntax.detect(text.substring(with: body))))
                        header(line)
                        if !editingLine {
                        Self.hide(storage, NSRange(location: left, length: 3))
                        Self.hide(storage, NSRange(location: limit-3, length: 3))
                        }
                    } else if !editingLine { Self.format(storage, line) }
                }
                start = end
            }
            if fence != nil { finish(text.length, text.length) }
            for block in blocks { NoteSyntax.apply(storage, block: block) }
            storage.endEditing()
            (view as? CodeNoteView)?.install(blocks)
            if editing.location == text.length, fence != nil { typing = codeBlock }
            view.typingAttributes = typing
        }

        static let code: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
            .foregroundColor: NSColor.controlAccentColor, .backgroundColor: NSColor.secondaryLabelColor.withAlphaComponent(0.12)
        ]
        static func hide(_ storage: NSTextStorage, _ range: NSRange) {
            storage.addAttributes([.font: NSFont.systemFont(ofSize: 0.01), .foregroundColor: NSColor.clear], range: range)
        }
        static let block = try! NSRegularExpression(pattern: #"^(#{1,6}|>|[-+*]|[0-9]+\.)[ \t]+"#, options: .anchorsMatchLines)
        static let spans = try! NSRegularExpression(pattern: #"(?<!\\)(?:`([^`]+)`|\*\*(.+?)\*\*|__(.+?)__|\*([^*]+)\*|\b_([^_]+)_\b|~~(.+?)~~|\[([^\]]+)\]\([^)]+\))"#)

        static func format(_ storage: NSTextStorage, _ line: NSRange) {
            let text = storage.string
            var body = line
            var size: CGFloat = 15
            if let prefix = block.firstMatch(in: text, options: .withTransparentBounds, range: line) {
                let marker = (text as NSString).substring(with: prefix.range(at: 1))
                body.location += prefix.range.length
                body.length -= prefix.range.length
                if marker.hasPrefix("#") {
                    size = CGFloat([25, 22, 19, 17, 16, 15][marker.count - 1])
                    hide(storage, prefix.range)
                    storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: size), range: body)
                } else if marker == ">" {
                    hide(storage, prefix.range)
                    let quote = NSMutableParagraphStyle()
                    quote.firstLineHeadIndent = 12
                    quote.headIndent = 12
                    quote.paragraphSpacing = 5
                    storage.addAttributes([.paragraphStyle: quote, .foregroundColor: NSColor.controlAccentColor,
                        .font: NSFontManager.shared.convert(NSFont.systemFont(ofSize: size), toHaveTrait: .italicFontMask)], range: line)
                    hide(storage, prefix.range)
                } else {
                    let list = NSMutableParagraphStyle()
                    list.firstLineHeadIndent = 6
                    list.headIndent = 22
                    list.paragraphSpacing = 4
                    storage.addAttribute(.paragraphStyle, value: list, range: line)
                    storage.addAttributes([.foregroundColor: NSColor.controlAccentColor, .font: NSFont.boldSystemFont(ofSize: size)], range: prefix.range)
                }
            }
            for match in spans.matches(in: text, range: body) {
                guard let index = (1..<match.numberOfRanges).first(where: { match.range(at: $0).location != NSNotFound }) else { continue }
                let content = match.range(at: index)
                hide(storage, NSRange(location: match.range.location, length: content.location-match.range.location))
                hide(storage, NSRange(location: NSMaxRange(content), length: NSMaxRange(match.range)-NSMaxRange(content)))
                switch index {
                case 1: storage.addAttributes(code, range: content)
                case 2,3: storage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: size), range: content)
                case 4,5: storage.addAttribute(.font, value: NSFontManager.shared.convert(NSFont.systemFont(ofSize: size), toHaveTrait: .italicFontMask), range: content)
                case 6: storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
                default: storage.addAttributes([.foregroundColor: NSColor.controlAccentColor, .underlineStyle: NSUnderlineStyle.single.rawValue], range: content)
                }
            }
        }
    }
}

#if !CENTER
typealias Utility = ScratchTool
typealias Content = ScratchView
#endif

// Decorations live in the document view so scrolling and wrapping move them
// with the source. No controls or display strings enter the Markdown storage.
final class CodeNoteView: NSTextView {
    struct Block {
        let start: Int
        let end: Int
        let body: NSRange
        let language: String
    }
    private(set) var blocks = [Block]()
    private var buttons = [NSButton]()
    private var frames = [NSRect]()

    func install(_ next: [Block]) {
        blocks = next
        let inset = NSSize(width: 0, height: next.first?.start == 0 ? 36 : 0)
        if textContainerInset != inset { textContainerInset = inset }
        while buttons.count > blocks.count { buttons.removeLast().removeFromSuperview() }
        while buttons.count < blocks.count {
            let button = NSButton(title: "Copy", target: self, action: #selector(copyBlock(_:)))
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.tag = buttons.count
            button.toolTip = "Copy code without Markdown fences"
            addSubview(button)
            buttons.append(button)
        }
        for button in buttons { button.title = "Copy" }
        needsLayout = true
        needsDisplay = true
    }

    func code(at index: Int) -> String {
        var value = (string as NSString).substring(with: blocks[index].body)
        if value.last?.isNewline == true { value.removeLast() }
        return value
    }

    @objc private func copyBlock(_ sender: NSButton) {
        guard blocks.indices.contains(sender.tag) else { return }
        let value = code(at: sender.tag)
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(value, forType: .string)
        sender.title = "Copied"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak sender] in sender?.title = "Copy" }
    }

    override func layout() {
        super.layout()
        frames = []
        guard !blocks.isEmpty, let manager = layoutManager, let container = textContainer else { return }
        manager.ensureLayout(for: container)
        let count = (string as NSString).length
        for (index, block) in blocks.enumerated() {
            guard block.start < count, block.end <= count else { break }
            func line(_ offset: Int) -> NSRect {
                let glyph = manager.glyphIndexForCharacter(at: offset)
                return manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let top = max(0, line(block.start).minY + textContainerOrigin.y - 32)
            let bottom = line(block.end - 1).maxY + textContainerOrigin.y
            let box = NSRect(x: 3, y: top, width: max(0, bounds.width - 6), height: max(34, bottom - top))
            frames.append(box)
            buttons[index].frame = NSRect(x: box.maxX - 84, y: top + 4, width: 78, height: 24)
        }
        needsDisplay = true
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        for (index, box) in frames.enumerated() where blocks.indices.contains(index) && box.intersects(rect) {
            let shape = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
            NSColor.labelColor.withAlphaComponent(0.065).setFill()
            shape.fill()
            NSColor.separatorColor.setStroke()
            shape.stroke()
            NSColor.separatorColor.setFill()
            NSRect(x: box.minX, y: box.minY + 30, width: box.width, height: 1).fill()
            let label = blocks[index].language
            let title = "</>  " + (label.isEmpty ? "Code" : label)
            (title as NSString).draw(in: NSRect(x: box.minX + 10, y: box.minY + 8, width: max(0, box.width - 100), height: 18),
                withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor])
        }
    }
}

// Token colors are semantic system colors. Only the original UTF-16 body range
// is styled, so selection, undo, copy and export still use the Markdown source.
private enum NoteSyntax {
    private struct Grammar {
        let regex: NSRegularExpression
        let colors: [NSColor]
        init(_ rules: [(String, NSColor)]) {
            // Each rule contributes exactly one capture to the ordered alternation.
            let pattern = rules.map { "(" + $0.0 + ")" }.joined(separator: "|")
            regex = try! NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
            colors = rules.map { $0.1 }
        }
    }

    private static let grammars: [String: Grammar] = {
        var table = [String: Grammar]()
        typealias Rule = (String, NSColor)
        let quoted = #""(?:\\[^\r\n]|[^"\\\r\n])*""#
        let single = #"'(?:\\[^\r\n]|[^'\\\r\n])*'"#
        let number: Rule = (#"\b(?:0[xX][a-fA-F0-9]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\b"#, .systemOrange)
        let cComment = #"//[^\n\r]*|/\*[\s\S]*?(?:\*/|\z)"#
        let hashComment = #"#[^\r\n]*"#
        let variable: Rule = (#"\$(?:\{[^}\r\n]*\}|[\w:?@]+)"#, .systemTeal)
        func add(_ names: String, _ rules: [Rule]) {
            let grammar = Grammar(rules)
            for name in names.split(separator: " ") { table[String(name)] = grammar }
        }
        func words(_ list: String, insensitive: Bool = false) -> Rule {
            let alternatives = list.split(separator: " ").joined(separator: "|")
            return ((insensitive ? "(?i)" : "") + #"\b(?:"# + alternatives + #")\b"#, .systemPurple)
        }
        func script(_ names: String, _ comment: String, _ keywords: String, extra: [Rule] = [], insensitive: Bool = false) {
            add(names, [(comment, .secondaryLabelColor)] + extra + [
                (quoted + "|" + single, .systemGreen),
                words(keywords, insensitive: insensitive), number,
                (#"\b[A-Za-z_]\w*(?=[ \t]*\()"#, .systemBlue)
            ])
        }
        let json: [Rule] = [(quoted + #"(?=\s*:)"#, .systemBlue), (quoted, .systemGreen),
                            words("true false null"), number]
        add("json jsonl ndjson", json)
        add("jsonc", [(cComment, .secondaryLabelColor)] + json)
        add("yaml yml", [(#"(?:^|[ \t])#[^\r\n]*"#, .secondaryLabelColor),
                         (#"(?:[\w.-]+|"[^"\r\n]*"|'[^'\r\n]*')(?=:[ \t]|\s*:$)"#, .systemBlue),
                         (quoted + "|" + single, .systemGreen), words("true false null yes no on off", insensitive: true), number])
        script("swift", cComment, "import public private internal fileprivate static override final class actor struct protocol enum extension let var func init self Self guard if else switch case default where for in while do return throw throws try catch async await as is some any true false nil weak typealias defer break continue", extra: [(#"@\w+"#, .systemTeal)])
        script("python py python3", hashComment, "def class import from as return if elif else in for while with try except finally raise yield lambda and not or is True False None async await pass break continue global nonlocal assert del match case", extra: [(#"(?:\x22{3}[\s\S]*?(?:\x22{3}|\z)|'{3}[\s\S]*?(?:'{3}|\z))"#, .systemGreen)])
        script("js javascript ts typescript mjs", cComment, "const let var function class extends interface type enum import export from default new this return async await if else for of in while do switch case break continue try catch finally throw typeof instanceof true false null undefined void as implements readonly public private static string number boolean", extra: [(#"\x60(?:\\.|[^\x60\\])*\x60"#, .systemGreen)])
        let shellCommand: Rule = (
            #"(?:^|(?<=[|;&(])|(?<=\bsudo)|(?<=\bthen)|(?<=\bdo)|(?<=\belse))[ \t]*(?:\$[ \t]+)?(?!(?:if|then|else|elif|fi|for|in|do|done|case|esac|while|until|function|return|local|export|sudo)\b)[\w./~][\w./~+-]*"#,
            .systemBlue)
        let shellFlag: Rule = (#"(?<=[ \t])--?[A-Za-z0-9][A-Za-z0-9_-]*(?=[\s=;|&)]|\z)"#, .systemOrange)
        script("bash sh shell zsh console shellscript", #"(?<!\S)#[^\r\n]*"#,
               "if then else elif fi for in do done case esac while until function return local export true false exit sudo",
               extra: [variable, shellCommand, shellFlag])
        script("powershell pwsh ps1", #"<#[\s\S]*?(?:#>|\z)|#[^\r\n]*"#, "param begin process end function filter if elseif else foreach in for while switch try catch finally throw return break continue class enum", extra: [variable, (#"\b[A-Za-z]+-[A-Za-z]+\b"#, .systemBlue)], insensitive: true)
        script("sql mysql postgres postgresql", #"--[^\r\n]*|/\*[\s\S]*?(?:\*/|\z)"#, "select distinct from where join inner outer left right full on as and or not null true false in is like between order by asc desc group having limit offset insert into values update set delete create alter drop table index view with union all case when then else end primary foreign key references constraint count sum max min avg returning", insensitive: true)
        add("html htm xml svg", [(#"<!--[\s\S]*?(?:-->|\z)"#, .secondaryLabelColor),
                                  (#"</?[\w:.-]+"#, .systemPurple), (quoted + "|" + single, .systemGreen),
                                  (#"[\w:.-]+(?=\s*=)"#, .systemBlue), (#"&[\w#]+;"#, .systemOrange)])
        return table
    }()

    static func detect(_ text: String) -> String {
        let sample = String(text.prefix(4096)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return "" }
        func matches(_ regex: String) -> Bool { sample.range(of: regex, options: .regularExpression) != nil }
        if matches(#"^(?:\{|\[)"#), (try? JSONSerialization.jsonObject(with: Data(sample.utf8))) != nil { return "json" }
        if matches(#"(?i)^<(?:!doctype html|html|div|body|head|p|span|script|section|article|a|ul|button)\b"#) { return "html" }
        if matches(#"^<(?:\?xml|[a-zA-Z][\w:.-]*[\s/>])"#) { return "xml" }
        if matches(#"(?im)^(?:select\s+.+\s+from\b|insert\s+into\b|create\s+table\b|delete\s+from\b|update\s+\w+\s+set\b)"#) { return "sql" }
        if matches(#"(?m)^(?:#!.*python|(?:async )?def \w+\(|from [\w.]+ import |print\(|if __name__)"#) { return "python" }
        if matches(#"(?m)^(?:import (?:SwiftUI|AppKit|Foundation)|(?:public |private )?func \w+\(|(?:let|var) \w+\s*=\s*(?:try |await |[A-Z]\w+\())"#) { return "swift" }
        if matches(#"(?m)^(?:export )?(?:interface \w+|type \w+\s*=|(?:const|let) \w+\s*:\s*\w+)"#) { return "ts" }
        if matches(#"(?m)^(?:console\.log\(|(?:export )?(?:const \w+\s*=|(?:async )?function \w+\())"#) { return "js" }
        if matches(#"(?im)^(?:get|set|new|write|invoke|test|select|import)-[a-z]+\b"#) { return "powershell" }
        if matches(#"(?m)^(?:#!.*\b(?:bash|sh|zsh)\b|\$ |(?:ls|git|echo|sudo|cd|grep|curl|docker|kubectl|brew|printf|cat|npm|export|mkdir|chmod|find|sed|awk|tar|swift)\s+)"#) { return "bash" }
        if matches(#"(?m)^[ \t-]*[\w.-]+:[ \t]*(?:true|false|null|\d+|\[.*\]|\{.*\})[ \t]*$"#) ||
           matches(#"(?m)^[ \t-]*[\w.-]+:.*\n[ \t-]*[\w.-]+:"#) { return "yaml" }
        return ""
    }

    static func apply(_ storage: NSTextStorage, block: CodeNoteView.Block) {
        guard block.body.length > 0, let grammar = grammars[block.language.lowercased()] else { return }
        grammar.regex.enumerateMatches(in: storage.string, range: block.body) { match, _, _ in
            guard let match else { return }
            for index in grammar.colors.indices where match.range(at: index + 1).location != NSNotFound {
                storage.addAttribute(.foregroundColor, value: grammar.colors[index], range: match.range)
                break
            }
        }
    }
}


struct FloatingScratch: View {
    @ObservedObject var tool: ScratchTool
    var body: some View { ScratchView(tool: tool).floatingBody }
}

final class ScratchWindow: NSWindow, NSWindowDelegate {
    private weak var scratch: ScratchTool?
    func windowWillClose(_ notification: Notification) {
        scratch?.windowConversions.clear()
        if NSApp.activationPolicy() == .regular { NSApp.setActivationPolicy(.accessory) }
    }
    private let pin = NSButton()
    init(tool: ScratchTool) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 426, height: 350),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                   backing: .buffered, defer: false)
        delegate = self
        title = "Scratch"
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        scratch = tool
        let host = NSHostingView(rootView: FloatingScratch(tool: tool))
        host.sizingOptions = []
        contentView = host
        contentMinSize = NSSize(width: 370, height: 215)
        center()
        setFrameAutosaveName("RoastScratchNote")
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        accessory.view = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 28))
        pin.frame = NSRect(x: 0, y: 2, width: 28, height: 24)
        pin.title = ""
        pin.isBordered = false
        pin.imagePosition = .imageOnly
        pin.target = self
        pin.action = #selector(togglePin)
        accessory.view.addSubview(pin)
        addTitlebarAccessoryViewController(accessory)
        applyPin(settings.object(forKey: "scratchPinned") as? Bool ?? true)
    }
    @objc private func togglePin() {
        let pinned = level != .floating
        settings.set(pinned, forKey: "scratchPinned")
        applyPin(pinned)
    }
    private func applyPin(_ pinned: Bool) {
        level = pinned ? .floating : .normal
        pin.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: nil)
        pin.contentTintColor = pinned ? .controlAccentColor : .secondaryLabelColor
        let label = pinned ? "Stop floating above other windows" : "Keep above other windows"
        pin.toolTip = label
        pin.setAccessibilityLabel(label)
    }
}

final class NoteTitleEdit: ObservableObject {
    @Published var editing = false
    @Published var error = ""
    var draft = ""
    private var originalID = ""
    private(set) var creating = false

    func begin(_ tool: ScratchTool, create: Bool) {
        originalID = tool.current
        creating = create
        draft = tool.titles[originalID] ?? ""
        if create {
            var index = 1
            draft = "Untitled"
            while tool.titles.values.contains(where: { $0.localizedCaseInsensitiveCompare(draft) == .orderedSame }) {
                index += 1
                draft = "Untitled \(index)"
            }
        }
        error = ""
        editing = true
    }
    func cancel() { editing = false; error = "" }
    func save(_ tool: ScratchTool) {
        guard editing else { return }
        guard originalID == tool.current else { cancel(); return }
        guard tool.nameNote(draft, create: creating) else {
            error = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Enter a note name" : "Name already in use"
            return
        }
        cancel()
    }
}

struct NoteTitleField: NSViewRepresentable {
    let edit: NoteTitleEdit
    let tool: ScratchTool

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let field: NoteTitleField
        init(_ field: NoteTitleField) { self.field = field }
        func controlTextDidChange(_ notification: Notification) {
            guard let input = notification.object as? NSTextField else { return }
            field.edit.draft = input.stringValue
            field.edit.error = ""
        }
        func controlTextDidEndEditing(_ notification: Notification) {
            field.edit.save(field.tool)
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) { field.edit.cancel(); return true }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) { field.edit.save(field.tool); return true }
            return false
        }
    }
    final class TitleInput: NSTextField {
        var onBlur: (() -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
            if let window {
                NotificationCenter.default.addObserver(self, selector: #selector(lostFocus),
                    name: NSWindow.didResignKeyNotification, object: window)
            }
        }
        @objc private func lostFocus() { onBlur?() }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let input = TitleInput(frame: .zero)
        input.stringValue = edit.draft
        input.onBlur = { edit.save(tool) }
        input.delegate = context.coordinator
        input.isBezeled = false
        input.drawsBackground = false
        input.font = .systemFont(ofSize: 15, weight: .semibold)
        input.usesSingleLineMode = true
        input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        input.setAccessibilityLabel(edit.creating ? "New note name" : "Rename note")
        DispatchQueue.main.async { [weak input] in
            guard let input, let window = input.window else { return }
            guard window.makeFirstResponder(input) else { return }
            input.currentEditor()?.selectAll(nil)
        }
        return input
    }
    func updateNSView(_ view: NSTextField, context: Context) {}
}

private struct NoteBar: View {
    @ObservedObject var tool: ScratchTool
    @StateObject private var edit = NoteTitleEdit()
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if edit.editing {
                HStack(spacing: 8) {
                    Image(systemName: "note.text").foregroundStyle(Color.accentColor)
                    NoteTitleField(edit: edit, tool: tool)
                        .frame(maxWidth: .infinity).frame(height: 22)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(edit.error.isEmpty ? Color.accentColor : Color.red).frame(height: 1)
                        }
                    noteAction("xmark", "Cancel") { edit.cancel() }
                    noteAction("checkmark", "Save name", primary: true) { edit.save(tool) }
                }.frame(height: 32)
                if !edit.error.isEmpty { Text(edit.error).font(.caption).foregroundStyle(.red) }
            } else { selector }
        }
        .onChange(of: tool.current) { _, _ in if edit.editing { edit.cancel() } }
        .onDisappear { edit.save(tool) }
    }
    var selector: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(tool.titles.keys.sorted { (tool.titles[$0] ?? "").localizedStandardCompare(tool.titles[$1] ?? "") == .orderedAscending }, id: \.self) { id in
                    Button { tool.select(id) } label: {
                        if id == tool.current {
                            Label(tool.titles[id] ?? "", systemImage: "checkmark")
                        } else { Text(verbatim: tool.titles[id] ?? "") }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "note.text").foregroundStyle(Color.accentColor)
                    Text(verbatim: tool.titles[tool.current] ?? "Scratch")
                        .font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.visible)
            .help("Switch notes").accessibilityLabel("Switch notes")
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                noteAction("rectangle.and.pencil.and.ellipsis", "Rename note") { edit.begin(tool, create: false) }
                noteAction("trash", "Delete note") { tool.confirmDeletion() }
                Divider().frame(height: 15).padding(.horizontal, 4)
                noteAction("plus", "New note", primary: true) { edit.begin(tool, create: true) }
            }.fixedSize()
        }.frame(height: 32)
    }

    func noteAction(_ symbol: String, _ title: String, primary: Bool = false,
                    action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: primary ? 14 : 15, weight: primary ? .semibold : .regular))
                .foregroundStyle(primary ? Color.accentColor : Color.secondary)
                .frame(width: 30, height: 28)
                .background(primary ? Color.accentColor.opacity(0.13) : Color.clear, in: Circle())
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}
