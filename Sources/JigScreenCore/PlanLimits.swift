import Foundation

/// Claude's plan limits: how much of the 5-hour limit and of the weekly limit is used, and when each resets.
/// Claude Code sends them to a status line only, on a Pro or Max plan. Jig's status line keeps them
/// (`limits` in `jig status --json`). With no Jig, the app's own status line step keeps them (`StatusLineStep`).
public struct PlanLimits: Decodable, Equatable {
    /// When the reading came: the time of the Claude reply it came with. Nil: not known.
    public var at: Date?
    public var fiveHour: Window?
    public var sevenDay: Window?

    public struct Window: Decodable, Equatable {
        /// The percent used, 0 to 100.
        public var used: Double
        public var resetsAt: Date
        public init(used: Double, resetsAt: Date) { self.used = used; self.resetsAt = resetsAt }
    }

    public init(at: Date?, fiveHour: Window?, sevenDay: Window?) {
        self.at = at
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
    }

    /// A reading is old after this: no Claude reply on this Mac since. Use on another device does not show.
    public static let oldAfter: TimeInterval = 30 * 60

    public func isOld(at now: Date) -> Bool { at.map { now.timeIntervalSince($0) > PlanLimits.oldAfter } ?? true }

    /// How a limit looks: plain, amber at 80%, red at 95%.
    public enum Tone: Equatable { case plain, high, full }

    /// One limit as the screen shows it.
    public struct Shown: Equatable, Identifiable {
        public var id: String { label }
        /// "5-hour" or "Week".
        public var label: String
        /// The percent used, rounded down: 79.9% is not yet 80%.
        public var percent: Int
        public var tone: Tone
        public var resetsAt: Date
    }

    /// The limits to show now. A limit whose reset has passed is gone: its count started over, and nothing
    /// says yet how much of the new one is used.
    public func shown(at now: Date) -> [Shown] {
        [("5-hour", fiveHour), ("Week", sevenDay)].compactMap { label, window in
            guard let window, window.resetsAt > now else { return nil }
            let percent = Int(max(0, min(100, window.used)).rounded(.down))
            return Shown(label: label, percent: percent, tone: percent >= 95 ? .full : percent >= 80 ? .high : .plain,
                         resetsAt: window.resetsAt)
        }
    }

    /// When a limit resets, in a few words: "4:10 PM" within a day, else "Sat 9 AM".
    public static func resets(_ date: Date, from now: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = locale
        format.timeZone = timeZone
        let whole = Calendar(identifier: .gregorian).dateComponents(in: timeZone, from: date).minute == 0
        let time = whole ? "j" : "j:mm"
        format.setLocalizedDateFormatFromTemplate(date.timeIntervalSince(now) < 20 * 3600 ? time : "EEE " + time)
        return format.string(from: date)
    }

    /// The newer of two readings. A reading with no time loses.
    public static func newer(_ a: PlanLimits?, _ b: PlanLimits?) -> PlanLimits? {
        guard let a else { return b }
        guard let b else { return a }
        return (b.at ?? .distantPast) > (a.at ?? .distantPast) ? b : a
    }

    /// Reads what Claude Code sends a status line (`rate_limits`, times in Unix seconds). `at` is the time of
    /// the reply it came with. Nil: no limits in it.
    public static func statusLine(_ data: Data, at: Date?) -> PlanLimits? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = json["rate_limits"] as? [String: Any] else { return nil }
        func window(_ key: String) -> Window? {
            guard let box = limits[key] as? [String: Any], let used = (box["used_percentage"] as? NSNumber)?.doubleValue,
                  let resets = (box["resets_at"] as? NSNumber)?.doubleValue else { return nil }
            return Window(used: used, resetsAt: Date(timeIntervalSince1970: resets))
        }
        let read = PlanLimits(at: at, fiveHour: window("five_hour"), sevenDay: window("seven_day"))
        return read.fiveHour == nil && read.sevenDay == nil ? nil : read
    }

    /// The transcript named in what Claude Code sends a status line. Its last change is the time of the last reply.
    public static func transcript(in data: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["transcript_path"] as? String
    }

    /// The same reading with every time moved by `by` seconds. The sample data uses it.
    public func moved(by: TimeInterval) -> PlanLimits {
        PlanLimits(at: at?.addingTimeInterval(by),
                   fiveHour: fiveHour.map { Window(used: $0.used, resetsAt: $0.resetsAt.addingTimeInterval(by)) },
                   sevenDay: sevenDay.map { Window(used: $0.used, resetsAt: $0.resetsAt.addingTimeInterval(by)) })
    }
}
