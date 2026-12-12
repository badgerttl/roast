import SwiftUI
import Darwin

enum ActivityMode: String, CaseIterable {
    case pulse = "Processes", traffic = "Traffic", ports = "Listening ports"
    var columns: [ActivityColumn] {
        switch self {
        case .pulse: return [.name,.pid,.cpu,.memory,.read,.write]
        case .traffic: return [.name,.pid,.download,.upload]
        case .ports: return [.name,.pid,.address,.port]
        }
    }
    var initial: ActivityColumn { self == .pulse ? .cpu : self == .traffic ? .download : .port }
}
enum ActivityColumn: String {
    case name = "Process", pid = "PID", cpu = "CPU", memory = "Memory", read = "Read/s", write = "Write/s"
    case download = "Download", upload = "Upload", port = "TCP port", address = "Local address"
    var width: CGFloat? {
        switch self {
        case .name: return nil
        case .pid: return 55
        case .cpu: return 61
        case .memory: return 78
        case .read,.write: return 80
        case .address: return 146
        case .port: return 84
        default: return 96
        }
    }
}

struct ProcessReading: Identifiable {
    let pid: Int32
    var name: String
    var start: UInt64 = 0
    var address = ""
    var values: [ActivityColumn:Double] = [:]
    var flows: [Int:(down:Double,up:Double)] = [:]
    var id: String { "\(pid)-\(start)-\(address)-\(values[.port] ?? 0)" }
    var tooltip: String {
        name + " · PID " + display(.pid) + (address.isEmpty ? "" : " · " + address)
    }
    func display(_ key: ActivityColumn) -> String {
        if key == .name { return name }
        if key == .pid { return String(pid) }
        if key == .address { return address }
        guard let n = values[key] else { return "—" }
        switch key {
        case .port: return String(Int(n))
        case .cpu: return String(format:"%.1f%%",n)
        case .memory: return ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .memory)
        default: return n == 0 ? "·" : rate(n)
        }
    }
}

