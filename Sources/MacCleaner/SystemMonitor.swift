import Foundation
import Combine
import Darwin

final class SystemMonitor: ObservableObject {
    @Published var cpu: Double = 0
    @Published var memUsed: UInt64 = 0
    @Published var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published var diskFree: Int64 = 0
    @Published var diskTotal: Int64 = 0

    private var prev: (UInt32, UInt32, UInt32, UInt32)?
    private var cancellable: AnyCancellable?

    init() {
        tick()
        cancellable = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
    }

    var memFraction: Double { memTotal == 0 ? 0 : Double(memUsed) / Double(memTotal) }
    var diskFraction: Double { diskTotal == 0 ? 0 : Double(diskTotal - diskFree) / Double(diskTotal) }
    var menuTitle: String { "CPU \(Int(cpu * 100))% · RAM \(Int(memFraction * 100))%" }

    private func tick() {
        cpu = readCPU()
        memUsed = readMemory()
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
            diskTotal = Int64(v.volumeTotalCapacity ?? 0)
        }
    }

    private func readCPU() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return cpu }
        let t = info.cpu_ticks // user, system, idle, nice
        let now = (UInt32(t.0), UInt32(t.1), UInt32(t.2), UInt32(t.3))
        defer { prev = now }
        guard let p = prev else { return 0 }
        let user = Double(now.0 &- p.0), sys = Double(now.1 &- p.1)
        let idle = Double(now.2 &- p.2), nice = Double(now.3 &- p.3)
        let total = user + sys + idle + nice
        return total == 0 ? 0 : (user + sys + nice) / total
    }

    private func readMemory() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return memUsed }
        let page = UInt64(getpagesize())
        // Как в Мониторе системы: память приложений + wired + сжатая
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.internal_page_count), UInt64(stats.purgeable_count))
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }
}
