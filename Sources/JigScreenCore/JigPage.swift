import Foundation

/// Jig's own page. Each link to it carries a tag that says which link it was, so the page can count
/// the visits from each. The app itself sends nothing: the browser opens the page.
public enum JigPage {
    /// Where the link is. The raw value is its tag: lower-case letters, digits and dashes only.
    public enum Place: String, CaseIterable {
        case blocked, menu
    }

    /// A visit counts for this app only when the source, the medium and the campaign are all there.
    public static func url(from place: Place) -> URL {
        URL(string: "https://hammaridgeventures.com/jig?utm_source=jig-screen&utm_medium=app&utm_campaign=free-screen&utm_content=\(place.rawValue)")!
    }
}
