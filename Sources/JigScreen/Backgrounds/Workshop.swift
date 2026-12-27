import JigScreenCore
import SwiftUI

/// A night workshop, drawn by code. Each session has a bench, and a small robot works at it:
/// it hammers, saws or sands while the session works, sleeps when the session stalls, and waves
/// when the session waits on the owner. A done session leaves its piece on the bench.
///
/// `flying`: the same benches with no room. They fly across a night sky (`FlyingScene`).
struct WorkshopBackground: SaverBackground {
    var flying = false
    var kind: BackgroundKind { flying ? .flying : .workshop }
    // A window, a lamp or a bench can sit behind the clock.
    var needsBacking: Bool { true }
    // A bench that flies behind the panel would show through its words.
    var backing: Double { flying ? 0.94 : 0.72 }
    func view(screenIndex: Int, muted: Bool) -> AnyView { AnyView(WorkshopView(muted: muted, flying: flying)) }
}

struct WorkshopView: View {
    let muted: Bool
    var flying = false
    @EnvironmentObject private var store: StatusStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A picture drawn for the docs stops the moves at this second, so two runs draw the same picture.
    static var frozenAt: Double?

    var body: some View {
        // The cast changes once a second at most. The moves are drawn 30 times a second.
        TimelineView(.periodic(from: .now, by: 1)) { slow in
            let shop = store.status.map { Workshop(Board($0, now: slow.date), now: slow.date) } ?? .empty
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || WorkshopView.frozenAt != nil)) { fast in
                // The owner asked macOS to reduce motion: one still picture.
                let time = WorkshopView.frozenAt ?? (reduceMotion ? 12.5 : fast.date.timeIntervalSinceReferenceDate)
                Canvas { context, size in
                    if flying {
                        FlyingScene(shop: shop, muted: muted, time: time, size: size).draw(in: context)
                    } else {
                        WorkshopScene(shop: shop, muted: muted, time: time, size: size).draw(in: context)
                    }
                }
            }
        }
    }
}

/// One frame of the workshop. Every place and move comes from `time`, so a frame can be drawn again.
struct WorkshopScene {
    let shop: Workshop
    /// Something waits on the owner: the room turns gray, and red is the one color left.
    let muted: Bool
    let time: Double
    let size: CGSize

    // MARK: Colors

    /// A color of the room. It turns gray while something waits on the owner.
    func ink(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        guard muted else { return Color(red: r, green: g, blue: b, opacity: a) }
        let gray = 0.30 * r + 0.59 * g + 0.11 * b
        return Color(red: gray, green: gray, blue: gray, opacity: a)
    }

    var red: Color { Ink.blocked }
    var blue: Color { muted ? ink(0.42, 0.72, 1.0) : Ink.working }
    var green: Color { muted ? ink(0.36, 0.86, 0.52) : Ink.done }

    // MARK: The room

