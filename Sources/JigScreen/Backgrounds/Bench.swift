import JigScreenCore
import SwiftUI

/// The woodworking bench of the flying workbenches, and the robot that works at it. Drawn by code.
///
/// The bench is a joiner's bench: a thick top with holes for bench dogs, a vise on its front and one
/// on its end, and stout legs on sled feet. It flies on a small jet under each foot.
/// Every move comes from `time` and from what the bench is in the middle of, so a frame can be drawn again.
struct BenchArt {
    /// How gray the picture is, from 0 to 1. While a session waits on the owner every color is gray,
    /// and red is the one color left.
    let gray: Double
    let time: Double

    /// What a bench's robot is in the middle of. It comes from `WorkshopChanges`.
    struct Act {
        /// How far out the "?" bubble is, from 0 to 1. The robot's hand goes up with it.
        var ask = 0.0
        /// How much the robot works, from 0 (its hand rests) to 1.
        var work = 1.0
        /// The seconds since the session finished, while its robot celebrates. Nil: no celebration.
        var party: Double? = nil
        /// How far the birdhouse is built, from 0 to 1.
        var built = 0.0
        /// The session's mood before this one. A robot that stops puts its work down at that mood's pace.
        var before: Workshop.Mood? = nil
    }

    // MARK: Colors

    /// A color of the picture. It turns gray while a session waits on the owner.
    func ink(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        guard gray > 0 else { return Color(red: r, green: g, blue: b, opacity: a) }
        let mid = 0.30 * r + 0.59 * g + 0.11 * b
        return Color(red: r + (mid - r) * gray, green: g + (mid - g) * gray, blue: b + (mid - b) * gray, opacity: a)
    }

    var red: Color { Ink.blocked }
    var blue: Color { ink(0.42, 0.72, 1.0) }
    var green: Color { ink(0.36, 0.86, 0.52) }

    private var beech: Color { ink(0.82, 0.64, 0.40) }
    private var oak: Color { ink(0.55, 0.37, 0.21) }
    private var walnut: Color { ink(0.40, 0.25, 0.14) }
    private var steel: Color { ink(0.72, 0.75, 0.80) }

    // MARK: The bench

