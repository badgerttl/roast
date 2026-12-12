import Foundation

struct Options: Codable, Equatable {
    var idle = true, display = false, disk = false, system = false, wake = false
    mutating func merge(_ o: Options) {
        idle = idle || o.idle
        display = display || o.display
        disk = disk || o.disk
        system = system || o.system
        wake = wake || o.wake
    }
}

struct Rule: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var path: String
    var enabled = true
    var custom = false
    var options = Options()
}

enum Policy: String, Codable, CaseIterable {
    case threshold = "Pause on low battery", always = "Always allow", plugged = "Only on external power"
}

struct Preferences: Codable, Equatable {
    var options = Options()
    var rules: [Rule] = []
    var policy = Policy.threshold
    var threshold = 20
    var favorite = 30
    var countdown = true
    var appearance = "System"
    var alerts = [true, true, false, false, false]
    var keys = ["", "", ""]
}

struct Session {
    var indefinite = false
    var duration = 0
    var deadline: Date?
    var paused: Int?
    var suppressed = Set<String>()
    var timed: Bool { deadline != nil || paused != nil }
    var manual: Bool { indefinite || deadline != nil }
    func remaining(_ now: Date) -> Int {
        paused ?? max(0, Int(ceil(deadline?.timeIntervalSince(now) ?? 0)))
    }
    mutating func start(_ seconds: Int?, now: Date) {
        indefinite = seconds == nil
        duration = seconds ?? 0
        deadline = seconds.map { now.addingTimeInterval(Double($0)) }
        paused = nil
    }
    mutating func pauseOrResume(_ now: Date) {
        if let paused { deadline = now.addingTimeInterval(Double(paused)); self.paused = nil }
        else if deadline != nil { paused = remaining(now); deadline = nil }
    }
    mutating func stop() { indefinite = false; deadline = nil; paused = nil }
    mutating func expire(_ now: Date) -> Bool {
        guard let deadline, deadline <= now else { return false }
        stop()
        return true
    }
    func active(_ prefs: Preferences, _ running: Set<String>) -> [Rule] {
        prefs.rules.filter { $0.enabled && running.contains($0.id) && !suppressed.contains($0.id) }
    }
    func protections(_ prefs: Preferences, rules: [Rule], ac: Bool, battery: Int) -> Options? {
        guard manual || !rules.isEmpty else { return nil }
        if !ac && (prefs.policy == .plugged || (prefs.policy == .threshold && battery < prefs.threshold)) { return nil }
        var result = manual ? prefs.options : Options(idle: false)
        for rule in rules { result.merge(rule.custom ? rule.options : prefs.options) }
        if !ac { result.system = false }
        return result
    }
}
