import SwiftUI
import JigScreenCore

struct ClockView: View {
    let now: Date
    let logo: Logo?
    let screenWidth: CGFloat
    let scale: CGFloat
    let backed: Bool

    var body: some View {
        HStack(spacing: 26 * scale) {
            if let logo { LogoView(logo: logo, screenWidth: screenWidth, scale: scale) }
            VStack(alignment: .leading, spacing: 2 * scale) {
                Text(now, format: .dateTime.hour().minute())
                    .font(.system(size: 88 * scale, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Ink.primary)
                Text(now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.system(size: 22 * scale, weight: .medium))
                    .foregroundStyle(Ink.secondary)
            }
        }
        .padding(.horizontal, backed ? 26 * scale : 0)
        .padding(.vertical, backed ? 16 * scale : 0)
        .modifier(ClockBacking(backed: backed, scale: scale))
    }
}

/// The logo is as tall as the time and the date together, or lower when it is very wide.
private struct LogoView: View {
    let logo: Logo
    let screenWidth: CGFloat
    let scale: CGFloat

    var body: some View {
        let size = LogoSize.fit(logo.image.size, height: 112 * scale, screenWidth: screenWidth)
        Image(nsImage: logo.image)
            .resizable()
            .interpolation(.high)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: logo.filled ? size.height * 0.2 : 0, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The clock has a backing only over a photo.
private struct ClockBacking: ViewModifier {
    let backed: Bool
    let scale: CGFloat

    func body(content: Content) -> some View {
        if backed { content.modifier(Backing(backed: true, scale: scale)) } else { content }
    }
}