    /// The bench, its robot and its work, in the bench's own units: the top is 172 wide, and y runs up
    /// from the feet at 0. `bench` nil: a bench with nobody at it. `thrust`: how strong its jets are, 0 to 1.
    func parts(_ bench: Workshop.Bench?, seed: Int, in c: GraphicsContext, thrust: Double, act: Act = Act()) {
        // The bench's own clock: no two benches move as one.
        let own = time + Double(seed) * 0.37
        // A done session's robot went home. It is at the bench only while it celebrates.
        let worker = bench.flatMap { $0.mood != .done || act.party != nil ? $0 : nil }

        if let worker { robot(worker, in: c, time: own, act: act) }

        for x in [CGFloat(-63), 63] {
            // The bench flies to the right, so each flame leans back to the left.
            let flick = 0.72 + 0.28 * sin(own * 31 + Double(x))
            let long = CGFloat((8 + 26 * thrust) * flick)
            for (wide, part, color) in [(CGFloat(7), CGFloat(1), ink(1, 0.52, 0.14, 0.9)), (4, 0.55, ink(1, 0.90, 0.55))] {
                var flame = Path()
                flame.move(to: CGPoint(x: x - wide, y: 4))
                flame.addLine(to: CGPoint(x: x + wide, y: 4))
                flame.addQuadCurve(to: CGPoint(x: x - 5 * part, y: 4 + long * part), control: CGPoint(x: x + wide * 0.6, y: 4 + long * part * 0.6))
                flame.closeSubpath()
                c.fill(flame, with: .color(color))
            }
            c.fill(Path(roundedRect: CGRect(x: x - 9, y: -1, width: 18, height: 7), cornerRadius: 2), with: .color(ink(0.30, 0.32, 0.37)))
        }

        // The base: two stout legs on sled feet, a rail, and boards kept on it.
        for x in [CGFloat(-70), 56] {
            c.fill(Path(CGRect(x: x, y: -52, width: 14, height: 50)), with: .color(oak))
            c.fill(Path(roundedRect: CGRect(x: x - 8, y: -8, width: 30, height: 8), cornerRadius: 2), with: .color(walnut))
        }
        c.fill(Path(CGRect(x: -56, y: -27, width: 112, height: 8)), with: .color(walnut))
        c.fill(Path(CGRect(x: -6, y: -33, width: 52, height: 6)), with: .color(beech))
        c.fill(Path(CGRect(x: 2, y: -38, width: 36, height: 5)), with: .color(ink(0.72, 0.54, 0.32)))

        // The top: a thick slab, with a row of square holes for the bench dogs.
        c.fill(Path(roundedRect: CGRect(x: -86, y: -66, width: 172, height: 17), cornerRadius: 2), with: .color(beech))
        c.fill(Path(CGRect(x: -86, y: -53, width: 172, height: 4)), with: .color(ink(0.66, 0.49, 0.29)))
        for x in stride(from: CGFloat(-44), through: 76, by: 20) {
            c.fill(Path(CGRect(x: x - 2.5, y: -62, width: 5, height: 5)), with: .color(ink(0.26, 0.17, 0.10)))
        }
        // The vise on the front: a wooden jaw, a screw and its handle.
        c.fill(Path(roundedRect: CGRect(x: -84, y: -64, width: 27, height: 36), cornerRadius: 2.5), with: .color(oak))
        c.fill(Path(ellipseIn: CGRect(x: -75, y: -49, width: 9, height: 9)), with: .color(steel))
        handle(in: c, from: CGPoint(x: -80, y: -35), to: CGPoint(x: -61, y: -54))
        // The vise on the end: a block, its screw, and a handle that stands out to the right.
        c.fill(Path(roundedRect: CGRect(x: 86, y: -66, width: 12, height: 17), cornerRadius: 2), with: .color(oak))
        c.fill(Path(CGRect(x: 98, y: -59.5, width: 11, height: 3.5)), with: .color(steel))
        handle(in: c, from: CGPoint(x: 109, y: -71), to: CGPoint(x: 109, y: -45))

        // The piece in work: a board, and two shavings beside it. A session that finishes puts it away.
        let board = bench?.mood == .done ? 1 - min(1, (act.party ?? 1) / WorkshopChanges.lifts) : 1
        if board > 0 {
            c.fill(Path(roundedRect: CGRect(x: -38, y: -72, width: 70, height: 6), cornerRadius: 1), with: .color(ink(0.90, 0.74, 0.50, board)))
            shaving(in: c, at: CGPoint(x: -50, y: -69.5), radius: 3.4, turn: 0.4, alpha: board)
            shaving(in: c, at: CGPoint(x: -58, y: -68.6), radius: 2.5, turn: 2.2, alpha: board)
        }
        if let bench {
            // A session's birdhouse stands where the spare plane was.
            if bench.craft == .plane, board > 0 { plane(in: c, at: planeAt(bench, time: own, act: act), y: -72, alpha: board) }
            piece(bench, in: c, time: own, act: act)
        } else {
            // A bench with nobody at it keeps a spare plane on its top.
            plane(in: c, at: 60)
        }

        if let worker { tool(worker, in: c, time: own, act: act) }
    }

