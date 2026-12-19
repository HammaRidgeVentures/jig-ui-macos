import CoreGraphics

/// How big the logo beside the clock is drawn.
public enum LogoSize {
    /// A logo takes no more than this share of the screen's width, so the time fits beside it on a
    /// display that stands on its side too.
    public static let share: CGFloat = 0.2

    /// The logo keeps its shape. It is as tall as the clock, or lower when it is very wide.
    public static func fit(_ picture: CGSize, height: CGFloat, screenWidth: CGFloat) -> CGSize {
        guard picture.width > 0, picture.height > 0 else { return .zero }
        let shape = picture.width / picture.height
        let width = min(height * shape, screenWidth * share)
        return CGSize(width: width, height: width / shape)
    }
}
