import Foundation
import IOKit.pwr_mgt
import IOKit.ps

func powerSource() -> (Bool, Int) {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return (true, 100) }
    let ac = IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == "AC Power"
    let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as NSArray
    for source in sources {
        guard let data = IOPSGetPowerSourceDescription(info, source as CFTypeRef)?.takeUnretainedValue() as? [String: Any],
              let current = data["Current Capacity"] as? Int, let max = data["Max Capacity"] as? Int, max > 0 else { continue }
        return (ac, current * 100 / max)
    }
    return (ac, 100)
}

final class Power {
    var held: [String: IOPMAssertionID] = [:]
    private var waking = false
    func apply(_ options: Options?) -> String? {
        var wanted = Set<String>()
        if let o = options {
            if o.idle { wanted.insert("PreventUserIdleSystemSleep") }
            if o.display { wanted.insert("PreventUserIdleDisplaySleep") }
            if o.disk { wanted.insert("PreventDiskIdle") }
            if o.system { wanted.insert("PreventSystemSleep") }
            if o.wake && !waking {
                var activity: IOPMAssertionID = 0
                IOPMAssertionDeclareUserActivity("Brew" as CFString, kIOPMUserActiveLocal, &activity)
            }
        }
        waking = options?.wake == true
        for (type, id) in held where !wanted.contains(type) {
            IOPMAssertionRelease(id)
            held.removeValue(forKey: type)
        }
        for type in wanted where held[type] == nil {
            var id: IOPMAssertionID = 0
            if IOPMAssertionCreateWithName(type as CFString, 255, "Brew session" as CFString, &id) == 0 {
                held[type] = id
            }
        }
        if let failed = wanted.subtracting(held.keys).first { return "Couldn’t enable \(failed)" }
        return options != nil && wanted.isEmpty ? "No ongoing protection selected" : nil
    }
    deinit { _ = apply(nil) }
}
