import Darwin
import Foundation
import IOKit
import Observation

/// This Mac's CPU, memory, GPU, network and disk, read straight from the kernel.
/// Samples only while the panel is open (every 2 s); stopped, it costs nothing.
@MainActor
@Observable
final class SystemMonitor {
    struct Snapshot: Equatable {
        var cpu: Double?            // 0...1, all cores
        var memoryUsed: UInt64 = 0  // bytes, as Activity Monitor's "Memory Used"
        var memoryTotal: UInt64 = 0
        var gpu: Double?            // 0...1, nil when the GPU does not report it
        var down: Double?           // bytes per second, all interfaces except loopback
        var up: Double?
        var diskFree: UInt64 = 0    // bytes available for important usage on the startup volume
        var diskTotal: UInt64 = 0
    }

    private(set) var now = Snapshot()

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastCPU: (busy: UInt64, total: UInt64)?
    @ObservationIgnored private var lastNet: (time: TimeInterval, bytes: [String: (UInt32, UInt32)])?
    @ObservationIgnored private var lastDiskRead: TimeInterval = 0

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        sample()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // The first CPU and network rates need two readings; take the second one soon.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.sample() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        lastCPU = nil
        lastNet = nil
    }

    private func sample() {
        if Demo.isActive {      // fixed, made-up numbers: the demo shows nothing about this Mac
            let gb: UInt64 = 1 << 30
            now = Snapshot(cpu: 0.18, memoryUsed: 11 * gb + gb / 5, memoryTotal: 24 * gb, gpu: 0.07,
                           down: 1_240_000, up: 86_000, diskFree: 412 * 1_000_000_000, diskTotal: 994 * 1_000_000_000)
            return
        }
        var s = now
        s.cpu = cpuUsage()
        (s.memoryUsed, s.memoryTotal) = memory()
        s.gpu = Self.gpuUtilization()
        (s.down, s.up) = network()
        let t = Date().timeIntervalSinceReferenceDate
        if t - lastDiskRead > 30 || s.diskTotal == 0 {      // free space changes slowly
            (s.diskFree, s.diskTotal) = Self.disk()
            lastDiskRead = t
        }
        if s != now { now = s }
    }

    // MARK: CPU

    private func cpuUsage() -> Double? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0), sys = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        let busy = user + sys + nice, total = busy + idle
        defer { lastCPU = (busy, total) }
        guard let last = lastCPU, total > last.total else { return now.cpu }
        return Double(busy - last.busy) / Double(total - last.total)
    }

    // MARK: Memory

    private func memory() -> (UInt64, UInt64) {
        let total = ProcessInfo.processInfo.physicalMemory
        var vm = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return (0, total) }
        let page = UInt64(vm_kernel_page_size)
        // Activity Monitor: app memory (internal − purgeable) + wired + compressed.
        let pages = UInt64(vm.internal_page_count) - UInt64(vm.purgeable_count)
            + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)
        return (pages * page, total)
    }

    // MARK: GPU

    /// The GPU driver publishes "Device Utilization %" in the IORegistry; no privileges needed.
    static func gpuUtilization() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let stats = IORegistryEntryCreateCFProperty(entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any],
                  let v = (stats["Device Utilization %"] ?? stats["GPU Activity(%)"]) as? NSNumber
            else { continue }
            best = max(best ?? 0, v.doubleValue / 100)
        }
        return best
    }

    // MARK: Network

    private func network() -> (Double?, Double?) {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (nil, nil) }
        defer { freeifaddrs(addrs) }
        var bytes: [String: (UInt32, UInt32)] = [:]
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = p {
            defer { p = ifa.pointee.ifa_next }
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  ifa.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
                  let data = ifa.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            bytes[String(cString: ifa.pointee.ifa_name)] = (data.pointee.ifi_ibytes, data.pointee.ifi_obytes)
        }
        let t = Date().timeIntervalSinceReferenceDate
        defer { lastNet = (t, bytes) }
        guard let last = lastNet, t - last.time > 0.2 else { return (now.down, now.up) }
        var down: UInt64 = 0, up: UInt64 = 0
        for (name, (i, o)) in bytes {
            guard let prev = last.bytes[name] else { continue }
            // Kernel counters are 32-bit and wrap; wrapping subtraction gives the true delta.
            down += UInt64(i &- prev.0)
            up += UInt64(o &- prev.1)
        }
        let dt = t - last.time
        return (Double(down) / dt, Double(up) / dt)
    }

    // MARK: Disk

    static func disk() -> (UInt64, UInt64) {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return (0, 0) }
        return (UInt64(max(0, v.volumeAvailableCapacityForImportantUsage ?? 0)), UInt64(max(0, v.volumeTotalCapacity ?? 0)))
    }
}
