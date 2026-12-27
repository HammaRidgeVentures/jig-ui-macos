import JigScreenCore
import SwiftUI

/// The flying workbenches: a flock of woodworking benches crosses a night sky, each on two small jets.
/// A robot works at a bench for each session. It planes, saws or uses a mallet while the session
/// works, and a birdhouse grows at the end of its bench. It sleeps when the session stalls.
/// When the session waits on the owner, its bench flies to the middle and the robot waves.
/// When the session is done, the robot puts the roof on the birdhouse, lifts it, and goes home.
/// The other benches fly with nobody at them.
struct FlyingBackground: SaverBackground {
    var kind: BackgroundKind { .flying }
    var needsBacking: Bool { true }
    // A bench that flies behind the panel would show through its words.
    var backing: Double { 0.94 }
    func view(screenIndex: Int, muted: Bool) -> AnyView { AnyView(FlyingView(muted: muted)) }
}

/// What the flying workbenches keep between two frames: which bench changed, and when.
/// It starts empty each time the screen opens.
final class FlyingMemory: ObservableObject {
    private var changes = WorkshopChanges()
    private var last: (shop: Workshop, muted: Bool)?
    /// The size of the picture, from its last frame.
    var size = CGSize.zero

    func note(_ shop: Workshop, muted: Bool, at time: Double) -> WorkshopChanges {
        if let last, last.shop == shop, last.muted == muted { return changes }
        // Where the benches are now says which place in the row is on a bench's way.
        changes.note(shop, muted: muted, at: time, places: last.map { FlyingScene(shop: $0.shop, changes: changes, time: time, size: size).places })
        FlyingScene.hold(&changes, shop: shop, at: time, size: size)
        last = (shop, muted)
        return changes
    }
}

struct FlyingView: View {
    let muted: Bool
    @EnvironmentObject private var store: StatusStore
    @EnvironmentObject private var settings: Settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var memory = FlyingMemory()
    /// A picture drawn for the docs stops the moves at this second, so two runs draw the same picture.
    static var frozenAt: Double?
    /// A film gives the changes itself, so each of its frames can be drawn again.
    static var staged: WorkshopChanges?

    var body: some View {
        // The cast changes once a second at most. The moves are drawn 30 times a second.
        TimelineView(.periodic(from: .now, by: 1)) { slow in
            let now = SaverRootView.frozenNow ?? slow.date
            let all = store.status.map { Workshop(Board($0, now: now), now: now) } ?? .empty
            let shop = settings.hidesNames ? all.hidingNames() : all
            // A still picture has no moves: each state shows at once. So has the screen of an owner who
            // asked macOS to reduce motion.
            let still = reduceMotion || FlyingView.frozenAt != nil
            let changes = FlyingView.staged ?? (still || store.status == nil ? WorkshopChanges(shop, muted: muted, at: FlyingView.frozenAt ?? 12.5)
                : memory.note(shop, muted: muted, at: Date().timeIntervalSinceReferenceDate))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { fast in
                let time = FlyingView.frozenAt ?? (reduceMotion ? 12.5 : fast.date.timeIntervalSinceReferenceDate)
                Canvas { context, size in
                    memory.size = size
                    FlyingScene(shop: shop, changes: changes, time: time, size: size).draw(in: context)
                }
            }
        }
    }
}

/// One frame of the flying workbenches.
///
/// A bench flies from left to right at its own height and speed, and its robot works on the way.
/// A bench whose session waits on the owner flies to the middle and hovers there, in front of the others.
/// The sky always has a flock in it: benches with nobody at them fill it up to `FlyingScene.flock`.
/// The benches pass behind the clock and the panel (`FlyingBackground.backing`).
/// Every place comes from the cast, its changes, `time` and the bench's own number, so a frame can be drawn again.
struct FlyingScene {
    let shop: Workshop
    /// What changed, and when: a bench that just changed is on its way from one state to the other.
    let changes: WorkshopChanges
    let time: Double
    let size: CGSize

    /// The fewest benches in the sky. A session's bench has a robot. The rest have nobody at them.
    static let flock = 10

