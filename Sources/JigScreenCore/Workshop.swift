import Foundation

/// The cast of the workshop screensaver, worked out from a board: one bench for each session.
///
/// The order is the panel's: the sessions blocked on the owner, then the ones at work, then the done ones.
public struct Workshop: Equatable {
    /// What the worker at a bench does.
    public enum Mood: Equatable {
        /// The session waits on the owner: the worker waves.
        case blocked
        /// A tool call in the last 30 seconds: the worker is fast.
        case busy
        /// It thinks, or one long step runs.
        case steady
        /// Minutes with no tool call: the worker is slow.
        case quiet
        /// More than 10 minutes: the worker sleeps.
        case stalled
        /// The session is done: the worker went home and left the piece on the bench.
        case done
    }

    /// The work at a bench. A session keeps its craft for as long as it keeps its name.
    public enum Craft: Int, CaseIterable, Equatable {
        case hammer, saw, sand
    }

    public struct Bench: Equatable, Identifiable {
        public var id: String
        /// The project's name, under the bench. Empty: not known.
        public var label: String
        public var mood: Mood
        public var craft: Craft
        /// A number from the bench's id, the same on every run. It sets the bench's own timing.
        public var seed: Int
    }

    /// The most benches the room holds: two rows of six.
    public static let most = 12
    public static let empty = Workshop(benches: [], hidden: 0)

    public var benches: [Bench]
    /// The sessions with no bench, because the room is full.
    public var hidden: Int

    public init(benches: [Bench], hidden: Int) {
        self.benches = benches
        self.hidden = hidden
    }

    public init(_ board: Board, now: Date, most: Int = Workshop.most) {
        func bench(_ id: String, _ name: String?, _ mood: Mood, project: String? = nil) -> Bench {
            // A session keeps its bench's craft by its name: its id changes when it blocks.
            let seed = Workshop.seed(name ?? id)
            return Bench(id: id, label: project ?? name.map(Board.project(of:)) ?? "", mood: mood,
                         craft: Craft.allCases[seed % Craft.allCases.count], seed: seed)
        }
        let blocked = board.blocked.map { bench($0.id, $0.agent, .blocked) }
        let working = board.workers.map { worker -> Bench in
            let mood: Mood
            switch worker.pulse(at: now) {
            case _ where worker.stalled: mood = .stalled
            case .stalled: mood = .stalled
            case .active: mood = .busy
            case .steady: mood = .steady
            case .quiet: mood = .quiet
            }
            return bench("worker:" + worker.name, worker.name, mood, project: worker.project)
        }
        let done = board.finished.map { bench($0.id, $0.agent, .done) }
        // A full room: the done ones give way first, then the ones at work. Never a blocked one before those.
        let all = blocked + working + done
        benches = Array(all.prefix(max(0, most)))
        hidden = all.count - benches.count
    }

    /// How many benches stand in the front row and in the back row. The first benches take the front.
    /// More than three make two rows, so each bench stays big enough to read from across the room.
    public static func rows(_ count: Int) -> (front: Int, back: Int) {
        if count <= 3 { return (max(0, count), 0) }
        return (count - count / 2, count / 2)
    }

    /// A small number from a name, the same on every run (Swift's own hash changes with each start).
    public static func seed(_ text: String) -> Int {
        var hash: UInt32 = 5381
        for byte in text.utf8 { hash = hash &* 33 &+ UInt32(byte) }
        return Int(hash % 9973)
    }
}
