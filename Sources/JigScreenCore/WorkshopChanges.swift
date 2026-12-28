import Foundation

/// What changed at the flying workbenches since the screen opened, and when.
///
/// A frame is drawn from the cast and the time alone, so it can't know that a bench just changed.
/// This keeps it. For each session it has its mood, the mood before, and when it changed.
/// A session is known by its name: its bench's id changes when it blocks.
/// A session that was there when the screen opened has no move. Nothing celebrates work that
/// finished an hour ago.
/// Every value here is a function of the time, so a frame can be drawn again.
public struct WorkshopChanges: Equatable {
    /// The seconds a bench takes to fly to its hover place, and to fly on from it.
    public static let flight = 1.5
    /// The seconds the sky takes to turn gray, and to get its color back. The "?" bubble comes after it.
    public static let graying = 0.9
    /// The seconds a robot celebrates a finished session. At `lifts` it lifts the birdhouse, at `setsDown`
    /// it puts the birdhouse on the bench, and at `leaves` it jets away.
    public static let celebration = 4.5, lifts = 0.45, setsDown = 2.5, leaves = 3.2
    /// The most seconds a finish waits for its bench to come into clear view. After that it celebrates at once.
    public static let longestWait = 90.0

    /// A number on its way from one value to another. It starts and stops softly.
    public struct Ramp: Equatable {
        public var from: Double, to: Double
        /// When it starts, and how many seconds it takes.
        public var at: Double, over: Double

        public init(still value: Double) { from = value; to = value; at = 0; over = 0 }
        public init(from: Double, to: Double, at: Double, over: Double) {
            self.from = from; self.to = to; self.at = at; self.over = over
        }

        /// How far it is on its way, from 0 to 1.
        public func progress(at time: Double) -> Double {
            over > 0 ? min(1, max(0, (time - at) / over)) : 1
        }

        public func value(at time: Double) -> Double {
            let p = progress(at: time)
            return from + (to - from) * p * p * (3 - 2 * p)
        }

        /// The same number, sent to a new value from where it is at `time`.
        func turned(to value: Double, at time: Double, over seconds: Double, after wait: Double = 0) -> Ramp {
            Ramp(from: self.value(at: time), to: value, at: time + wait, over: seconds)
        }

        /// The seconds that pass on a clock whose rate goes softly from 0 to 1 in `over` seconds, `seconds` after it starts.
        static func run(_ seconds: Double, over: Double) -> Double {
            guard seconds > 0 else { return 0 }
            guard over > 0 else { return seconds }
            let p = min(1, seconds / over)
            return over * (p * p * p - p * p * p * p / 2) + max(0, seconds - over)
        }
    }

    /// A bench's own clock: the seconds it has flown along its path. It slows down while the bench
    /// brakes, and it stands still while the bench hovers.
    struct Clock: Equatable {
        /// What it showed at `at`.
        var value: Double
        var at: Double
        /// How fast it ran at `at`, the rate it goes to, and how long that takes. 1: a second each second.
        var from: Double, to: Double, over: Double

        func value(at time: Double) -> Double {
            // A clock with one rate is right before `at` too: a frame can be a moment older than the cast.
            guard over > 0 else { return value + to * (time - at) }
            let seconds = max(0, time - at)
            return value + from * seconds + (to - from) * Ramp.run(seconds, over: over)
        }

        func rate(at time: Double) -> Double {
            Ramp(from: from, to: to, at: at, over: over).value(at: time)
        }
    }

    /// Where a bench's path runs. A bench that hovered flies on from where it is, never from its old path.
    public indirect enum Anchor: Equatable {
        /// Its own path, from its own number.
        case own
        /// It left its path for the row of hovering benches when its clock showed `left`, and it flew on when
        /// its clock showed `clock`. Then it was `amount` of the way from its path before to the place `slot`
        /// in the row. Its path runs on from there.
        case row(before: Anchor, left: Double, slot: Double, amount: Double, clock: Double)

        var depth: Int {
            if case .row(let before, _, _, _, _) = self { return before.depth + 1 }
            return 0
        }
    }

    /// One session's bench.
    public struct Session: Equatable {
        public var mood: Workshop.Mood
        /// The mood before this one. Nil: the screen never saw another.
        public var before: Workshop.Mood?
        /// When the mood changed. Nil: before the screen opened.
        public var at: Double?
        /// How far the bench is from its path (0) to its hover place (1). Its height and its size follow it.
        public var hover: Ramp
        /// The same, for its place from left to right.
        public var pull: Ramp
        /// Its place in the row of hovering benches, from 0 (left) to 1.
        public var slot: Ramp
        /// How far out the "?" bubble is, from 0 to 1.
        public var ask: Ramp
        /// How much the robot works, from 0 (its hand rests) to 1.
        public var work: Ramp
        /// When the robot celebrates its session's finish, once, if the screen saw the finish happen. It can be later
        /// than the finish (`at`): the celebration waits for its bench to come into clear view (`hold`).
        public var finished: Double?
        /// How far its birdhouse is built. It never gets smaller.
        public var built: Double
        /// How far it was built when its session finished. It shows while the celebration waits.
        var unfinished: Double
        public var anchor: Anchor
        /// What its clock showed when it last left its path for the row.
        public var left: Double
        var clock: Clock

