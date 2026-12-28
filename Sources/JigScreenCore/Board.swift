import Foundation

/// What the panel shows, worked out from a status file at one moment.
///
/// It sorts every session into one of three: blocked on the owner, working, or done. Then it
/// counts the issues outside the sessions: the ones that wait on the owner, the ones to do,
/// and the ones shipped today.
public struct Board: Equatable {
    /// A session that is blocked on the owner: at a question, a plan or a permission prompt,
    /// or stopped with an ask.
    public struct Wait: Equatable, Identifiable {
        public var id: String
        public var title: String
        public var kind: StatusFile.Kind
        public var since: Date?
        /// The session's name. Nil: not known.
        public var agent: String?
        /// The issue the session works on, short: "#42". Nil: none.
        public var issue: String?

        /// Why it waits: "needs your permission". Nil: the title says it.
        public var reason: String?
        /// How many tools the session has called, and when its work started. Nil: not known.
        public var calls: Int? = nil
        public var started: Date? = nil

        /// The small line under the title: its project, its issue and why it waits, "shop · #42".
        public var origin: String { [agent.map(Board.project(of:)), issue, reason].compactMap { $0 }.joined(separator: " · ") }
    }

    /// A session that is done and waits to be archived.
    public struct Finished: Equatable, Identifiable {
        public var id: String
        public var title: String
        public var agent: String?
        public var since: Date?
    }

    public struct Worker: Equatable, Identifiable {
        public var id: String { name }
        /// Its own name: a session's is its repo, with a number from the second one on ("shop 2").
        /// A fleet worker's is its repo and slot: "shop worker 2". The screen shows the project, not this.
        public var name: String
        /// The project it works in: "shop". The screen names it once, with its agents under it.
        public var project: String
        public var task: String
        public var since: Date?
        public var stalled: Bool
        public var heartbeat: Date?
        /// What the agent is doing now, in plain words: "running a command". Nil: not known.
        public var action: String?
        /// The issue the agent works on, short: "#42". Nil: the session has no issue.
        public var issue: String?
        /// Its turn ended and work it started still runs. It calls no tool, so it has no heartbeat.
        public var background: Bool = false
        /// The agent's name in the status file. Its strip of tool calls is kept under it.
        public var agent: String? = nil
        /// A fleet worker: which one, and where its logs are. Nil: a session someone started.
        public var fleet: FleetInfo? = nil
        /// How many tools the agent has called so far. Nil: not known.
        public var calls: Int? = nil

        /// Every field. Public, for the checks.
        public init(name: String, task: String, since: Date?, stalled: Bool, heartbeat: Date?, action: String? = nil,
                    issue: String? = nil, background: Bool = false, agent: String? = nil, fleet: Board.FleetInfo? = nil,
                    project: String? = nil) {
            self.name = name
            self.project = project ?? Board.project(of: name)
            self.task = task
            self.since = since
            self.stalled = stalled
            self.heartbeat = heartbeat
            self.action = action
            self.issue = issue
            self.background = background
            self.agent = agent
            self.fleet = fleet
        }

        /// The task with its issue in front: "#42 · Fix the cart total".
        public var line: String { issue.map { "\($0) · \(task)" } ?? task }

        /// How lively the agent is at `now`. The screen's pulse follows it. Jig's word "stuck" wins.
        public func pulse(at now: Date) -> Pulse {
            if fleet?.stuck == true { return .stalled }
            return background ? .steady : Pulse(heartbeat: heartbeat, now: now)
        }
    }

    /// One project under "Working", and the agents at work in it.
    public struct Group: Equatable, Identifiable {
        public var id: String { project }
        public var project: String
        public var workers: [Worker]
    }

    /// What the screen knows of a fleet worker beyond a session.
    public struct FleetInfo: Equatable {
        public init(run: String, slot: Int, host: String? = nil, stuck: Bool = false, log: String? = nil, claudeLog: String? = nil) {
            self.run = run
            self.slot = slot
            self.host = host
            self.stuck = stuck
            self.log = log
            self.claudeLog = claudeLog
        }
        public var run: String
        public var slot: Int
        public var host: String?
        /// Jig says the worker made no move for 10 minutes.
        public var stuck: Bool
        public var log: String?
        public var claudeLog: String?
    }