enum ActivitySampler {
    static let secondsPerTick: Double = {
        var time = mach_timebase_info_data_t()
        mach_timebase_info(&time)
        return Double(time.numer) / Double(time.denom) / 1e9
    }()
    static func fullName(_ pid: Int32, fallback: String) -> String {
        guard fallback.utf8.count >= 15 else { return fallback }
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, 4096) > 0 else { return fallback }
        let executable = (String(cString:path) as NSString).lastPathComponent
        return executable.hasPrefix(fallback) ? executable : fallback
    }
    static func processes() -> [ProcessReading] {
        let capacity = max(256,Int(proc_listallpids(nil,0)) + 128)
        var ids = [Int32](repeating: 0, count: capacity)
        let count = proc_listallpids(&ids,Int32(capacity * MemoryLayout<Int32>.stride))
        return ids.prefix(max(0,Int(count))).compactMap { pid in
            guard pid > 0 else { return nil }
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                proc_pid_rusage(pid,RUSAGE_INFO_V4,UnsafeMutableRawPointer($0).assumingMemoryBound(to:rusage_info_t?.self))
            }
            guard status == 0 else { return nil }
            var name = [CChar](repeating: 0, count: 256)
            guard proc_name(pid, &name, 256) > 0 else { return nil }
            return ProcessReading(pid: pid, name: fullName(pid, fallback:String(cString: name)), start: usage.ri_proc_start_abstime,
                values: [.cpu: Double(usage.ri_user_time + usage.ri_system_time) * secondsPerTick * 100,
                         .memory: Double(usage.ri_phys_footprint), .read: Double(usage.ri_diskio_bytesread),
                         .write: Double(usage.ri_diskio_byteswritten)])
        }
    }
    static func traffic(_ text: String) -> [ProcessReading] {
        var rows = [Int32:ProcessReading]()
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ",")
            guard parts.count >= 3, let down = Double(parts[parts.count-2]), let up = Double(parts.last!) else { continue }
            let process = parts.dropLast(2).joined(separator:",")
            guard let dot = process.lastIndex(of:"."), let pid = Int32(process[process.index(after:dot)...]), pid > 0 else { continue }
            rows[pid] = ProcessReading(pid:pid, name:String(process[..<dot]), values:[.download:down, .upload:up])
        }
        return Array(rows.values)
    }
    // Each process summary is followed by its connections. Only retain a
    // process-local hash for matching counters across consecutive samples.
    static func adapterTraffic(_ text: String, interface: String) -> [ProcessReading] {
        var result = [ProcessReading]()
        var current: ProcessReading?
        for line in text.split(whereSeparator: \.isNewline) {
            var parts = line.split(separator: ",", omittingEmptySubsequences: false)
            if parts.last == "" { parts.removeLast() }
            guard parts.count >= 4 else { current = nil; continue }
            let label = parts.dropLast(3).joined(separator: ",")
            let device = parts[parts.count-3]
            if device.isEmpty, let dot = label.lastIndex(of: "."),
               let pid = Int32(label[label.index(after:dot)...]), !label.contains("<->") {
                if let old = current, !old.flows.isEmpty { result.append(old) }
                current = pid > 0 ? ProcessReading(pid:pid,name:String(label[..<dot])) : nil
            } else if device == interface, let down = Double(parts[parts.count-2]), let up = Double(parts[parts.count-1]) {
                current?.flows[label.hashValue] = (down,up)
            }
        }
        if let old = current, !old.flows.isEmpty { result.append(old) }
        return result
    }
    static func addresses(_ interface: String) -> Set<String> {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return [] }
        defer { freeifaddrs(first) }
        var result = Set<String>()
        var item: UnsafeMutablePointer<ifaddrs>? = first
        while let info = item?.pointee {
            item = info.ifa_next
            guard String(cString:info.ifa_name) == interface, let a = info.ifa_addr,
                  [AF_INET,AF_INET6].contains(Int32(a.pointee.sa_family)) else { continue }
            var buffer = [CChar](repeating:0,count:Int(NI_MAXHOST))
            if getnameinfo(a,socklen_t(a.pointee.sa_len),&buffer,socklen_t(buffer.count),nil,0,NI_NUMERICHOST) == 0 {
                result.insert(String(cString:buffer).components(separatedBy:"%")[0])
            }
        }
        return result
    }
    static func listeners(_ text: String, interface: String = "", addresses: Set<String> = []) -> [ProcessReading] {
        var family = ""
        var pid: Int32 = 0, name = ""
        var rows = [String:ProcessReading]()
        for line in text.split(whereSeparator: \.isNewline) {
            let body = line.dropFirst()
            switch line.first {
            case "p": pid = Int32(body) ?? 0; name = ""
            case "c": name = String(body)
            case "t": family = String(body)
            case "n":
                guard pid > 0, !name.isEmpty, let colon = body.lastIndex(of:":"),
                      let port = UInt16(body[body.index(after:colon)...]) else { continue }
                let address = String(body[..<colon])
                let host = address.trimmingCharacters(in:CharacterSet(charactersIn:"[]")).components(separatedBy:"%")
                let shared = ["*","::","0.0.0.0"].contains(host[0])
                if !interface.isEmpty {
                    if shared {
                        guard addresses.contains(where: { family.isEmpty || ($0.contains(":") ? "IPv6" : "IPv4") == family }) else { continue }
                    } else {
                        guard addresses.contains(host[0]), host.count == 1 || host[1] == interface else { continue }
                    }
                }
                let row = ProcessReading(pid:pid, name:name, address: shared ? "All interfaces" : address, values:[.port:Double(port)])
                rows[row.id] = row
            default: break
            }
        }
        return Array(rows.values)
    }
    static func sample(_ mode: ActivityMode, interface: String = "") -> [ProcessReading]? {
        if mode == .pulse { return processes() }
        let ports = mode == .ports
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: ports ? "/usr/sbin/lsof" : "/usr/bin/nettop")
        task.arguments = ports ? ["-nP","-iTCP","-sTCP:LISTEN","-Fpctn","+c","0"] : (interface.isEmpty ? ["-P"] : []) + ["-L","1","-n","-x","-J",interface.isEmpty ? "bytes_in,bytes_out" : "interface,bytes_in,bytes_out"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 || (ports && task.terminationStatus == 1 && data.isEmpty) else { return nil }
        let text = String(decoding:data,as:UTF8.self)
        var rows = ports ? listeners(text, interface:interface, addresses:interface.isEmpty ? [] : addresses(interface))
            : (interface.isEmpty ? traffic(text) : adapterTraffic(text,interface:interface))
        for index in rows.indices {
            rows[index].name = fullName(rows[index].pid, fallback:rows[index].name)
        }
        return rows
    }
    static func rates(_ current: [ProcessReading], previous: [Int32:ProcessReading], elapsed: Double, mode: ActivityMode) -> [ProcessReading] {
        if mode == .ports { return current }
        return current.map { row in
            var result = row
            if !row.flows.isEmpty {
                guard let old = previous[row.pid], old.name == row.name, elapsed > 0 else { return result }
                for (id,flow) in row.flows {
                    guard let prior = old.flows[id] else { continue }
                    result.values[.download,default:0] += max(0,flow.down-prior.down)/elapsed
                    result.values[.upload,default:0] += max(0,flow.up-prior.up)/elapsed
                }
                return result
            }
            for key in mode.columns where key != .memory && key != .name && key != .pid {
                guard elapsed > 0, let old = previous[row.pid], old.start == row.start, old.name == row.name,
                      let a = old.values[key], let b = row.values[key], b >= a else { result.values[key] = nil; continue }
                result.values[key] = (b-a)/elapsed
            }
            return result
        }
    }
}

