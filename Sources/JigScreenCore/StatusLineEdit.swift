import Foundation

/// The change to Claude Code's settings that puts the app's step in its status line, and takes it out again.
/// The step keeps Claude's plan limits for the screen, then runs the status line that was there before.
public enum StatusLineEdit {
    public enum Problem: Error, Equatable { case notJSON }

    /// The settings with the step in the status line, and the old `statusLine` to put back later ("null": none).
    /// A step that is in already changes nothing.
    public static func on(_ settings: Data?, step: String) throws -> (settings: Data, before: Data) {
        var json = try object(settings)
        let old = json["statusLine"] as? [String: Any]
        if old?["command"] as? String == step { return (try write(json), Data("null".utf8)) }
        var line = old ?? [:]
        line["type"] = "command"
        line["command"] = step
        json["statusLine"] = line
        let before = try old.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .withoutEscapingSlashes]) }
        return (try write(json), before ?? Data("null".utf8))
    }

    /// The settings with the old status line back. Nil: the step is not there, because someone changed the
    /// status line since. Then nothing changes: their own line stays.
    public static func off(_ settings: Data?, step: String, before: Data?) throws -> Data? {
        var json = try object(settings)
        guard (json["statusLine"] as? [String: Any])?["command"] as? String == step else { return nil }
        if let before, let old = try? JSONSerialization.jsonObject(with: before) as? [String: Any] {
            json["statusLine"] = old
        } else {
            json.removeValue(forKey: "statusLine")
        }
        return try write(json)
    }

    /// The command of the status line that was there before. Nil: none.
    public static func command(in before: Data?) -> String? {
        guard let before, let old = try? JSONSerialization.jsonObject(with: before) as? [String: Any] else { return nil }
        return old["command"] as? String
    }

    /// The step is in the status line now.
    public static func isOn(_ settings: Data?, step: String) -> Bool {
        guard let json = try? object(settings) else { return false }
        return (json["statusLine"] as? [String: Any])?["command"] as? String == step
    }

    private static func object(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.allSatisfy({ [0x20, 0x0A, 0x0D, 0x09].contains($0) }) else { return [:] }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem.notJSON }
        return json
    }

    private static func write(_ json: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) + Data("\n".utf8)
    }
}