    /// One fleet run, as one line under "Working": where it runs, and how many of its slots are at work.
    public struct FleetLine: Equatable, Identifiable {
        public var id: String { run }
        public var run: String
        /// "shop fleet".
        public var name: String
        /// The computer it runs on. Nil: not known.
        public var host: String?
        public var width: Int
        public var working: Int
        /// Live workers with no issue.
        public var empty: Int
        /// It takes no new issue, so an empty slot is right.
        public var stopping: Bool
        /// Since when its longest empty slot has no issue. Nil: none is empty, or the time is not known.
        public var emptySince: Date?

        init(_ fleet: StatusFile.Fleet) {
            let idle = fleet.workers.filter { $0.state == "picking" || $0.state == "waiting" }
            run = fleet.run
            name = fleet.repo.map { "\($0) fleet" } ?? "fleet"
            host = fleet.host
            width = fleet.width ?? fleet.workers.count
            working = fleet.working ?? fleet.workers.filter { $0.state == "working" }.count
            empty = fleet.emptySlots ?? idle.count
            stopping = fleet.stopping ?? false
            emptySince = idle.compactMap(\.since).min()
        }

        /// A slot has had no issue for more than 2 minutes, and the run still takes issues: that is time lost.
        public func losesTime(at now: Date) -> Bool {
            guard empty > 0, !stopping, let emptySince else { return false }
            return now.timeIntervalSince(emptySince) > Board.emptyAfter
        }
    }

    /// One repo's issues, as one row under the counts.
    public struct RepoCount: Equatable, Identifiable {
        /// Its name in the status file: "acme/shop", or "acme/shop#label".
        public var id: String
        /// Its short name: "shop".
        public var name: String
        public var ready: Int
        public var decisions: Int
        public var alerts: Int
        /// Jig can open a session in this repo: a click on its to-do count starts work there.
        public var canStart: Bool = false

        /// What a click on its to-do count starts. Nil: nothing to do, or no session can open there.
        public var start: Start? { canStart && ready > 0 ? Start(repo: id, count: ready) : nil }
    }

    /// A start on a repo's issues to do: `jig start <repo> --next <count>`.
    public struct Start: Equatable {
        /// The repo's name in the status file: "acme/shop", or "acme/shop#label".
        public var repo: String
        public var count: Int
        public init(repo: String, count: Int) { self.repo = repo; self.count = count }
    }

    /// How long ago an agent last called a tool, as four steps.
    public enum Pulse: Equatable {
        /// A tool call in the last 30 seconds.
        case active
        /// Up to 3 minutes: it is thinking, or one long step runs. Also when no heartbeat is known.
        case steady
        /// Up to 10 minutes with no tool call.
        case quiet
        /// More than 10 minutes.
        case stalled

        public init(heartbeat: Date?, now: Date) {
            guard let heartbeat else { self = .steady; return }
            let age = now.timeIntervalSince(heartbeat)
            if age > Board.stallAfter { self = .stalled }
            else if age > 180 { self = .quiet }
            else if age > 30 { self = .steady }
            else { self = .active }
        }
    }

    /// An agent is stalled when its last heartbeat is older than this.
    public static let stallAfter: TimeInterval = 10 * 60
    /// The panel dims when the data is older than this.
    public static let staleAfter: TimeInterval = 2 * 60

    /// An empty fleet slot is time lost after this.
    public static let emptyAfter: TimeInterval = 2 * 60

