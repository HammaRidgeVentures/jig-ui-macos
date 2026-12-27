import Foundation

/// When the screen plays its sound: once, as a session starts to wait on the owner while the screen shows.
///
/// - A session that waited before the screen came up plays nothing.
/// - A finished session plays nothing: only the blocked list counts.
/// - Two sounds are a minute apart at least. A session that blocks inside that minute plays nothing later.
public struct Chime: Equatable {
    /// The least time between two sounds.
    public static let gap: TimeInterval = 60

    private let shownAt: Date
    /// The sessions blocked at the last look.
    private var heard: Set<String>
    /// When the sound last played. It outlives one showing, so a screen closed and opened again keeps the minute.
    public private(set) var lastPlayed: Date

    /// The screen came up at `now`, with these sessions blocked.
    public init(blocked: [Board.Wait], now: Date, lastPlayed: Date = .distantPast) {
        shownAt = now
        self.lastPlayed = lastPlayed
        heard = Set(blocked.map(\.id))
    }

    /// A new status while the screen shows. True: play the sound now.
    public mutating func update(blocked: [Board.Wait], now: Date) -> Bool {
        // A session that waited before the screen came up, read late: it is no news.
        let new = blocked.filter { !heard.contains($0.id) && ($0.since.map { $0 >= shownAt } ?? true) }
        // A session that was answered and asks again is news again.
        heard = Set(blocked.map(\.id))
        guard !new.isEmpty, now.timeIntervalSince(lastPlayed) >= Chime.gap else { return false }
        lastPlayed = now
        return true
    }
}
