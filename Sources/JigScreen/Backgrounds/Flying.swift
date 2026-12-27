import JigScreenCore
import SwiftUI

/// The flying workbenches: a flock of woodworking benches crosses a night sky, each on two small jets.
/// A robot works at a bench for each session. It planes, saws or uses a mallet while the session
/// works, sleeps when the session stalls, and waves when the session waits on the owner.
/// A done session's bench carries a finished birdhouse. The other benches fly with nobody at them.
struct FlyingBackground: SaverBackground {
    var kind: BackgroundKind { .flying }
    var needsBacking: Bool { true }
    // A bench that flies behind the panel would show through its words.
    var backing: Double { 0.94 }
    func view(screenIndex: Int, muted: Bool) -> AnyView { AnyView(FlyingView(muted: muted)) }
}

struct FlyingView: View {
    let muted: Bool
    @EnvironmentObject private var store: StatusStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A picture drawn for the docs stops the moves at this second, so two runs draw the same picture.
    static var frozenAt: Double?

    var body: some View {
        // The cast changes once a second at most. The moves are drawn 30 times a second.
        TimelineView(.periodic(from: .now, by: 1)) { slow in
            let shop = store.status.map { Workshop(Board($0, now: slow.date), now: slow.date) } ?? .empty
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || FlyingView.frozenAt != nil)) { fast in
                // The owner asked macOS to reduce motion: one still picture.
                let time = FlyingView.frozenAt ?? (reduceMotion ? 12.5 : fast.date.timeIntervalSinceReferenceDate)
                Canvas { context, size in
                    FlyingScene(shop: shop, muted: muted, time: time, size: size).draw(in: context)
                }
            }
        }
    }
}

/// One frame of the flying workbenches.
///
/// A bench flies from left to right at its own height and speed, and its robot works on the way.
/// A bench whose session waits on the owner stops in the middle and hovers there, in front of the others.
/// The sky always has a flock in it: benches with nobody at them fill it up to `FlyingScene.flock`.
/// The benches pass behind the clock and the panel (`FlyingBackground.backing`).
/// Every place comes from `time` and the bench's own number, so a frame can be drawn again.
struct FlyingScene {
    let shop: Workshop
    /// Something waits on the owner: the sky turns gray, and red is the one color left.
    let muted: Bool
    let time: Double
    let size: CGSize

    /// The fewest benches in the sky. A session's bench has a robot. The rest have nobody at them.
    static let flock = 10

    private var art: BenchArt { BenchArt(muted: muted, time: time) }

    /// A number from 0 to 1 that a bench keeps: its own share of `turn`.
    private func part(_ seed: Int, _ turn: Double) -> Double {
        (Double(seed) * turn).truncatingRemainder(dividingBy: 1)
    }

    func draw(in context: GraphicsContext) {
        let art = art
        let s = min(1.6, max(0.85, size.height / 980))
        sky(in: context, art: art, s: s)

        let waiting = shop.benches.filter { $0.mood == .blocked }
        let flying = shop.benches.filter { $0.mood != .blocked }
        let count = shop.benches.count
        let base = s * (count <= 4 ? 1.2 : count <= 8 ? 1.0 : 0.85)

        // The far benches first, so a near one passes in front.
        // Each bench has a height of its own, so two benches never fly as one for long. The order is by
        // the benches' own numbers, so a bench changes height only when a session comes or goes.
        let order = flying.sorted { (part($0.seed, 0.754877), $0.id) < (part($1.seed, 0.754877), $1.id) }
        var flights = order.enumerated().map { index, bench -> (bench: Workshop.Bench?, seed: Int, depth: Double, lane: Double) in
            (bench, bench.seed, 0.74 + 0.38 * part(bench.seed, 0.6180339), (Double(index) + 0.5) / Double(order.count))
        }
        // The rest of the flock: benches with nobody at them, most of them farther off than a session's bench.
        for extra in 0..<max(0, FlyingScene.flock - count) {
            let seed = 7001 + extra * 613
            flights.append((nil, seed, 0.42 + 0.40 * part(seed, 0.6180339), (Double(extra) * 0.6180339 + 0.12).truncatingRemainder(dividingBy: 1)))
        }
        flights.sort { $0.depth < $1.depth }
        for flight in flights {
            fly(flight.bench, seed: flight.seed, depth: flight.depth, lane: flight.lane, base: base, s: s, in: context, art: art)
        }

        // The ones that wait on the owner hover side by side, clear of the panel.
        let left = 44 * s
        var right = size.width - 450 * s
        if right - left < 420 * s { right = size.width - 44 * s }
        let slot = (right - left) / CGFloat(max(1, waiting.count))
        let u = min(1.35 * s, slot / 240)
        for (index, bench) in waiting.enumerated() {
            let bob = 7 * s * sin(time * 1.1 + Double(index) * 1.9)
            let at = CGPoint(x: left + slot * (CGFloat(index) + 0.5), y: size.height * 0.60 + bob)
            place(bench, seed: bench.seed, at: at, u: u, tilt: 0, thrust: 0.55, in: context, art: art)
        }

        if shop.hidden > 0 {
            context.draw(Text("+\(shop.hidden) more").font(.system(size: 14 * s, weight: .medium)).foregroundColor(Ink.label),
                         at: CGPoint(x: 44 * s, y: size.height - 62 * s), anchor: .leading)
        }
    }

