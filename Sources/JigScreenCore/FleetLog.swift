import Foundation

/// The text of a fleet worker's log window: the worker's own log, then its Claude session's.
public enum FleetLog {
    /// The only folder whose logs the app reads. A status from a web address must not show any other file of this Mac.
    public static var root: String { ("~/.claude/jig/fleet" as NSString).expandingTildeInPath }

    public static func words(for worker: Board.Worker, root: String = FleetLog.root, lines: Int = 80) -> String {
        guard let fleet = worker.fleet else { return "This agent is no fleet worker." }
        var parts: [String] = []
        if let log = readable(fleet.log, root: root) { parts.append("── The worker ──\n" + tail(log, lines)) }
        if let log = readable(fleet.claudeLog, root: root) { parts.append("── Its Claude session ──\n" + tail(log, lines)) }
        if parts.isEmpty {
            let host = fleet.host.map { " on \($0)" } ?? ""
            return "This worker's log is not on this Mac.\n\nRun this\(host):\n    jig fleet log \(fleet.slot) \(fleet.run)"
        }
        return parts.joined(separator: "\n\n")
    }

    /// The file, when it is a .log inside `root`, after links are followed, and can be read.
    public static func readable(_ path: String?, root: String = FleetLog.root) -> URL? {
        guard let path, path.hasSuffix(".log") else { return nil }
        let top = URL(fileURLWithPath: root).resolvingSymlinksInPath().path + "/"
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        guard url.path.hasPrefix(top), FileManager.default.isReadableFile(atPath: url.path) else { return nil }
        return url
    }

    /// The last `count` lines of a file. A big log is read from its end only.
    public static func tail(_ url: URL, _ count: Int) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > 200_000 ? size - 200_000 : 0)
        let data = (try? handle.readToEnd()) ?? Data()
        let all = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
            .split(separator: "\n", omittingEmptySubsequences: false)
        let shown = all.suffix(count).joined(separator: "\n")
        return shown.isEmpty ? "(empty)" : shown
    }
}
