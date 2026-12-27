import Foundation

/// One session as `claude agents --json` lists it. That command is Claude Code's own way for another
/// program to read what its sessions do. Every field can be missing.
public struct ClaudeSession: Decodable, Equatable {
    public var sessionId: String?
    /// The process. Nil: a background session with no process now.
    public var pid: Int?
    public var cwd: String?
    /// "interactive" or "background".
    public var kind: String?
    public var name: String?
    /// Milliseconds since 1970.
    public var startedAt: Double?
    /// busy, waiting or idle.
    public var status: String?
    /// "permission prompt", "input needed" and so on, while `status` is waiting.
    public var waitingFor: String?
    /// A background session's state: working, blocked, done, failed or stopped.
    public var state: String?

    /// Reads the command's answer: a JSON array. An entry in a shape this app doesn't know is left out.
    public static func list(_ data: Data) throws -> [ClaudeSession] {
        struct Loose: Decodable {
            var session: ClaudeSession?
            init(from decoder: Decoder) throws { session = try? ClaudeSession(from: decoder) }
        }
        return try JSONDecoder().decode([Loose].self, from: data).compactMap(\.session)
    }
}

/// Turns Claude Code's own list of sessions into the status the screen shows. It needs no plugin and no hook.
///
/// The list says which sessions work, wait or rest. Two more places add detail, and the screen does
/// without them when they are missing or change shape, because Claude Code calls both internal:
/// - the session's small file (`~/.claude/sessions/<pid>.json`): when its state last changed;
/// - its transcript: the tools it called, and when. Only tool names and times are read from it.
///
/// It keeps its place in each transcript from one load to the next. Use one reader, from one thread at a time.
public final class ClaudeReader {
    /// A session at rest shows under "Done" for this long. A failed one counts for as long.
    static let restingFor: TimeInterval = 24 * 3600
    /// A background session that waits, with no process, shows for this long. An older one was given up.
    static let blockedFor: TimeInterval = 7 * 24 * 3600

    private let home: URL
    private var transcripts: [String: Transcript] = [:]
    /// Session id → its name on the screen. It stays the same while the session lives.
    private var names: [String: String] = [:]

    /// `home` is Claude Code's folder, `~/.claude`.
    public init(home: URL) { self.home = home }

    /// Each agent's tool calls in the last minutes, oldest first, by the agent's name. Read it after `status`.
    public private(set) var history: [String: [Int]] = [:]

    public func status(_ sessions: [ClaudeSession], now: Date) -> StatusFile {
        var items: [StatusFile.Item] = []
        var agents: [StatusFile.Agent] = []
        var bars: [String: [Int]] = [:]
        let known = sessions.filter { $0.sessionId?.isEmpty == false }
            .sorted { ($0.startedAt ?? 0, $0.sessionId!) < ($1.startedAt ?? 0, $1.sessionId!) }
        let alive = Set(known.compactMap(\.sessionId))
        transcripts = transcripts.filter { alive.contains($0.key) }
        names = names.filter { alive.contains($0.key) }

        for session in known {
            let id = session.sessionId!
            guard let state = ClaudeReader.state(of: session) else { continue }
            let notes = Notes.read(session, home: home)
            let transcript = transcripts[id] ?? Transcript()
            transcripts[id] = transcript
            transcript.read(id: id, cwd: session.cwd, home: home, now: now)

            let started = session.startedAt.map { Date(timeIntervalSince1970: $0 / 1000) }
            let changed = notes.changedAt ?? transcript.lastMove ?? started
            // The list keeps every background session there ever was. An old one is not news.
            let age = changed.map { now.timeIntervalSince($0) } ?? (session.pid == nil ? .infinity : 0)
            let item = "session:\(id)"
            switch state {
            case .waitingUser:
                if session.pid == nil, age > ClaudeReader.blockedFor { continue }
                // A turn that ended with an ask is a question. So is a prompt for words.
                let asks = session.status == "idle" || session.waitingFor == "input needed"
                items.append(.init(id: item, title: title(session, notes), kind: asks ? .question : .approval,
                                   state: .waitingUser, agent: name(id, session.cwd), waitingSince: changed,
                                   reason: ClaudeReader.reason(session.waitingFor)))
            case .working:
                let agent = name(id, session.cwd)
                items.append(.init(id: item, title: title(session, notes), kind: .task, state: .working, agent: agent,
                                   startedAt: notes.promptedAt ?? changed))
                // A turn that has only just begun has called nothing yet: its start is its first sign of life.
                let beat = [transcript.lastMove, notes.promptedAt, notes.changedAt].compactMap { $0 }.max() ?? started
                // Between two steps (a loop, a wait for a build) a session is quiet, and that is no stall.
                let between = session.status != "busy"
                agents.append(.init(name: agent, currentItemId: item, lastHeartbeat: between ? nil : beat,
                                    activity: transcript.activity, toolCalls: transcript.calls, background: between))
                bars[agent] = transcript.bars(at: now)
            case .done:
                // A session that was opened and never used is not done work.
                guard transcript.hasWorked || session.state == "done", age <= ClaudeReader.restingFor else { continue }
                items.append(.init(id: item, title: title(session, notes), kind: .task, state: .done,
                                   agent: name(id, session.cwd), completedAt: changed))
            default:
                guard age <= ClaudeReader.restingFor else { continue }
                items.append(.init(id: item, title: title(session, notes), kind: .task, state: state, completedAt: changed))
            }
        }
        history = bars
        return StatusFile(updatedAt: now, items: items, agents: agents, queue: false)
    }