    /// One bench on its way across. Its speed and its place in the line come from its own number,
    /// so it keeps them for as long as its session keeps its name. `lane`: its height, from 0 (top) to 1.
    private func fly(_ bench: Workshop.Bench?, seed: Int, depth: Double, lane: Double, base: CGFloat, s: CGFloat,
                     in context: GraphicsContext, art: BenchArt) {
        let u = base * CGFloat(depth)
        let pad = 190 * u
        let span = size.width + 2 * pad
        // A near bench is faster, as it would look from a window.
        let speed = (44 + 36 * part(seed, 0.37)) * Double(s) * depth
        let x = CGFloat((time * speed + part(seed, 0.4142) * Double(span)).truncatingRemainder(dividingBy: Double(span))) - pad
        let mood = bench?.mood
        let asleep = mood == .stalled
        let lane = size.height * CGFloat(0.22 + 0.58 * lane)
        let bob = CGFloat(Double(16 * s) * depth * sin(time * (asleep ? 0.5 : 0.9) + Double(seed)))
        // A sleeping robot's bench hangs low on one side, and its jets cough.
        let tilt = asleep ? 0.15 + 0.04 * sin(time * 0.6 + Double(seed)) : 0.05 * sin(time * 0.7 + Double(seed) * 1.3)
        let cough = sin((time + Double(seed)) * 9) > 0.2 ? 0.30 : 0.04
        let thrust = asleep ? cough : mood == .done || mood == nil ? 0.35 : mood == .busy ? 1 : mood == .steady ? 0.75 : 0.5

        // Its smoke stays behind it, to the left.
        for n in 0..<5 {
            let q = (time * 0.8 + Double(n) / 5 + Double(seed)).truncatingRemainder(dividingBy: 1)
            let r = (5 + 9 * q) * Double(u)
            let puff = CGPoint(x: Double(x) - (78 + 95 * q) * Double(u), y: Double(lane + bob) + (64 + 16 * q) * Double(u))
            context.fill(Path(ellipseIn: CGRect(x: puff.x - r, y: puff.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(art.ink(0.75, 0.78, 0.88, 0.16 * (1 - q) * thrust)))
        }
        place(bench, seed: seed, at: CGPoint(x: x, y: lane + bob), u: u, tilt: tilt, thrust: thrust, in: context, art: art)
    }

    /// Draws a bench with its middle at `at`, and its name under it.
    private func place(_ bench: Workshop.Bench?, seed: Int, at: CGPoint, u: CGFloat, tilt: Double, thrust: Double,
                       in context: GraphicsContext, art: BenchArt) {
        context.drawLayer { c in
            var c = c
            c.translateBy(x: at.x, y: at.y)
            c.rotate(by: .radians(tilt))
            // The bench's own units start at its feet. Its middle is 60 up.
            c.translateBy(x: 0, y: 60 * u)
            c.scaleBy(x: u, y: u)
            art.parts(bench, seed: seed, in: c, thrust: thrust)
        }
        if let bench, !bench.label.isEmpty {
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
