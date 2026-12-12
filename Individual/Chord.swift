import SwiftUI
import Carbon

struct Entry: Identifiable {
    let title: String
    let hint: String
    let source: String
    var id: String { source + "/" + title }
}
final class ChordTool: ObservableObject {
    static let width: CGFloat = 470
    static let icon = "keyboard"
    @Published var message = ""
    @Published var extra = [Entry]()
    @Published var query = "" { didSet { selection = 0 } }
    @Published var selection = 0
    @Published var key = settings.string(forKey: "letter") ?? "K" {
        didSet { settings.set(key, forKey: "letter"); register() }
    }
    let letters = Array("ASDFHGZXCVBQWERTYUIOPLJKMN").map(String.init)
    let codes: [UInt32] = [0,1,2,3,4,5,6,7,8,9,11,12,13,14,15,16,17,32,34,31,35,37,38,40,46,45]
    var ref: EventHotKeyRef?
    #if CENTER
    let tools = ["Brew","Steep","Scratch","Stash","Pulse","Beacon","Floating Scratch"]
    var toolRefs = [String: EventHotKeyRef]()
    static func namedKeys(_ saved: [String:String]) -> [String:String] {
        var keys = saved
        if let legacy = keys.removeValue(forKey: "Grove"), keys["Stash"] == nil {
            keys["Stash"] = legacy
        }
        return keys
    }
    @Published var toolKeys = ChordTool.namedKeys(settings.dictionary(forKey: "toolKeys") as? [String:String] ?? [:]) {
        didSet { settings.set(toolKeys, forKey: "toolKeys"); register() }
    }
    func letter(_ title: String) -> String {
        if title == "Floating Scratch", toolKeys[title] == nil {
            return homeKey == "F" || key == "F" || toolKeys.values.contains("F") ? "" : "F"
        }
        return title == "Roast" ? homeKey : title == "Press" ? key : toolKeys[title] ?? ""
    }
    func hint(_ title: String) -> String {
        let value = letter(title)
        guard !value.isEmpty else { return title + " · Set shortcut in the bean menu" }
        let available = title == "Roast" ? homeRef != nil : title == "Press" ? ref != nil : toolRefs[title] != nil
        return title + "  ⌃⌥" + value + (available ? "" : " (in use)")
    }
    var homeRef: EventHotKeyRef?
    @Published var homeConflict = false
    @Published var homeKey = settings.string(forKey: "roastKey") ?? "R" {
        didSet { settings.set(homeKey, forKey: "roastKey"); register() }
    }
    #endif
    var sourceIcon: NSImage?
    var previousApp: NSRunningApplication?
    var request = UUID()
    func rememberApp() {
        guard let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        previousApp = app
    }
    @objc func activated(_ note: Notification) { rememberApp() }
    func contextualize() {
        rememberApp()
        clear()
        if let app = previousApp, !app.isTerminated { inspect(app) }
    }
    func clear() {
        request = UUID()
        extra = []
        query = ""
        message = ""
    }
    var entries: [Entry] {
        var shortcuts = systemKeys.keys.sorted().map { Entry(title: $0, hint: systemKeys[$0]!, source: "macOS") }
        #if CENTER
        for title in tools where toolRefs[title] != nil {
            shortcuts.append(Entry(title: title == "Floating Scratch" ? "Toggle Floating Scratch" : "Open " + title, hint: "⌃ ⌥ " + letter(title), source: "Roast"))
        }
        if homeRef != nil { shortcuts.append(Entry(title: "Open Roast", hint: "⌃ ⌥ " + homeKey, source: "Roast")) }
        #endif
        guard ref != nil else { return shortcuts }
        return shortcuts + [Entry(title: "Open Press", hint: "⌃ ⌥ " + key, source: name)]
    }
    var matches: [Entry] {
        (extra + entries).filter { row in
            query.split(separator: " ").allSatisfy { (row.id + " " + row.hint).localizedCaseInsensitiveContains(String($0)) }
        }
    }
    func start(_ button: NSStatusBarButton) {
        rememberApp()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(activated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard key.signature == 0x43484F52 else { return OSStatus(eventNotHandledErr) }
            #if CENTER
            if key.id >= 3 {
                let offset = Int(key.id) - 3
                if delegate.chord.tools.indices.contains(offset) {
                    let title = delegate.chord.tools[offset]
                    if title == "Floating Scratch" { delegate.toggleScratchWindow() }
                    else if delegate.popover.isShown && delegate.page == title { delegate.popover.performClose(nil) }
                    else { delegate.go(title) }
                }
                return noErr
            }
            if key.id == 2 { delegate.toggleHome(); return noErr }
            #endif
            delegate.toggle()
            return noErr
        }, 1, &spec, nil, nil)
        register()
    }
    func register() {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        #if CENTER
        for token in toolRefs.values { UnregisterEventHotKey(token) }
        toolRefs.removeAll()
        defer {
            for (index,title) in tools.enumerated() {
                guard let n = letters.firstIndex(of: letter(title)) else { continue }
                var token: EventHotKeyRef?
                let id = EventHotKeyID(signature: 0x43484F52, id: UInt32(index+3))
                if RegisterEventHotKey(codes[n], UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &token) == noErr {
                    toolRefs[title] = token
                }
            }
            objectWillChange.send()
        }
        if let homeRef { UnregisterEventHotKey(homeRef); self.homeRef = nil }
        homeConflict = false
        if let n = letters.firstIndex(of: homeKey) {
            let id = EventHotKeyID(signature: 0x43484F52, id: 2)
            homeConflict = key == homeKey || RegisterEventHotKey(codes[n], UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &homeRef) != noErr
        }
        #endif
        guard let index = letters.firstIndex(of: key) else { message = ""; return }
        let id = EventHotKeyID(signature: 0x43484F52, id: 1)
        let code = RegisterEventHotKey(codes[index], UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
        message = code == noErr ? "" : "Shortcut unavailable. Choose another letter."
    }
    func inspect(_ app: NSRunningApplication) {
        clear()
        let token = request
        guard AXIsProcessTrusted() else {
            message = "Allow \(name) in Accessibility to read app menus."
            return
        }
        message = "Reading menus…"
        DispatchQueue.global(qos: .userInitiated).async {
            let pairs = applicationShortcuts(app)
            DispatchQueue.main.async {
                guard token == self.request else { return }
                self.selection = 0
                self.sourceIcon = app.icon
                self.extra = pairs.keys.sorted().map { Entry(title: $0, hint: pairs[$0]!, source: app.localizedName ?? "App") }

                self.message = pairs.isEmpty ? "No menu shortcuts found." : ""
            }
        }
    }
    func select(_ item: Entry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.hint, forType: .string)
        message = "Copied " + item.hint
    }
}
struct ChordView: View {
    @ObservedObject var tool: ChordTool
    @FocusState private var focus: Bool
    func heading(_ source: String) -> some View {
        HStack(spacing: 7) {
            if source == "macOS" {
                Image(systemName: "apple.logo").font(.system(size: 16)).frame(width: 20)
            } else if let icon = source == name ? NSApp.applicationIconImage : tool.sourceIcon {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            } else { Image(systemName: "app") }
            Text(source).font(.headline)
            Spacer()
        }.padding(.horizontal, 8).padding(.vertical, 5)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityAddTraits(.isHeader)
    }
    func shortcut(_ row: Entry, _ index: Int) -> some View {
        let parts = row.title.components(separatedBy: "  /  ")
        let keys = row.hint.split(separator: " ")
        return Button { tool.select(row) } label: {
            HStack(spacing: 6) {
                if parts.count > 1 && parts[0] != row.source {
                    Text(parts[0]).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(.secondary)
                }
                Text(parts.last ?? row.title).layoutPriority(1)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    ForEach(keys.indices, id: \.self) { i in
                        Text(String(keys[i])).font(.system(size: 12, weight: .medium, design: .rounded))
                            .frame(minWidth: 14, minHeight: 21).padding(.horizontal, 4)
                            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.13)))
                    }
                }.fixedSize()
            }.lineLimit(1).padding(.horizontal, 8).padding(.vertical, 5)
                .background(Color.accentColor.opacity(tool.selection == index ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).id(index)
    }
    var body: some View {
        let rows = tool.matches
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.accentColor)
            TextField("Find a keyboard shortcut", text: $tool.query).textFieldStyle(.plain)
                .focused($focus).onAppear { tool.contextualize(); focus = true }
                .onSubmit { if rows.indices.contains(tool.selection) { tool.select(rows[tool.selection]) } }
                .onKeyPress(.upArrow) { tool.selection = max(0, tool.selection - 1); return .handled }
                .onKeyPress(.downArrow) { tool.selection = max(0, min(rows.count - 1, tool.selection + 1)); return .handled }
        }.font(.title3).padding(12).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3, pinnedViews: [.sectionHeaders]) {
                    if rows.isEmpty { Text("No matches").padding() }
                    ForEach(rows.indices.filter { $0 == 0 || rows[$0].source != rows[$0-1].source }, id: \.self) { start in
                        let end = rows[start...].firstIndex { $0.source != rows[start].source } ?? rows.endIndex
                        Section {
                            ForEach(start..<end, id: \.self) { i in shortcut(rows[i], i) }
                        } header: { heading(rows[start].source) }
                    }
                }
            }.scrollIndicators(.hidden).frame(height: 288)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.96), .init(color: rows.count > 7 && tool.selection < rows.count - 1 ? .black.opacity(0.4) : .black, location: 1)], startPoint: .top, endPoint: .bottom))
            .onChange(of: tool.selection) { _, i in proxy.scrollTo(i, anchor: .center) }
            .onChange(of: rows.first?.id) { _, _ in proxy.scrollTo(0, anchor: .center) }
        }
        if !tool.message.isEmpty { Text(tool.message).foregroundStyle(Color.accentColor) }
        HStack {
            Menu("App menus") {
                Button("Clear app shortcuts") { tool.clear() }
                ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                    Button(app.localizedName ?? "App") { tool.inspect(app) }
                }
            }.fixedSize()
            Spacer()
            Text("↩ Copy keys").font(.caption).foregroundStyle(.secondary)
            Picker("Shortcut", selection: $tool.key) {
                Text("Off").tag("")
                ForEach(tool.letters.sorted(), id: \.self) { Text("⌃⌥" + $0).tag($0) }
            }.labelsHidden().frame(width: 82)
        }
    }
}

#if !CENTER
typealias Utility = ChordTool
typealias Content = ChordView
#endif
