/// What is behind the clock and the panel. The raw value is kept in the settings.
public enum BackgroundKind: String {
    case solid
    /// The pictures that ship with the app.
    case builtIn
    /// The owner's own folder of photos.
    case slideshow

    /// The kind to start with. `saved` is nil until the owner picks one, so a new install opens in color.
    public static func start(saved: String?) -> BackgroundKind {
        saved.flatMap(BackgroundKind.init) ?? .builtIn
    }
}
