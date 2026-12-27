import JigScreenCore
import SwiftUI

/// The woodworking bench of the flying workbenches, and the robot that works at it. Drawn by code.
///
/// The bench is a joiner's bench: a thick top with holes for bench dogs, a vise on its front and one
/// on its end, and stout legs on sled feet. It flies on a small jet under each foot.
/// Every move comes from `time`, so a frame can be drawn again.
struct BenchArt {
    /// Something waits on the owner: every color turns gray, and red is the one color left.
    let muted: Bool
    let time: Double

    // MARK: Colors

    /// A color of the picture. It turns gray while something waits on the owner.
    func ink(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        guard muted else { return Color(red: r, green: g, blue: b, opacity: a) }
        let gray = 0.30 * r + 0.59 * g + 0.11 * b
        return Color(red: gray, green: gray, blue: gray, opacity: a)
    }

    var red: Color { Ink.blocked }
    var blue: Color { muted ? ink(0.42, 0.72, 1.0) : Ink.working }
    var green: Color { muted ? ink(0.36, 0.86, 0.52) : Ink.done }

    private var beech: Color { ink(0.82, 0.64, 0.40) }
    private var oak: Color { ink(0.55, 0.37, 0.21) }
    private var walnut: Color { ink(0.40, 0.25, 0.14) }
    private var steel: Color { ink(0.72, 0.75, 0.80) }

    // MARK: The bench