    /// A vise handle: a steel rod with a knob on each end.
    private func handle(in c: GraphicsContext, from: CGPoint, to: CGPoint) {
        var rod = Path()
        rod.move(to: from); rod.addLine(to: to)
        c.stroke(rod, with: .color(steel), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        for end in [from, to] {
            c.fill(Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)), with: .color(steel))
        }
    }

    /// A hand plane with its middle at x, on the board or on the bench top: a wooden body, a steel sole,
    /// the iron, a handle at the back and a knob at the front.
    private func plane(in c: GraphicsContext, at x: CGFloat, y: CGFloat = -66, alpha: Double = 1) {
        var c = c
        c.opacity = alpha
        c.fill(Path(roundedRect: CGRect(x: x - 17, y: y - 11, width: 34, height: 9), cornerRadius: 2.5), with: .color(walnut))
        c.fill(Path(CGRect(x: x - 17, y: y - 2.5, width: 34, height: 2.5)), with: .color(steel))
        var iron = Path()
        iron.move(to: CGPoint(x: x + 1, y: y - 10)); iron.addLine(to: CGPoint(x: x - 4, y: y - 21))
        c.stroke(iron, with: .color(steel), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        var tote = Path()
        tote.move(to: CGPoint(x: x - 15, y: y - 10)); tote.addLine(to: CGPoint(x: x - 13, y: y - 22))
        tote.addLine(to: CGPoint(x: x - 7, y: y - 22)); tote.addLine(to: CGPoint(x: x - 8, y: y - 10))
        tote.closeSubpath()
        c.fill(tote, with: .color(oak))
        c.fill(Path(ellipseIn: CGRect(x: x + 9, y: y - 18, width: 8, height: 8)), with: .color(oak))
    }

    /// A curl of wood, as a plane leaves it.
    private func shaving(in c: GraphicsContext, at: CGPoint, radius: CGFloat, turn: Double, alpha: Double) {
        var curl = Path()
        curl.addArc(center: at, radius: radius, startAngle: .radians(turn), endAngle: .radians(turn + 4.9), clockwise: false)
        c.stroke(curl, with: .color(ink(0.95, 0.82, 0.58, alpha)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
    }

    // MARK: The birdhouse

    /// Where a birdhouse stands while its session works (the right end of the bench), where the robot
    /// holds it over its head, and where a finished one stands.
    private static let built = CGPoint(x: 69, y: -66), lifted = CGPoint(x: -34, y: -178), set = CGPoint(x: -11, y: -66)

    /// The session's birdhouse. It grows while the session works: a floor, then walls, then the hole.
    /// It gets its roof when the session is done, and not before: the roof means done, and nothing else does.
    private func piece(_ bench: Workshop.Bench, in c: GraphicsContext, time: Double, act: Act) {
        guard bench.mood == .done else {
            // The walls are full at 0.95 (near 60 tool calls). Then the hole is cut.
            birdhouse(in: c, at: BenchArt.built, scale: 0.85, walls: min(1, act.built / 0.95), hole: min(1, max(0, (act.built - 0.95) / 0.03)))
            return
        }
        let bob = 2 * sin(time * 1.3)
        guard let party = act.party else {
            birdhouse(in: c, at: BenchArt.set, scale: 1, roof: 0, check: 1, bob: bob)
            return
        }
        // Shavings fly when the robot lifts it.
        let since = party - WorkshopChanges.lifts
        if since > 0, since < 1.45 {
            for n in 0..<10 {
                let angle = -Double.pi * (0.10 + 0.80 * Double(n) / 9), speed = 62 + 24 * Double((n * 7) % 5)
                shaving(in: c, at: CGPoint(x: 18 + speed * since * cos(angle), y: -78 + speed * since * sin(angle) + 80 * since * since),
                        radius: 3 + CGFloat(n % 3), turn: 5 * since + Double(n), alpha: 1 - since / 1.45)
            }
        }
        let (at, scale) = carried(party)
        // The roof drops on it, and comes to rest with a small bounce.
        let fall = min(1, party / 0.38)
        let roof = party < 0.38 ? -58 * (1 - fall * fall) : party < WorkshopChanges.lifts ? -3 * sin((party - 0.38) / 0.07 * .pi) : 0
        birdhouse(in: c, at: at, scale: scale, roof: roof, roofAlpha: min(1, fall * 3), check: pop(min(1, max(0, since / 0.3))),
                  bob: bob * min(1, max(0, since)))
    }

    /// Where a finished session's birdhouse is, `party` seconds into the celebration, and how big.
    private func carried(_ party: Double) -> (CGPoint, CGFloat) {
        func between(_ a: CGPoint, _ b: CGPoint, _ p: Double, arc: Double) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p - arc * sin(p * .pi))
        }
        let up = ease(min(1, max(0, (party - WorkshopChanges.lifts) / 0.5)))
        let down = ease(min(1, max(0, (party - WorkshopChanges.setsDown) / 0.6)))
        if down > 0 { return (between(BenchArt.lifted, BenchArt.set, down, arc: 10), 1) }
        // The robot shakes it a little over its head.
        let shake = 3 * sin((party - 0.95) * 6) * (up < 1 ? 0 : 1 - ease(min(1, max(0, (party - 2.2) / 0.3))))
        let at = between(BenchArt.built, BenchArt.lifted, up, arc: 20)
        return (CGPoint(x: at.x, y: at.y + shake), 0.85 + 0.15 * up)
    }

    /// Something that pops in: from 0 to 1, a little past 1 on the way.
    private func pop(_ p: Double) -> Double { 1 + 3.7 * pow(p - 1, 3) + 2.7 * pow(p - 1, 2) }

    /// A birdhouse with the middle of its floor at `at`. `walls` and `hole`: how far each is built, from 0 to 1.
    /// `roof`: how far over its place the roof is. Nil: no roof yet. `check`: the size of the green mark of a
    /// done session over it. 0: no mark.
    private func birdhouse(in c: GraphicsContext, at: CGPoint, scale: CGFloat, walls: Double = 1, hole: Double = 1,
                           roof: Double? = nil, roofAlpha: Double = 1, check: Double = 0, bob: Double = 0) {
        var c = c
        c.translateBy(x: at.x, y: at.y)
        c.scaleBy(x: scale, y: scale)
        let high = 31 * walls
        if high > 0 {
            c.fill(Path(CGRect(x: -18, y: -3 - high, width: 36, height: high)), with: .color(ink(0.88, 0.71, 0.46)))
            // The walls are boards, one on the other.
            var joints = Path()
            for y in stride(from: -11.0, to: -3 - high + 1, by: -8) {
                joints.move(to: CGPoint(x: -18, y: y)); joints.addLine(to: CGPoint(x: 18, y: y))
            }
            c.stroke(joints, with: .color(ink(0.72, 0.56, 0.34)), lineWidth: 0.8)
            // With no roof on it, the box is open: its far wall shows over the edge.
            if roof == nil { c.fill(Path(CGRect(x: -16, y: -5 - high, width: 32, height: 2)), with: .color(ink(0.60, 0.45, 0.27))) }
        }
        c.fill(Path(roundedRect: CGRect(x: -21, y: -3, width: 42, height: 3), cornerRadius: 1), with: .color(oak))
        if hole > 0 {
            let r = 6 * hole
            c.fill(Path(ellipseIn: CGRect(x: -r, y: -21 - r, width: 2 * r, height: 2 * r)), with: .color(ink(0.20, 0.13, 0.08)))
            if hole > 0.5 { c.fill(Path(roundedRect: CGRect(x: -1.5, y: -11, width: 3, height: 3), cornerRadius: 1.5), with: .color(walnut)) }
        }
        if let roof {
            var top = Path()
            top.move(to: CGPoint(x: -25, y: -33 + roof)); top.addLine(to: CGPoint(x: 0, y: -56 + roof)); top.addLine(to: CGPoint(x: 25, y: -33 + roof))
            top.closeSubpath()
            c.fill(top, with: .color(ink(0.62, 0.30, 0.22, roofAlpha)))
        }
        if check > 0 {
            c.translateBy(x: 0, y: -72 + bob)
            c.scaleBy(x: check, y: check)
            c.fill(Path(ellipseIn: CGRect(x: -12, y: -12, width: 24, height: 24)), with: .color(green))
            var tick = Path()
            tick.move(to: CGPoint(x: -6, y: 0)); tick.addLine(to: CGPoint(x: -1.5, y: 5)); tick.addLine(to: CGPoint(x: 6, y: -5))
            c.stroke(tick, with: .color(Color.black.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: The robot

    /// How many times a second the robot's work repeats.
    private func pace(_ mood: Workshop.Mood) -> Double { mood == .busy ? 1.25 : mood == .steady ? 0.8 : 0.4 }

    /// How far the plane is along the board, from 0 to 1: a slow push, and a quick way back.
    private func push(_ p: Double) -> Double { p < 0.65 ? ease(p / 0.65) : 1 - ease((p - 0.65) / 0.35) }

    /// The mood whose work the robot's hand does: its own, or the one it just left as it puts its work down.
    private func craftMood(_ bench: Workshop.Bench, _ act: Act) -> Workshop.Mood {
        func works(_ mood: Workshop.Mood?) -> Bool { mood == .busy || mood == .steady || mood == .quiet }
        return works(bench.mood) ? bench.mood : works(act.before) ? act.before! : .steady
    }

    /// How far the robot's work is through one stroke, from 0 to 1.
    private func stroke(_ bench: Workshop.Bench, time: Double, act: Act) -> Double {
        (time * pace(craftMood(bench, act))).truncatingRemainder(dividingBy: 1)
    }

    /// The middle of a session's plane. It stays on the board when the robot lets go of it.
    private func planeAt(_ bench: Workshop.Bench, time: Double, act: Act) -> CGFloat {
        -17 + 34 * push(stroke(bench, time: time, act: act)) * act.work
    }

    private static let rest = CGPoint(x: -6, y: -74)

    /// Where the robot's near hand is, and how far the mallet is lifted (0 to 1).
    private func hand(_ bench: Workshop.Bench, time: Double, act: Act) -> (point: CGPoint, lift: Double) {
        var at = BenchArt.rest, lift = 0.0
        if act.work > 0 {
            let p = stroke(bench, time: time, act: act)
            var busy = at
            switch bench.craft {
            case .hammer:
                // A slow lift, a fast blow, a short rest.
                lift = (p < 0.6 ? ease(p / 0.6) : p < 0.72 ? 1 - pow((p - 0.6) / 0.12, 2) : 0) * act.work
                busy = CGPoint(x: -4 - 6 * lift, y: -84 - 34 * lift)
            case .saw:
                let along = 11 * sin(p * 2 * .pi)
                busy = CGPoint(x: -8 + along * 0.91, y: -96 + along * 0.42)
            case .plane:
                busy = CGPoint(x: -26 + 34 * push(p), y: -89)
            }
            at = mix(at, busy, act.work)
        }
        // A robot that waits on the owner waves over its head.
        if act.ask > 0 { at = mix(at, CGPoint(x: 0 + 7 * sin(time * 7), y: -150 + 2 * cos(time * 7)), min(1, act.ask)) }
        if let party = act.party { at = held(party, from: at, side: 1) }
        return (at, lift)
    }

    /// Where a hand of a celebrating robot is: it reaches for the birdhouse, holds it, and lets go of it.
    /// `side`: 1 for the near hand, -1 for the far one.
    private func held(_ party: Double, from rest: CGPoint, side: CGFloat) -> CGPoint {
        let (at, scale) = carried(party)
        let grip = CGPoint(x: at.x + side * 20 * scale, y: at.y - 2)
        // After it sets the birdhouse down, it throws its hands up.
        let free = ease(min(1, max(0, (party - 3.1) / 0.25)))
        if free > 0 { return mix(grip, CGPoint(x: -34 + side * 34, y: -152), free) }
        return mix(rest, grip, ease(min(1, max(0, (party - 0.2) / 0.25))))
    }

    /// A celebrating robot jets up and away at the end: how far it is from its place, how far it leans, and how much of it shows.
    private func away(_ act: Act) -> (by: CGSize, lean: Double, alpha: Double) {
        guard let party = act.party, party > WorkshopChanges.leaves else { return (.zero, 0, 1) }
        let q = min(1, (party - WorkshopChanges.leaves) / (WorkshopChanges.celebration - WorkshopChanges.leaves))
        return (CGSize(width: 170 * q * q, height: -1500 * q * q), 0.14 * q, 1 - ease(max(0, (q - 0.7) / 0.3)))
    }

    private func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    private func mix(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)
    }

    /// The robot, behind the bench: legs, a body, a head with two eyes, and a light on its antenna.
    /// The light is the session's light: blue at work, red when it waits on the owner or stalls, green when it is done.
    private func robot(_ bench: Workshop.Bench, in c: GraphicsContext, time: Double, act: Act) {
        let blocked = bench.mood == .blocked, asleep = bench.mood == .stalled
        let happy = (act.party ?? 0) >= WorkshopChanges.lifts
        let shell = ink(0.78, 0.81, 0.87), dark = ink(0.36, 0.39, 0.45)
        var c = c
        let gone = away(act)
        if gone.by != .zero {
            c.translateBy(x: gone.by.width, y: gone.by.height)
            c.rotate(by: .radians(gone.lean))
            c.opacity = gone.alpha
            // It leaves on a jet under each foot.
            for x in [CGFloat(-41), -25] {
                let long = 34 + 12 * sin(time * 31 + Double(x))
                for (wide, part, color) in [(CGFloat(6), CGFloat(1), ink(1, 0.52, 0.14, 0.9)), (3.5, 0.55, ink(1, 0.90, 0.55))] {
                    var flame = Path()
                    flame.move(to: CGPoint(x: x - wide, y: 0)); flame.addLine(to: CGPoint(x: x + wide, y: 0))
                    flame.addLine(to: CGPoint(x: x, y: long * part))
                    flame.closeSubpath()
                    c.fill(flame, with: .color(color))
                }
            }
        }
        c.fill(Path(CGRect(x: -45, y: -48, width: 8, height: 48)), with: .color(dark))
        c.fill(Path(CGRect(x: -29, y: -48, width: 8, height: 48)), with: .color(dark))
        c.fill(Path(roundedRect: CGRect(x: -54, y: -108, width: 40, height: 62), cornerRadius: 9), with: .color(ink(0.56, 0.60, 0.67)))
        // The far arm rests on the bench. A celebrating robot holds the birdhouse with it.
        var rest = Path()
        rest.move(to: CGPoint(x: -50, y: -98)); rest.addLine(to: act.party.map { held($0, from: CGPoint(x: -58, y: -72), side: -1) } ?? CGPoint(x: -58, y: -72))
        c.stroke(rest, with: .color(dark), style: StrokeStyle(lineWidth: 7, lineCap: .round))

        // The head. A sleeping robot lets it hang; a working one nods with its work.
        var head = c
        let nod = asleep ? 0.20 : blocked ? 0.05 * sin(time * 2) : 0.03 * sin(time * 2.3)
        head.translateBy(x: -34, y: -110)
        head.rotate(by: .radians(nod))
        head.translateBy(x: 34, y: 110)
        var stem = Path()
        stem.move(to: CGPoint(x: -34, y: -150)); stem.addLine(to: CGPoint(x: -34, y: -161))
        head.stroke(stem, with: .color(dark), lineWidth: 3)
        let pulse = 0.55 + 0.45 * sin(time * (blocked ? 6 : bench.mood == .busy ? 5 : 2.4))
        let light = blocked || asleep ? red : act.party != nil ? green : blue
        let glow = asleep ? 0.35 : pulse
        head.fill(Path(ellipseIn: CGRect(x: -45, y: -177, width: 22, height: 22)), with: .color(light.opacity(0.22 * glow)))
        head.fill(Path(ellipseIn: CGRect(x: -39.5, y: -171, width: 11, height: 11)), with: .color(light.opacity(0.45 + 0.55 * glow)))
        head.fill(Path(roundedRect: CGRect(x: -63, y: -136, width: 6, height: 12), cornerRadius: 2), with: .color(dark))
        head.fill(Path(roundedRect: CGRect(x: -11, y: -136, width: 6, height: 12), cornerRadius: 2), with: .color(dark))
        head.fill(Path(roundedRect: CGRect(x: -58, y: -150, width: 48, height: 40), cornerRadius: 12), with: .color(shell))
        head.fill(Path(roundedRect: CGRect(x: -52, y: -144, width: 36, height: 26), cornerRadius: 8), with: .color(ink(0.07, 0.09, 0.13)))
        // The eyes look down at the work, or out at the owner. They blink now and then.
        let blink = asleep || (time * 0.31).truncatingRemainder(dividingBy: 1) > 0.965
        let out = min(1, act.ask)
        let look = CGPoint(x: 2.5 * (1 - out), y: 2.5 * (1 - out))
        let eye = ink(0.72, 0.92, 1)
        for x in [CGFloat(-42), -26] {
            if happy {
                // Its eyes smile.
                var smile = Path()
                smile.addArc(center: CGPoint(x: x, y: -127.5), radius: 5, startAngle: .radians(.pi * 1.08), endAngle: .radians(.pi * 1.92), clockwise: false)
                head.stroke(smile, with: .color(eye), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            } else if blink {
                head.fill(Path(roundedRect: CGRect(x: x - 4 + look.x, y: -131.5 + look.y, width: 8, height: 2), cornerRadius: 1), with: .color(eye))
            } else {
                let r = 4 + CGFloat(out)
                head.fill(Path(ellipseIn: CGRect(x: x - r + look.x, y: -131 - r + look.y, width: 2 * r, height: 2 * r)), with: .color(eye))
            }
        }

        if asleep {
            // Three small z's drift up.
            for n in 0..<3 {
                let p = (time * 0.25 + Double(n) / 3).truncatingRemainder(dividingBy: 1)
                c.draw(Text("z").font(.system(size: 13 + 9 * p, weight: .bold, design: .rounded)).foregroundColor(Ink.secondary.opacity(sin(p * .pi))),
                       at: CGPoint(x: -8 + 26 * p, y: -160 - 44 * p))
            }
        }
        if act.ask > 0.01 {
            // A red bubble with a question mark: this one needs the owner. It pops in, and it goes when the owner answers.
            var bubble = c
            let beat = (1 + 0.07 * sin(time * 6)) * pop(min(1, act.ask))
            bubble.translateBy(x: -34, y: -204)
            bubble.scaleBy(x: beat, y: beat)
            var tail = Path()
            tail.move(to: CGPoint(x: -7, y: 14)); tail.addLine(to: CGPoint(x: 0, y: 26)); tail.addLine(to: CGPoint(x: 7, y: 14))
            tail.closeSubpath()
            bubble.fill(tail, with: .color(red))
            bubble.fill(Path(roundedRect: CGRect(x: -21, y: -19, width: 42, height: 36), cornerRadius: 12), with: .color(red))
            bubble.draw(Text("?").font(.system(size: 27, weight: .heavy, design: .rounded)).foregroundColor(.white), at: CGPoint(x: 0, y: -1))
        }
    }

    /// The near arm and what it holds. It is drawn over the bench.
    private func tool(_ bench: Workshop.Bench, in c: GraphicsContext, time: Double, act: Act) {
        let (hand, lift) = hand(bench, time: time, act: act)
        let dark = ink(0.36, 0.39, 0.45)
        let p = stroke(bench, time: time, act: act)
        var c = c
        let gone = away(act)
        if gone.by != .zero {
            c.translateBy(x: gone.by.width, y: gone.by.height)
            c.rotate(by: .radians(gone.lean))
            c.opacity = gone.alpha
        }

        // A robot that stops puts its tool away. The plane stays on the board.
        if act.work > 0.01 {
            var c = c
            c.opacity = act.work
            switch bench.craft {
            case .hammer:
                // A joiner's mallet. The handle turns up as the hand lifts, and the head comes down on the board.
                var t = c
                t.translateBy(x: hand.x, y: hand.y)
                t.rotate(by: .radians(-1.25 * lift))
                t.fill(Path(roundedRect: CGRect(x: -3, y: -2.5, width: 30, height: 5), cornerRadius: 2), with: .color(walnut))
                t.fill(Path(roundedRect: CGRect(x: 19, y: -11, width: 16, height: 23), cornerRadius: 2.5), with: .color(oak))
                if p >= 0.72 && p < 0.88 {
                    // Chips of wood, for a moment after the blow.
                    let fade = 1 - (p - 0.72) / 0.16
                    var chips = Path()
                    for n in 0..<5 {
                        let a = -Double.pi * (0.12 + 0.19 * Double(n))
                        let near = 7 + 12 * (1 - fade), far = near + 5
                        chips.move(to: CGPoint(x: 24 + near * cos(a), y: -73 + near * sin(a)))
                        chips.addLine(to: CGPoint(x: 24 + far * cos(a), y: -73 + far * sin(a)))
                    }
                    c.stroke(chips, with: .color(ink(0.95, 0.80, 0.52, fade)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                }
            case .saw:
                // The blade runs down through the board's end. Dust falls under the cut.
                var t = c
                t.translateBy(x: hand.x, y: hand.y)
                t.rotate(by: .radians(0.43))
                var blade = Path()
                blade.move(to: CGPoint(x: 4, y: -6)); blade.addLine(to: CGPoint(x: 52, y: -1))
                blade.addLine(to: CGPoint(x: 52, y: 4)); blade.addLine(to: CGPoint(x: 4, y: 6))
                blade.closeSubpath()
                t.fill(blade, with: .color(steel))
                t.fill(Path(roundedRect: CGRect(x: -8, y: -8, width: 15, height: 16), cornerRadius: 4), with: .color(oak))
                for n in 0..<5 {
                    let q = (time * 0.9 + Double(n) * 0.2).truncatingRemainder(dividingBy: 1)
                    let x = 31 + CGFloat((n * 7) % 5) * 1.6 - 3 + 4 * q
                    c.fill(Path(ellipseIn: CGRect(x: x, y: -64 + 58 * q * q, width: 2.6, height: 2.6)), with: .color(ink(0.92, 0.76, 0.50, 1 - q)))
                }
            case .plane:
                // The plane goes along the board. Shavings curl up out of it on the push.
                let x = planeAt(bench, time: time, act: act)
                let cuts = p < 0.65
                for n in 0..<3 {
                    let q = (time * 1.3 + Double(n) / 3).truncatingRemainder(dividingBy: 1)
                    shaving(in: c, at: CGPoint(x: x - 4 - 20 * q, y: -92 - 30 * q), radius: 3 + 2.5 * q, turn: 6 * q + Double(n),
                            alpha: (1 - q) * (cuts ? 1 : 0.35))
                }
            }
        }
        var arm = Path()
        arm.move(to: CGPoint(x: -20, y: -98)); arm.addLine(to: hand)
        c.stroke(arm, with: .color(dark), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: hand.x - 5.5, y: hand.y - 5.5, width: 11, height: 11)), with: .color(ink(0.78, 0.81, 0.87)))
    }
}