        /// A session as the screen finds it: in its place already.
        public init(_ bench: Workshop.Bench, slot: Double? = nil, at time: Double = 0) {
            let blocked = bench.mood == .blocked
            mood = bench.mood
            hover = Ramp(still: blocked ? 1 : 0)
            pull = hover
            self.slot = Ramp(still: slot ?? 0.5)
            ask = hover
            work = Ramp(still: Session.works(bench.mood) ? 1 : 0)
            built = bench.built
            unfinished = bench.built
            anchor = .own
            left = time
            clock = Clock(value: time, at: time, from: blocked ? 0 : 1, to: blocked ? 0 : 1, over: 0)
        }

        static func works(_ mood: Workshop.Mood) -> Bool { mood == .busy || mood == .steady || mood == .quiet }

        /// The seconds the bench has flown along its path.
        public func flown(at time: Double) -> Double {
            var seconds = clock.value(at: time)
            if let finished {
                // It slows down while its robot celebrates, and speeds up again when the robot leaves.
                seconds -= 0.6 * (Ramp.run(time - finished, over: 0.8) - Ramp.run(time - finished - WorkshopChanges.leaves, over: 1.3))
            }
            return seconds
        }

        /// The robot works on: its session finished, and the celebration waits for its bench to come into clear view.
        public func holds(at time: Double) -> Bool { finished.map { time < $0 } ?? false }

        /// The mood its bench shows at `time`. While the celebration waits, the robot goes on as before.
        /// A bench that waited on the owner flies on at a steady pace: it leaves the row at the finish.
        public func mood(at time: Double) -> Workshop.Mood {
            guard holds(at: time), let before, before != .blocked, before != .done else { return holds(at: time) ? .steady : mood }
            return before
        }

        /// How far its birdhouse is built at `time`. While the celebration waits, it is as the finish found it.
        public func built(at time: Double) -> Double { holds(at: time) ? unfinished : built }

        /// Starts the celebration at `start`, not when the session finished. The robot works on till then.
        mutating func celebrate(from start: Double) {
            // The hand comes to rest when the celebration starts. A hand that rested already stays at rest.
            if let finished, work.at == finished, work.over > 0 { work.at = start }
            finished = start
        }

        /// The seconds since its celebration started, while its robot celebrates. Nil: no celebration.
        public func celebrating(at time: Double) -> Double? {
            guard let finished, time >= finished, time - finished < WorkshopChanges.celebration else { return nil }
            return time - finished
        }

        /// Takes the session's bench from a new cast.
        mutating func turn(to bench: Workshop.Bench, slot place: Double?, at time: Double) {
            let was = mood
            let had = built
            built = max(built, bench.built)
            if let place, place != slot.to {
                // The row makes room. A bench on its way to the row goes straight to its place.
                slot = was == .blocked ? slot.turned(to: place, at: time, over: WorkshopChanges.graying) : Ramp(still: place)
            }
            guard bench.mood != was else { return }
            if finished != nil {
                // A done session works again: its clock keeps what the celebration took.
                clock = Clock(value: flown(at: time), at: time, from: 1, to: 1, over: 0)
                finished = nil
            }
            before = was
            at = time
            mood = bench.mood
            let works = Session.works(mood)
            if works != Session.works(was) { work = work.turned(to: works ? 1 : 0, at: time, over: 0.3) }

            if mood == .blocked {
                // It brakes, flies to its hover place and grows. The bubble pops in when the sky is gray.
                let far = 1 - hover.value(at: time)
                left = clock.value(at: time)
                clock = Clock(value: left, at: time, from: clock.rate(at: time), to: 0, over: 0.6)
                hover = hover.turned(to: 1, at: time, over: max(0.5, WorkshopChanges.flight * far))
                pull = Ramp(from: 0, to: 1, at: time, over: WorkshopChanges.flight)
                ask = ask.turned(to: 1, at: time, over: 0.25, after: WorkshopChanges.graying)
            } else if was == .blocked {
                // Answered: the bubble goes, and the bench flies on from where it is.
                let amount = pull.value(at: time), far = hover.value(at: time)
                let flown = clock.value(at: time)
                anchor = .row(before: amount > 0.995 || anchor.depth > 2 ? .own : anchor, left: left, slot: slot.value(at: time), amount: amount, clock: flown)
                clock = Clock(value: flown, at: time, from: clock.rate(at: time), to: 1, over: 0.8)
                hover = hover.turned(to: 0, at: time, over: max(0.5, WorkshopChanges.flight * far))
                pull = Ramp(still: 0)
                ask = ask.turned(to: 0, at: time, over: 0.2)
            }
            if mood == .done {
                finished = time
                unfinished = had
                built = 1
            }
        }
    }

