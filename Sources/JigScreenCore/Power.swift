import Foundation

/// The Mac's battery, as the app reads it. Nil where it is used: the Mac has no battery.
public struct Battery: Equatable {
    /// The charge, from 0 to 100.
    public var percent: Int
    /// True: the Mac runs on its battery, not on the charger.
    public var onBattery: Bool

    public init(percent: Int, onBattery: Bool) {
        self.percent = percent
        self.onBattery = onBattery
    }
}

/// What a Mac that runs agents with nobody at it needs: to stay awake, and a word when its battery runs low.
public enum Power {
    /// The battery line shows at this charge or less.
    public static let lowAt = 20

    /// True: hold off the Mac's idle sleep. The switch is on, and at least one session works.
    /// A blocked or done session does not count. Old data says nothing about now, so it lets go.
    public static func holdsAwake(isOn: Bool, board: Board?, now: Date) -> Bool {
        guard isOn, let board, !board.isStale(now: now) else { return false }
        return !board.workers.isEmpty
    }

    /// The amber line on the screen: "Battery 18%. 2 agents work. Plug in." Nil: nothing to say.
    public static func warning(battery: Battery?, working: Int) -> String? {
        guard let battery, battery.onBattery, battery.percent <= lowAt, working > 0 else { return nil }
        let agents = working == 1 ? "1 agent works" : "\(working) agents work"
        return "Battery \(battery.percent)%. \(agents). Plug in."
    }
}
