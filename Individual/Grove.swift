import SwiftUI

final class GroveTool: ObservableObject {
    static let width: CGFloat = 396
    static let icon = "folder.fill"
    @Published var paths = settings.stringArray(forKey: "favorites") ??
        ["Desktop", "Documents", "Downloads"].map { NSHomeDirectory() + "/" + $0 } {
        didSet { settings.set(paths, forKey: "favorites") }
    }
    func start(_ button: NSStatusBarButton) {}
    func toggle(_ path: String) {
        if paths.contains(path) { paths.removeAll { $0 == path } }
        else { paths.append(path) }
    }
    func add() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = true
        picker.prompt = "Add to Stash"
        delegate.popover.behavior = .applicationDefined
        defer { delegate.popover.behavior = .transient }
        if picker.runModal() == .OK {
            for url in picker.urls where !paths.contains(url.path) { paths.append(url.path) }
        }
    }
    @Published var showFiles = settings.bool(forKey: "showFiles") {
        didSet { settings.set(showFiles, forKey: "showFiles") }
    }
    @Published var recent = settings.bool(forKey: "groveRecent") {
        didSet { settings.set(recent, forKey: "groveRecent") }
    }
    func moveFavorites(_ source: IndexSet, to destination: Int) {
        paths.move(fromOffsets: source, toOffset: destination)
    }
    static func contents(_ path: String, recent: Bool = false) throws -> (folders: [String], files: [String]) {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isRegularFileKey, .contentModificationDateKey]
        let urls = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path),
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        var folders = [String](), files = [String]()
        let entries = urls.compactMap { url in
            (try? url.resourceValues(forKeys: keys)).map { (url, $0) }
        }
        for (url, info) in entries.sorted(by: { lhs, rhs in
            let a = lhs.1.contentModificationDate ?? .distantPast
            let b = rhs.1.contentModificationDate ?? .distantPast
            if recent && a != b { return a > b }
            return lhs.0.lastPathComponent.localizedStandardCompare(rhs.0.lastPathComponent) == .orderedAscending
        }) {
            if info.isDirectory == true && info.isPackage != true { folders.append(url.path) }
            else if info.isRegularFile == true { files.append(url.path) }
        }
        return (folders, files)
    }
}