final class ActivityList: ObservableObject {
    @Published var mode: ActivityMode
    @Published var rows = [ProcessReading]()
    @Published var sort: ActivityColumn
    @Published var ascending: Bool
    @Published var query = ""
    @Published var message = "Measuring…"
    init(_ mode: ActivityMode) { self.mode = mode; sort = mode.initial; ascending = mode == .ports }
    func order(_ key: ActivityColumn) {
        ascending = key == sort ? !ascending : key == .name || key == .address || key == .port || key == .pid
        sort = key
    }
    var visible: [ProcessReading] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return rows.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || String($0.pid).contains(q) ||
            $0.address.localizedCaseInsensitiveContains(q) || $0.display(.port).contains(q) }.sorted { a,b in
            if sort == .pid && a.pid != b.pid { return ascending ? a.pid < b.pid : a.pid > b.pid }
            if sort == .name || sort == .address {
                let comparison = a.display(sort).localizedStandardCompare(b.display(sort))
                if comparison != .orderedSame { return ascending ? comparison == .orderedAscending : comparison == .orderedDescending }
            } else if a.values[sort] != b.values[sort] {
                guard let x = a.values[sort] else { return false }
                guard let y = b.values[sort] else { return true }
                return ascending ? x < y : x > y
            }
            return a.pid == b.pid ? a.id < b.id : a.pid < b.pid
        }
    }
    @MainActor func run(_ kind: ActivityMode, interface: String) async {
        guard !Task.isCancelled else { return }
        rows = []
        message = "Measuring…"
        var previous = [Int32:ProcessReading]()
        var last = 0.0
        while !Task.isCancelled {
            let data = await Task.detached(priority:.utility) { ActivitySampler.sample(kind,interface:interface) }.value
            guard !Task.isCancelled, mode == kind else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if let data {
                rows = ActivitySampler.rates(data,previous:previous,elapsed:now-last,mode:kind)
                if kind != .ports { previous = Dictionary(data.map { ($0.pid,$0) }, uniquingKeysWith: { _,new in new }) }
                last = now
                message = kind == .ports ? "No visible TCP listeners" : "No visible processes"
            } else { rows = []; message = "Activity unavailable" }
            do { try await Task.sleep(nanoseconds: kind == .ports ? 4_000_000_000 : 2_000_000_000) } catch { return }
        }
    }
}