    /// The sessions blocked on the owner, longest wait first.
    public var blocked: [Wait]
    public var workers: [Worker]
    /// The fleet runs, one line each.
    public var fleets: [FleetLine]
    /// The sessions that are done, newest first.
    public var finished: [Finished]
    /// Issues that wait on the owner, outside every session.
    public var decisions: Int
    /// Issues an agent can take.
    public var queued: Int
    /// Issues closed today, by the calendar's day.
    public var shipped: Int
    public var failed: Int
    /// Each repo that has an issue to do, one that waits on the owner, or an alert. Empty when there is one
    /// repo in all: the counts say the same.
    public var repos: [RepoCount]
    /// What a click on the total "To do" starts: the repo with the most to do that a session can open in.
    /// Nil: nothing to do, or no such repo.
    public var start: Start?
    /// There is a list of issues behind the sessions, so the panel shows its counts.
    public var hasQueue: Bool
    public var updatedAt: Date
    /// Claude's plan limits that show, the 5-hour one first. Empty: no reading.
    public var limits: [PlanLimits.Shown] = []
    /// When that reading came. Nil: not known.
    public var limitsAt: Date?
    /// The reading is old: the panel dims it and says its age.
    public var limitsOld = false

    /// Everything that waits on the owner: the blocked sessions and the issues.
    public var waitingCount: Int { blocked.count + decisions }

    /// "owner/name#42" → "#42". Nil for an id that is no issue.
    public static func shortIssue(_ id: String?) -> String? {
        guard let id, !id.hasPrefix("session:"), let hash = id.lastIndex(of: "#"),
              !id[id.index(after: hash)...].isEmpty, id[id.index(after: hash)...].allSatisfy(\.isNumber) else { return nil }
        return String(id[hash...])
    }

