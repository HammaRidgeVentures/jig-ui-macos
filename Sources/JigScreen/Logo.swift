import AppKit

/// The picture to the left of the clock. The owner picks the file. It is not copied: a new picture
/// in the same file shows the next time the screen opens.
struct Logo {
    let image: NSImage
    /// The picture fills its box to the corners. The screen rounds those corners, as on an app icon.
    let filled: Bool

    /// Reads a picture: PNG, JPEG, HEIC, SVG, PDF and the rest NSImage knows. Nil when it can't.
    static func load(_ path: String?) -> Logo? {
        guard let path, let image = NSImage(contentsOfFile: path), image.isValid,
              image.size.width > 0, image.size.height > 0 else { return nil }
        return Logo(image: image, filled: cornersAreSolid(image))
    }

    /// Draws the picture small, and looks at its four corners.
    private static func cornersAreSolid(_ image: NSImage) -> Bool {
        let side = 32
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let ends = [0, side - 1]
        return ends.allSatisfy { x in ends.allSatisfy { y in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.9 } }
    }
}
