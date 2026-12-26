import Foundation
import JigScreenCore

/// Claude Code on this Mac. The app asks it for its sessions with `claude agents --json`, and changes nothing.
/// Everything but `isHere` runs on the status queue, one load at a time.
enum ClaudeTool {
    /// Someone uses Claude Code on this Mac.
    static var isHere: Bool {
        let files = FileManager.default
        return files.fileExists(atPath: files.homeDirectoryForCurrentUser.appendingPathComponent(".claude").path)
            || places().contains { files.isExecutableFile(atPath: $0) }
    }

    /// The program that answered last. The next load asks it first.
    private static var found: String?
    private static let shell = Shell.ask()
    private static let reader = ClaudeReader(home: shell.config.map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude"))

    /// The status, and each agent's last 12 minutes.
    static func load() throws -> (file: StatusFile, history: [String: [Int]]) {
        let file = reader.status(try sessions(), now: Date())
        return (file, reader.history)
    }

    private static func sessions() throws -> [ClaudeSession] {
        var seen = Set<String>(), any = false
        for path in [found].compactMap({ $0 }) + places() + shell.path.map({ $0 + "/claude" }) {
            guard seen.insert(path).inserted, FileManager.default.isExecutableFile(atPath: path) else { continue }
            any = true
            // `--all` adds the background sessions that are done.
            for arguments in [["agents", "--json", "--all"], ["agents", "--json"]] {
                if let out = run(path, arguments, seconds: 10), let list = try? ClaudeSession.list(out) {
                    found = path
                    return list
                }
            }
        }
        throw StatusStore.Problem(any ? "This Claude Code can't list its sessions. Update it." : "Claude Code is not on this Mac")
    }

    /// The usual places, then the copy inside the Claude desktop app, newest first.
    private static func places() -> [String] {
        let user = FileManager.default.homeDirectoryForCurrentUser
        let usual = [user.path + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
                     user.path + "/.claude/local/claude"]
        let app = user.appendingPathComponent("Library/Application Support/Claude/claude-code")
        func folders(_ url: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        }
        let versions = folders(app).sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        let inApp = versions.flatMap { [$0] + folders($0) }.map { $0.appendingPathComponent("claude.app/Contents/MacOS/claude").path }
        return usual + inApp
    }

    /// Two settings that only the user's own shell knows, because an app does not get them. Asked once.
    private struct Shell {
        /// The folders on the PATH. A Node version manager puts `claude` in one of its own.
        var path: [String] = []
        /// Claude Code's folder, when the user moved it (CLAUDE_CONFIG_DIR).
        var config: String?

        static func ask() -> Shell {
            var answer = Shell()
            let program = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
            let words = #"printf '%s\n' "JIG_PATH=$PATH" "JIG_CONFIG=$CLAUDE_CONFIG_DIR""#
            guard let out = run(program, ["-lic", words], seconds: 5) else { return answer }
            for line in String(decoding: out, as: UTF8.self).split(separator: "\n") {
                if line.hasPrefix("JIG_PATH=") {
                    answer.path = line.dropFirst(9).split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
                } else if line.hasPrefix("JIG_CONFIG=/") {
                    answer.config = String(line.dropFirst(11))
                }
            }
            return answer
        }
    }

    /// Runs a program and gives what it printed. Nil: it failed, or it took too long and was stopped.
    /// It prints into a file, not a pipe: a job that a shell's profile leaves running would hold a pipe open.
    private static func run(_ path: String, _ arguments: [String], seconds: Double) -> Data? {
        let files = FileManager.default
        let out = files.temporaryDirectory.appendingPathComponent("jig-screen-\(UUID().uuidString)")
        guard files.createFile(atPath: out.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let handle = try? FileHandle(forWritingTo: out) else { return nil }
        defer { try? handle.close(); try? files.removeItem(at: out) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.currentDirectoryURL = files.homeDirectoryForCurrentUser
        // An app has a bare PATH. A `claude` from npm is a script that needs `node` beside it.
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = [(path as NSString).deletingLastPathComponent, "/opt/homebrew/bin", "/usr/local/bin",
                               environment["PATH"] ?? "/usr/bin:/bin"].joined(separator: ":")
        if arguments.first == "agents", let config = shell.config { environment["CLAUDE_CONFIG_DIR"] = config }
        process.environment = environment
        process.standardOutput = handle
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        do { try process.run() } catch { return nil }
        guard ended.wait(timeout: .now() + seconds) == .success else {
            // An interactive shell ignores a polite stop.
            kill(process.processIdentifier, SIGKILL)
            return nil
        }
        return process.terminationStatus == 0 ? try? Data(contentsOf: out) : nil
    }
}