    /// The bench, its robot and its work, in the bench's own units: the top is 172 wide, and y runs up
    /// from the feet at 0. `bench` nil: a bench with nobody at it. `thrust`: how strong its jets are, 0 to 1.
    func parts(_ bench: Workshop.Bench?, seed: Int, in c: GraphicsContext, thrust: Double) {
        let mood = bench?.mood
        let working = mood == .busy || mood == .steady || mood == .quiet
        // The bench's own clock: no two benches move as one.
        let own = time + Double(seed) * 0.37

        if let bench, bench.mood != .done { robot(bench, in: c, time: own) }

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

        if mood == .done {
            birdhouse(in: c, bob: 2 * sin(own * 1.3))
        } else {
            // The piece in work: a board, and two shavings beside it.
            c.fill(Path(roundedRect: CGRect(x: -38, y: -72, width: 70, height: 6), cornerRadius: 1), with: .color(ink(0.90, 0.74, 0.50)))
            shaving(in: c, at: CGPoint(x: -50, y: -69.5), radius: 3.4, turn: 0.4, alpha: 1)
            shaving(in: c, at: CGPoint(x: -58, y: -68.6), radius: 2.5, turn: 2.2, alpha: 1)
        }
        // The plane rests on the bench, when nobody pushes it.
        if !(working && bench?.craft == .plane) { plane(in: c, at: 60) }

        if let bench, bench.mood != .done { tool(bench, in: c, time: own) }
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
    private func plane(in c: GraphicsContext, at x: CGFloat, y: CGFloat = -66) {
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

    /// The finished piece of a done session: a birdhouse, and the green mark of a done session over it.
    private func birdhouse(in c: GraphicsContext, bob: Double) {
        c.fill(Path(CGRect(x: -29, y: -100, width: 36, height: 34)), with: .color(ink(0.88, 0.71, 0.46)))
        var roof = Path()
        roof.move(to: CGPoint(x: -36, y: -99)); roof.addLine(to: CGPoint(x: -11, y: -122)); roof.addLine(to: CGPoint(x: 14, y: -99))
        roof.closeSubpath()
        c.fill(roof, with: .color(ink(0.62, 0.30, 0.22)))
        c.fill(Path(ellipseIn: CGRect(x: -17, y: -93, width: 12, height: 12)), with: .color(ink(0.20, 0.13, 0.08)))
        c.fill(Path(roundedRect: CGRect(x: -12.5, y: -77, width: 3, height: 3), cornerRadius: 1.5), with: .color(walnut))
        c.fill(Path(ellipseIn: CGRect(x: -23, y: -150 + bob, width: 24, height: 24)), with: .color(green))
        var tick = Path()
        tick.move(to: CGPoint(x: -17, y: -138 + bob)); tick.addLine(to: CGPoint(x: -12.5, y: -133 + bob)); tick.addLine(to: CGPoint(x: -5, y: -143 + bob))
        c.stroke(tick, with: .color(Color.black.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    // MARK: The robot

    /// How many times a second the robot's work repeats.
    private func pace(_ mood: Workshop.Mood) -> Double { mood == .busy ? 1.25 : mood == .steady ? 0.8 : 0.4 }

    /// How far the plane is along the board, from 0 to 1: a slow push, and a quick way back.
    private func push(_ p: Double) -> Double { p < 0.65 ? ease(p / 0.65) : 1 - ease((p - 0.65) / 0.35) }

    /// Where the robot's hand is, and how far the mallet is lifted (0 to 1).
    private func hand(_ bench: Workshop.Bench, time: Double) -> (point: CGPoint, lift: Double) {
        switch bench.mood {
        case .blocked:
            // It waves over its head.
            return (CGPoint(x: 0 + 7 * sin(time * 7), y: -150 + 2 * cos(time * 7)), 0)
        case .stalled, .done:
            return (CGPoint(x: -6, y: -74), 0)
        case .busy, .steady, .quiet:
            let p = (time * pace(bench.mood)).truncatingRemainder(dividingBy: 1)
            switch bench.craft {
            case .hammer:
                // A slow lift, a fast blow, a short rest.
                let lift = p < 0.6 ? ease(p / 0.6) : p < 0.72 ? 1 - pow((p - 0.6) / 0.12, 2) : 0
                return (CGPoint(x: -4 - 6 * lift, y: -84 - 34 * lift), lift)
            case .saw:
                let along = 11 * sin(p * 2 * .pi)
                return (CGPoint(x: -8 + along * 0.91, y: -96 + along * 0.42), 0)
            case .plane:
                return (CGPoint(x: -26 + 34 * push(p), y: -89), 0)
            }
        }
    }

    private func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    /// The robot, behind the bench: legs, a body, a head with two eyes, and a light on its antenna.
    /// The light is the session's light: blue at work, red when it waits on the owner or stalls.
    private func robot(_ bench: Workshop.Bench, in c: GraphicsContext, time: Double) {
        let blocked = bench.mood == .blocked, asleep = bench.mood == .stalled
        let shell = ink(0.78, 0.81, 0.87), dark = ink(0.36, 0.39, 0.45)
        c.fill(Path(CGRect(x: -45, y: -48, width: 8, height: 48)), with: .color(dark))
        c.fill(Path(CGRect(x: -29, y: -48, width: 8, height: 48)), with: .color(dark))
        c.fill(Path(roundedRect: CGRect(x: -54, y: -108, width: 40, height: 62), cornerRadius: 9), with: .color(ink(0.56, 0.60, 0.67)))
        // The far arm rests on the bench.
        var rest = Path()
        rest.move(to: CGPoint(x: -50, y: -98)); rest.addLine(to: CGPoint(x: -58, y: -72))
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
        let light = blocked || asleep ? red : blue
        let glow = asleep ? 0.35 : pulse
        head.fill(Path(ellipseIn: CGRect(x: -45, y: -177, width: 22, height: 22)), with: .color(light.opacity(0.22 * glow)))
        head.fill(Path(ellipseIn: CGRect(x: -39.5, y: -171, width: 11, height: 11)), with: .color(light.opacity(0.45 + 0.55 * glow)))
        head.fill(Path(roundedRect: CGRect(x: -63, y: -136, width: 6, height: 12), cornerRadius: 2), with: .color(dark))
        head.fill(Path(roundedRect: CGRect(x: -11, y: -136, width: 6, height: 12), cornerRadius: 2), with: .color(dark))
        head.fill(Path(roundedRect: CGRect(x: -58, y: -150, width: 48, height: 40), cornerRadius: 12), with: .color(shell))
        head.fill(Path(roundedRect: CGRect(x: -52, y: -144, width: 36, height: 26), cornerRadius: 8), with: .color(ink(0.07, 0.09, 0.13)))
        // The eyes look down at the work, or out at the owner. They blink now and then.
        let blink = asleep || (time * 0.31).truncatingRemainder(dividingBy: 1) > 0.965
        let look = blocked ? CGPoint.zero : CGPoint(x: 2.5, y: 2.5)
        let eye = ink(0.72, 0.92, 1)
        for x in [CGFloat(-42), -26] {
            if blink {
                head.fill(Path(roundedRect: CGRect(x: x - 4 + look.x, y: -131.5 + look.y, width: 8, height: 2), cornerRadius: 1), with: .color(eye))
            } else {
                let r: CGFloat = blocked ? 5 : 4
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
        if blocked {
            // A red bubble with a question mark: this one needs the owner.
            var bubble = c
            let beat = 1 + 0.07 * sin(time * 6)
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
    private func tool(_ bench: Workshop.Bench, in c: GraphicsContext, time: Double) {
        let (hand, lift) = hand(bench, time: time)
        let dark = ink(0.36, 0.39, 0.45)
        let working = [.busy, .steady, .quiet].contains(bench.mood)
        let p = (time * pace(bench.mood)).truncatingRemainder(dividingBy: 1)

        if working {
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
                let x = hand.x + 9
                plane(in: c, at: x, y: -72)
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
