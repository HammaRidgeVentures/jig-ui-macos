import Foundation
import JigScreenCore

/// The app's step in Claude Code's status line: the menu's "Plan limits" switch. Off at first.
/// Claude Code sends the plan limits to a status line only. On: `~/.claude/settings.json` runs the step, which
/// keeps each session's last reading here, then runs the status line that was there before. Off: that one is back.
/// Jig's own status line keeps them too, so a Mac with Jig needs no step.
enum StatusLineStep {
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Jig Screen", isDirectory: true)
    private static var script: URL { folder.appendingPathComponent("status-line.sh") }
    private static var before: URL { folder.appendingPathComponent("status-line-before.json") }
    private static var oldCommand: URL { folder.appendingPathComponent("status-line-command") }
    /// The settings as the step wrote them. Still the same at "off": the copy from before goes back, byte for byte.
    private static var written: URL { folder.appendingPathComponent("settings-written.json") }
    private static var readings: URL { folder.appendingPathComponent("limits", isDirectory: true) }

    /// The command in the settings. The path has a space, so it is in quotes.
    static var command: String { "sh \"\(script.path)\"" }

    /// Claude Code's settings file. A link (a settings folder kept in sync) is followed, so the link stays.
    static var settingsFile: URL {
        let config = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        return config.appendingPathComponent("settings.json").resolvingSymlinksInPath()
    }

    static var isOn: Bool { StatusLineEdit.isOn(try? Data(contentsOf: settingsFile), step: command) }

    /// Puts the step in. A copy of the settings as they were stays beside them, as `settings.json.jig-screen`.
    static func turnOn() throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(scriptText.utf8).write(to: script, options: .atomic)
        let current = try? Data(contentsOf: settingsFile)
        let (settings, old) = try StatusLineEdit.on(current, step: command)
        if StatusLineEdit.isOn(current, step: command) { return }
        if let current { try current.write(to: settingsFile.appendingPathExtension("jig-screen"), options: .atomic) }
        try old.write(to: before, options: .atomic)
        try Data((StatusLineEdit.command(in: old) ?? "").utf8).write(to: oldCommand, options: .atomic)
        try files.createDirectory(at: settingsFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try settings.write(to: settingsFile, options: .atomic)
        try settings.write(to: written, options: .atomic)
    }

    /// Takes the step out and puts the old status line back. A status line someone changed since stays as it is.
    static func turnOff() throws {
        let current = try? Data(contentsOf: settingsFile)
        let copy = settingsFile.appendingPathExtension("jig-screen")
        if let current, current == (try? Data(contentsOf: written)), let old = try? Data(contentsOf: copy),
           StatusLineEdit.isOn(current, step: command) {
            try old.write(to: settingsFile, options: .atomic)
        } else if let settings = try StatusLineEdit.off(current, step: command, before: try? Data(contentsOf: before)) {
            try settings.write(to: settingsFile, options: .atomic)
        }
        try? FileManager.default.removeItem(at: readings)
        try? FileManager.default.removeItem(at: written)
    }

    /// The newest reading the step kept. Its time is when its session's transcript last changed: the last reply.
    /// A session gone for 8 days is forgotten.
    static func reading(now: Date = Date()) -> PlanLimits? {
        let files = FileManager.default
        guard let names = try? files.contentsOfDirectory(at: readings, includingPropertiesForKeys: [.contentModificationDateKey]) else { return nil }
        var newest: PlanLimits?
        for url in names where url.pathExtension == "json" {
            let changed = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let changed, now.timeIntervalSince(changed) > 8 * 86400 { try? files.removeItem(at: url); continue }
            guard let data = try? Data(contentsOf: url) else { continue }
            let transcript = PlanLimits.transcript(in: data)
                .flatMap { try? files.attributesOfItem(atPath: $0)[.modificationDate] as? Date }
            newest = PlanLimits.newer(newest, PlanLimits.statusLine(data, at: transcript ?? changed))
        }
        return newest
    }

    private static let scriptText = """
    #!/bin/sh
    # Jig Screen's step in Claude Code's status line. It keeps Claude's plan limits for the screen,
    # then runs the status line you had before. Turn it off in Jig Screen's menu: Plan limits.
    dir=$(cd "$(dirname "$0")" && pwd)
    input=$(cat)
    case "$input" in *'"rate_limits"'*)
      id=$(printf '%s' "$input" | tr -d '\\n' | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\\([A-Za-z0-9_-]*\\)".*/\\1/p')
      if [ -n "$id" ] && mkdir -p "$dir/limits"; then
        printf '%s' "$input" >"$dir/limits/$id.tmp" && mv -f "$dir/limits/$id.tmp" "$dir/limits/$id.json"
      fi ;;
    esac
    old=$(cat "$dir/status-line-command" 2>/dev/null)
    [ -n "$old" ] && printf '%s' "$input" | /bin/sh -c "$old"
    exit 0

    """
}
