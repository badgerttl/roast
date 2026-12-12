import SwiftUI
import UserNotifications

struct ReminderChimes {
    static let options = ["Glass", "Ping", "Tink", "Pop", "Purr", "Bottle"]
    static func load(_ name: String) -> NSSound? {
        guard options.contains(name) else { return nil }
        return NSSound(contentsOfFile: "/System/Library/Sounds/" + name + ".aiff", byReference: false)
    }
    private var announced: Set<UUID>?
    mutating func shouldPlay(_ alarms: [Alarm], at now: Date, muted: Bool) -> Bool {
        let due = Set(alarms.lazy.filter { $0.date <= now }.map(\.id))
        defer { announced = due }
        // Existing overdue reminders reopen silently. Coalesce simultaneous alarms.
        guard let announced, !muted else { return false }
        return !due.isSubset(of: announced)
    }
}

struct ReminderSoundMenu: View {
    @ObservedObject var tool: SteepTool
    var body: some View {
        Menu {
            Toggle("Mute reminders", isOn: $tool.muted)
            Divider()
            Picker("Reminder sound", selection: $tool.tone) {
                ForEach(ReminderChimes.options, id: \.self) { name in Text(name).tag(name) }
            }.pickerStyle(.inline)
            Divider()
            Button("Preview sound") { tool.playChime() }.disabled(tool.muted)
        } label: {
            Image(systemName: tool.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size:14)).frame(width:24,height:22)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
         .accessibilityLabel("Reminder sound")
         .help(tool.muted ? "Reminders muted" : "Reminder sound · " + tool.tone)
    }
}

final class SteepTool: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let width: CGFloat = 408
    static let icon = "hourglass"
    let center = UNUserNotificationCenter.current()
    private var chimes = ReminderChimes()
    private var playing: NSSound?
    @Published var tone = settings.string(forKey: "steepTone") ?? "Glass" {
        didSet { settings.set(tone, forKey: "steepTone") }
    }
    @Published var muted = settings.bool(forKey: "steepMuted") {
        didSet {
            settings.set(muted, forKey: "steepMuted")
            if muted { playing?.stop() }
        }
    }
    func playChime() {
        guard !muted else { return }
        playing?.stop()
        playing = ReminderChimes.load(tone)
        if playing?.play() != true { NSSound.beep() }
    }
    @Published var now = Date()
    @Published var error = ""
    @Published var alarms = (settings.data(forKey: "alarms").flatMap { try? JSONDecoder().decode([Alarm].self, from: $0) } ?? []) {
        didSet { settings.set(try? JSONEncoder().encode(alarms), forKey: "alarms"); update() }
    }
    weak var button: NSStatusBarButton?
    func start(_ button: NSStatusBarButton) {
        self.button = button
        center.delegate = self
        // Replace only legacy Steep requests that still have a system sound.
        Task { @MainActor in
            for request in await center.pendingNotificationRequests() where request.content.sound != nil {
                guard let alarm = alarms.first(where: { $0.id.uuidString == request.identifier }),
                      alarm.date.timeIntervalSinceNow > 1,
                      let content = request.content.mutableCopy() as? UNMutableNotificationContent else { continue }
                content.sound = nil
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, alarm.date.timeIntervalSinceNow), repeats:false)
                try? await center.add(UNNotificationRequest(identifier:request.identifier,content:content,trigger:trigger))
                if !alarms.contains(where: { $0.id == alarm.id }) {
                    center.removePendingNotificationRequests(withIdentifiers:[request.identifier])
                }
            }
        }
        update()
        RunLoop.main.add(Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.now = Date()
            self?.update()
        }, forMode: .common)
    }
    func clock(_ alarm: Alarm) -> String {
        let s = Int(ceil(alarm.date.timeIntervalSince(now)))
        return s <= 0 ? "Due" : String(format: "%02d:%02d", s/60, s%60)
    }
    private(set) var alertPanel: NSPanel?
    private var showing: UUID?
    func presentDueReminder() {
        let due = alarms.first { $0.date <= now }
        guard due?.id != showing else { return }
        alertPanel?.orderOut(nil)
        alertPanel = nil
        showing = due?.id
        guard let due else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingController(rootView: ReminderCard(alarm: due) { [weak self] snooze in
            self?.cancel(due)
            if snooze { self?.add(Alarm(date: Date().addingTimeInterval(300), text: due.text)) }
        })
        panel.contentViewController = host
        panel.setContentSize(host.view.fittingSize)
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: frame.maxX - panel.frame.width - 16, y: frame.maxY - 16))
        }
        alertPanel = panel
        panel.orderFrontRegardless()
    }
    func update() {
        if chimes.shouldPlay(alarms, at: now, muted: muted) { playChime() }
        presentDueReminder()
        guard let button else { return }
        let next = alarms.first { $0.date > now }
        #if CENTER
        let title = next.map { " " + clock($0) } ?? ""
        let idleTitle = "Roast"
        #else
        let title = next.map { " " + clock($0) } ?? (alarms.isEmpty ? "" : " Due")
        let idleTitle = "Steep"
        #endif
        button.title = title
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.toolTip = next.map { $0.text + " · " + clock($0) } ?? idleTitle
    }
    func cancel(_ alarm: Alarm) {
        center.removePendingNotificationRequests(withIdentifiers: [alarm.id.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [alarm.id.uuidString])
        alarms.removeAll { $0.id == alarm.id }
    }
    func add(_ alarm: Alarm) {
        now = Date()
        alarms = (alarms + [alarm]).sorted { $0.date < $1.date }
        error = ""
        Task { @MainActor in
            do {
                guard try await center.requestAuthorization(options: [.alert]) else {
                    if alarms.contains(where: { $0.id == alarm.id }) {
                        error = "Keep this app running for pop-ups. For system alerts, enable notifications for \(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Steep")."
                    }
                    return
                }
                guard alarms.contains(where: { $0.id == alarm.id }) else { return }
                let message = UNMutableNotificationContent()
                message.title = "Steep"
                message.body = alarm.text
                message.sound = nil
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, alarm.date.timeIntervalSinceNow), repeats: false)
                try await center.add(UNNotificationRequest(identifier: alarm.id.uuidString, content: message, trigger: trigger))
                if !alarms.contains(where: { $0.id == alarm.id }) {
                    center.removePendingNotificationRequests(withIdentifiers: [alarm.id.uuidString])
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
       withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) { completion([.banner]) }
}
private struct ReminderCard: View {
    let alarm: Alarm
    let respond: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Steep", systemImage: "hourglass").font(.headline)
                Spacer()
                Text(alarm.date, style: .time).foregroundStyle(.secondary)
            }
            Text(verbatim: alarm.text).font(.title3.weight(.medium)).lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Snooze 5m") { respond(true) }
                Spacer()
                Button("Dismiss") { respond(false) }.buttonStyle(.borderedProminent)
            }
        }.padding(16).frame(width: 330).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}
