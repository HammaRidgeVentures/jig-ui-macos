import Foundation
import Combine
import Darwin
import JigScreenCore

/// Reads how busy this Mac's processors are, every 2 seconds while the screen shows.
final class CPUMeter: ObservableObject {
    /// 0 is idle, 1 is every core full. Nil before the first two readings.
    @Published private(set) var load: Double?

    private var timer: Timer?
    private var last: CPULoad.Ticks?
    private static let host = mach_host_self()

    init() {}

    /// A meter that stays at one value. A snapshot run uses it.
    init(fixed: Double) { load = fixed }

    func start() {
        stop()
        last = CPUMeter.read()
        // The first value comes soon, so the bar is not empty at first sight.
        let t = Timer(fire: Date().addingTimeInterval(0.5), interval: 2, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        last = nil
        load = nil
    }

    private func sample() {
        guard let now = CPUMeter.read() else { return }
        if let last, let share = CPULoad.share(from: last, to: now) { load = share }
        last = now
    }

    /// The kernel's tick counters, summed over every core. It needs no permission.
    static func read() -> CPULoad.Ticks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        // The order is the kernel's: user, system, idle, nice.
        return CPULoad.Ticks(user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
    }
}
