import Foundation

/// Jig's page in the store. Each link to it carries a tag that says which link it was, so the store
/// can count the visits from each. The app itself sends nothing: the browser opens the page.
public enum JigPage {
    /// Where the link is. The raw value is its tag: lower-case letters, digits and dashes only.
    public enum Place: String, CaseIterable {
        case blocked, menu
    }

    /// The store counts a visit only when the source, the medium and the campaign are all there.
    public static func url(from place: Place) -> URL {
        URL(string: "https://hammaridge.gumroad.com/l/jig?utm_source=jig-screen&utm_medium=app&utm_campaign=free-screen&utm_content=\(place.rawValue)")!
    }
}