struct GroveView: View {
    final class UI: ObservableObject {
    @Published var trail = [String]()
    @Published var files = [String]()
    @Published var children = [String]()
    @Published var filter = ""
    @Published var error = ""
    @Published var busy = false
    @Published var hover: String?
    }
    @StateObject private var ui = UI()
    @ObservedObject var tool: GroveTool
    var showingFiles: Bool { !ui.trail.isEmpty && tool.showFiles }
    var items: [String] {
        (ui.trail.isEmpty ? tool.paths : ui.children + (showingFiles ? ui.files : [])).filter {
            ui.filter.isEmpty || ($0 as NSString).lastPathComponent.localizedCaseInsensitiveContains(ui.filter)
        }
    }
    func open(_ path: String) {
        var directory: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &directory), directory.boolValue,
           NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true)) {
            delegate.popover.performClose(nil)
        } else { ui.error = "Folder unavailable. Check the path or access permissions." }
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(showingFiles ? "Filter folders and files" : "Filter folders", text: $ui.filter).textFieldStyle(.plain)
                if !ui.trail.isEmpty {
                    Menu {
                        Picker("Sort by", selection: $tool.recent) {
                            Text("Name").tag(false)
                            Text("Recent").tag(true)
                        }
                    } label: {
                        Label(tool.recent ? "Recent" : "Name", systemImage: "arrow.up.arrow.down")
                    }.menuStyle(.borderlessButton).fixedSize().help("Sort by name or last modified, folders first")
                }
                if !ui.filter.isEmpty { Button { ui.filter = "" } label: { Image(systemName: "xmark") } }
            }.padding(10).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            HStack {
                if let current = ui.trail.last {
                    Button { ui.trail.removeLast() } label: { Image(systemName: "chevron.left") }.help("Back")
                    Button { ui.trail = [] } label: { Image(systemName: "house") }.help("Favorites")
                    Button((current as NSString).lastPathComponent) { open(current) }.lineLimit(1).help(current)
                } else {
                    Text("FAVORITES").font(.system(size: 10, weight: .bold)).tracking(1.6).foregroundStyle(Color.accentColor)
                }
                Spacer()
                if !ui.trail.isEmpty {
                    Toggle("Show files", isOn: $tool.showFiles).toggleStyle(.switch).controlSize(.small).fixedSize()
                }
                Text(String(items.count)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }.frame(height: 22)
            if !ui.error.isEmpty { Text(ui.error).font(.callout).foregroundStyle(.orange) }
            if ui.busy { ProgressView().controlSize(.small).frame(height: 80) }
            else if items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder").font(.largeTitle).foregroundStyle(Color.accentColor)
                    Text(!ui.filter.isEmpty ? "No matches" : ui.trail.isEmpty ? "Add your first favorite" : showingFiles ? "No visible items" : "No visible subfolders")
                }.frame(height: 110)
            } else if ui.trail.isEmpty && ui.filter.isEmpty {
                List {
                    ForEach(tool.paths, id: \.self) { path in
                        row(path).listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                            .listRowSeparator(.hidden).listRowBackground(Color.clear)
                    }.onMove(perform: tool.moveFavorites)
                }.listStyle(.plain).scrollContentBackground(.hidden)
                    .frame(height: CGFloat(min(6, tool.paths.count)) * 58)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(items, id: \.self) { path in
                            if showingFiles && !ui.children.contains(path) { fileRow(path) }
                            else { row(path) }
                        }
                    }
                }.frame(height: CGFloat(min(6, items.count)) * 58).id(ui.trail)
            }
            Divider()
            HStack {
                Text("Click to open  ·  › to browse").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    tool.add()
                    ui.filter = ""
                    ui.trail = []
                } label: {
                    Label("Add folder", systemImage: "plus").font(.callout.bold())
                }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }.buttonStyle(.plain)
        .onChange(of: ui.trail) { _, _ in ui.filter = "" }
        .task(id: [ui.trail.last ?? "", String(tool.recent)]) {
            let recent = tool.recent
            ui.error = ""
            ui.files = []
            ui.children = []
            ui.busy = false
            guard let path = ui.trail.last else { return }
            ui.busy = true
            let result = await Task.detached(priority: .userInitiated) { Result { try GroveTool.contents(path, recent: recent) } }.value
            guard !Task.isCancelled else { return }
            ui.busy = false
            switch result {
            case .success(let list): ui.children = list.folders; ui.files = list.files
            case .failure(let failure): ui.error = failure.localizedDescription
            }
        }
    }
    func fileRow(_ path: String) -> some View {
        let url = URL(fileURLWithPath: path, isDirectory: false)
        return Button {
            if NSWorkspace.shared.open(url) { delegate.popover.performClose(nil) }
            else { ui.error = "Couldn’t open this file." }
        } label: {
            HStack(spacing: 11) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 32, height: 32).padding(2)
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary).frame(width: 28)
            }.padding(.horizontal, 9).frame(height: 54).contentShape(Rectangle())
        }.background(.primary.opacity(ui.hover == path ? 0.11 : 0.045), in: RoundedRectangle(cornerRadius: 12))
        .onHover { inside in ui.hover = inside ? path : nil }
        .help("Open " + url.lastPathComponent)
    }
    func row(_ path: String) -> some View {
        let url = URL(fileURLWithPath: path)
        let parent = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        let starred = tool.paths.contains(path)
        let palette: [Color] = [.cyan, .orange, mint, .purple, .pink]
        let color = palette[(tool.paths.firstIndex(of: path) ?? ui.trail.count) % palette.count]
        let symbol = ["Desktop":"desktopcomputer", "Documents":"doc.text.fill", "Downloads":"arrow.down.circle.fill"][url.lastPathComponent] ?? "folder.fill"
        return HStack(spacing: 8) {
            if ui.trail.isEmpty && ui.filter.isEmpty {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).help("Drag to reorder")
            }
            Button { open(path) } label: {
                HStack(spacing: 11) {
                    Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(color)
                        .frame(width: 36, height: 36).background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(url.lastPathComponent).font(.system(size: 14, weight: .semibold))
                        Text(parent).font(.caption).foregroundStyle(.secondary).truncationMode(.middle)
                    }.lineLimit(1)
                    Spacer()
                }.contentShape(Rectangle())
            }.help("Open \(path) in Finder")
            Button { tool.toggle(path) } label: {
                Image(systemName: starred ? "star.fill" : "star").foregroundStyle(starred ? Color.accentColor : Color.secondary).frame(width: 24, height: 36)
            }.help(starred ? "Remove favorite" : "Add favorite")
            Button { ui.trail.append(path) } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 28, height: 34)
                    .background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
            }.help("Browse subfolders")
        }.padding(.horizontal, 9).frame(height: 54)
        .background(.primary.opacity(ui.hover == path ? 0.11 : 0.045), in: RoundedRectangle(cornerRadius: 12))
        .onHover { inside in ui.hover = inside ? path : nil }
    }
}

#if !CENTER
typealias Utility = GroveTool
typealias Content = GroveView
#endif
