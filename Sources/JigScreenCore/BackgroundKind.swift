/// The screensaver: what is behind the clock and the panel. The raw value is kept in the settings.
public enum BackgroundKind: String, CaseIterable {
    /// The workshop's benches with no room: they fly across a night sky.
    case flying
    /// A night workshop, drawn by code: each session has a bench.
    case workshop
    case solid
    /// The pictures that ship with the app.
    case builtIn
    /// The owner's own folder of photos.
    case slideshow

    /// Its name in the menu.
    public var label: String {
        switch self {
        case .flying: return "Flying workbenches"
        case .workshop: return "Workshop"
        case .solid: return "Plain color"
        case .builtIn: return "Built-in pictures"
        case .slideshow: return "Your photos"
        }
    }

    /// The kind to start with. `saved` is nil until the owner picks one, so a new install opens in color.
    public static func start(saved: String?) -> BackgroundKind {
        saved.flatMap(BackgroundKind.init) ?? .builtIn
    }
}
