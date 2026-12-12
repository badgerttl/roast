import SwiftUI
import ServiceManagement

let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as! String
let mint = Color(red: 0.44, green: 0.94, blue: 0.77)
let midnight = Color(red: 0.065, green: 0.073, blue: 0.11)
let settings = UserDefaults.standard

struct Surface<Content: View>: View {
    let icon: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                if icon == "hourglass", let artwork = Bundle.main.image(forResource: "Steep") {
                    Image(nsImage: artwork).resizable().frame(width: 36, height: 36)
                } else {
                    Image(systemName: icon).foregroundStyle(mint)
                }
                Text(name).font(.system(size: 19, weight: .bold, design: .rounded))
                Spacer()
                Button { delegate.popover.performClose(nil) } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction).help("Close")
            }
            content
        }
        .padding(17).frame(width: Utility.width)
        .background(LinearGradient(colors: [Color(red: 0.095, green: 0.15, blue: 0.19), midnight, midnight], startPoint: .topLeading, endPoint: .bottomTrailing))
        .tint(mint).preferredColorScheme(.dark)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popover = NSPopover()
    let tool = Utility()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        let edit = NSMenu(title: "Edit")
        for (title, selector, key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        main.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = NSMenu()
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
        item.autosaveName = name
        let button = item.button!
        button.image = NSImage(systemSymbolName: Utility.icon, accessibilityDescription: name)
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        button.toolTip = name
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .transient
        popover.animates = false
        tool.start(button)
    }
    func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }
    func show() {
        guard !popover.isShown, let b = item.button else { return }
        let host = NSHostingController(rootView: Surface(icon: Utility.icon) { Content(tool: tool) })
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
    @objc func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { toggle(); return }
        popover.performClose(nil)
        let menu = NSMenu()
        let startup = menu.addItem(withTitle: "Launch at Login", action: #selector(login), keyEquivalent: "")
        startup.target = self
        startup.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit " + name, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }
    @objc func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
app.run()