    /// Which of the screen's lists a session belongs to. Nil: none.
    static func state(of session: ClaudeSession) -> StatusFile.State? {
        // A live process knows best. A background session with none has only its last state.
        switch session.status {
        case "busy": return .working
        case "waiting": return .waitingUser
        case "idle" where session.state == nil || session.state == "done":
            // Its turn ended. A light on its title says how: it asks you, or work it left still runs.
            switch light(of: session.name) {
            case "🔴": return .waitingUser
            case "🔵": return .working
            default: return .done
            }
        default: break
        }
        switch session.state {
        case "working": return .working
        case "blocked": return .waitingUser
        case "done": return .done
        case "failed": return .failed
        default: return nil
        }
    }

    /// The light a session's title starts with: 🔴, 🔵 or 🟢. Jig puts it there when a turn ends.
    static func light(of name: String?) -> Character? {
        guard let first = name?.drop(while: \.isWhitespace).first, "🔴🔵🟢".contains(first) else { return nil }
        return first
    }

    /// Why it waits, in plain words.
    static func reason(_ waitingFor: String?) -> String {
        switch waitingFor {
        case "permission prompt", "sandbox request": return "needs your permission"
        case "input needed": return "asks you a question"
        case "dialog open": return "has a dialog open"
        default: return "waits for you"
        }
    }

    private func title(_ session: ClaudeSession, _ notes: Notes) -> String {
        // The light says which list the session is on. It is no part of the title.
        let words = (session.name ?? "").components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        let name = (ClaudeReader.light(of: words.first) == nil ? words : [String(words[0].dropFirst())] + words.dropFirst())
            .filter { !$0.isEmpty }.joined(separator: " ")
        // Before it has a title, a session's name is made from its folder's name. That says nothing here.
        return name.isEmpty || notes.nameIsMadeUp ? "New session" : name
    }

    /// The session's name on the screen: its project, with a number from the second session on.
    private func name(_ id: String, _ cwd: String?) -> String {
        if let name = names[id] { return name }
        let project = ClaudeReader.project(of: cwd)
        let taken = Set(names.values)
        var name = project, n = 2
        while taken.contains(name) { name = "\(project) \(n)"; n += 1 }
        names[id] = name
        return name
    }

    /// The project a folder belongs to: its repo's folder name. A git worktree counts as the repo it came from.
    public static func project(of cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "session" }
        let start = URL(fileURLWithPath: cwd).standardizedFileURL
        // Claude Code's own worktrees say it in their path, also after the folder is gone.
        if let range = start.path.range(of: "/.claude/worktrees/") {
            return URL(fileURLWithPath: String(start.path[..<range.lowerBound])).lastPathComponent
        }
        let files = FileManager.default
        var folder = start
        while folder.path != "/" {
            let git = folder.appendingPathComponent(".git")
            var isFolder: ObjCBool = false
            if files.fileExists(atPath: git.path, isDirectory: &isFolder) {
                if !isFolder.boolValue, let text = try? String(contentsOf: git, encoding: .utf8),
                   let end = text.range(of: "/.git/worktrees/"), let begin = text.range(of: "gitdir: "),
                   begin.upperBound < end.lowerBound {
                    return URL(fileURLWithPath: String(text[begin.upperBound..<end.lowerBound])).lastPathComponent
                }
                // A home folder kept in git is no project.
                if folder.path != files.homeDirectoryForCurrentUser.path { return folder.lastPathComponent }
                break
            }
            folder.deleteLastPathComponent()
        }
        if start.path == files.homeDirectoryForCurrentUser.path { return "home" }
        return start.path == "/" ? "session" : start.lastPathComponent
    }

    /// The times in the small file Claude Code keeps for a session. Every one can be missing.
    private struct Notes {
        var changedAt: Date?
        var promptedAt: Date?
        var nameIsMadeUp = false

        static func read(_ session: ClaudeSession, home: URL) -> Notes {
            var notes = Notes()
            func object(_ path: String) -> [String: Any]? {
                (try? Data(contentsOf: home.appendingPathComponent(path)))
                    .flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            }
            if let pid = session.pid, let file = object("sessions/\(pid).json"), file["sessionId"] as? String == session.sessionId {
                func date(_ key: String) -> Date? { (file[key] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } }
                notes.changedAt = date("statusUpdatedAt")
                notes.promptedAt = date("promptedAt")
                notes.nameIsMadeUp = file["nameSource"] as? String == "derived"
            } else if session.pid == nil, let id = session.sessionId?.prefix(8), id.allSatisfy(\.isHexDigit),
                      let file = object("jobs/\(id)/state.json") {
                notes.changedAt = (file["updatedAt"] as? String).flatMap(Transcript.date)
            }
            return notes
        }
    }
}

