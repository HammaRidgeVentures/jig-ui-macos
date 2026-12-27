import JigScreenCore
import SwiftUI

/// A screensaver: what the screen shows behind the clock and the panel. To add one: add a case to
/// `BackgroundKind`, write a type that conforms, and list it in `Backgrounds.all`. The menu lists every kind.
protocol SaverBackground {
    /// The value kept in the settings.
    var kind: BackgroundKind { get }
    /// True when text over it needs a dark backing: a photo can be any color.
    var needsBacking: Bool { get }
    /// `muted`: something waits on the owner, so the background gives up its color and amber is the only one.
    func view(screenIndex: Int, muted: Bool) -> AnyView
}

enum Backgrounds {
    static func all(_ settings: Settings) -> [SaverBackground] {
        [WorkshopBackground(),
         SolidBackground(color: Color(nsColor: NSColor(hex: settings.solidColor))),
         SlideshowBackground(kind: .builtIn, folder: builtInFolder, seconds: settings.secondsPerPhoto,
                             fallback: Color(nsColor: NSColor(hex: settings.solidColor))),
         SlideshowBackground(kind: .slideshow, folder: settings.photoFolder, seconds: settings.secondsPerPhoto,
                             fallback: Color(nsColor: NSColor(hex: settings.solidColor)))]
    }

    /// The pictures that ship with the app. A build that is not in an app bundle reads them from the repo.
    static let builtInFolder: String = {
        let shipped = Bundle.main.resourceURL?.appendingPathComponent("photos").path
        return shipped.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil } ?? "mock/photos"
    }()

    static func current(_ settings: Settings) -> SaverBackground {
        let all = all(settings)
        return all.first { $0.kind == settings.background } ?? all[1]
    }
}

struct SolidBackground: SaverBackground {
    let color: Color
    var kind: BackgroundKind { .solid }
    var needsBacking: Bool { false }
    func view(screenIndex: Int, muted: Bool) -> AnyView { AnyView(color) }
}
