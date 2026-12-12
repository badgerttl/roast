import SystemConfiguration
import SwiftUI

func percent(_ value: Double?) -> String {
    value.map { String(format: "%.0f%%", $0) } ?? "—"
}

func rate(_ value: Double?) -> String {
    guard var n = value else { return "—" }
    var index = 0
    while n >= 999.5 && index < 3 { n /= 1000; index += 1 }
    return String(format: index > 0 && n < 10 ? "%.1f" : "%.0f", n) + [" B/s"," KB/s"," MB/s"," GB/s"][index]
}

func latencyValue(_ text: String) -> Double? {
    guard let range = text.range(of: "time=") else { return nil }
    return Double(text[range.upperBound...].prefix { $0.isNumber || $0 == "." })
}

final class MonitorTool: ObservableObject {
    static let width: CGFloat = 364
    @Published var data = Metrics()
    #if BEACON
    static let icon = "antenna.radiowaves.left.and.right"
    @Published var interface = settings.string(forKey: "networkInterface") ?? "" {
        didSet {
            settings.set(interface, forKey: "networkInterface")
            data.sampleNetwork(interface: interface)
        }
    }
    var deviceNames = (SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []).reduce(into: [String:String]()) { result, device in
        if let id = SCNetworkInterfaceGetBSDName(device), let label = SCNetworkInterfaceGetLocalizedDisplayName(device) {
            result[id as String] = label as String
        }
    }
    @Published var latency: Double?
    @Published var enabled = settings.object(forKey: "ping") as? Bool ?? true {
        didSet {
            settings.set(enabled, forKey: "ping")
            latency = nil
            ticks = 0
            update()
        }
    }
    var ticks = 0
    var probing = false
    var ping: String { latency.map { String(format: "%.0f ms", $0) } ?? "— ms" }
    func probe() {
        guard enabled, !probing else { return }
        probing = true
        DispatchQueue.global(qos: .utility).async {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/sbin/ping")
            process.arguments = ["-n","-c","1","-W","1500","-t","2","1.1.1.1"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            var result: Double?
            do {
                try process.run()
                let output = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if process.terminationStatus == 0 { result = latencyValue(String(decoding: output, as: UTF8.self)) }
            } catch { result = nil }
            DispatchQueue.main.async { [result] in
                self.probing = false
                self.latency = self.enabled ? result : nil
                self.update()
            }
        }
    }
    #else
    static let icon = "waveform.path.ecg"
    #endif
    weak var button: NSStatusBarButton?
    func start(_ button: NSStatusBarButton) {
        #if !CENTER
        self.button = button
        #endif
        tick()
        RunLoop.main.add(Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }, forMode: .common)
    }
    func tick() {
        #if BEACON
        #if CENTER
        data.sampleLoad()
        #endif
        data.sampleNetwork(interface: interface)
        if ticks % 5 == 0 { probe() }
        ticks += 1
        #else
        data.sampleLoad()
        #endif
        update()
    }
    func update() {
        #if BEACON
        button?.title = (enabled ? " " + ping : "") + "  ↑" + rate(data.up.last) + "  ↓" + rate(data.down.last)
        #else
        button?.title = " CPU " + percent(data.cpu.last) + "  MEM " + percent(data.ram.last)
        #endif
    }
}

struct MonitorView: View {
    @ObservedObject var tool: MonitorTool
    var body: some View {
        #if BEACON
        Picker("Traffic", selection: $tool.interface) {
            Text("All adapters").tag("")
            ForEach(tool.data.interfaces.sorted(), id: \.self) { id in
                Text((tool.deviceNames[id] ?? "Adapter") + " · " + id).tag(id)
            }
            if !tool.interface.isEmpty && !tool.data.interfaces.contains(tool.interface) {
                Text(tool.interface + " (unavailable)").tag(tool.interface)
            }
        }
        #if CENTER
        HStack(spacing: 10) {
            graph("Download", tool.data.down, .cyan)
            graph("Upload", tool.data.up, mint)
        }
        #else
        graph("Upload", tool.data.up, mint)
        graph("Download", tool.data.down, .cyan)
        #endif
        Toggle("Latency to 1.1.1.1 every 5s", isOn: $tool.enabled).toggleStyle(.switch)
        if tool.enabled {
            LabeledContent("Round trip · default route", value: tool.latency == nil ? (tool.probing ? "Measuring…" : "No reply") : tool.ping)
        }
        #else
        graph("CPU", tool.data.cpu, mint)
        graph("Memory", tool.data.ram, .cyan)
        #endif
        #if !CENTER
        Text("Last minute  ·  Updated every second").font(.caption).foregroundStyle(.secondary)
        #endif
    }
    func isNetwork(_ load: Bool) -> Bool {
        #if BEACON
        return !load
        #else
        return false
        #endif
    }
    func graph(_ title: String, _ values: [Double], _ color: Color, load: Bool = false) -> some View {
        #if BEACON
        let ceiling = load ? 100 : max(1, values.max() ?? 0)
        let reading = load ? percent(values.last) : rate(values.last)
        #else
        let ceiling = 100.0
        let reading = percent(values.last)
        #endif
        return VStack {
            HStack {
                Text(title).foregroundStyle(color).bold()
                Spacer()
                Text(reading).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            ActivityLine(values: values, ceiling: ceiling, color: color, isRate: isNetwork(load)).frame(height: 48)
        }.padding(12).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
    }
}

#if !CENTER
typealias Utility = MonitorTool
typealias Content = MonitorView
#endif


struct ActivityLine: View {
    let values: [Double]
    let ceiling: Double
    let color: Color
    let isRate: Bool
    final class Cursor: ObservableObject { @Published var x: CGFloat? }
    @StateObject private var cursor = Cursor()
    var body: some View {
        Canvas { ctx, size in
                guard values.count > 1 else { return }
                var path = Path()
                for (i, value) in values.enumerated() {
                    let point = CGPoint(x: size.width * Double(i) / Double(values.count-1), y: size.height * (1 - value / ceiling))
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                ctx.fill(path, with: .linearGradient(Gradient(colors: [color.opacity(0.38), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            }
        .overlay {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                if let x = cursor.x, !values.isEmpty {
                    let index = Int((max(0, min(1, x / width)) * CGFloat(values.count - 1)).rounded())
                    let age = values.count - 1 - index
                    let value = isRate ? rate(values[index]) : percent(values[index])
                    Rectangle().fill(color).frame(width: 1).offset(x: x)
                    Text((age == 0 ? "Now" : "−" + String(age) + "s") + "  " + value)
                        .font(.system(size: 10, weight: .medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4)
                        .frame(width: min(width, 100), height: 18)
                        .background(.thickMaterial, in: Capsule())
                        .position(x: max(min(50, width/2), min(width-50, x)), y: 9)
                }
            }.allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): cursor.x = point.x
            case .ended: cursor.x = nil
            }
        }
        .padding(.vertical, 1)
    }
}
