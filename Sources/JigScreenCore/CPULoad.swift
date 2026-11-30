import Foundation

/// How busy this Mac's processors are, from two readings of the kernel's tick counters.
public enum CPULoad {
    /// The kernel's count of clock ticks in each state, summed over every core, since the Mac started.
    public struct Ticks: Equatable {
        public var user: UInt32
        public var system: UInt32
        public var idle: UInt32
        public var nice: UInt32

        public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
            self.user = user
            self.system = system
            self.idle = idle
            self.nice = nice
        }
    }

    /// The share of the time between two readings that the cores were busy: 0 is idle, 1 is every core full.
    /// Nil when no tick passed. A counter that went past its top and started over still gives the right answer.
    public static func share(from old: Ticks, to new: Ticks) -> Double? {
        let busy = Double(new.user &- old.user) + Double(new.system &- old.system) + Double(new.nice &- old.nice)
        let total = busy + Double(new.idle &- old.idle)
        guard total > 0 else { return nil }
        return min(1, max(0, busy / total))
    }
}
