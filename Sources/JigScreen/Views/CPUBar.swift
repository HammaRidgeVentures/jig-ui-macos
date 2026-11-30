import SwiftUI

/// A thin line along the bottom edge: how busy this Mac's processors are. Empty is idle, full width
/// is every core full. It is white, because color on the screen is for the sessions.
struct CPUBar: View {
    @EnvironmentObject private var meter: CPUMeter
    @Environment(\.accessibilityReduceMotion) private var still
    let width: CGFloat
    let scale: CGFloat
    /// Over a photo the track is dark, so the white line shows on a white picture.
    let backed: Bool

    static let height: CGFloat = 3

    var body: some View {
        let load = meter.load ?? 0
        ZStack(alignment: .leading) {
            Rectangle().fill(backed ? Color.black.opacity(0.6) : Color.white.opacity(0.08))
            // A busy Mac's line is brighter as well as longer.
            Rectangle().fill(Color.white.opacity(0.5 + 0.4 * load))
                .frame(width: width * load)
        }
        .frame(width: width, height: CPUBar.height * scale)
        .animation(still ? nil : .easeInOut(duration: 1.2), value: load)
        .accessibilityLabel("Processor use")
        .accessibilityValue("\(Int((load * 100).rounded())) percent")
    }
}
