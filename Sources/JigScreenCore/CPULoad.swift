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

    /// A color: red, green and blue, each from 0 to 1.
    public struct Tone: Equatable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public static let calm = Tone(red: 0.19, green: 0.90, blue: 0.52)
    public static let warm = Tone(red: 1.0, green: 0.82, blue: 0.16)
    public static let hot = Tone(red: 1.0, green: 0.27, blue: 0.30)

    /// The line's far end has the color of a load this much lower.
    public static let sweep = 0.35

    /// The color of a load. It is green up to 30%, yellow at 60% and red from 85%. Between those it blends.
    public static func heat(_ load: Double) -> Tone {
        func blend(_ a: Tone, _ b: Tone, _ t: Double) -> Tone {
            Tone(red: a.red + (b.red - a.red) * t, green: a.green + (b.green - a.green) * t, blue: a.blue + (b.blue - a.blue) * t)
        }
        if load.isNaN || load <= 0.30 { return calm }
        if load < 0.60 { return blend(calm, warm, (load - 0.30) / 0.30) }
        if load < 0.85 { return blend(warm, hot, (load - 0.60) / 0.25) }
        return hot
    }
}