struct ActivityTable: View {
    @StateObject var list: ActivityList
    let open: Bool
    var interface = ""
    var body: some View {
        let mode = list.mode
        let rows = list.visible
        VStack(spacing: 8) {
            HStack {
                if mode == .pulse {
                    Text("Processes").font(.headline)
                    Text("\(rows.count)").monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Picker("Network view", selection: Binding(get: { list.mode }, set: { value in
                        guard list.mode != value else { return }
                        list.rows = []
                        list.message = "Measuring…"
                        list.query = ""
                        list.sort = value.initial
                        list.ascending = value == .ports
                        list.mode = value
                    })) {
                        Text("Traffic").tag(ActivityMode.traffic)
                        Text("Listening ports").tag(ActivityMode.ports)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField(mode == .ports ? "Process, PID or port" : "Process or PID", text:$list.query).textFieldStyle(.plain)
                    if !list.query.isEmpty {
                        Button { list.query = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                    }
                }.padding(.horizontal,9).frame(width:170,height:26).background(.primary.opacity(0.06),in:Capsule())
            }
            VStack(spacing:0) {
                HStack(spacing:0) {
                    ForEach(mode.columns, id:\.self) { key in
                        Button { list.order(key) } label: {
                            HStack(spacing:3) {
                                Text(key.rawValue)
                                if key == list.sort { Image(systemName:list.ascending ? "chevron.up" : "chevron.down").font(.system(size:9,weight:.bold)) }
                            }.frame(width:key.width,alignment:.trailing)
                             .frame(maxWidth:key == .name ? .infinity : nil,alignment:.leading)
                             .contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(key == list.sort ? Color.primary : Color.secondary)
                    }
                }.font(.system(size:11, weight:.semibold)).padding(.horizontal,12).frame(height:29).background(.primary.opacity(0.05))
                if rows.isEmpty {
                    Text(list.rows.isEmpty ? list.message : "No matching processes").foregroundStyle(.secondary).frame(maxWidth:.infinity).frame(height:210)
                } else {
                    ScrollView {
                        LazyVStack(spacing:0) {
                            ForEach(rows) { row in
                                HStack(spacing:0) {
                                    Text(verbatim:row.name).font(.system(size:12,weight:.medium)).lineLimit(1).truncationMode(.middle)
                                        .frame(maxWidth:.infinity,alignment:.leading)
                                    ForEach(mode.columns.dropFirst(),id:\.self) { key in
                                        Text(verbatim:row.display(key)).monospacedDigit().minimumScaleFactor(0.9).foregroundStyle(key == list.sort ? Color.primary : Color.secondary)
                                            .frame(width:key.width,alignment:.trailing)
                                    }
                                }.font(.system(size:12)).lineLimit(1).padding(.horizontal,12).frame(height:30)
                                 .overlay(alignment:.bottom) { Divider().opacity(0.45) }
                                 .help(Text(verbatim: row.tooltip))
                            }
                        }
                    }.frame(height:210)
                }
            }.background(.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:12)).clipShape(RoundedRectangle(cornerRadius:12))
            Text(mode == .pulse ? "100% CPU = one core   ·   Memory footprint   ·   Disk I/O per second" :
                (interface.isEmpty ? "All adapters" : interface) + (mode == .traffic ? "   ·   Per-process rates update every 2 seconds" : "   ·   Local TCP listeners   ·   Refreshes every 4 seconds"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id:open ? mode.rawValue + interface : "") { if open { await list.run(mode,interface:interface) } }
    }
}
