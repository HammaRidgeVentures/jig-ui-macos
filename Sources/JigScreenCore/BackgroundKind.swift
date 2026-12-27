/// The screensaver: what is behind the clock and the panel. The raw value is kept in the settings.
public enum BackgroundKind: String, CaseIterable {
    /// Woodworking benches that fly across a night sky, drawn by code: a robot works at one for each session.
    case flying
    case solid
    /// The pictures that ship with the app.
    case builtIn
    /// The owner's own folder of photos.
    case slideshow

    /// Its name in the menu.
    public var label: String {
        switch self {
        case .flying: return "Flying workbenches"
        case .solid: return "Plain color"
        case .builtIn: return "Built-in pictures"
        case .slideshow: return "Your photos"
        }
    }

    /// The kind to start with. `saved` is nil until the owner picks one, so a new install opens in color.
    public static func start(saved: String?) -> BackgroundKind {
        // Jig Screen 0.19 and 0.20 had a workshop that stood still. The flying workbenches took its place.
        if saved == "workshop" { return .flying }
        return saved.flatMap(BackgroundKind.init) ?? .builtIn
    }
}