    /// One bench, and where it is in this frame.
    struct Flight {
        var bench: Workshop.Bench?
        var seed: Int
        var at: CGPoint
        /// The length of one of the bench's own units.
        var u: CGFloat
        var tilt: Double
        var thrust: Double
        /// How much of its smoke shows. A bench that hovers leaves none.
        var smoke: Double
        /// A low number is drawn first. A far bench is behind a near one, a bench whose robot celebrates
        /// is in front of both, and a bench that hovers is in front of all.
        var order: Double
        var act = BenchArt.Act()
    }

    private var s: CGFloat { min(1.6, max(0.85, size.height / 980)) }

    /// A number from 0 to 1 that a bench keeps: its own share of `turn`.
    private func part(_ seed: Int, _ turn: Double) -> Double {
        (Double(seed) * turn).truncatingRemainder(dividingBy: 1)
    }

    private func ease(_ x: Double) -> Double {
        let p = min(1, max(0, x))
        return p * p * (3 - 2 * p)
    }

    func draw(in context: GraphicsContext) {
        let art = BenchArt(gray: changes.gray.value(at: time), time: time)
        let s = s
        sky(in: context, art: art, s: s)

        for flight in flights() {
            // Its smoke stays behind it, to the left.
            if flight.smoke > 0 {
                for n in 0..<5 {
                    let q = (time * 0.8 + Double(n) / 5 + Double(flight.seed)).truncatingRemainder(dividingBy: 1)
                    let r = (5 + 9 * q) * Double(flight.u)
                    let puff = CGPoint(x: Double(flight.at.x) - (78 + 95 * q) * Double(flight.u), y: Double(flight.at.y) + (64 + 16 * q) * Double(flight.u))
                    context.fill(Path(ellipseIn: CGRect(x: puff.x - r, y: puff.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(art.ink(0.75, 0.78, 0.88, 0.16 * (1 - q) * flight.thrust * flight.smoke)))
                }
            }
            place(flight, in: context, art: art)
        }

        if shop.hidden > 0 {
            context.draw(Text("+\(shop.hidden) more").font(.system(size: 14 * s, weight: .medium)).foregroundColor(Ink.label),
                         at: CGPoint(x: 44 * s, y: size.height - 62 * s), anchor: .leading)
        }
    }

    /// Every bench of this frame, the ones to draw first in front.
    func flights() -> [Flight] {
        let s = s
        let count = shop.benches.count
        let base = base(s)
        // Each bench has a height of its own, so two benches never fly as one for long. The order is by
        // the benches' own numbers, so a bench changes height only when a session comes or goes.
        // A bench that hovers keeps its height free for its way back.
        var all = own(base: base, s: s)
        // The rest of the flock: benches with nobody at them, most of them farther off than a session's bench.
        for extra in 0..<max(0, FlyingScene.flock - count) {
            let seed = 7001 + extra * 613
            all.append(flight(nil, seed: seed, depth: 0.42 + 0.40 * part(seed, 0.6180339),
                              lane: (Double(extra) * 0.6180339 + 0.12).truncatingRemainder(dividingBy: 1), base: base, s: s))
        }
        return all.sorted { $0.order < $1.order }
    }

    /// The base length of a unit, for a flock of this many sessions.
    private func base(_ s: CGFloat) -> CGFloat {
        let count = shop.benches.count
        return s * (count <= 4 ? 1.2 : count <= 8 ? 1.0 : 0.85)
    }

    /// The sessions' benches, or the one of the session `only`.
    private func own(base: CGFloat, s: CGFloat, only: String? = nil) -> [Flight] {
        let order = shop.benches.sorted { (part($0.seed, 0.754877), $0.name) < (part($1.seed, 0.754877), $1.name) }
        return order.enumerated().compactMap { index, bench in
            if let only, bench.name != only { return nil }
            return flight(bench, seed: bench.seed, depth: 0.74 + 0.38 * part(bench.seed, 0.6180339), lane: (Double(index) + 0.5) / Double(order.count), base: base, s: s)
        }
    }

    /// Where a session's bench is in this frame, and how long one of its units is. Nil: it has no bench.
    func spot(of name: String) -> (at: CGPoint, u: CGFloat)? {
        own(base: base(s), s: s, only: name).first.map { ($0.at, $0.u) }
    }

    /// The session's bench is in clear view in this frame: all of it on the screen, clear of the clock and the panel.
    /// A screen with a full panel is the measure: the panel's column is covered from top to bottom.
    func inClearView(_ name: String) -> Bool {
        guard size.width > 0, let spot = spot(of: name) else { return false }
        let s = s, u = spot.u
        // The bench, its robot with the birdhouse over its head, and its name under it.
        let bench = CGRect(x: spot.at.x - 150 * u, y: spot.at.y - 175 * u, width: 300 * u, height: 300 * u)
        let clock = CGRect(x: 0, y: 0, width: 44 * s + 440 * s, height: 44 * s + 175 * s)
        let panel = size.width - 44 * s - 360 * s
        return CGRect(origin: .zero, size: size).contains(bench) && !bench.intersects(clock) && bench.maxX < panel
    }

    /// Holds each finish that is not celebrated yet until its bench is in clear view for all of the celebration.
    static func hold(_ changes: inout WorkshopChanges, shop: Workshop, at time: Double, size: CGSize) {
        guard size.width > 0 else { return }
        for name in changes.unsung(at: time) {
            changes.hold(name, at: time) { trial, moment in
                FlyingScene(shop: shop, changes: trial, time: moment, size: size).inClearView(name)
            }
        }
    }

    /// Where each session's bench is in this frame, from left to right. `WorkshopChanges.note` takes it.
    var places: (String) -> Double? {
        let all = Dictionary(flights().compactMap { flight in flight.bench.map { ($0.name, Double(flight.at.x)) } }, uniquingKeysWith: { first, _ in first })
        return { all[$0] }
    }

    /// The row of hovering benches: from where to where it runs, clear of the panel.
    private func row(_ s: CGFloat) -> (left: Double, right: Double) {
        let left = 44 * s
        var right = size.width - 450 * s
        if right - left < 420 * s { right = size.width - 44 * s }
        return (Double(left), Double(right))
    }

    /// One bench on its way across. Its speed and its place in the line come from its own number,
    /// so it keeps them for as long as its session keeps its name. `lane`: its height, from 0 (top) to 1.
    /// A bench whose session waits on the owner leaves its path for the row of hovering benches.
    private func flight(_ bench: Workshop.Bench?, seed: Int, depth: Double, lane: Double, base: CGFloat, s: CGFloat) -> Flight {
        let move = bench.map { changes[$0.name] ?? WorkshopChanges.Session($0, at: time) }
        // While its celebration waits for room, the robot works on as before.
        var bench = bench
        if let move { bench?.mood = move.mood(at: time) }
        let u = Double(base) * depth
        let pad = 190 * u
        let span = Double(size.width) + 2 * pad
        // A near bench is faster, as it would look from a window.
        let speed = (44 + 36 * part(seed, 0.37)) * Double(s) * depth
        let row = row(s)
        let mood = bench?.mood

        /// How far along its path the bench is when its own clock shows `clock`.
        func along(_ anchor: WorkshopChanges.Anchor, _ clock: Double) -> Double {
            switch anchor {
            case .own:
                return clock * speed + part(seed, 0.4142) * span
            case .row(let before, let left, let slot, let amount, let then):
                // It flew on from the row: its path starts where it was then.
                let was = braking(before, from: left, to: then)
                return was + (row.left + (row.right - row.left) * slot - was) * amount + pad + (clock - then) * speed
            }
        }
        /// Where a bench that left its path at the clock `left` is on the screen at `clock`. It never goes
        /// round to the other side of the screen while it brakes.
        func braking(_ anchor: WorkshopChanges.Anchor, from left: Double, to clock: Double) -> Double {
            wrap(along(anchor, left), span) - pad + (clock - left) * speed
        }
        let flown = move?.flown(at: time) ?? time
        var x = wrap(along(move?.anchor ?? .own, flown), span) - pad
        if let move, mood == .blocked { x = braking(move.anchor, from: move.left, to: flown) }

        let asleep = mood == .stalled
        var y = Double(size.height) * (0.22 + 0.58 * lane) + Double(16 * s) * depth * sin(time * (asleep ? 0.5 : 0.9) + Double(seed))
        // A sleeping robot's bench hangs low on one side, and its jets cough.
        var tilt = asleep ? 0.15 + 0.04 * sin(time * 0.6 + Double(seed)) : 0.05 * sin(time * 0.7 + Double(seed) * 1.3)
        let cough = sin((time + Double(seed)) * 9) > 0.2 ? 0.30 : 0.04
        var thrust = asleep ? cough : mood == .done || mood == nil ? 0.35 : mood == .busy ? 1 : mood == .steady ? 0.75 : 0.5
        var flight = Flight(bench: bench, seed: seed, at: .zero, u: CGFloat(u), tilt: 0, thrust: 0, smoke: 1, order: depth)
        guard let bench, let move else {
            flight.at = CGPoint(x: x, y: y)
            flight.tilt = tilt
            flight.thrust = thrust
            return flight
        }

        var long = u
        let hover = move.hover.value(at: time), pull = move.pull.value(at: time)
        if hover > 0 || pull > 0 {
            // The ones that wait on the owner hover side by side.
            let wide = (row.right - row.left) / max(1, changes.row.value(at: time))
            let place = row.left + (row.right - row.left) * move.slot.value(at: time)
            x += (place - x) * pull
            y += (Double(size.height) * 0.60 + Double(7 * s) * sin(time * 1.1 + Double(seed % 7) * 1.9) - y) * hover
            long += (min(1.35 * Double(s), wide / 240) - long) * hover
            tilt *= 1 - hover
            thrust += (0.55 - thrust) * hover
            flight.smoke = 1 - hover
            flight.order = 3 + move.slot.to
            if bench.mood == .blocked {
                // It brakes: its front comes up, and its jets work hard.
                let p = move.pull.progress(at: time)
                tilt -= 0.36 * sin(p * .pi) * (1 - p)
                thrust += (1 - thrust) * sin(p * .pi)
            } else {
                // It flies on: its front goes down a little.
                let p = move.hover.progress(at: time)
                tilt += 0.10 * sin(p * .pi)
                thrust += (1 - thrust) * sin(p * .pi)
            }
        }
        if let party = move.celebrating(at: time) {
            // Its robot celebrates: the bench comes a little forward. A bench that hovers stays in front of it.
            long *= 1 + 0.25 * ease(party / 0.6) * (1 - ease((party - 3.4) / 1.1))
            flight.order = max(flight.order, 2 + depth)
            flight.act.party = party
        }
        flight.at = CGPoint(x: x, y: y)
        flight.u = CGFloat(long)
        flight.tilt = tilt
        flight.thrust = thrust
        flight.act.ask = move.ask.value(at: time)
        flight.act.work = move.work.value(at: time)
        flight.act.built = move.built(at: time)
        flight.act.before = move.before
        return flight
    }

    /// A length on a path that goes round: from 0 up to `span`.
    private func wrap(_ value: Double, _ span: Double) -> Double {
        let rest = value.truncatingRemainder(dividingBy: span)
        return rest < 0 ? rest + span : rest
    }

    /// Draws a bench with its middle at its place, and its name under it.
    private func place(_ flight: Flight, in context: GraphicsContext, art: BenchArt) {
        let at = flight.at, u = flight.u
        context.drawLayer { c in
            var c = c
            c.translateBy(x: at.x, y: at.y)
            c.rotate(by: .radians(flight.tilt))
            // The bench's own units start at its feet. Its middle is 60 up.
            c.translateBy(x: 0, y: 60 * u)
            c.scaleBy(x: u, y: u)
            art.parts(flight.bench, seed: flight.seed, in: c, thrust: flight.thrust, act: flight.act)
        }
        if let bench = flight.bench, !bench.label.isEmpty {
            let font = max(12, min(20, 15 * u))
            context.draw(Text(bench.label).font(.system(size: font, weight: .semibold))
                            .foregroundColor(bench.mood == .blocked ? art.red : Ink.secondary),
                         at: CGPoint(x: at.x, y: at.y + 104 * u + font * 0.5), anchor: .center)
        }
    }

    // MARK: The sky

    private func sky(in context: GraphicsContext, art: BenchArt, s: CGFloat) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [art.ink(0.020, 0.030, 0.085), art.ink(0.070, 0.075, 0.190), art.ink(0.150, 0.115, 0.250)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // The stars pass slowly, the other way.
        for star in 0..<90 {
            let turn = Double(star) * 0.6180339
            let span = Double(size.width) + 40
            let x = (turn.truncatingRemainder(dividingBy: 1) * span - time * (1.5 + Double(star % 3))).truncatingRemainder(dividingBy: span)
            let y = abs(sin(Double(star) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1) * Double(size.height) * 0.92
            let glow = 0.30 + 0.70 * abs(sin(time * 0.5 + Double(star) * 1.7))
            let r = (0.8 + Double(star % 4) * 0.45) * Double(s)
            context.fill(Path(ellipseIn: CGRect(x: (x < 0 ? x + span : x) - 20 - r, y: y - r, width: 2 * r, height: 2 * r)),
                         with: .color(art.ink(0.88, 0.92, 1, glow * 0.9)))
        }

        // The moon, top right, with a soft ring and three marks.
        let moon = CGPoint(x: size.width - 250 * s, y: 170 * s), radius = 62 * s
        for ring in 1...3 {
            let r = radius + CGFloat(ring) * 16 * s
            context.fill(Path(ellipseIn: CGRect(x: moon.x - r, y: moon.y - r, width: 2 * r, height: 2 * r)), with: .color(art.ink(0.90, 0.90, 1, 0.035)))
        }
        context.fill(Path(ellipseIn: CGRect(x: moon.x - radius, y: moon.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(art.ink(0.93, 0.91, 0.80)))
        for (dx, dy, r) in [(CGFloat(-20), CGFloat(-14), CGFloat(13)), (18, 8, 9), (-6, 26, 7)] {
            context.fill(Path(ellipseIn: CGRect(x: moon.x + (dx - r) * s, y: moon.y + (dy - r) * s, width: 2 * r * s, height: 2 * r * s)),
                         with: .color(art.ink(0.80, 0.78, 0.68)))
        }

        // A shooting star, now and then.
        let fall = (time / 19).truncatingRemainder(dividingBy: 1)
        if fall < 0.035 {
            let p = fall / 0.035
            let from = CGPoint(x: size.width * (0.30 + 0.25 * CGFloat(Int(time / 19) % 3)) + CGFloat(p) * 260 * s, y: 90 * s + CGFloat(p) * 120 * s)
            var trail = Path()
            trail.move(to: from)
            trail.addLine(to: CGPoint(x: from.x - 70 * s, y: from.y - 32 * s))
            context.stroke(trail, with: .linearGradient(Gradient(colors: [art.ink(1, 1, 1, sin(p * .pi)), art.ink(1, 1, 1, 0)]),
                                                         startPoint: from, endPoint: CGPoint(x: from.x - 70 * s, y: from.y - 32 * s)),
                           style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round))
        }

        // The clouds pass the other way too, the low ones faster.
        for cloud in 0..<6 {
            let level = Double(cloud) / 5
            let wide = Double(230 + (cloud * 67) % 150) * Double(s)
            let span = Double(size.width) + 2 * wide
            let start = (Double(cloud) * 0.37).truncatingRemainder(dividingBy: 1) * span
            var x = (start - time * (5 + 11 * level) * Double(s)).truncatingRemainder(dividingBy: span)
            if x < 0 { x += span }
            let y = Double(size.height) * (0.30 + 0.62 * level)
            self.cloud(in: context, at: CGPoint(x: x - wide, y: y), wide: wide,
                       color: art.ink(0.13 + 0.05 * level, 0.14 + 0.04 * level, 0.28 + 0.06 * level, 0.55 + 0.25 * level))
        }
    }

    /// A cloud: a flat base with three humps on it.
    private func cloud(in context: GraphicsContext, at origin: CGPoint, wide: Double, color: Color) {
        let high = wide * 0.16
        var shape = Path(roundedRect: CGRect(x: origin.x, y: origin.y, width: wide, height: high), cornerRadius: high / 2)
        for (where_, size) in [(0.18, 0.30), (0.42, 0.42), (0.68, 0.28)] {
            let r = wide * size / 2
            shape.addEllipse(in: CGRect(x: origin.x + wide * where_ - r * 0.2, y: origin.y + high * 0.55 - r, width: 2 * r, height: 2 * r * 0.8))
        }
        context.fill(shape, with: .color(color))
    }
}