private struct WheelInput: NSViewRepresentable {
    let step: (Int) -> Void
    final class Surface: NSView {
        var step: (Int) -> Void = { _ in }
        var pending: CGFloat = 0
        override func scrollWheel(with event: NSEvent) {
            if event.phase == .began { pending = 0 }
            guard event.momentumPhase.isEmpty else { return }
            let delta = event.scrollingDeltaY
            if !event.hasPreciseScrollingDeltas {
                if delta != 0 { step(delta < 0 ? 1 : -1) }
                return
            }
            pending -= delta
            let ticks = Int(pending / 22)
            if ticks != 0 {
                pending -= CGFloat(ticks * 22)
                step(ticks)
            }
        }
        override func mouseDown(with event: NSEvent) {
            let y = convert(event.locationInWindow, from:nil).y
            if y < 30 { step(1) }
            if y > 60 { step(-1) }
        }
    }
    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ view: Surface, context: Context) { view.step = step }
}

private struct DurationWheel: View {
    let unit: String
    let count: Int
    @Binding var value: Int
    func advance(_ amount: Int) {
        value = min(count-1,max(0,value+amount))
    }
    var body: some View {
        HStack(spacing: 2) {
            VStack(spacing:0) {
                ForEach(-1...1,id: \.self) { offset in
                    let number = value + offset
                    Text(verbatim:(0..<count).contains(number) ? String(format:"%02d",number) : "")
                        .font(.system(size:offset == 0 ? 20 : 16,weight:offset == 0 ? .semibold : .regular,design:.rounded))
                        .monospacedDigit().foregroundStyle(offset == 0 ? Color.primary : Color.secondary)
                        .opacity(offset == 0 ? 1 : 0.65)
                        .frame(width:56,height:30)
                }
            }
            Text(unit).font(.callout).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity)
        .overlay { WheelInput(step:advance) }
        .help("Scroll or click the numbers above and below")
        .accessibilityElement(children:.ignore).accessibilityLabel(unit).accessibilityValue(String(value))
        .accessibilityAdjustableAction { advance($0 == .increment ? 1 : -1) }
    }
}
struct SteepView: View {
    final class UI: ObservableObject {
        @Published var input = ""
        @Published var custom = false
        @Published var hours = 0
        @Published var minutes = 15
        @Published var seconds = 0
        var duration: Int { hours * 3600 + minutes * 60 + seconds }
        var name: String {
            let value = input.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !custom, Alarm.parse(value, now: Date()) != nil else { return value }
            return value.split(separator:" ",maxSplits:1).dropFirst().first.map(String.init) ?? ""
        }
        func preset(_ n: Int) {
            input = "\(n)m " + name
            custom = false
        }
        func toggleCustom() {
            if custom {
                if duration > 0 { input = "\(duration)s " + input }
                custom = false
            } else {
                if let parsed = Alarm.parse(input, now: Date()) {
                    let interval = max(1,Int(parsed.date.timeIntervalSinceNow.rounded()))
                    hours = min(167,interval/3600)
                    minutes = (interval/60)%60
                    seconds = interval%60
                }
                input = name
                custom = true
            }
        }
        func reminder(now: Date) -> Alarm? {
            if !custom { return Alarm.parse(input,now:now) }
            guard duration > 0 else { return nil }
            return Alarm(date:now.addingTimeInterval(Double(duration)),text:name.isEmpty ? "Reminder" : name)
        }
    }
    @StateObject var ui = UI()
    @ObservedObject var tool: SteepTool
    @FocusState private var focused: Bool
    func submit() {
        guard let alarm = ui.reminder(now: Date()) else {
            tool.error = ui.custom ? "Choose a duration above zero." : "Choose a duration or type 15m Tea or 4:30pm Leave."
            return
        }
        tool.add(alarm)
        ui.input = ""
        ui.custom = false
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName:"bell").font(.system(size:16)).foregroundStyle(.secondary)
                TextField(ui.custom ? "Reminder name (optional)" : "15m Tea or 4:30pm Leave", text:$ui.input)
                    .textFieldStyle(.plain).font(.system(size:15))
                    .focused($focused).onSubmit(submit).onAppear { focused = true }
            }.padding(.horizontal,12).frame(height:40)
             .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:11))
            HStack(spacing: 6) {
                ForEach([5,10,15,30,60],id: \.self) { minutes in
                    let selected = !ui.custom && ui.input.split(separator:" ").first == "\(minutes)m"
                    Button {
                        ui.preset(minutes)
                        tool.error = ""
                        focused = true
                    } label: {
                        Text(minutes == 60 ? "1h" : "\(minutes)m").font(.system(size:12,weight:.medium))
                            .frame(maxWidth:.infinity).frame(height:28)
                            .background(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.065),in:Capsule())
                            .foregroundStyle(selected ? Color.accentColor : Color.primary)
                    }
                }
                Button { ui.toggleCustom(); tool.error = "" } label: {
                    HStack(spacing:4) {
                        Text("Custom")
                        Image(systemName:ui.custom ? "chevron.up" : "chevron.down").font(.system(size:9,weight:.bold))
                    }.font(.system(size:12,weight:.medium)).padding(.horizontal,10).frame(height:28)
                     .background(ui.custom ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.065),in:Capsule())
                     .foregroundStyle(ui.custom ? Color.accentColor : Color.primary)
                }.fixedSize()
            }.buttonStyle(.plain)
            if ui.custom {
                HStack(spacing:0) {
                    DurationWheel(unit:"hr",count:168,value:$ui.hours)
                    DurationWheel(unit:"min",count:60,value:$ui.minutes)
                    DurationWheel(unit:"sec",count:60,value:$ui.seconds)
                }.background(RoundedRectangle(cornerRadius:10).fill(.primary.opacity(0.07)).frame(height:32))
            }
            Button(action:submit) {
                Label("Set reminder",systemImage:"bell.badge").font(.system(size:14,weight:.semibold))
                    .frame(maxWidth:.infinity).frame(height:27)
            }.buttonStyle(.borderedProminent).controlSize(.large)
             .disabled(ui.custom && ui.duration == 0)
        }
        if !tool.error.isEmpty { Text(tool.error).foregroundStyle(.orange) }
        if !tool.alarms.isEmpty {
            ScrollView {
                ForEach(tool.alarms) { alarm in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(alarm.text).lineLimit(1)
                            Text(tool.clock(alarm)).font(.title3.monospacedDigit()).foregroundStyle(Color.accentColor)
                        }
                        Spacer()
                        Button("Snooze 5m") {
                            tool.cancel(alarm)
                            tool.add(Alarm(date: Date().addingTimeInterval(300), text: alarm.text))
                        }
                        Button("Dismiss") { tool.cancel(alarm) }
                    }.frame(height: 50)
                }
            }.frame(height: CGFloat(min(ui.custom ? 3 : 5, tool.alarms.count)) * 60)
        }
    }
}

#if !CENTER
typealias Utility = SteepTool
typealias Content = SteepView
#endif
