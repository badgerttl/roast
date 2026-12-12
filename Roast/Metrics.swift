import Foundation

struct Metrics {
  var cpu = [Double](), ram = [Double](), down = [Double](), up = [Double]()
  var lastCPU: (Double, Double)?
  var network: (Double, Double, Date)?
  var disk = 0.0, free = 0.0, swap = 0.0
  mutating func sample() {
    sampleLoad()
    sampleNetwork()
    var swapInfo = xsw_usage()
    var size = MemoryLayout<xsw_usage>.size
    if sysctlbyname("vm.swapusage", &swapInfo, &size, nil, 0) == 0 {
      swap = Double(swapInfo.xsu_used)
    }
    if let v = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()) {
      disk = (v[.systemSize] as? NSNumber)?.doubleValue ?? 0
      free = (v[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
    }
  }
  mutating func sampleLoad() {
    var load = host_cpu_load_info()
    var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: load) / 4)
    let ok = withUnsafeMutablePointer(to: &load) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
        host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &n)
      }
    }
    if ok == KERN_SUCCESS {
      let t = load.cpu_ticks
      let used = Double(t.0) + Double(t.1) + Double(t.3)
      let total = used + Double(t.2)
      if let (u, v) = lastCPU, total > v, used >= u {
        cpu.append(min(100, 100 * (used - u) / (total - v)))
      }
      lastCPU = (used, total)
    }
    var vm = vm_statistics64()
    n = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
    let read = withUnsafeMutablePointer(to: &vm) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
        host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n)
      }
    }
    if read == KERN_SUCCESS {
      let used =
        Double(vm.internal_page_count) + Double(vm.wire_count) + Double(vm.compressor_page_count)
        - Double(vm.purgeable_count)
      ram.append(
        max(
          0,
          min(
            100,
            100 * used * Double(vm_kernel_page_size)
              / Double(ProcessInfo.processInfo.physicalMemory))))
    }
    cpu = Array(cpu.suffix(60))
    ram = Array(ram.suffix(60))
  }
  var interfaces = [String]()
  var selected = ""
  mutating func sampleNetwork(interface: String = "") {
    if selected != interface {
      selected = interface
      network = nil
      up = []
      down = []
    }
    interfaces = []
    var first: UnsafeMutablePointer<ifaddrs>?
    if getifaddrs(&first) == 0 {
      defer { freeifaddrs(first) }
      var addr = first
      var rx = 0.0
      var tx = 0.0
      while let a = addr?.pointee {
        addr = a.ifa_next
        guard a.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          String(cString: a.ifa_name).hasPrefix("en"),
          let info = a.ifa_data?.assumingMemoryBound(to: if_data.self).pointee
        else { continue }
        let name = String(cString: a.ifa_name)
        interfaces.append(name)
        guard interface.isEmpty || name == interface else { continue }
        rx += Double(info.ifi_ibytes)
        tx += Double(info.ifi_obytes)
      }
      if !interface.isEmpty && !interfaces.contains(interface) {
        network = nil
        up = []
        down = []
        return
      }
      if let (r, t, date) = network {
        let dt = max(0.1, -date.timeIntervalSinceNow)
        down.append(max(0, (rx - r) / dt))
        up.append(max(0, (tx - t) / dt))
      }
      network = (rx, tx, Date())
    }
    down = Array(down.suffix(60))
    up = Array(up.suffix(60))
  }
}