    public private(set) var sessions: [String: Session] = [:]
    /// How gray the sky is, from 0 to 1.
    public private(set) var gray = Ramp(still: 0)
    /// How many benches share the row of hovering benches.
    public private(set) var row = Ramp(still: 0)
    /// The sessions of the row, from left to right.
    public private(set) var order: [String] = []
    private var opened = false

    public init() {}

    /// The changes of a screen that just opened on this cast: none. Each state shows at once.
    public init(_ cast: Workshop, muted: Bool, at time: Double = 0) {
        note(cast, muted: muted, at: time)
    }

    public subscript(name: String) -> Session? { sessions[name] }

    /// The sessions whose finish is not celebrated yet at `time`: they just finished, or they wait for room.
    public func unsung(at time: Double) -> [String] {
        sessions.filter { $0.value.mood == .done && ($0.value.finished.map { $0 >= time } ?? false) }.keys.sorted()
    }

    /// Holds a finish's celebration until its bench is in clear view for all of it, so the owner sees it.
    /// `clear` says if the session's bench is in clear view at a time, with the changes as they would be.
    /// The celebration starts at the first tenth of a second from `time` on that gives its bench clear view until
    /// its robot jets away. No such moment within `longestWait` seconds: it starts at `time`.
    public mutating func hold(_ name: String, at time: Double, clear: (WorkshopChanges, Double) -> Bool) {
        guard var session = sessions[name], session.mood == .done, let finished = session.finished, finished >= time else { return }
        var trial = self
        for step in 0...Int(WorkshopChanges.longestWait * 10) {
            let start = time + Double(step) / 10
            session.celebrate(from: start)
            trial.sessions[name] = session
            if stride(from: start, through: start + WorkshopChanges.leaves + 0.01, by: 0.1).allSatisfy({ clear(trial, $0) }) {
                self = trial
                return
            }
        }
        session.celebrate(from: time)
        sessions[name] = session
    }

    /// Takes a new cast, at `time`. The first cast is what the screen opens on, and gives no move.
    /// `muted`: a session waits on the owner, so the sky is gray.
    /// `places`: where a session's bench is now, from left to right, when the caller knows. A bench that
    /// begins to wait takes the place in the row that is on its way, so no bench crosses another.
    public mutating func note(_ cast: Workshop, muted: Bool, at time: Double, places: ((String) -> Double?)? = nil) {
        var waiting: [String] = []
        for bench in cast.benches where bench.mood == .blocked && !waiting.contains(bench.name) { waiting.append(bench.name) }
        order.removeAll { !waiting.contains($0) }
        let new = waiting.filter { !order.contains($0) }
        if let places {
            for name in new.sorted(by: { (places($0) ?? .infinity) < (places($1) ?? .infinity) }) {
                let x = places(name) ?? .infinity
                order.insert(name, at: order.firstIndex { (places($0) ?? .infinity) > x } ?? order.count)
            }
        } else {
            order += new
        }
        let count = Double(order.count), dim = muted ? 1.0 : 0.0
        if !opened {
            row = Ramp(still: count)
            gray = Ramp(still: dim)
        } else {
            if row.to != count { row = row.turned(to: count, at: time, over: WorkshopChanges.graying) }
            if gray.to != dim { gray = gray.turned(to: dim, at: time, over: WorkshopChanges.graying) }
        }
        var next: [String: Session] = [:]
        for bench in cast.benches where next[bench.name] == nil {
            let slot = order.firstIndex(of: bench.name).map { (Double($0) + 0.5) / count }
            if var session = sessions[bench.name] {
                session.turn(to: bench, slot: slot, at: time)
                next[bench.name] = session
            } else if opened, bench.mood == .blocked {
                // A session the screen never saw, and it waits already: its bench flies in from its path.
                var flying = bench
                flying.mood = .steady
                var session = Session(flying, slot: slot, at: time)
                session.turn(to: bench, slot: slot, at: time)
                session.before = nil
                session.work = Ramp(still: 0)
                next[bench.name] = session
            } else {
                next[bench.name] = Session(bench, slot: slot, at: time)
            }
        }
        sessions = next
        opened = true
    }
}
