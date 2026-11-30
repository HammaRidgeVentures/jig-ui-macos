import SwiftUI
import JigScreenCore

/// A thin line along the bottom edge: how busy this Mac's processors are. Empty is idle, full width
/// is every core full. Its color is the load too: green, then yellow, then red. A soft glow rises
/// from it, and its leading end is the brightest part.
struct CPUBar: View {
    @EnvironmentObject private var meter: CPUMeter
    @Environment(\.accessibilityReduceMotion) private var still
    let width: CGFloat
    let scale: CGFloat
    /// Over a photo the track is dark, so the line shows on a white picture.
    let backed: Bool

    static let height: CGFloat = 4
    /// How far the glow rises above the bottom edge.
    static let glow: CGFloat = 26

    var body: some View {
        let load = meter.load ?? 0
        HeatLine(load: load, width: width, scale: scale, backed: backed)
            .animation(still ? nil : .easeInOut(duration: 1.2), value: load)
            .accessibilityLabel("Processor use")
            .accessibilityValue("\(Int((load * 100).rounded())) percent")
    }
}

/// The line at one load. SwiftUI draws it anew at each step of a change, so the color moves with
/// the length.
private struct HeatLine: View, Animatable {
    var load: Double
    let width: CGFloat
    let scale: CGFloat
    let backed: Bool

    var animatableData: Double {
        get { load }
        set { load = newValue }
    }

    var body: some View {
        let reach = width * load
        let line = CPUBar.height * scale
        let rise = CPUBar.glow * scale
        let tip = Color(CPULoad.heat(load))
        // The far end is the color of a lower load, and the line runs through every color between.
        // The far end is fainter too, so the eye goes to the leading end.
        let steps = 6
        let shades = (0...steps).map { i -> Color in
            let part = Double(i) / Double(steps)
            return Color(CPULoad.heat(load - CPULoad.sweep * (1 - part))).opacity(0.6 + 0.4 * part)
        }
        let sweep = LinearGradient(colors: shades, startPoint: .leading, endPoint: .trailing)
        let head = min(reach, 56 * scale)
        let bloom = 170 * scale
        // The glow runs past the leading end and fades out there, so it has no hard edge.
        let past = bloom / 2
        let haze = Gradient(stops: shades.enumerated().map { i, shade in
            .init(color: shade, location: reach / (reach + past) * CGFloat(i) / CGFloat(steps))
        } + [.init(color: tip.opacity(0), location: 1)])

        ZStack(alignment: .bottomLeading) {
            // The glow: the line's own colors, fading out upward. A busy Mac glows more.
            Rectangle().fill(LinearGradient(gradient: haze, startPoint: .leading, endPoint: .trailing))
                .frame(width: reach + past, height: rise)
                .mask(LinearGradient(colors: [.clear, .white.opacity(0.16 + 0.26 * load)], startPoint: .top, endPoint: .bottom))
                .opacity(reach > 0 ? 1 : 0)
            // A round glow at the leading end.
            Rectangle()
                .fill(EllipticalGradient(colors: [tip.opacity(0.32 + 0.33 * load), tip.opacity(0)], center: .center))
                .frame(width: bloom, height: rise * 2)
                .offset(x: reach - bloom / 2, y: rise)
                .opacity(reach > 0 ? 1 : 0)
            Rectangle().fill(backed ? Color.black.opacity(0.6) : Color.white.opacity(0.08))
                .frame(width: width, height: line)
            Rectangle().fill(sweep)
                .frame(width: reach, height: line)
            // The leading end is white hot.
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.85)], startPoint: .leading, endPoint: .trailing))
                .frame(width: head, height: line)
                .offset(x: reach - head)
        }
        .frame(width: width, height: rise, alignment: .bottomLeading)
        .clipped()
        .allowsHitTesting(false)
    }
}

private extension Color {
    init(_ tone: CPULoad.Tone) {
        self.init(red: tone.red, green: tone.green, blue: tone.blue)
    }
}
