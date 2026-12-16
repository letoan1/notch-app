import Darwin
import Foundation
import IOKit

/// Số liệu cho tab Hệ thống. Chỉ đo khi có view đang xem (`retain` / `release`):
/// không ai xem thì không có timer nào chạy.
@MainActor
final class SystemStats: ObservableObject {
    static let shared = SystemStats()

    struct Snapshot: Equatable {
        var cpu: Double?               // 0...1
        var cores = ProcessInfo.processInfo.processorCount
        var memUsed: UInt64 = 0
        var memTotal = ProcessInfo.processInfo.physicalMemory
        var batteryPercent: Int?       // nil = máy không có pin
        var batteryWatts: Double?      // dương: đang sạc, âm: đang xả
        var batteryOnAC = false
        var down: Double?              // byte/giây
        var up: Double?
        var diskFree: Int64?
        var diskTotal: Int64?
        var thermal: ProcessInfo.ThermalState = .nominal
    }

    @Published private(set) var snapshot = Snapshot()

    static let interval: TimeInterval = 1.5
    enum Scope: Int, Comparable {
        case telemetry, details
        static func < (lhs: Scope, rhs: Scope) -> Bool { lhs.rawValue < rhs.rawValue }
    }
    private var viewers: [Scope: Int] = [:]
    private var timer: Timer?
    private var lastDiskRead = -TimeInterval.infinity
    private var lastCPU: (busy: UInt64, total: UInt64)?
    private var lastNet: (down: [String: UInt32], up: [String: UInt32], at: TimeInterval)?

    func retain(_ scope: Scope = .details) {
        let previous = viewers.keys.max()
        viewers[scope, default: 0] += 1
        if previous != viewers.keys.max() { reschedule() }
    }

    func release(_ scope: Scope = .details) {
        guard let count = viewers[scope] else { return }
        let previous = viewers.keys.max()
        viewers[scope] = count > 1 ? count - 1 : nil
        if previous != viewers.keys.max() { reschedule() }
    }

    /// Một timer duy nhất, kể cả lần đo đầu. Thu notch sẽ huỷ luôn lần đo đang chờ.
    private func reschedule() {
        timer?.invalidate()
        timer = nil
        guard let scope = viewers.keys.max() else { return }
        _ = readCPU()
        _ = readNetwork()
        let t = Timer(fire: Date().addingTimeInterval(0.35), interval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample(scope) }
        }
        t.tolerance = 0.15
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func sample(_ scope: Scope) {
        var s = snapshot
        s.cpu = readCPU()
        if let m = Self.readMemory() { s.memUsed = m }
        let battery = BatteryMonitor.read()
        s.batteryPercent = battery?.percent
        s.batteryOnAC = battery?.onAC ?? false
        let net = readNetwork()
        s.down = net?.down
        s.up = net?.up
        s.thermal = ProcessInfo.processInfo.thermalState
        if scope == .details {
            s.batteryWatts = battery == nil ? nil : Self.readBatteryWatts()
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastDiskRead >= 15 {
                lastDiskRead = now
                if let d = Self.readDisk() { s.diskFree = d.free; s.diskTotal = d.total }
            }
        }
        if s != snapshot { snapshot = s }
    }

    // MARK: - Nguồn số liệu

    private func readCPU() -> Double? {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        var busy: UInt64 = 0, total: UInt64 = 0
        for cpu in 0..<Int(count) {
            let base = cpu * Int(CPU_STATE_MAX)
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            busy += user + system + nice
            total += user + system + nice + idle
        }
        defer { lastCPU = (busy, total) }
        guard let last = lastCPU, total > last.total, busy >= last.busy else { return nil }
        return min(1, Double(busy - last.busy) / Double(total - last.total))
    }

    /// Giống Activity Monitor: bộ nhớ app + wired + nén.
    private static func readMemory() -> UInt64? {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &size)
            }
        }
        guard ok == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    /// Công suất pin (W) từ AppleSmartBattery: Voltage (mV) × Amperage (mA).
    private static func readBatteryWatts() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func number(_ key: String) -> NSNumber? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber
        }
        guard let mv = number("Voltage")?.doubleValue, let ma = number("Amperage")?.int64Value else { return nil }
        return mv * Double(ma) / 1_000_000
    }

    /// Tổng byte vào / ra của các interface vật lý đang chạy (Wi‑Fi, Ethernet, mạng di động).
    private func readNetwork() -> (down: Double, up: Double)? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        var down: [String: UInt32] = [:], up: [String: UInt32] = [:]
        var p: UnsafeMutablePointer<ifaddrs>? = head
        while let ifa = p {
            defer { p = ifa.pointee.ifa_next }
            let flags = Int32(ifa.pointee.ifa_flags)
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0,
                  let data = ifa.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("pdp_ip") else { continue }
            down[name] = data.pointee.ifi_ibytes
            up[name] = data.pointee.ifi_obytes
        }
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastNet = (down, up, now) }
        guard let last = lastNet, now - last.at > 0.2 else { return nil }
        // Bộ đếm 32 bit: trừ kiểu tràn số vẫn đúng khi bộ đếm quay vòng.
        func delta(_ cur: [String: UInt32], _ old: [String: UInt32]) -> Double {
            cur.reduce(0) { sum, kv in sum + Double(old[kv.key].map { kv.value &- $0 } ?? 0) }
        }
        let dt = now - last.at
        return (delta(down, last.down) / dt, delta(up, last.up) / dt)
    }

    private static func readDisk() -> (free: Int64, total: Int64)? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return (free, Int64(total))
    }
}

#if DEBUG
import AppKit

extension SystemStats {
    /// --system-stats-selftest chạy riêng để không phụ thuộc số đo CPU/RAM có thay đổi hay không.
    static func selfTest() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let stats = SystemStats.shared
        for _ in 0..<6 {
            stats.retain(.details)
            let pending = stats.timer
            stats.release(.details)
            precondition(pending?.isValid == false && stats.timer == nil)
        }

        let panel = NSPanel(contentRect: NSRect(x: -5000, y: -5000, width: 10, height: 10),
                            styleMask: .borderless, backing: .buffered, defer: false)
        let anchor = StatsVisibility.Anchor()
        anchor.scope = .telemetry
        panel.contentView = anchor
        func flush() { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        panel.orderFrontRegardless()
        flush()
        precondition(stats.timer?.timeInterval == interval)
        stats.retain(.details)
        panel.orderOut(nil)
        flush()
        precondition(stats.timer?.timeInterval == interval)
        stats.release(.details)
        precondition(stats.timer == nil)
        panel.orderFrontRegardless()
        flush()
        precondition(stats.timer?.isValid == true)
        panel.contentView = nil
        flush()
        precondition(stats.timer == nil && stats.viewers.isEmpty)
        print("SystemStats visibility and sampling OK")
    }
}
#endif

// MARK: - Định dạng

extension SystemStats {
    static func gb(_ bytes: UInt64) -> String {
        let v = Double(bytes) / 1_073_741_824
        return v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    /// Byte/giây → ("2.4", "MB/s").
    static func rate(_ bps: Double) -> (value: String, unit: String) {
        if bps >= 1_000_000 {
            let v = bps / 1_000_000
            return (v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v), "MB/s")
        }
        if bps >= 1_000 { return (String(format: "%.0f", bps / 1_000), "KB/s") }
        return (String(format: "%.0f", bps), "B/s")
    }

    static func diskSize(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_000_000_000
        return gb >= 1000 ? String(format: "%.1f TB", gb / 1000) : String(format: "%.0f GB", gb)
    }
}