    /// A session's project: its name without the number Jig gives the second session of one repo.
    /// "shop 2" → "shop".
    public static func project(of name: String) -> String {
        guard let space = name.lastIndex(of: " "), space != name.startIndex else { return name }
        let number = name[name.index(after: space)...]
        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return name }
        return String(name[..<space])
    }

    /// An item that is a session, not an issue: Jig gives it the id "session:<id>", and only a
    /// session's waiting or done item names an agent.
    private static func isSession(_ item: StatusFile.Item) -> Bool {
        item.id.hasPrefix("session:") || item.agent != nil
    }

    /// A session waits on the owner, so the background turns gray. A question in the inbox does not
    /// count: it has its amber count, and the gray always agrees with the Blocked list.
    public static func turnsGray(_ status: StatusFile) -> Bool {
        status.items.contains { $0.state == .waitingUser && isSession($0) }
    }

    public init(_ status: StatusFile, now: Date, calendar: Calendar = .current) {
        let waits = status.items
            .filter { $0.state == .waitingUser }
            .sorted { ($0.waitingSince ?? .distantFuture) < ($1.waitingSince ?? .distantFuture) }
        let sessionWaits = waits.filter(Board.isSession)
        let byID = Dictionary(status.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        blocked = sessionWaits.map { item in
            let agent = status.agents.first { $0.name == item.agent }
            return Wait(id: item.id, title: item.title, kind: item.kind, since: item.waitingSince, agent: item.agent,
                        issue: Board.shortIssue(item.issue), reason: item.reason, calls: agent?.toolCalls,
                        started: item.startedAt ?? agent?.currentItemId.flatMap { byID[$0]?.startedAt })
        }
        decisions = waits.count - sessionWaits.count

        // An agent that waits on the owner is not working: it shows above, not here.
        let waitingAgents = Set(waits.compactMap(\.agent))
        let sessions = status.agents
            .filter { !waitingAgents.contains($0.name) && $0.fleet == nil }
            .map { agent in
                let item = agent.currentItemId.flatMap { byID[$0] }
                let background = agent.background ?? false
                let heartbeat = background ? nil : agent.lastHeartbeat
                let stalled = heartbeat.map { now.timeIntervalSince($0) > Board.stallAfter } ?? false
                var worker = Worker(name: agent.name, task: item?.title ?? "—", since: item?.startedAt, stalled: stalled,
                                    heartbeat: heartbeat, action: Activity.words(for: agent.activity),
                                    issue: Board.shortIssue(agent.currentItemId), background: background, agent: agent.name)
                worker.calls = agent.toolCalls
                return worker
            }
        workers = (sessions + Board.fleetWorkers(status, byID: byID, now: now))
            .sorted { a, b in
                if a.stalled != b.stalled { return a.stalled }
                return (a.since ?? .distantFuture) < (b.since ?? .distantFuture)
            }

        let done = status.items.filter { $0.state == .done }
        finished = done.filter(Board.isSession)
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
            .map { Finished(id: $0.id, title: $0.title, agent: $0.agent, since: $0.completedAt) }
        shipped = done.filter { item in
            !Board.isSession(item) && item.completedAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        }.count

        queued = status.items.filter { $0.state == .queued }.count
        failed = status.items.filter { $0.state == .failed }.count
        hasQueue = status.queue ?? true
        fleets = (status.fleets ?? []).map(FleetLine.init)
        let counts = status.queue ?? true ? status.counts ?? [:] : [:]
        repos = Board.repos(counts, startable: status.startable ?? [])
        start = Board.start(counts, startable: status.startable ?? [])
        updatedAt = status.updatedAt
        limits = status.limits?.shown(at: now) ?? []
        limitsAt = limits.isEmpty ? nil : status.limits?.at
        limitsOld = !limits.isEmpty && status.limits?.isOld(at: now) == true
    }

    /// Alerts first, then what waits on the owner, then the most to do.
    static func repos(_ counts: [String: StatusFile.Counts], startable: [String] = []) -> [RepoCount] {
        let short = counts.keys.map(Board.repoName)
        let rows = counts.filter { $0.value != .init() }.map { id, count -> RepoCount in
            let name = Board.repoName(id)
            // Two owners can have a repo of one name: those keep the owner.
            return RepoCount(id: id, name: short.filter { $0 == name }.count > 1 ? id : name,
                             ready: count.ready, decisions: count.you, alerts: count.alerts,
                             canStart: startable.contains(Board.repoOnly(id)))
        }
        if counts.count == 1, rows.allSatisfy({ $0.alerts == 0 }) { return [] }
        return rows.sorted { a, b in
            if (a.alerts > 0) != (b.alerts > 0) { return a.alerts > 0 }
            if a.decisions != b.decisions { return a.decisions > b.decisions }
            if a.ready != b.ready { return a.ready > b.ready }
            return a.id < b.id
        }
    }

    /// The repo with the most to do, of the ones a session can open in. Of two with the same count, the
    /// whole repo comes before one label of it.
    static func start(_ counts: [String: StatusFile.Counts], startable: [String]) -> Start? {
        counts.filter { $0.value.ready > 0 && startable.contains(Board.repoOnly($0.key)) }
            .sorted { a, b in a.value.ready != b.value.ready ? a.value.ready > b.value.ready : a.key < b.key }
            .first.map { Start(repo: $0.key, count: $0.value.ready) }
    }

    /// "acme/shop#area:cart" → "acme/shop".
    static func repoOnly(_ id: String) -> String {
        String(id.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
    }

    /// "acme/shop" → "shop". "acme/shop#area:cart", one label of a repo, → "cart". Jig's queue band has the same names.
    static func repoName(_ id: String) -> String {
        let parts = id.split(separator: "#", maxSplits: 1)
        if parts.count == 2, let label = parts[1].split(separator: ":").last { return String(label) }
        return parts.first?.split(separator: "/").last.map(String.init) ?? id
    }

    /// The fleet workers at work, as rows under "Working". A worker that picks or waits has no issue: it shows no row.
    /// Its fleet's line counts it.
    /// Its session's agent, when the status has one, gives the task and the strip of tool calls.
    static func fleetWorkers(_ status: StatusFile, byID: [String: StatusFile.Item], now: Date) -> [Worker] {
        var rows: [Worker] = []
        var names = Set(status.agents.map(\.name))
        for fleet in status.fleets ?? [] {
            for worker in fleet.workers where worker.state == "working" {
                let agent = status.agents.first { $0.fleet == StatusFile.FleetRef(run: fleet.run, slot: worker.slot) }
                // The issue's item: the one at work, or else any (a worker can wait on a deploy after its issue closed).
                let issueID = agent?.currentItemId.flatMap { Board.shortIssue($0) != nil ? $0 : nil }
                    ?? worker.issue.flatMap { number in
                        let mine = status.items.filter { $0.id.hasSuffix("/\(fleet.repo ?? "")#\(number)") }
                        return (mine.first { $0.state == .working } ?? mine.first)?.id
                    }
                let short = issueID.flatMap(Board.shortIssue) ?? worker.issue.map { "#\($0)" }
                // Two runs of one repo: "shop worker 1", then "shop worker 1 (2)".
                var name = "\(fleet.repo ?? "fleet") worker \(worker.slot)"
                if names.contains(name) {
                    var n = 2
                    while names.contains("\(name) (\(n))") { n += 1 }
                    name = "\(name) (\(n))"
                }
                names.insert(name)
                // Its turn ended and work it started still runs: it calls no tool, so no silence makes it stalled.
                let background = worker.background ?? (agent?.background ?? false)
                let heartbeat = worker.lastMoveAt ?? agent?.lastHeartbeat
                let stuck = !background && (worker.stuck ?? false)
                let stalled = stuck || (!background && (heartbeat.map { now.timeIntervalSince($0) > Board.stallAfter } ?? false))
                let move = worker.lastMove ?? (worker.lastMoveAt == nil ? agent?.activity : nil)
                var row = Worker(name: name, task: issueID.flatMap { byID[$0]?.title } ?? (fleet.repo ?? "An issue"),
                                 since: worker.since, stalled: stalled, heartbeat: heartbeat,
                                 action: Activity.words(for: move) ?? "starting", issue: short,
                                 background: background, agent: agent?.name ?? name,
                                 fleet: FleetInfo(run: fleet.run, slot: worker.slot, host: fleet.host, stuck: stuck,
                                                  log: worker.log, claudeLog: worker.claudeLog),
                                 project: fleet.repo ?? "fleet")
                row.calls = agent?.toolCalls
                rows.append(row)
            }
        }
        return rows
    }

    /// The agents at work, by project. A project stands where its first agent does, so one with a
    /// stalled agent comes first.
    public var groups: [Group] {
        var groups: [Group] = []
        for worker in workers {
            if let index = groups.firstIndex(where: { $0.project == worker.project }) {
                groups[index].workers.append(worker)
            } else {
                groups.append(Group(project: worker.project, workers: [worker]))
            }
        }
        return groups
    }

    /// The first `count` agents in the order the panel draws them, by project.
    /// At the smallest size, the projects with two agents or more come first. The rest share one grid, with no name above it.
    public func groups(showing count: Int, density: Density) -> [Group] {
        var all = groups
        if density == .compact { all = all.filter { $0.workers.count > 1 } + all.filter { $0.workers.count == 1 } }
        var left = count
        var shown: [Group] = []
        for group in all where left > 0 {
            shown.append(Group(project: group.project, workers: Array(group.workers.prefix(left))))
            left -= min(left, group.workers.count)
        }
        return shown
    }

    /// How much room one agent gets under "Working". More agents, less room each.
    /// At every size a project's name shows once, with its agents under it.
    public enum Density: Equatable {
        /// Two lines: the task and the time, then the strip and what the agent does now.
        case full
        /// One line: the task, a short strip and the time.
        case medium
        /// A project with one agent is a cell in a two-column grid: the pulse, the project, the time, and the strip.
        /// A project with more keeps its name, and one line for each agent.
        case compact

        /// The most agents the panel shows at this density. The rest are a "+ N more" line.
        public var limit: Int {
            switch self {
            case .full: return 5
            case .medium: return 8
            case .compact: return 16
            }
        }

        /// The height of projects with this many agents each at this density, in points before scaling.
        func height(of sizes: [Int]) -> Double {
            let count = sizes.reduce(0, +)
            switch self {
            case .full: return Double(sizes.count) * Layout.project + Double(count) * Layout.fullRow
            case .medium: return Double(sizes.count) * Layout.smallProject + Double(count) * Layout.mediumRow
            case .compact:
                // A project of one has no name above it: they share one grid.
                let named = sizes.filter { $0 > 1 }
                return Double(named.count) * Layout.smallProject + Double(named.reduce(0, +)) * Layout.mediumRow
                    + Double((sizes.count - named.count + 1) / 2) * Layout.gridRow
            }
        }
    }

    /// How many rows of each list the panel shows, so the whole panel fits the display.
    /// The lists take room in the owner's order: blocked first, then working, then done. The issues of
    /// each repo give way before the agents get smaller than one line each.
    public struct Layout: Equatable {
        public var blocked: Int
        public var density: Density
        public var workers: Int
        public var finished: Int
        /// The rows with one repo's issues each, under the counts.
        public var repos: Int

        public init(blocked: Int, density: Density, workers: Int, finished: Int, repos: Int = 0) {
            self.blocked = blocked
            self.density = density
            self.workers = workers
            self.finished = finished
            self.repos = repos
        }

        /// The room for the three lists on a display 900 points high, in points before scaling.
        public static let room = 640.0

        /// The room for the three lists on a display of this height, drawn at this scale.
        /// The panel is as tall as the display less its margins (88). The counts on top, the
        /// footer and the padding take 215. 30 more stay free, for a title that runs long.
        /// Every number here and below is measured from a drawn panel.
        public static func room(height: Double, scale: Double) -> Double { height / scale - 333 }
        /// A list's heading, with the gap and the rule above it.
        static let heading = 60.0
        /// The blocked list sits right under the counts, with no rule.
        static let blockedHeading = 41.0
        /// A blocked row at its tallest: a title of two lines, then the session's name.
        static let blockedRow = 68.0
        /// A project's name above its agents, over two-line rows and over one-line rows.
        static let project = 26.2
        static let smallProject = 25.6
        static let fullRow = 48.0
        static let mediumRow = 24.5
        static let gridRow = 41.0
        static let finishedRow = 29.0
        static let moreLine = 24.0
        /// The line under the blocked list that says what Jig adds.
        static let tip = 25.0
        /// A fleet's line under the agents.
        static let fleetLine = 29.0
        /// The most fleets with a line. The rest are a "+ N more" line.
        public static let fleetLimit = 3
        /// A repo's row under the counts, and the gap above the first one.
        static let repoRow = 21.8
        static let repoGap = 3.0
        /// The plan limits' line in the footer.
        static let limits = 42.0
        /// The low battery's line in the footer.
        static let battery = 24.0
        /// The most repos with a row. The rest are a "+ N more" line.
        public static let repoLimit = 6
    }

    /// True when the line that says what Jig adds shows: on a Mac with no Jig, while something is
    /// blocked, unless the owner turned it off.
    public func showsTip(hasJig: Bool, isOn: Bool) -> Bool { isOn && !hasJig && !hasQueue && !blocked.isEmpty }

    /// `tip`: the line that says what Jig adds shows under the blocked list.
    /// `battery`: the low battery's line shows in the footer.
    public func layout(room: Double = Layout.room, tip: Bool = false, battery: Bool = false) -> Layout {
        let shownBlocked = min(3, blocked.count)
        var room = room
        if shownBlocked > 0 {
            room -= Layout.blockedHeading + Double(shownBlocked) * Layout.blockedRow
            if blocked.count > shownBlocked { room -= Layout.moreLine }
            if tip { room -= Layout.tip }
        }
        room -= Layout.heading  // "Working" always shows, with a line when nobody works.
        if !limits.isEmpty { room -= Layout.limits }
        if battery { room -= Layout.battery }
        room -= Double(min(fleets.count, Layout.fleetLimit)) * Layout.fleetLine
        if fleets.count > Layout.fleetLimit { room -= Layout.fleetLine }

        let sizes = groups.map(\.workers.count)
        // Do these agents fit at this density, beside `rows` done rows and `issues` repo rows?
        func fits(_ density: Density, _ rows: Int, _ issues: Int) -> Bool {
            guard workers.count <= density.limit else { return false }
            var left = room - density.height(of: sizes)
            if issues > 0 { left -= Layout.repoGap + Double(issues + (repos.count > issues ? 1 : 0)) * Layout.repoRow }
            if rows > 0 {
                left -= Layout.heading + Double(rows) * Layout.finishedRow
                if finished.count > rows { left -= Layout.moreLine }
            }
            return left >= 0
        }
        // Working comes before done, so the done list gives way first. One step is fair the other
        // way: a two-line agent row beside a done row beats a three-line row and no done row.
        let wanted = min(2, finished.count)
        let rowed: [(Density, Int)] = [(.full, 2), (.full, 1), (.medium, 2), (.medium, 1), (.full, 0), (.medium, 0)]
        let grid: [(Density, Int)] = [(.compact, 2), (.compact, 1), (.compact, 0)]
        // The done list has its count on top. A repo's issues show nowhere else, so its row stays longer.
        for order in [rowed, grid] {
            for issues in stride(from: min(repos.count, Layout.repoLimit), through: 0, by: -1) {
                for (density, rows) in order where rows <= wanted && fits(density, rows, issues) {
                    return Layout(blocked: shownBlocked, density: density, workers: workers.count, finished: rows, repos: issues)
                }
            }
        }
        // Too many agents for the room: a grid of what fits, and a "+ N more" line.
        let fit = max(2, Board.gridFit(sizes, room: room - Layout.moreLine))
        return Layout(blocked: shownBlocked, density: .compact,
                      workers: min(workers.count, fit, Density.compact.limit), finished: 0)
    }

    /// How many agents the smallest size shows in `room`. It fills in the order the panel draws:
    /// the projects with two agents or more, each under its name, then the rest in one grid.
    static func gridFit(_ sizes: [Int], room: Double) -> Int {
        var left = room
        var shown = 0
        for size in sizes where size > 1 {
            left -= Layout.smallProject
            let rows = min(size, max(0, Int(left / Layout.mediumRow)))
            shown += rows
            left -= Double(rows) * Layout.mediumRow
            if rows < size { return shown }
        }
        let alone = sizes.filter { $0 == 1 }.count
        return shown + min(alone, max(0, Int(left / Layout.gridRow)) * 2)
    }

    /// Agents at work whose heartbeat is fresh.
    public var running: Int { workers.filter { !$0.stalled }.count }

    public func isStale(now: Date) -> Bool { now.timeIntervalSince(updatedAt) > Board.staleAfter }
}

extension Board {
    /// The same board with no names on it, for a screen that people walk by. Each session is "Session 1",
    /// "Session 2", top to bottom. No title, project, question, issue number or computer's name is left.
    /// The counts, the states, what each agent does now and the times stay. The repos' rows go: their names
    /// are projects.
    public func hidingNames() -> Board {
        var copy = self
        var number = 0
        func next() -> String { number += 1; return "Session \(number)" }
        copy.blocked = blocked.map { wait in
            var w = wait
            w.title = next()
            w.agent = nil
            w.issue = nil
            return w
        }
        copy.workers = workers.map { worker in
            var w = worker
            w.task = next()
            w.project = ""
            w.issue = nil
            return w
        }
        copy.finished = finished.map { session in
            var f = session
            f.title = next()
            return f
        }
        copy.fleets = fleets.map { fleet in
            var f = fleet
            f.name = "fleet"
            f.host = nil
            return f
        }
        copy.repos = []
        return copy
    }
}

public enum Elapsed {
    /// A short length of time: "45s", "12m", "1h 05m", "2d 3h".
    public static func short(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h \(String(format: "%02d", (s % 3600) / 60))m" }
        return "\(s / 86400)d \((s % 86400) / 3600)h"
    }

    public static func short(from start: Date?, to now: Date) -> String {
        guard let start else { return "" }
        return short(now.timeIntervalSince(start))
    }
}

public enum Activity {
    /// A tool's name as plain words for the screen. Nil stays nil: an older writer sends no tool.
    public static func words(for tool: String?) -> String? {
        guard let tool else { return nil }
        if tool.isEmpty { return "thinking" }
        switch tool {
        case "Bash", "BashOutput", "KillShell": return "running a command"
        case "Edit", "Write", "MultiEdit", "NotebookEdit": return "editing files"
        case "Read": return "reading files"
        case "Grep", "Glob", "LS", "ToolSearch": return "searching"
        case "WebFetch", "WebSearch": return "reading the web"
        case "Agent", "Task": return "running a helper agent"
        case "TodoWrite": return "planning"
        case "AskUserQuestion", "ExitPlanMode": return "asking you"
        default: break
        }
        let lower = tool.lowercased()
        if lower.contains("browser") || lower.contains("chrome") || lower.contains("playwright") { return "using the browser" }
        if lower.contains("plan") { return "planning" }
        return lower.hasPrefix("mcp__") ? "using a tool" : "working"
    }
}

/// How many tools each agent called, minute by minute. The screen draws it as a strip of bars.
/// A status file holds only the latest count, so the app keeps the history itself.
public struct ActivityLog: Equatable {
    public static let minute: TimeInterval = 60

    private struct Seen: Equatable {
        var calls: Int?
        var beat: Date?
    }

    private var seen: [String: Seen] = [:]
    /// Agent name → minute number → tool calls in that minute.
    private var counts: [String: [Int: Int]] = [:]

    public init() {}

    private static func index(_ date: Date) -> Int { Int(date.timeIntervalSinceReferenceDate / minute) }

    /// Takes one loaded status. The calls since the load before it go into the minute of `now`.
    public mutating func record(_ status: StatusFile, at now: Date) {
        let index = ActivityLog.index(now)
        for agent in status.agents {
            var added = 0
            if let before = seen[agent.name] {
                if let calls = agent.toolCalls, let old = before.calls {
                    added = max(0, calls - old)
                } else if agent.toolCalls == nil, let beat = agent.lastHeartbeat, beat != before.beat {
                    // A writer with no count: a new heartbeat is one sign of work.
                    added = 1
                }
            }
            seen[agent.name] = Seen(calls: agent.toolCalls, beat: agent.lastHeartbeat)
            if added > 0 { counts[agent.name, default: [:]][index, default: 0] += added }
        }
        // Forget an agent that is gone, and minutes too old to draw.
        let names = Set(status.agents.map(\.name))
        seen = seen.filter { names.contains($0.key) }
        counts = counts.filter { names.contains($0.key) }.mapValues { $0.filter { $0.key > index - 30 } }
    }

    /// The last `count` minutes for one agent, oldest first. The last value is the minute of `now`.
    public func bars(for name: String, at now: Date, count: Int = 12) -> [Int] {
        let index = ActivityLog.index(now)
        return (0..<count).map { counts[name]?[index - (count - 1) + $0] ?? 0 }
    }

    /// Tool calls a minute across every agent, over the last 3 minutes.
    public func rate(at now: Date) -> Int {
        let index = ActivityLog.index(now)
        let total = counts.values.reduce(0) { sum, minutes in sum + (0..<3).reduce(0) { $0 + (minutes[index - $1] ?? 0) } }
        return Int((Double(total) / 3).rounded())
    }

    /// A history that the source keeps itself: each agent's minutes, oldest first.
    public init(_ history: [String: [Int]], at now: Date) {
        for (name, bars) in history { seed(name, bars: bars, at: now) }
    }

    /// Puts a history in place for one agent, oldest first. The sample data uses it.
    public mutating func seed(_ name: String, bars: [Int], at now: Date) {
        let index = ActivityLog.index(now)
        for (offset, value) in bars.enumerated() where value > 0 {
            counts[name, default: [:]][index - (bars.count - 1) + offset] = value
        }
    }
}