    func draw(in context: GraphicsContext) {
        let s = min(1.6, max(0.85, size.height / 980))
        let whole = CGRect(origin: .zero, size: size)
        context.fill(Path(whole), with: .linearGradient(
            Gradient(colors: [ink(0.035, 0.045, 0.075), ink(0.075, 0.085, 0.125)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        // Burn-in guard: the whole room moves a few points, slowly.
        var room = context
        room.translateBy(x: 7 * sin(time / 97), y: 4 * sin(time / 131))

        // The benches keep clear of the panel, bottom right. A narrow display gives them the whole width.
        let left = 44 * s
        var right = size.width - 450 * s
        if right - left < 420 * s { right = size.width - 44 * s }
        let floorY = size.height - 112 * s

        let windowX = max(640 * s, (left + right) / 2 + 130 * s)
        window(in: room, at: CGPoint(x: windowX, y: 62 * s), s: s)
        // The tool rack hangs beside the window, when the wall has the room.
        if windowX + 400 * s < size.width - 400 * s { rack(in: room, at: CGPoint(x: windowX + 215 * s, y: 84 * s), s: s) }
        floor(in: room, y: floorY, s: s)

        let benches = shop.benches
        let (front, back) = Workshop.rows(max(1, benches.count))
        let slot = min(330 * s, (right - left) / CGFloat(max(front, 1)))
        let u = slot / 250
        if back > 0 {
            // The back row stands on a low stage, and is a little smaller.
            let stageY = floorY - 262 * u
            let stage = Path(CGRect(x: -20, y: stageY, width: size.width + 40, height: 5 * s))
            room.fill(stage, with: .color(ink(0.22, 0.17, 0.13)))
            row(Array(benches.dropFirst(front)), in: room, left: left, right: right, floorY: stageY, slot: slot * 0.86, dim: 0.78)
        }
        if benches.isEmpty {
            // Nobody is in: one bench, tidy, with its lamp off.
            bench(nil, in: room, at: CGPoint(x: (left + right) / 2, y: floorY), u: u, dim: 1)
        } else {
            row(Array(benches.prefix(front)), in: room, left: left, right: right, floorY: floorY, slot: slot, dim: 1)
        }
        if shop.hidden > 0 {
            room.draw(Text("+\(shop.hidden) more").font(.system(size: 14 * s, weight: .medium)).foregroundColor(Ink.label),
                      at: CGPoint(x: right, y: floorY + 62 * s), anchor: .trailing)
        }
    }

    private func row(_ benches: [Workshop.Bench], in context: GraphicsContext, left: CGFloat, right: CGFloat,
                     floorY: CGFloat, slot: CGFloat, dim: Double) {
        let width = slot * CGFloat(benches.count)
        let start = left + (right - left - width) / 2 + slot / 2
        for (index, one) in benches.enumerated() {
            bench(one, in: context, at: CGPoint(x: start + slot * CGFloat(index), y: floorY), u: slot / 250, dim: dim)
        }
    }

    private func floor(in context: GraphicsContext, y: CGFloat, s: CGFloat) {
        context.fill(Path(CGRect(x: -20, y: y, width: size.width + 40, height: size.height - y + 20)), with: .color(ink(0.085, 0.07, 0.06)))
        context.fill(Path(CGRect(x: -20, y: y, width: size.width + 40, height: 3 * s)), with: .color(ink(0.30, 0.23, 0.17)))
        // The ends of the floor boards.
        var boards = Path()
        var x: CGFloat = 30 * s
        var n = 0
        while x < size.width {
            let top = y + CGFloat(18 + (n * 37) % 60) * s
            boards.move(to: CGPoint(x: x, y: top))
            boards.addLine(to: CGPoint(x: x + 70 * s, y: top))
            x += CGFloat(150 + (n * 53) % 110) * s
            n += 1
        }
        context.stroke(boards, with: .color(ink(0.16, 0.13, 0.11)), lineWidth: 2 * s)
    }

    /// A window on the back wall, with the moon and a few stars.
    private func window(in context: GraphicsContext, at origin: CGPoint, s: CGFloat) {
        let frame = CGRect(x: origin.x, y: origin.y, width: 150 * s, height: 136 * s)
        context.fill(Path(frame), with: .linearGradient(
            Gradient(colors: [ink(0.07, 0.10, 0.24), ink(0.14, 0.19, 0.38)]),
            startPoint: frame.origin, endPoint: CGPoint(x: frame.minX, y: frame.maxY)))
        for star in 0..<9 {
            let x = frame.minX + CGFloat((star * 67 + 23) % 131) / 131 * frame.width * 0.9 + frame.width * 0.05
            let y = frame.minY + CGFloat((star * 43 + 11) % 97) / 97 * frame.height * 0.8 + frame.height * 0.06
            let glow = 0.35 + 0.65 * abs(sin(time * 0.6 + Double(star) * 1.7))
            let r = CGFloat(1.2 + Double(star % 3) * 0.5) * s
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(ink(0.9, 0.93, 1, glow)))
        }
        // A thin moon: a disc, with a disc of sky over most of it.
        let moon = CGRect(x: frame.minX + 92 * s, y: frame.minY + 20 * s, width: 34 * s, height: 34 * s)
        var sky = context
        sky.clip(to: Path(frame))
        sky.fill(Path(ellipseIn: moon), with: .color(ink(0.96, 0.93, 0.80)))
        sky.fill(Path(ellipseIn: moon.offsetBy(dx: -10 * s, dy: -5 * s)), with: .color(ink(0.085, 0.12, 0.27)))
        // The frame, its cross and its sill.
        let wood = ink(0.33, 0.25, 0.18)
        var cross = Path()
        cross.move(to: CGPoint(x: frame.midX, y: frame.minY)); cross.addLine(to: CGPoint(x: frame.midX, y: frame.maxY))
        cross.move(to: CGPoint(x: frame.minX, y: frame.midY)); cross.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
        context.stroke(cross, with: .color(wood), lineWidth: 4 * s)
        context.stroke(Path(frame), with: .color(wood), lineWidth: 7 * s)
        context.fill(Path(CGRect(x: frame.minX - 12 * s, y: frame.maxY + 2 * s, width: frame.width + 24 * s, height: 8 * s)), with: .color(wood))
    }

    /// A rail on the wall with a saw, a hammer, a square and a rule on it.
    private func rack(in outer: GraphicsContext, at origin: CGPoint, s: CGFloat) {
        var c = outer
        c.translateBy(x: origin.x, y: origin.y)
        c.scaleBy(x: s, y: s)
        let wood = ink(0.33, 0.25, 0.18), steel = ink(0.42, 0.45, 0.50), grip = ink(0.46, 0.28, 0.16)
        c.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 180, height: 8), cornerRadius: 2), with: .color(wood))
        for x in [CGFloat(24), 70, 112, 152] {
            c.fill(Path(ellipseIn: CGRect(x: x - 3, y: 1, width: 6, height: 6)), with: .color(steel))
        }
        // The saw.
        var blade = Path()
        blade.move(to: CGPoint(x: 16, y: 30)); blade.addLine(to: CGPoint(x: 32, y: 30))
        blade.addLine(to: CGPoint(x: 28, y: 92)); blade.addLine(to: CGPoint(x: 21, y: 92))
        blade.closeSubpath()
        c.fill(blade, with: .color(steel))
        c.fill(Path(roundedRect: CGRect(x: 13, y: 10, width: 22, height: 22), cornerRadius: 6), with: .color(grip))
        // The hammer.
        c.fill(Path(roundedRect: CGRect(x: 67, y: 20, width: 6, height: 62), cornerRadius: 2), with: .color(grip))
        c.fill(Path(roundedRect: CGRect(x: 56, y: 10, width: 28, height: 13), cornerRadius: 3), with: .color(steel))
        // The square.
        var square = Path()
        square.move(to: CGPoint(x: 100, y: 12)); square.addLine(to: CGPoint(x: 100, y: 72)); square.addLine(to: CGPoint(x: 134, y: 72))
        c.stroke(square, with: .color(steel), style: StrokeStyle(lineWidth: 7, lineJoin: .miter))
        // The rule.
        c.fill(Path(CGRect(x: 147, y: 10, width: 10, height: 84)), with: .color(ink(0.62, 0.50, 0.30)))
        var marks = Path()
        for n in 1..<8 { marks.move(to: CGPoint(x: 147, y: 10 + CGFloat(n) * 10.5)); marks.addLine(to: CGPoint(x: n % 2 == 0 ? 153 : 151, y: 10 + CGFloat(n) * 10.5)) }
        c.stroke(marks, with: .color(ink(0.25, 0.20, 0.12)), lineWidth: 1.2)
    }