/// What the screen takes from one session's transcript: its tool calls and their times, never its words.
/// It reads the end of the file once, and after that only what was added.
final class Transcript {
    /// How much of a long transcript the first read takes. A busy session's last 12 minutes fit in it.
    static let firstRead: UInt64 = 4_000_000

    private(set) var calls = 0
    /// The name of the tool it called last, or "" while it thinks. Nil: no tool seen yet.
    private(set) var activity: String?
    /// The last line that the session or one of its helper agents wrote.
    private(set) var lastMove: Date?
    /// Claude has answered at least once.
    private(set) var hasWorked = false

    private var file: URL?
    private var offset: UInt64 = 0
    /// Minute number → tool calls.
    private var minutes: [Int: Int] = [:]
    private var openCall: String?

    func read(id: String, cwd: String?, home: URL, now: Date) {
        if file.map({ !FileManager.default.fileExists(atPath: $0.path) }) ?? true { file = Transcript.find(id, cwd, home) }
        guard let file, let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        // A file that got shorter was written anew: start over.
        if size < offset { offset = 0 }
        var skipFirstLine = false
        if offset == 0, size > Transcript.firstRead { offset = size - Transcript.firstRead; skipFirstLine = true }
        if size > offset, (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.readToEnd(),
           let end = data.lastIndex(of: UInt8(ascii: "\n")) {
            // The last line may still be half written: leave it for the next read.
            offset += UInt64(end - data.startIndex + 1)
            for line in data[...end].split(separator: UInt8(ascii: "\n")).dropFirst(skipFirstLine ? 1 : 0) { take(line) }
        }
        activity = openCall ?? (hasWorked ? "" : nil)
        helpers(of: file, now: now)
        let oldest = Transcript.minute(now) - 30
        minutes = minutes.filter { $0.key > oldest }
    }

    private static let marks = [Data(#""type":"assistant""#.utf8), Data(#""type":"user""#.utf8)]

    private func take(_ line: Data) {
        // Most of a transcript's bytes are other kinds of line. Look before the costly read.
        guard Transcript.marks.contains(where: { line.range(of: $0) != nil }),
              let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let type = object["type"] as? String, type == "assistant" || type == "user",
              object["isSidechain"] as? Bool != true else { return }
        let time = (object["timestamp"] as? String).flatMap(Transcript.date)
        if let time { lastMove = max(lastMove ?? time, time) }
        let blocks = (object["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        if type == "assistant" {
            hasWorked = true
            openCall = nil
            for block in blocks where block["type"] as? String == "tool_use" {
                calls += 1
                openCall = block["name"] as? String
                if let time { minutes[Transcript.minute(time), default: 0] += 1 }
            }
        } else {
            openCall = nil
        }
    }

    /// A session that waits for its helper agents writes nothing itself. Their files say it is alive.
    private func helpers(of file: URL, now: Date) {
        let folder = file.deletingPathExtension().appendingPathComponent("subagents")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let newest = files.filter { $0.pathExtension == "jsonl" }
            .compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.max()
        if let newest, newest <= now { lastMove = max(lastMove ?? newest, newest) }
    }

    func bars(at now: Date, count: Int = 12) -> [Int] {
        let index = Transcript.minute(now)
        return (0..<count).map { minutes[index - (count - 1) + $0] ?? 0 }
    }

    private static func minute(_ date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate / ActivityLog.minute) }

    /// The transcript sits in a folder named after the place the session began. A session can move after that.
    private static func find(_ id: String, _ cwd: String?, _ home: URL) -> URL? {
        guard id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        let files = FileManager.default
        let projects = home.appendingPathComponent("projects")
        if let cwd {
            let slug = String(cwd.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
            let likely = projects.appendingPathComponent(slug).appendingPathComponent("\(id).jsonl")
            if files.fileExists(atPath: likely.path) { return likely }
        }
        for folder in (try? files.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? [] {
            let file = folder.appendingPathComponent("\(id).jsonl")
            if files.fileExists(atPath: file.path) { return file }
        }
        return nil
    }

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain = ISO8601DateFormatter()
    static func date(_ text: String) -> Date? { fractional.date(from: text) ?? plain.date(from: text) }
}
