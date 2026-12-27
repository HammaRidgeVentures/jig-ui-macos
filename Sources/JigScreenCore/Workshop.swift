import Foundation

/// The cast of the flying workbenches, worked out from a board: one bench for each session.
///
/// The order is the panel's: the sessions blocked on the owner, then the ones at work, then the done ones.
public struct Workshop: Equatable {
    /// What the worker at a bench does.
    public enum Mood: Equatable {
        /// The session waits on the owner: the robot waves.
        case blocked
        /// A tool call in the last 30 seconds: the robot is fast.
        case busy
        /// It thinks, or one long step runs.
        case steady
        /// Minutes with no tool call: the robot is slow.
        case quiet
        /// More than 10 minutes: the robot sleeps.
        case stalled
        /// The session is done: the robot went home and left the finished piece on the bench.
        case done
    }

    /// The work at a bench. A session keeps its craft for as long as it keeps its name.
    public enum Craft: Int, CaseIterable, Equatable {
        case hammer, saw, plane
    }

    public struct Bench: Equatable, Identifiable {
        public var id: String
        /// The session's name. A bench keeps it when its session blocks or finishes, and its id does not.
        public var name: String
        /// The project's name, under the bench. Empty: not known.
        public var label: String
        public var mood: Mood
        public var craft: Craft
        /// A number from the bench's id, the same on every run. It sets the bench's own timing.
        public var seed: Int
        /// How far the session's birdhouse is built, from 0 to 1. See `Workshop.built`.
        public var built: Double

        public init(id: String, name: String, label: String, mood: Mood, craft: Craft, seed: Int, built: Double = 0) {
            self.id = id
            self.name = name
            self.label = label
            self.mood = mood
            self.craft = craft
            self.seed = seed
            self.built = built
        }
    }

    /// The most sessions with a bench.
    public static let most = 12
    public static let empty = Workshop(benches: [], hidden: 0)

    public var benches: [Bench]
    /// The sessions with no bench, because the sky is full.
    public var hidden: Int

    public init(benches: [Bench], hidden: Int) {
        self.benches = benches
        self.hidden = hidden
    }

    public init(_ board: Board, now: Date, most: Int = Workshop.most) {
        func bench(_ id: String, _ name: String?, _ mood: Mood, project: String? = nil, built: Double) -> Bench {
            // A session keeps its bench's craft by its name: its id changes when it blocks.
            let seed = Workshop.seed(name ?? id)
            return Bench(id: id, name: name ?? id, label: project ?? name.map(Board.project(of:)) ?? "", mood: mood,
                         craft: Craft.allCases[seed % Craft.allCases.count], seed: seed, built: built)
        }
        let blocked = board.blocked.map {
            bench($0.id, $0.agent, .blocked, built: Workshop.built(calls: $0.calls, since: $0.started, now: now))
        }
        let working = board.workers.map { worker -> Bench in
            let mood: Mood
            switch worker.pulse(at: now) {
            case _ where worker.stalled: mood = .stalled
            case .stalled: mood = .stalled
            case .active: mood = .busy
            case .steady: mood = .steady
            case .quiet: mood = .quiet
            }
            // A fleet worker is known by its session's name: that is the name it has when it blocks.
            return bench("worker:" + worker.name, worker.agent ?? worker.name, mood, project: worker.project,
                         built: Workshop.built(calls: worker.calls, since: worker.since, now: now))
        }
        let done = board.finished.map { bench($0.id, $0.agent, .done, built: 1) }
        // A full sky: the done ones give way first, then the ones at work. Never a blocked one before those.
        let all = blocked + working + done
        benches = Array(all.prefix(max(0, most)))
        hidden = all.count - benches.count
    }

    /// The same benches with no project's name under them. A bench keeps its session's name, so it
    /// keeps its craft and its moves: the name is never drawn.
    public func hidingNames() -> Workshop {
        var copy = self
        copy.benches = benches.map { bench in
            var b = bench
            b.label = ""
            return b
        }
        return copy
    }

    /// How far a session's birdhouse is built, from 0 to 1. It grows with the session's tool calls, fast at
    /// first and then slower: the walls are full near 60 calls (0.95). With no count of tool calls, the time
    /// since the session started stands in, as a call every 15 seconds.
    public static func built(calls: Int?, since: Date?, now: Date) -> Double {
        let count = calls.map(Double.init) ?? since.map { now.timeIntervalSince($0) / 15 } ?? 30
        return 1 - exp(-max(0, count) / 20)
    }

    /// A small number from a name, the same on every run (Swift's own hash changes with each start).
    public static func seed(_ text: String) -> Int {
        var hash: UInt32 = 5381
        for byte in text.utf8 { hash = hash &* 33 &+ UInt32(byte) }
        return Int(hash % 9973)
    }
}
