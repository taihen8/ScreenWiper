import Foundation
import Combine
import Darwin

/// Место на диске. Отдельно от процессора и памяти: Главная следит только за ним и не перерисовывается каждые 2 секунды.
final class DiskMonitor: ObservableObject {
    @Published fileprivate(set) var free: Int64 = 0
    @Published fileprivate(set) var total: Int64 = 0

    fileprivate func refresh() {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return }
        // Точнее 10 МБ на экране не видно, а каждое изменение запускает анимацию кольца.
        let step: Int64 = 10_000_000
        let newFree = (v.volumeAvailableCapacityForImportantUsage ?? 0) / step * step
        let newTotal = Int64(v.volumeTotalCapacity ?? 0)
        if newFree != free { free = newFree }
        if newTotal != total { total = newTotal }
    }
}

final class SystemMonitor: ObservableObject {
    static let shared = SystemMonitor()
    let disk = DiskMonitor()

    @Published var cpu: Double = 0
    @Published var memUsed: UInt64 = 0
    @Published var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory

    private var prev: (UInt32, UInt32, UInt32, UInt32)?
    private var cancellable: AnyCancellable?
    private var ticks = 0

    init() {
        tick()
        cancellable = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
    }

    var memFraction: Double { memTotal == 0 ? 0 : Double(memUsed) / Double(memTotal) }
    var menuTitle: String { "CPU \(Int((cpu * 100).rounded()))% · RAM \(Int(memFraction * 100))%" }

    private func tick() {
        // Публикуем только то, что изменится на экране: целые проценты и сотые доли гигабайта.
        let newCPU = (readCPU() * 100).rounded() / 100
        if newCPU != cpu { cpu = newCPU }
        let newMem = readMemory() / 10_000_000 * 10_000_000
        if newMem != memUsed { memUsed = newMem }
        if ticks % 15 == 0 { disk.refresh() }   // диск — раз в 30 секунд
        ticks += 1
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