    // MARK: A bench

    /// One bench and its worker. It is drawn in its own units: the bench is 160 wide, and y runs up from the floor at 0.
    private func bench(_ bench: Workshop.Bench?, in outer: GraphicsContext, at foot: CGPoint, u: CGFloat, dim: Double) {
        // The bench is one layer, so a dimmed back row does not show the robot through its bench.
        var layer = outer
        layer.opacity = dim
        layer.drawLayer { c in
            var c = c
            c.translateBy(x: foot.x, y: foot.y)
            c.scaleBy(x: u, y: u)
            parts(bench, in: c, thrust: nil)
        }
        if let bench, !bench.label.isEmpty {
            // The name is drawn at its real size, so a small bench still reads.
            let size = max(12, min(19, 15 * u))
            outer.draw(Text(bench.label).font(.system(size: size, weight: .semibold))
                        .foregroundColor(bench.mood == .blocked ? red : Ink.secondary.opacity(dim)),
                       at: CGPoint(x: foot.x, y: foot.y + 10 * u + size * 0.7), anchor: .center)
        }
    }

    /// The bench, its lamp, its robot and its work, in the bench's own units.
    /// `thrust`: the bench flies, on a small jet under each leg, this strong (0 to 1). Nil: it stands on a floor.
    func parts(_ bench: Workshop.Bench?, in c: GraphicsContext, thrust: Double?) {
        let mood = bench?.mood
        let lit = mood != nil && mood != .stalled && mood != .done
        // The bench's own clock: no two benches move as one.
        let own = time + Double(bench?.seed ?? 0) * 0.37

        if let bench, bench.mood != .done { robot(bench, in: c, time: own) }

        if let thrust {
            for x in [CGFloat(-64), 64] {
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
                c.fill(Path(roundedRect: CGRect(x: x - 9, y: -2, width: 18, height: 7), cornerRadius: 2), with: .color(ink(0.30, 0.32, 0.37)))
            }
        }

        // The bench: a top, an apron, two legs and a rail.
        c.fill(Path(CGRect(x: -70, y: -46, width: 12, height: 46)), with: .color(ink(0.34, 0.22, 0.13)))
        c.fill(Path(CGRect(x: 58, y: -46, width: 12, height: 46)), with: .color(ink(0.34, 0.22, 0.13)))
        c.fill(Path(CGRect(x: -58, y: -20, width: 116, height: 6)), with: .color(ink(0.30, 0.19, 0.11)))
        c.fill(Path(CGRect(x: -74, y: -56, width: 148, height: 12)), with: .color(ink(0.42, 0.27, 0.15)))
        c.fill(Path(roundedRect: CGRect(x: -80, y: -66, width: 160, height: 10), cornerRadius: 2), with: .color(ink(0.58, 0.39, 0.22)))

        lamp(in: c, lit: lit, strength: mood == .quiet ? 0.55 : 1)

        if mood == .done {
            // The finished piece: a small crate, and the green mark of a done session over it.
            c.fill(Path(roundedRect: CGRect(x: -30, y: -96, width: 44, height: 30), cornerRadius: 3), with: .color(ink(0.80, 0.62, 0.40)))
            c.fill(Path(CGRect(x: -30, y: -86, width: 44, height: 3)), with: .color(ink(0.58, 0.42, 0.25)))
            c.fill(Path(CGRect(x: -10, y: -96, width: 4, height: 30)), with: .color(ink(0.58, 0.42, 0.25)))
            let bob = 2 * sin(own * 1.3)
            c.fill(Path(ellipseIn: CGRect(x: -20, y: -130 + bob, width: 24, height: 24)), with: .color(green))
            var tick = Path()
            tick.move(to: CGPoint(x: -14, y: -118 + bob)); tick.addLine(to: CGPoint(x: -9.5, y: -113 + bob)); tick.addLine(to: CGPoint(x: -2, y: -123 + bob))
            c.stroke(tick, with: .color(Color.black.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        } else {
            // The piece in work: a board.
            c.fill(Path(roundedRect: CGRect(x: -38, y: -72, width: 70, height: 6), cornerRadius: 1), with: .color(ink(0.82, 0.65, 0.42)))
        }

        if let bench, bench.mood != .done { tool(bench, in: c, time: own) }
    }

    /// The lamp on the right end of the bench, and its light.
    private func lamp(in c: GraphicsContext, lit: Bool, strength: Double) {
        let metal = ink(0.46, 0.49, 0.54)
        if lit {
            var cone = Path()
            cone.move(to: CGPoint(x: 28, y: -132)); cone.addLine(to: CGPoint(x: 60, y: -132))
            cone.addLine(to: CGPoint(x: 80, y: -66)); cone.addLine(to: CGPoint(x: -22, y: -66))
            cone.closeSubpath()
            c.fill(cone, with: .linearGradient(
                Gradient(colors: [ink(1, 0.86, 0.60, 0.34 * strength), ink(1, 0.86, 0.60, 0.05 * strength)]),
                startPoint: CGPoint(x: 44, y: -132), endPoint: CGPoint(x: 30, y: -66)))
        }
        var arm = Path()
        arm.move(to: CGPoint(x: 64, y: -68)); arm.addLine(to: CGPoint(x: 70, y: -114)); arm.addLine(to: CGPoint(x: 48, y: -142))
        c.stroke(arm, with: .color(metal), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
        c.fill(Path(roundedRect: CGRect(x: 54, y: -70, width: 20, height: 4), cornerRadius: 2), with: .color(metal))
        var shade = Path()
        shade.move(to: CGPoint(x: 36, y: -148)); shade.addLine(to: CGPoint(x: 52, y: -148))
        shade.addLine(to: CGPoint(x: 62, y: -132)); shade.addLine(to: CGPoint(x: 26, y: -132))
        shade.closeSubpath()
        c.fill(shade, with: .color(ink(0.62, 0.30, 0.22)))
        c.fill(Path(ellipseIn: CGRect(x: 38, y: -135, width: 12, height: 8)),
               with: .color(lit ? ink(1, 0.93, 0.74, 0.5 + 0.5 * strength) : ink(0.30, 0.30, 0.32)))
    }

    // MARK: The robot

    /// Where the robot's hand is, and how far the hammer is lifted (0 to 1).
    private func hand(_ bench: Workshop.Bench, time: Double) -> (point: CGPoint, lift: Double) {
        switch bench.mood {
        case .blocked:
            // It waves over its head.
            return (CGPoint(x: 0 + 7 * sin(time * 7), y: -150 + 2 * cos(time * 7)), 0)
        case .stalled, .done:
            return (CGPoint(x: -6, y: -74), 0)
        case .busy, .steady, .quiet:
            let pace = bench.mood == .busy ? 1.25 : bench.mood == .steady ? 0.8 : 0.4
            let p = (time * pace).truncatingRemainder(dividingBy: 1)
            switch bench.craft {
            case .hammer:
                // A slow lift, a fast blow, a short rest.
                let lift = p < 0.6 ? ease(p / 0.6) : p < 0.72 ? 1 - pow((p - 0.6) / 0.12, 2) : 0
                return (CGPoint(x: -4 - 6 * lift, y: -84 - 34 * lift), lift)
            case .saw:
                let along = 11 * sin(p * 2 * .pi)
                return (CGPoint(x: -8 + along * 0.91, y: -96 + along * 0.42), 0)
            case .sand:
                return (CGPoint(x: -4 + 16 * sin(p * 2 * .pi), y: -80 + 1.5 * sin(p * 4 * .pi)), 0)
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
        let dark = ink(0.36, 0.39, 0.45), steel = ink(0.74, 0.77, 0.82), grip = ink(0.62, 0.36, 0.20)
        let working = [.busy, .steady, .quiet].contains(bench.mood)
        let pace = bench.mood == .busy ? 1.25 : bench.mood == .steady ? 0.8 : 0.4
        let p = (time * pace).truncatingRemainder(dividingBy: 1)

        if working {
            switch bench.craft {
            case .hammer:
                // The handle turns up as the hand lifts. The head comes down on the board.
                let angle = -1.25 * lift
                var t = c
                t.translateBy(x: hand.x, y: hand.y)
                t.rotate(by: .radians(angle))
                t.fill(Path(roundedRect: CGRect(x: -3, y: -2.5, width: 30, height: 5), cornerRadius: 2), with: .color(grip))
                t.fill(Path(roundedRect: CGRect(x: 22, y: -8, width: 11, height: 20), cornerRadius: 2), with: .color(steel))
                if p >= 0.72 && p < 0.86 {
                    // Sparks, for a moment after the blow.
                    let fade = 1 - (p - 0.72) / 0.14
                    var sparks = Path()
                    for n in 0..<5 {
                        let a = -Double.pi * (0.12 + 0.19 * Double(n))
                        let near = 7 + 10 * (1 - fade), far = near + 8
                        sparks.move(to: CGPoint(x: 24 + near * cos(a), y: -73 + near * sin(a)))
                        sparks.addLine(to: CGPoint(x: 24 + far * cos(a), y: -73 + far * sin(a)))
                    }
                    c.stroke(sparks, with: .color(ink(1, 0.85, 0.45, fade)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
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
                t.fill(Path(roundedRect: CGRect(x: -8, y: -8, width: 15, height: 16), cornerRadius: 4), with: .color(grip))
                for n in 0..<5 {
                    let q = (time * 0.9 + Double(n) * 0.2).truncatingRemainder(dividingBy: 1)
                    let x = 31 + CGFloat((n * 7) % 5) * 1.6 - 3 + 4 * q
                    c.fill(Path(ellipseIn: CGRect(x: x, y: -64 + 58 * q * q, width: 2.6, height: 2.6)), with: .color(ink(0.86, 0.70, 0.46, 1 - q)))
                }
            case .sand:
                // A block goes back and forth. Dust lifts behind it.
                c.fill(Path(roundedRect: CGRect(x: hand.x - 11, y: -79, width: 22, height: 7), cornerRadius: 2), with: .color(grip))
                for n in 0..<4 {
                    let q = (time * 0.7 + Double(n) * 0.25).truncatingRemainder(dividingBy: 1)
                    let x = -18 + CGFloat(n) * 13 + 5 * sin(q * 5)
                    let r = 2 + 3 * q
                    c.fill(Path(ellipseIn: CGRect(x: x - r, y: -78 - 22 * q - r, width: 2 * r, height: 2 * r)), with: .color(ink(0.86, 0.74, 0.56, 0.5 * (1 - q))))
                }
            }
        }
        var arm = Path()
        arm.move(to: CGPoint(x: -20, y: -98)); arm.addLine(to: hand)
        c.stroke(arm, with: .color(dark), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: hand.x - 5.5, y: hand.y - 5.5, width: 11, height: 11)), with: .color(ink(0.78, 0.81, 0.87)))
    }
}
