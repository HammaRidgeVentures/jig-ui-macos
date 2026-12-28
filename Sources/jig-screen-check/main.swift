// Checks for JigScreenCore. Run from the repo's top folder: swift run jig-screen-check
import Foundation
import JigScreenCore

var passed = 0, failed = 0
func check<T: Equatable>(_ name: String, _ want: T, _ got: T) {
    if want == got { passed += 1 } else { failed += 1; print("FAIL \(name)\n  want: \(want)\n  got:  \(got)") }
}

extension ClaudeSession {
    static func one(_ id: String, status: String) -> ClaudeSession {
        try! ClaudeSession.list(Data(#"[{"sessionId":"\#(id)","status":"\#(status)"}]"#.utf8))[0]
    }
}

let data = try Data(contentsOf: URL(fileURLWithPath: "mock/status.json"))
let file = try StatusFile.decode(data)
let now = file.updatedAt
var utc = Calendar(identifier: .gregorian)
utc.timeZone = TimeZone(identifier: "UTC")!
let board = Board(file, now: now, calendar: utc)

check("the sample decodes: items", 21, file.items.count)
check("the sample decodes: agents", 6, file.agents.count)
check("blocked: the sessions that wait, longest wait first", ["session:a1", "session:c3"], board.blocked.map(\.id))
check("blocked: a kind comes through", .approval, board.blocked[0].kind)
check("blocked: the session's name and its issue", "shop · #210", board.blocked[0].origin)
check("blocked: a session with no issue has its name only", "docs", board.blocked[1].origin)
let second = StatusFile(updatedAt: now, items: [.init(id: "session:x", title: "?", kind: .question, state: .waitingUser, agent: "shop 2", issue: "acme/shop#7")], agents: [])
check("blocked: a second session of a project shows the project, with no number", "shop · #7", Board(second, now: now).blocked[0].origin)
check("decisions: the issues that wait, outside every session", 2, board.decisions)
check("waiting: the blocked sessions and the decisions", 4, board.waitingCount)
// The background turns gray for a blocked session only. A question in the inbox keeps the color.
let inboxOnly = StatusFile(updatedAt: now, items: file.items.filter { !($0.state == .waitingUser && ($0.id.hasPrefix("session:") || $0.agent != nil)) }, agents: file.agents)
check("gray: a blocked session turns the background gray", true, Board.turnsGray(file))
check("gray: a question in the inbox alone keeps the color", [0, 0, 2],
      [Board.turnsGray(inboxOnly) ? 1 : 0, Board(inboxOnly, now: now).blocked.count, Board(inboxOnly, now: now).decisions])
// The inbox: what waits on the owner, as cards with answers.
let inbox = Inbox(file)
check("inbox: a question with a date comes first", ["site#77", "shop#212"], inbox.cards.map(\.name))
check("inbox: the cards and the sessions are the screen's count", board.waitingCount, inbox.cards.count + inbox.sessions.count)
check("inbox: a question reads", "Refund the 4 buyers who paid twice in June?", inbox.cards[1].ask?.question ?? "")
check("inbox: the pick comes first", ["Refund all 4", "Refund who asks"], inbox.cards[1].ask?.options.map(\.label) ?? [])
check("inbox: a session's id opens it", ["a1", "c3"], inbox.sessions.map(\.id))
check("inbox: the owner's minutes", 4, inbox.minutes)
check("inbox: what was decided without asking", ["shop#205", "site#71"], inbox.decided.map(\.name))
check("inbox: a card and a session say since when they wait", [2, 13, 42, 3],
      (inbox.cards.map(\.since) + inbox.sessions.map(\.since)).map { Int(now.timeIntervalSince($0 ?? now)) / 60 })
check("inbox: a session that waits for a yes is known", [true, true], inbox.sessions.map(\.isApproval))
check("inbox: a pick says how long ago it was made", ["3h ago", "22h ago"], inbox.decided.map { Inbox.ago($0.at, at: now) ?? "" })
check("inbox: how long ago, in one unit", ["just now", "12m ago", "5h ago", "2d ago"],
      [30, 750, 19_000, 200_000].map { Inbox.ago(now.addingTimeInterval(-$0), at: now) ?? "" })
let oddPicks = try! StatusFile.decode(Data(#"{"updatedAt":"2026-11-27T19:00:00Z","agents":[],"items":[],"decided":[{"repo":"acme/shop","issue":1,"pick":"x","at":"soon"},{"repo":"acme/shop","issue":2,"pick":"y"}]}"#.utf8))
check("inbox: a pick with no time, or an odd one, still shows", [true, true], Inbox(oddPicks).decided.map { $0.at == nil })
func waits(_ json: String) -> Inbox {
    Inbox(try! StatusFile.decode(Data(#"{"updatedAt":"2026-11-27T19:00:00Z","agents":[],"decided":[],"items":[\#(json)]}"#.utf8)))
}
let bare = #""title":"A name","kind":"question","state":"waiting_user""#
check("inbox: an issue with no question is a card", true, waits(#"{"id":"acme/shop#1",\#(bare)}"#).cards.map(\.ask) == [nil])
check("inbox: an odd question reads as none, and hides nothing", [true, true, true],
      ["7", #"{"q":5,"options":"x"}"#, #"{"q":"Yes?","options":[]}"#].map { waits(#"{"id":"acme/shop#1",\#(bare),"ask":\#($0)}"#).cards.map(\.ask) == [nil] })
let linked = waits(#"{"id":"acme/shop#1","url":"javascript:1",\#(bare),"ask":{"q":"Yes?","options":[{"id":"1","label":"Yes"},4],"links":[{"label":"a","url":"file:///etc/hosts"},{"url":"https://example.com/b"}]}}"#)
check("inbox: only an https link shows", ["https://example.com/b"], linked.cards[0].ask?.links.map(\.label) ?? [])
check("inbox: an issue's link that is not https is none", true, linked.cards[0].url == nil)
check("inbox: an older Jig takes no answers", [true, false], [file, second].map(\.hasInbox))
func said(_ json: String) -> Said { Said.read(Data(json.utf8)) }
check("answer: done", [true, false, false, false], [#"{"ok":true,"did":"build","say":"x"}"#, #"{"ok":true,"did":"with"}"#, #"{"ok":false,"why":"x"}"#, ""].map { said($0).isOver })
check("answer: no words from jig says what to do", "GitHub can't be reached. Nothing changed. Try again.", said("").why ?? "")
func w(_ name: String) -> Board.Worker { board.workers.first { $0.name == name }! }
check("working: an agent that waits on the owner is left out; stalled first", ["shop worker 1", "feeds", "site", "news", "shop 2"], board.workers.map(\.name))
check("working: a heartbeat older than 10 minutes is stalled", [true, true, false, false, false], board.workers.map(\.stalled))
check("working: the task is the agent's item", "Speed up the pricing page", w("site").task)
check("working: an agent on an issue shows its number", "#208 · Fix the cart total when a coupon is removed", w("shop 2").line)
check("working: a session with no issue shows its title", "Nightly import of supplier feeds", w("feeds").line)
check("working: a session whose turn ended works in the background", [false, false, false, true, false], board.workers.map(\.background))
check("working: background work is never stalled", .steady, w("news").pulse(at: now.addingTimeInterval(3600)))
check("running: the agents at work that are not stalled", 3, board.running)

// A project's name shows once, with its agents under it.
check("project: a session's name without its number", ["shop", "shop", "shop 2b", "my shop", "7"],
      ["shop", "shop 12", "shop 2b", "my shop", "7"].map(Board.project(of:)))
check("project: a session and a fleet worker of one repo share a project", ["shop", "shop"], [w("shop 2").project, w("shop worker 1").project])
check("groups: one for each project, where its first agent stands", ["shop", "feeds", "site", "news"], board.groups.map(\.project))
check("groups: a project's agents keep their order", ["shop worker 1", "shop 2"], board.groups[0].workers.map(\.name))
check("groups: the first three agents, by project", [["shop worker 1", "shop 2"], ["feeds"]],
      board.groups(showing: 3, density: .full).map { $0.workers.map(\.name) })
check("groups: the sample's one project of two stands first at any size", ["shop", "feeds", "site", "news"],
      board.groups(showing: 5, density: .compact).map(\.project))
let late = StatusFile(updatedAt: now, items: file.items, agents: file.agents + [.init(name: "news 2", lastHeartbeat: now)], fleets: nil)
check("groups: at the smallest size the projects of two or more come first", ["news", "feeds", "site", "shop"],
      Board(late, now: now).groups(showing: 9, density: .compact).map(\.project))
check("done: the sessions that wait to be archived", ["session:g7"], board.finished.map(\.id))
check("footer: to do", 5, board.queued)
check("footer: shipped counts the issues closed today, not the sessions", 4, board.shipped)
check("footer: failed", 1, board.failed)
check("issue: a short number", "#42", Board.shortIssue("acme/shop#42"))
check("issue: a session is no issue", true, Board.shortIssue("session:a1") == nil && Board.shortIssue(nil) == nil && Board.shortIssue("sample:3") == nil)
let yesterday = StatusFile(updatedAt: now, items: [.init(id: "a/b#1", title: "t", kind: .task, state: .done, completedAt: now.addingTimeInterval(-20 * 3600))], agents: [])
check("footer: an issue closed yesterday is not shipped today", 0, Board(yesterday, now: now, calendar: utc).shipped)
let older = StatusFile(updatedAt: now, items: [.init(id: "session:x", title: "Pick one", kind: .question, state: .waitingUser, agent: "shop")], agents: [.init(name: "shop", currentItemId: "session:x", lastHeartbeat: now)])
check("an older writer's waiting session is blocked", [1, 0, 0], [Board(older, now: now).blocked.count, Board(older, now: now).decisions, Board(older, now: now).workers.count])
check("fresh data is not stale", false, board.isStale(now: now))
check("data older than 2 minutes is stale", true, board.isStale(now: now.addingTimeInterval(121)))

// Fleet workers.
let stuckOne = w("shop worker 1")
check("fleet: a working worker is a row, with its issue and task", "#217 · Retry a failed payout webhook", stuckOne.line)
check("fleet: a worker that picks has no row", false, board.workers.contains { $0.name == "shop worker 2" })
check("fleet: Jig's stuck is stalled, and red at any heartbeat", [true, true], [stuckOne.stalled, stuckOne.pulse(at: now) == .stalled])
check("fleet: its last move in plain words", "running a command", stuckOne.action)
check("fleet: the heartbeat is the last move", 14 * 60, Int(now.timeIntervalSince(stuckOne.heartbeat!)))
check("fleet: the worker knows its run and slot", "shop-20261127-180500 1 mini", "\(stuckOne.fleet!.run) \(stuckOne.fleet!.slot) \(stuckOne.fleet!.host!)")
check("running: a stuck worker does not run", 3, board.running)
let fleetFile = StatusFile(updatedAt: now, items: [.init(id: "acme/shop#9", title: "Fix the cart", kind: .task, state: .working, agent: "shop")],
    agents: [.init(name: "shop", currentItemId: "acme/shop#9", lastHeartbeat: now.addingTimeInterval(-20), activity: "Edit", toolCalls: 40,
                   fleet: .init(run: "r", slot: 3)),
             .init(name: "shop worker 3", currentItemId: "session:z", lastHeartbeat: now)],
    fleets: [.init(run: "r", repo: "shop", host: "mini", workers: [
        .init(slot: 3, state: "working", issue: 9, since: now.addingTimeInterval(-600), lastMove: "Edit",
              lastMoveAt: now.addingTimeInterval(-20), stuck: false, log: "/tmp/x.log")])])
let fleetBoard = Board(fleetFile, now: now)
check("fleet: its session shows once, as the worker", ["shop worker 3", "shop worker 3 (2)"], fleetBoard.workers.map(\.name).sorted())
let three = fleetBoard.workers.first { $0.fleet != nil }!
check("fleet: a name taken by a session gets a number", "shop worker 3 (2)", three.name)
check("fleet: the strip is kept under its session's name", "shop", three.agent)
check("fleet: the task comes from its session's issue", "#9 · Fix the cart", three.line)
check("fleet: a fresh move is not stuck", false, three.stalled)
// A worker whose turn ended waits on a deploy: its issue closed, and its last move is 14 minutes old.
let deployFile = StatusFile(updatedAt: now,
    items: [.init(id: "acme/shop#9", title: "Fix the cart", kind: .task, state: .done)],
    agents: [.init(name: "shop", currentItemId: "session:s", background: true, fleet: .init(run: "r", slot: 1))],
    fleets: [.init(run: "r", repo: "shop", workers: [
        .init(slot: 1, state: "working", issue: 9, since: now.addingTimeInterval(-1800), lastMove: "Bash",
              lastMoveAt: now.addingTimeInterval(-840), stuck: false, background: true)])])
let deploying = Board(deployFile, now: now).workers[0]
check("fleet: a worker that waits on background work is not stalled", [true, false, true],
      [deploying.background, deploying.stalled, deploying.pulse(at: now) == .steady])
check("fleet: it keeps its issue's title after the issue closed", "#9 · Fix the cart", deploying.line)
var olderJig = deployFile
olderJig.fleets![0].workers[0].background = nil
olderJig.fleets![0].workers[0].stuck = true
check("fleet: an older Jig's stuck gives way to its session's background", false, Board(olderJig, now: now).workers[0].stalled)
check("fleet: an older Jig with no fleets has none", 0, Board(StatusFile(updatedAt: now, items: [], agents: []), now: now).workers.count)
let oldWorker = StatusFile(updatedAt: now, items: [], agents: [],
    fleets: [.init(run: "r", repo: "shop", workers: [.init(slot: 1, state: "working", issue: 4, since: now.addingTimeInterval(-3600))])])
check("fleet: a worker from an older Jig, with no moves known, is not stalled", false, Board(oldWorker, now: now).workers[0].stalled)
check("fleet: moved keeps a worker's times", 14 * 60,
      Int(now.addingTimeInterval(3600).timeIntervalSince(Board(file.moved(to: now.addingTimeInterval(3600)), now: now.addingTimeInterval(3600)).workers[0].heartbeat!)))

// A fleet worker's log window.
let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("jig-screen-check-\(getpid())")
let fleetRoot = tmp.appendingPathComponent("fleet").path
try FileManager.default.createDirectory(atPath: fleetRoot + "/r", withIntermediateDirectories: true)
try (1...100).map { "line \($0)" }.joined(separator: "\n").write(toFile: fleetRoot + "/r/worker-1.log", atomically: true, encoding: .utf8)
try "secret".write(toFile: tmp.path + "/outside.log", atomically: true, encoding: .utf8)
try FileManager.default.createSymbolicLink(atPath: fleetRoot + "/r/link.log", withDestinationPath: tmp.path + "/outside.log")
func logged(_ log: String?, _ claude: String? = nil) -> Board.Worker {
    Board.Worker(name: "w", task: "t", since: nil, stalled: false, heartbeat: nil,
                 fleet: .init(run: "r", slot: 1, host: "mini", log: log, claudeLog: claude))
}
let shownLog = FleetLog.words(for: logged(fleetRoot + "/r/worker-1.log"), root: fleetRoot, lines: 3)
check("log: the worker's last lines", "── The worker ──\nline 98\nline 99\nline 100", shownLog)
check("log: a file outside the fleet folder is not read", true,
      FleetLog.words(for: logged(tmp.path + "/outside.log"), root: fleetRoot).hasPrefix("This worker's log is not on this Mac"))
check("log: nor a link that leads out of it", nil, FleetLog.readable(fleetRoot + "/r/link.log", root: fleetRoot))
check("log: nor a path that climbs out of it", nil, FleetLog.readable(fleetRoot + "/r/../../outside.log", root: fleetRoot))
check("log: nor a file that is no .log", nil, FleetLog.readable(fleetRoot + "/r/worker-1.json", root: fleetRoot))
check("log: not here, it says where to run jig", "This worker's log is not on this Mac.\n\nRun this on mini:\n    jig fleet log 1 r",
      FleetLog.words(for: logged(nil), root: fleetRoot))
try? FileManager.default.removeItem(at: tmp)

let later = now.addingTimeInterval(3600)
let moved = file.moved(to: later)
check("moved: updatedAt is now", later, moved.updatedAt)
check("moved: a wait is as long as before", 42 * 60, Int(later.timeIntervalSince(moved.items[0].waitingSince!)))
check("moved: the board is the same", board.workers.map(\.stalled), Board(moved, now: later).workers.map(\.stalled))

check("elapsed: seconds", "45s", Elapsed.short(45))
check("elapsed: minutes", "12m", Elapsed.short(12 * 60 + 9))
check("elapsed: hours", "1h 05m", Elapsed.short(3900))
check("elapsed: days", "2d 3h", Elapsed.short(2 * 86400 + 3 * 3600))
check("elapsed: no start, no text", "", Elapsed.short(from: nil, to: now))

// How lively an agent is.
check("pulse: a tool call 5 seconds ago is active", .active, Board.Pulse(heartbeat: now.addingTimeInterval(-5), now: now))
check("pulse: 2 minutes ago is steady", .steady, Board.Pulse(heartbeat: now.addingTimeInterval(-120), now: now))
check("pulse: 5 minutes ago is quiet", .quiet, Board.Pulse(heartbeat: now.addingTimeInterval(-300), now: now))
check("pulse: 11 minutes ago is stalled", .stalled, Board.Pulse(heartbeat: now.addingTimeInterval(-660), now: now))
check("pulse: no heartbeat is steady", .steady, Board.Pulse(heartbeat: nil, now: now))
check("pulse: a worker carries its heartbeat", .active, w("shop 2").pulse(at: now))
check("action: a tool's name in plain words", "running a command", Activity.words(for: "Bash"))
check("action: no tool is thinking", "thinking", Activity.words(for: ""))
check("action: a browser tool", "using the browser", Activity.words(for: "mcp__claude-in-chrome__navigate"))
check("action: another connector tool", "using a tool", Activity.words(for: "mcp__github__list_issues"))
check("action: not known stays nil", true, Activity.words(for: nil) == nil)
check("action: the sample's worker has one", "editing files", w("shop 2").action)

// How the lists share the panel's room.
/// `together`: the agents are sessions of one project. Without it, each is a project of its own.
func crowd(_ workers: Int, blocked: Int = 0, done: Int = 0, together: Bool = false) -> Board.Layout {
    let agents = (0..<workers).map { StatusFile.Agent(name: together ? "a \($0 + 2)" : "a\($0)", lastHeartbeat: now) }
    let waits = (0..<blocked).map { StatusFile.Item(id: "session:w\($0)", title: "?", kind: .question, state: .waitingUser) }
    let ended = (0..<done).map { StatusFile.Item(id: "session:d\($0)", title: "t", kind: .task, state: .done, completedAt: now) }
    return Board(StatusFile(updatedAt: now, items: waits + ended, agents: agents), now: now).layout()
}
func layout(_ blocked: Int, _ density: Board.Density, _ workers: Int, _ finished: Int) -> Board.Layout {
    Board.Layout(blocked: blocked, density: density, workers: workers, finished: finished)
}
check("layout: five agents alone get full rows", layout(0, .full, 5, 0), crowd(5))
check("layout: six are over the limit for full rows", layout(0, .medium, 6, 0), crowd(6))
check("layout: eight are medium", layout(0, .medium, 8, 0), crowd(8))
check("layout: nine are a grid", layout(0, .compact, 9, 0), crowd(9))
check("layout: the blocked list shows three at most", layout(3, .full, 2, 0), crowd(2, blocked: 5))
check("layout: four agents keep full rows beside two blocked and one done", layout(2, .full, 4, 1), crowd(4, blocked: 2, done: 1))
check("layout: the done list shows two at most", layout(0, .full, 3, 2), crowd(3, done: 6))
check("layout: a done row is worth one step down for the agents", layout(3, .medium, 4, 1), crowd(4, blocked: 3, done: 1))
check("layout: the done list gives way before the agents go to a grid", layout(3, .medium, 6, 0), crowd(6, blocked: 3, done: 2))
check("layout: in a grid there is room for done again", layout(3, .compact, 9, 2), crowd(9, blocked: 3, done: 2))
check("layout: sixteen agents fit the grid when nothing is blocked", layout(0, .compact, 16, 2), crowd(16, done: 2))
check("layout: more agents than the room holds are cut, and done gives way", layout(3, .compact, 14, 0), crowd(20, blocked: 4, done: 2))
check("layout: compact shows up to sixteen", 16, Board.Density.compact.limit)
check("layout: four agents of one project keep full rows beside three blocked and one done", layout(3, .full, 4, 1), crowd(4, blocked: 3, done: 1, together: true))
check("layout: eight of one project keep the done list beside three blocked", layout(3, .medium, 8, 1), crowd(8, blocked: 3, done: 2, together: true))
check("layout: more of one project than the room holds are cut", layout(3, .compact, 10, 0), crowd(14, blocked: 4, together: true))
// The line that says what Jig adds.
let noJig = Board(StatusFile(updatedAt: now, items: [.init(id: "session:w", title: "Fix it", kind: .question, state: .waitingUser)], agents: [], queue: false), now: now)
let withJig = Board(StatusFile(updatedAt: now, items: [.init(id: "session:w", title: "Fix it", kind: .question, state: .waitingUser)], agents: []), now: now)
let calm = Board(StatusFile(updatedAt: now, items: [], agents: [], queue: false), now: now)
check("tip: it shows on a Mac with no Jig, while something is blocked", true, noJig.showsTip(hasJig: false, isOn: true))
check("tip: it never shows with Jig, when off, over Jig's own data, or with nothing blocked", [false, false, false, false],
      [noJig.showsTip(hasJig: true, isOn: true), noJig.showsTip(hasJig: false, isOn: false),
       withJig.showsTip(hasJig: false, isOn: true), calm.showsTip(hasJig: false, isOn: true)])
check("tip: every link has the three tags Jig's page counts by", true, JigPage.Place.allCases.allSatisfy { place in
    let tags = URLComponents(url: JigPage.url(from: place), resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? []
    return ["utm_source", "utm_medium", "utm_campaign"].allSatisfy(tags.contains)
})
check("layout: the room on a display 900 points high", 647, Int(Board.Layout.room(height: 900, scale: 900.0 / 980)))
let eight = Board(StatusFile(updatedAt: now, items: (0..<2).map { .init(id: "session:w\($0)", title: "?", kind: .question, state: .waitingUser) },
                             agents: (0..<8).map { .init(name: "a\($0)", lastHeartbeat: now) }), now: now)
check("layout: eight agents beside two blocked are medium on a tall display", .medium, eight.layout().density)
check("layout: on a small display they are a grid", .compact, eight.layout(room: Board.Layout.room(height: 800, scale: 0.85)).density)

// The to-do count of each repo.
check("repos: alerts first, and a repo with nothing is left out", ["site", "shop"], board.repos.map(\.name))
check("repos: the numbers of jig counts", [[3, 1, 1], [2, 1, 0]], board.repos.map { [$0.ready, $0.decisions, $0.alerts] })
check("repos: the sample's rows add up to its totals", [board.queued, board.decisions],
      [board.repos.map(\.ready).reduce(0, +), board.repos.map(\.decisions).reduce(0, +)])
func repos(_ counts: String, queue: Bool = true) -> [Board.RepoCount] {
    let json = #"{"updatedAt":"2026-11-27T19:00:00Z","agents":[],"items":[],"queue":\#(queue),"counts":\#(counts)}"#
    return Board(try! StatusFile.decode(Data(json.utf8)), now: now).repos
}
check("repos: what waits on the owner comes before the most to do", ["b", "c", "a"],
      repos(#"{"x/a":{"ready":1,"you":0},"x/b":{"ready":0,"you":2},"x/c":{"ready":9,"you":0},"x/d":{"ready":0,"you":0}}"#).map(\.name))
check("repos: with one repo in all, the totals say it", 0, repos(#"{"x/a":{"ready":4,"you":1,"alerts":0}}"#).count)
check("repos: one repo with an alert has a row", 1, repos(#"{"x/a":{"ready":4,"you":1,"alerts":1}}"#).count)
check("repos: one label of a repo has the label's name, as on the band", ["cart", "shop"],
      repos(#"{"x/shop":{"ready":1,"you":0},"x/shop#area:cart":{"ready":2,"you":0}}"#).map(\.name))
check("repos: two of one name keep their owners", ["x/shop", "y/shop"],
      repos(#"{"x/shop":{"ready":2},"y/shop":{"ready":1}}"#).map(\.name))
check("repos: an odd count reads as 0, and breaks nothing", [3], repos(#"{"x/a":{"ready":3,"you":"x"},"x/b":7}"#).map(\.ready))
// A click on a to-do count starts work, in a repo Jig can open a session in.
check("start: the sample's total starts on the repo with the most to do", Board.Start(repo: "acme/site", count: 3), board.start)
check("start: each row starts on its own repo", [Board.Start(repo: "acme/site", count: 3), Board.Start(repo: "acme/shop", count: 2)], board.repos.map(\.start))
func started(_ counts: String, _ startable: String?) -> Board {
    let json = #"{"updatedAt":"2026-11-27T19:00:00Z","agents":[],"items":[],"counts":\#(counts)\#(startable.map { #","startable":\#($0)"# } ?? "")}"#
    return Board(try! StatusFile.decode(Data(json.utf8)), now: now)
}
check("start: an older Jig names no repo, so nothing is a link", [true, true],
      [started(#"{"x/a":{"ready":3},"x/b":{"ready":1}}"#, nil).start == nil, started(#"{"x/a":{"ready":3},"x/b":{"ready":1}}"#, nil).repos.allSatisfy { $0.start == nil }])
check("start: a repo Jig can't open a session in is no link", Board.Start(repo: "x/b", count: 1),
      started(#"{"x/a":{"ready":3},"x/b":{"ready":1}}"#, #"["x/b"]"#).start)
check("start: a repo with nothing to do is no link", true, started(#"{"x/a":{"ready":0,"you":2},"x/b":{"ready":0}}"#, #"["x/a","x/b"]"#).start == nil)
check("start: with one repo in all, the total is the link", Board.Start(repo: "x/a", count: 4), started(#"{"x/a":{"ready":4}}"#, #"["x/a"]"#).start)
check("start: one label of a repo starts on that label", [Board.Start(repo: "x/shop#area:cart", count: 5), Board.Start(repo: "x/shop", count: 2)],
      started(#"{"x/shop":{"ready":2},"x/shop#area:cart":{"ready":5}}"#, #"["x/shop"]"#).repos.map(\.start))
check("start: of two with the same count, the whole repo comes first", "x/shop",
      started(#"{"x/shop":{"ready":2},"x/shop#area:cart":{"ready":2}}"#, #"["x/shop"]"#).start?.repo ?? "")
check("repos: none with no list of issues, and none from an older Jig", [0, 0],
      [repos(#"{"x/a":{"ready":3},"x/b":{"ready":3}}"#, queue: false).count, Board(second, now: now).repos.count])

// The line for each fleet.
let line = board.fleets[0]
check("fleet line: its name, its computer and its slots", ["shop fleet", "mini", "1", "2", "1"],
      [line.name, line.host ?? "", "\(line.working)", "\(line.width)", "\(line.empty)"])
check("fleet line: a slot that was empty for 8 minutes is time lost", true, line.losesTime(at: now))
func fleet(_ state: String, empty seconds: Double, stopping: Bool? = nil) -> Board.FleetLine {
    let workers = [StatusFile.FleetWorker(slot: 1, state: "working", issue: 1, since: now.addingTimeInterval(-3600)),
                   .init(slot: 2, state: state, since: now.addingTimeInterval(-seconds))]
    return Board(StatusFile(updatedAt: now, items: [], agents: [], fleets: [.init(run: "r", workers: workers, stopping: stopping)]), now: now).fleets[0]
}
check("fleet line: with no numbers written, the workers say them", [1, 2, 1], [fleet("picking", empty: 9)].flatMap { [$0.working, $0.width, $0.empty] })
check("fleet line: a slot that is empty for up to 2 minutes is not", false, fleet("picking", empty: 119).losesTime(at: now))
check("fleet line: nor one in a run that stops", false, fleet("waiting", empty: 900, stopping: true).losesTime(at: now))
check("fleet line: a stopped worker is no empty slot", [0, 0], [fleet("stopped", empty: 900).empty, fleet("stopped", empty: 900).losesTime(at: now) ? 1 : 0])
check("fleet line: moved keeps how long a slot is empty", true,
      Board(file.moved(to: now.addingTimeInterval(3600)), now: now.addingTimeInterval(3600)).fleets[0].losesTime(at: now.addingTimeInterval(3600)))

// The rows of the repos, and the room they take.
func issues(_ repos: Int, agents: Int, blocked: Int = 0, done: Int = 0, fleets: Int = 0) -> Board.Layout {
    Board(StatusFile(updatedAt: now,
                     items: (0..<blocked).map { .init(id: "session:w\($0)", title: "?", kind: .question, state: .waitingUser) }
                        + (0..<done).map { .init(id: "session:d\($0)", title: "t", kind: .task, state: .done, completedAt: now) },
                     agents: (0..<agents).map { .init(name: "a\($0)", lastHeartbeat: now) },
                     fleets: (0..<fleets).map { .init(run: "r\($0)", workers: [.init(slot: 1, state: "waiting")]) },
                     counts: Dictionary(uniqueKeysWithValues: (0..<repos).map { ("x/r\($0)", .init(ready: 1)) })), now: now).layout()
}
check("layout: every repo has a row when there is room", 4, issues(4, agents: 3).repos)
check("layout: six repos at most", 6, issues(9, agents: 2).repos)
check("layout: the done list gives way before the repos", Board.Layout(blocked: 3, density: .medium, workers: 4, finished: 0, repos: 4),
      issues(4, agents: 4, blocked: 3, done: 2))
check("layout: the repos give way before the agents go to a grid", Board.Layout(blocked: 3, density: .medium, workers: 6, finished: 0, repos: 0),
      issues(6, agents: 6, blocked: 3))
check("layout: no agent is cut for a repo", [crowd(20, blocked: 4).workers, 0], [issues(6, agents: 20, blocked: 4).workers, issues(6, agents: 20, blocked: 4).repos])
check("layout: a fleet's line takes room from the agents", [.full, .medium], [0, 3].map { issues(0, agents: 5, blocked: 2, fleets: $0).density })

// The history of tool calls.
func one(_ calls: Int?, beat: TimeInterval = 0) -> StatusFile {
    StatusFile(updatedAt: now, items: [], agents: [.init(name: "a", currentItemId: nil, lastHeartbeat: now.addingTimeInterval(beat), activity: "Bash", toolCalls: calls)])
}
let t0 = Date(timeIntervalSinceReferenceDate: 60 * 1000 + 5)
var log = ActivityLog()
log.record(one(10), at: t0)
check("log: the first load adds nothing", 0, log.bars(for: "a", at: t0).reduce(0, +))
log.record(one(14), at: t0.addingTimeInterval(15))
check("log: new calls go into this minute", 4, log.bars(for: "a", at: t0.addingTimeInterval(15)).last!)
log.record(one(14), at: t0.addingTimeInterval(30))
check("log: the same count adds nothing", 4, log.bars(for: "a", at: t0.addingTimeInterval(30)).last!)
log.record(one(20), at: t0.addingTimeInterval(70))
check("log: the next minute is the next bar", [4, 6], Array(log.bars(for: "a", at: t0.addingTimeInterval(70)).suffix(2)))
check("log: twelve bars", 12, log.bars(for: "a", at: t0).count)
check("log: the rate is calls a minute over 3 minutes", 3, log.rate(at: t0.addingTimeInterval(70)))
log.record(one(3), at: t0.addingTimeInterval(80))
check("log: a count that went down (a new session) adds nothing", 6, log.bars(for: "a", at: t0.addingTimeInterval(80)).last!)
log.record(one(nil, beat: 1), at: t0.addingTimeInterval(90))
log.record(one(nil, beat: 2), at: t0.addingTimeInterval(100))
check("log: with no count, each new heartbeat is one", 8, log.bars(for: "a", at: t0.addingTimeInterval(100)).last!)
log.record(StatusFile(updatedAt: now, items: [], agents: []), at: t0.addingTimeInterval(110))
check("log: an agent that is gone is forgotten", 0, log.bars(for: "a", at: t0.addingTimeInterval(110)).reduce(0, +))

// The processor line.
func ticks(_ user: UInt32, _ system: UInt32, _ idle: UInt32, _ nice: UInt32 = 0) -> CPULoad.Ticks {
    .init(user: user, system: system, idle: idle, nice: nice)
}
check("cpu: busy ticks over all ticks", 0.25, CPULoad.share(from: ticks(100, 50, 1000), to: ticks(115, 55, 1060)) ?? -1)
check("cpu: nice ticks are busy", 0.5, CPULoad.share(from: ticks(0, 0, 0), to: ticks(10, 10, 40, 20)) ?? -1)
check("cpu: an idle Mac is zero", 0.0, CPULoad.share(from: ticks(5, 5, 5), to: ticks(5, 5, 105)) ?? -1)
check("cpu: every core full is one", 1.0, CPULoad.share(from: ticks(5, 5, 5), to: ticks(55, 55, 5)) ?? -1)
check("cpu: no tick passed, no answer", true, CPULoad.share(from: ticks(5, 5, 5), to: ticks(5, 5, 5)) == nil)
check("cpu: a counter that started over still counts", 0.5,
      CPULoad.share(from: ticks(UInt32.max - 4, 0, 0), to: ticks(5, 0, 10)) ?? -1)
func tone(_ t: CPULoad.Tone) -> [Double] { [t.red, t.green, t.blue].map { ($0 * 100).rounded() / 100 } }
check("heat: an idle Mac is green", tone(CPULoad.calm), tone(CPULoad.heat(0)))
check("heat: still green at 30%", tone(CPULoad.calm), tone(CPULoad.heat(0.30)))
check("heat: half way from green to yellow at 45%", [0.60, 0.86, 0.34], tone(CPULoad.heat(0.45)))
check("heat: yellow at 60%", tone(CPULoad.warm), tone(CPULoad.heat(0.60)))
check("heat: red from 85%", tone(CPULoad.hot), tone(CPULoad.heat(0.85)))
check("heat: every core full is red", tone(CPULoad.hot), tone(CPULoad.heat(1)))
check("heat: a load below zero is green", tone(CPULoad.calm), tone(CPULoad.heat(-0.2)))

let odd = #"{"updatedAt":"2026-11-27T19:00:00.250Z","items":[{"id":"x","title":"t","kind":"vote","state":"paused"}],"agents":[{"name":"a"}]}"#
let oddFile = try StatusFile.decode(Data(odd.utf8))
check("a time with fractions reads", true, oddFile.updatedAt > Date(timeIntervalSince1970: 0))
check("an unknown kind and state read as other", [StatusFile.Kind.other.rawValue, StatusFile.State.other.rawValue], [oddFile.items[0].kind.rawValue, oddFile.items[0].state.rawValue])
check("a missing optional key is nil", true, oddFile.agents[0].lastHeartbeat == nil && oddFile.items[0].agent == nil)
check("an agent with no item shows a dash", "—", Board(oddFile, now: oddFile.updatedAt).workers[0].task)

func logo(_ width: CGFloat, _ height: CGFloat, screen: CGFloat = 1500) -> [CGFloat] {
    let size = LogoSize.fit(CGSize(width: width, height: height), height: 100, screenWidth: screen)
    return [size.width, size.height]
}
check("logo: a square one is as tall as the clock", [100, 100], logo(1024, 1024))
check("logo: a small one grows to the clock's height", [200, 100], logo(32, 16))
check("logo: a tall one keeps its shape", [50, 100], logo(50, 100))
check("logo: a very wide one gets lower, and keeps its shape", [300, 30], logo(1000, 100))
check("logo: a narrow display makes it smaller", [80, 80], logo(64, 64, screen: 400))
check("logo: a picture with no size draws nothing", [0, 0], logo(0, 10))

// Claude Code's own list of sessions, with no Jig.
do {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("jig-screen-check-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    func write(_ path: String, _ text: String) {
        let file = home.appendingPathComponent(path)
        try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(text.utf8).write(to: file)
    }
    let t = Date(timeIntervalSince1970: 1_800_000_000)
    func ms(_ secondsAgo: Double) -> Int { Int((t.timeIntervalSince1970 - secondsAgo) * 1000) }
    func iso(_ secondsAgo: Double) -> String { ISO8601DateFormatter().string(from: t.addingTimeInterval(-secondsAgo)) }
    func tool(_ name: String, _ ago: Double) -> String {
        #"{"type":"assistant","timestamp":"\#(iso(ago))","message":{"content":[{"type":"tool_use","name":"\#(name)","input":{}}]}}"# + "\n"
    }
    func result(_ ago: Double) -> String {
        #"{"type":"user","timestamp":"\#(iso(ago))","message":{"content":[{"type":"tool_result","content":"ok"}]}}"# + "\n"
    }
    write("code/shop/.git/HEAD", "ref: refs/heads/main")
    write("code/shop-fix/.git", "gitdir: \(home.path)/code/shop/.git/worktrees/shop-fix\n")
    let shop = home.path + "/code/shop"
    check("claude: a repo's subfolder is the repo", "shop", ClaudeReader.project(of: shop + "/src/deep"))
    check("claude: a git worktree is the repo it came from", "shop", ClaudeReader.project(of: home.path + "/code/shop-fix"))
    check("claude: Claude Code's own worktree, also once it is gone", "shop", ClaudeReader.project(of: "/gone/shop/.claude/worktrees/calm-fox/src"))
    check("claude: a folder with no repo is its own name", "notes", ClaudeReader.project(of: "/gone/notes"))
    check("claude: the home folder", "home", ClaudeReader.project(of: NSHomeDirectory()))

    write("sessions/11.json", #"{"sessionId":"s-work","statusUpdatedAt":\#(ms(60)),"promptedAt":\#(ms(600)),"nameSource":"auto"}"#)
    write("sessions/12.json", #"{"sessionId":"s-ask","statusUpdatedAt":\#(ms(180)),"nameSource":"derived"}"#)
    write("sessions/13.json", #"{"sessionId":"s-rest","statusUpdatedAt":\#(ms(900))}"#)
    write("sessions/16.json", #"{"sessionId":"someone-else","statusUpdatedAt":\#(ms(5))}"#)
    write("jobs/abcdef12/state.json", #"{"updatedAt":"\#(iso(30 * 86400))"}"#)
    let mine = "projects/any-folder/s-work.jsonl"
    write(mine, tool("Read", 130) + result(125) + tool("Edit", 20) + result(15) + tool("Bash", 5))
    write("projects/any-folder/s-rest.jsonl", tool("Edit", 950) + result(940))
    let json = """
    [{"sessionId":"s-work","pid":11,"cwd":"\(shop)","kind":"interactive","name":"Fix the cart","startedAt":\(ms(9000)),"status":"busy"},
     {"sessionId":"s-ask","pid":12,"cwd":"\(shop)","kind":"interactive","name":"shop-3f","startedAt":\(ms(8000)),"status":"waiting","waitingFor":"permission prompt"},
     {"sessionId":"s-rest","pid":13,"cwd":"/gone/docs","name":"Tidy the guide","startedAt":\(ms(7000)),"status":"idle"},
     {"sessionId":"s-new","pid":14,"cwd":"/gone/docs","name":"docs-1a","startedAt":\(ms(10)),"status":"idle"},
     {"sessionId":"abcdef12-1","cwd":"/gone/docs","kind":"background","name":"Old job","startedAt":\(ms(31 * 86400)),"state":"blocked"},
     {"sessionId":"s-job","cwd":"/gone/docs","kind":"background","name":"New job","startedAt":\(ms(3600)),"state":"blocked"},
     {"sessionId":"s-lost","pid":16,"cwd":"/gone/docs","name":"Long build","startedAt":\(ms(300)),"status":"busy"},
     {"sessionId":"s-odd","pid":17,"name":"Odd","status":"a word from next year"},
     {"sessionId":42}, "not a session"]
    """
    let list = try ClaudeSession.list(Data(json.utf8))
    check("claude: an entry in another shape is left out", 8, list.count)
    let reader = ClaudeReader(home: home)
    let status = reader.status(list, now: t)
    let seen = Board(status, now: t)
    check("claude: at work, stalled or not", ["Fix the cart", "Long build"], seen.workers.map(\.task))
    check("claude: a waiting session is blocked; one given up long ago is not", ["New job", "New session"], seen.blocked.map(\.title))
    check("claude: why it waits shows beside the project", "shop · needs your permission", seen.blocked[1].origin)
    check("claude: how long it waits", t.addingTimeInterval(-180), seen.blocked[1].since)
    check("claude: at rest is done; one that never ran is not", ["Tidy the guide"], seen.finished.map(\.title))
    check("claude: there is no queue to count", false, seen.hasQueue)
    check("claude: work counts from the prompt", t.addingTimeInterval(-600), seen.workers[0].since)
    check("claude: the tool that runs now", "running a command", seen.workers[0].action)
    check("claude: another session's file is not read", t.addingTimeInterval(-300), seen.workers[1].heartbeat)
    check("claude: the calls of the last minutes", 3, reader.history["shop"]?.reduce(0, +))
    check("claude: the strips are full at the first load", 3, ActivityLog(reader.history, at: t).bars(for: "shop", at: t).reduce(0, +))

    // Background sessions: one between two steps, and the ones that ended.
    write("jobs/aaaaaaaa/state.json", #"{"updatedAt":"\#(iso(3 * 3600))"}"#)
    write("jobs/bbbbbbbb/state.json", #"{"updatedAt":"\#(iso(3 * 86400))"}"#)
    let jobs = try ClaudeSession.list(Data("""
    [{"sessionId":"loop-1","pid":21,"cwd":"/gone/a","kind":"background","name":"A loop","startedAt":\(ms(9000)),"status":"idle","state":"working"},
     {"sessionId":"loop-2","cwd":"/gone/b","kind":"background","name":"Waits for a build","startedAt":\(ms(9000)),"state":"working"},
     {"sessionId":"aaaaaaaa-1","cwd":"/gone/c","kind":"background","name":"Done today","startedAt":\(ms(5 * 86400)),"state":"done"},
     {"sessionId":"bbbbbbbb-1","cwd":"/gone/c","kind":"background","name":"Done last week","startedAt":\(ms(5 * 86400)),"state":"done"},
     {"sessionId":"aaaaaaaa-2","cwd":"/gone/c","kind":"background","name":"Failed today","startedAt":\(ms(5 * 86400)),"state":"failed"},
     {"sessionId":"bbbbbbbb-2","cwd":"/gone/c","kind":"background","name":"Failed last week","startedAt":\(ms(5 * 86400)),"state":"failed"},
     {"sessionId":"s-stop","cwd":"/gone/c","kind":"background","name":"Stopped","startedAt":\(ms(60)),"state":"stopped"}]
    """.utf8))
    let ran = Board(ClaudeReader(home: home).status(jobs, now: t), now: t)
    check("claude: a session between two steps is not stalled", [false, false], ran.workers.map(\.stalled))
    check("claude: it counts as running", 2, ran.running)
    check("claude: a background session that ended today is done", ["Done today"], ran.finished.map(\.title))
    check("claude: only today's failures count", 1, ran.failed)

    // A light on a title says how the turn ended. Claude Code's list says only that the session rests.
    write("sessions/31.json", #"{"sessionId":"s-red","statusUpdatedAt":\#(ms(240))}"#)
    write("projects/any-folder/s-green.jsonl", tool("Edit", 950) + result(940))
    let lit = try ClaudeSession.list(Data("""
    [{"sessionId":"s-red","pid":31,"cwd":"\(shop)","name":"🔴 Post the video","startedAt":\(ms(9000)),"status":"idle"},
     {"sessionId":"s-blue","pid":32,"cwd":"/gone/a","name":"🔵 Build the app","startedAt":\(ms(8000)),"status":"idle"},
     {"sessionId":"s-green","pid":33,"cwd":"/gone/docs","name":"🟢 Tidy the guide","startedAt":\(ms(7000)),"status":"idle"},
     {"sessionId":"s-again","pid":34,"cwd":"/gone/b","name":"🔴 Asked, then answered","startedAt":\(ms(60)),"status":"busy"}]
    """.utf8))
    let lights = Board(ClaudeReader(home: home).status(lit, now: t), now: t)
    check("claude: a turn that ended with an ask (🔴) is blocked", ["Post the video"], lights.blocked.map(\.title))
    check("claude: it waits for you, since its turn ended", ["shop · waits for you"], lights.blocked.map(\.origin))
    check("claude: how long it has asked", [t.addingTimeInterval(-240)], lights.blocked.map(\.since))
    check("claude: it is a question, not a permission", [.question], lights.blocked.map(\.kind))
    check("claude: work left running (🔵) is at work, and so is an old 🔴 that is busy again",
          ["Asked, then answered", "Build the app"], lights.workers.map(\.task).sorted())
    check("claude: work left running is not stalled", [false, false], lights.workers.map(\.stalled))
    check("claude: a turn that ended done (🟢) is done", ["Tidy the guide"], lights.finished.map(\.title))

    // The next load reads only what was added, and a half-written line waits for its end.
    let handle = try FileHandle(forWritingTo: home.appendingPathComponent(mine))
    try handle.seekToEnd()
    let next = tool("Grep", 1)
    try handle.write(contentsOf: Data((result(2) + next.prefix(40)).utf8))
    var again = reader.status(list, now: t)
    check("claude: a half-written line is not read", 3, again.agents.first { $0.name == "shop" }?.toolCalls)
    check("claude: a tool that is done leaves it thinking", "", again.agents.first { $0.name == "shop" }?.activity)
    try handle.write(contentsOf: Data(next.dropFirst(40).utf8))
    again = reader.status(list, now: t)
    check("claude: the line is read once it is whole", 4, again.agents.first { $0.name == "shop" }?.toolCalls)
    check("claude: nothing is counted twice", 4, reader.status(list, now: t).agents.first { $0.name == "shop" }?.toolCalls)

    // The first session of a project ends: the second one keeps its name, and so its strip.
    let two = [ClaudeSession](list.prefix(2)).map { s -> ClaudeSession in var c = s; c.status = "busy"; return c }
    check("claude: a second session of a project gets a number", ["shop", "shop 2"], reader.status(two, now: t).agents.map(\.name))
    check("claude: it keeps its name when the first one ends", ["shop 2"], reader.status([two[1]], now: t).agents.map(\.name))

    // A session that waits for its helper agents is alive.
    write("projects/any-folder/s-long.jsonl", tool("Agent", 1500))
    write("projects/any-folder/s-long/subagents/agent-1.jsonl", "{}")
    let helper = home.appendingPathComponent("projects/any-folder/s-long/subagents/agent-1.jsonl")
    try FileManager.default.setAttributes([.modificationDate: t.addingTimeInterval(-8)], ofItemAtPath: helper.path)
    let long = ClaudeSession.one("s-long", status: "busy")
    check("claude: a session with a helper at work is not stalled", false, Board(reader.status([long], now: t), now: t).workers[0].stalled)
}

// A new install opens in color. A background the owner picked stays, also one from an older version.
check("background: a new install starts with the built-in pictures", .builtIn, BackgroundKind.start(saved: nil))
check("background: a color that was picked stays", .solid, BackgroundKind.start(saved: "solid"))
check("background: a photo folder that was picked stays", .slideshow, BackgroundKind.start(saved: "slideshow"))

check("background: a workshop from an older version becomes the flying workbenches", .flying, BackgroundKind.start(saved: "workshop"))
check("background: the flying workbenches that were picked stay", .flying, BackgroundKind.start(saved: "flying"))
check("background: every screensaver has a name in the menu", 4, Set(BackgroundKind.allCases.map(\.label)).count)

// The flying workbenches: one bench for each session, in the panel's order.
let shop = Workshop(board, now: now)
check("workshop: blocked first, then working, then done", [.blocked, .blocked, .stalled, .stalled, .steady, .steady, .busy, .done], shop.benches.map(\.mood))
check("workshop: a bench has its project's name, with no number", ["shop", "docs", "shop", "feeds", "site", "news", "shop", "shop"], shop.benches.map(\.label))
check("workshop: every session has a bench", 0, shop.hidden)
check("workshop: a name gives the same number on every run", 3617, Workshop.seed("shop"))
let small = Workshop(board, now: now, most: 6)
check("workshop: a full sky keeps the blocked and the working, and counts the rest", [2, 2, 0], [small.hidden, small.benches.filter { $0.mood == .blocked }.count, small.benches.filter { $0.mood == .done }.count])
check("workshop: an empty board has no benches", true, Workshop(Board(StatusFile(updatedAt: now, items: [], agents: []), now: now), now: now) == .empty)

// A session's birdhouse grows with its tool calls, fast at first and then slower.
func built(_ calls: Int?, minutes: Double? = nil) -> Double {
    Workshop.built(calls: calls, since: minutes.map { now.addingTimeInterval(-$0 * 60) }, now: now)
}
check("workshop: a session with no tool call has a floor and no wall", 0, built(0))
check("workshop: the walls are full near 60 tool calls", [false, true, true], [built(40) >= 0.95, built(60) >= 0.95, built(60) < 0.96])
check("workshop: a birdhouse is never done before its session is", true, built(100_000) <= 1 && shop.benches.filter { $0.mood != .done }.allSatisfy { $0.built < 1 || $0.built == built(100_000) })
check("workshop: with no count of tool calls, the time since the start stands in", built(40), built(nil, minutes: 10))
check("workshop: a done session's birdhouse is built", [1], shop.benches.filter { $0.mood == .done }.map(\.built))
check("workshop: a blocked session keeps what it built", built(41), shop.benches[0].built)

// The flying workbenches remember what changed, so a bench moves from one state to the next.
// A cast of made-up sessions, in a board's order: blocked, working, done.
func cast(_ sessions: (String, Workshop.Mood)...) -> Workshop {
    let groups = [sessions.filter { $0.1 == .blocked }, sessions.filter { $0.1 != .blocked && $0.1 != .done }, sessions.filter { $0.1 == .done }]
    return Workshop(benches: groups.flatMap { $0 }.map { name, mood in
        Workshop.Bench(id: (mood == .blocked ? "session:" : "worker:") + name, name: name, label: name, mood: mood, craft: .saw,
                       seed: Workshop.seed(name), built: 0.3)
    }, hidden: 0)
}
func near(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }

// The screen opens: every state shows at once.
var opening = WorkshopChanges()
opening.note(cast(("shop", .blocked), ("site", .busy), ("docs", .done)), muted: true, at: 100)
check("changes: no move at the start: a blocked bench hovers already, with its bubble out", [1, 1, 1],
      [opening["shop"]!.hover.value(at: 100), opening["shop"]!.ask.value(at: 100), opening.gray.value(at: 100)])
check("changes: no move at the start: nothing celebrates work that was done before", true, opening["docs"]!.celebrating(at: 100.1) == nil)
check("changes: no move at the start: no session has a time of change", [true, true, true], ["shop", "site", "docs"].map { opening[$0]!.at == nil })
check("changes: a still picture is the same as a screen that just opened", opening, WorkshopChanges(cast(("shop", .blocked), ("site", .busy), ("docs", .done)), muted: true, at: 100))
opening.note(cast(("shop", .blocked), ("site", .steady), ("docs", .done)), muted: true, at: 130)
check("changes: a session that only slows down makes no move", [0, 0], [opening["site"]!.hover.value(at: 131), opening["site"]!.ask.value(at: 131)])
check("changes: its mood before is kept", [.busy, .steady], [opening["site"]!.before!, opening["site"]!.mood])

// A session blocks: its bench has another id, and it is the same bench.
let asks = StatusFile(updatedAt: now, items: file.items + [.init(id: "session:b2", title: "?", kind: .question, state: .waitingUser, agent: "shop 2", waitingSince: now)],
                      agents: file.agents, fleets: file.fleets)
let waits = Workshop(Board(asks, now: now), now: now)
let was = shop.benches.first { $0.name == "shop 2" }!, isNow = waits.benches.first { $0.name == "shop 2" }!
check("changes: a session that blocks has another id", ["worker:shop 2", "session:b2"], [was.id, isNow.id])
check("changes: a session that blocks keeps its identity", [true, true, true], [was.seed == isNow.seed, was.craft == isNow.craft, was.built == isNow.built])
var memory = WorkshopChanges(shop, muted: true, at: 0)
memory.note(waits, muted: true, at: 10)
check("changes: it knows the mood before, and when it changed", [.busy, .blocked], [memory["shop 2"]!.before!, memory["shop 2"]!.mood])
check("changes: when it changed", 10, memory["shop 2"]!.at)
check("changes: the row makes room for it: the first one moves over", [near(0.25), near(1.0 / 6)], [opening.sessions.count == 3 ? near(memory["shop"]!.slot.from) : 0, near(memory["shop"]!.slot.to)])

// Needs you: the bench flies to its hover place in 1.5 seconds, the sky is gray after 0.9, then the bubble pops in.
var one = WorkshopChanges(cast(("cart", .busy), ("site", .busy)), muted: false, at: 0)
one.note(cast(("cart", .blocked), ("site", .busy)), muted: true, at: 10)
let flight = one["cart"]!
check("changes: needs you: the bench leaves from where it is", [0, 0], [flight.hover.value(at: 10), flight.pull.value(at: 10)])
check("changes: needs you: it is half way after half the time", 0.5, near(flight.hover.value(at: 10.75)))
check("changes: needs you: it hovers after 1.5 seconds", [1, 1], [flight.hover.value(at: 11.5), flight.pull.value(at: 11.5)])
check("changes: needs you: the sky is gray after 0.9 seconds", [0, 0.5, 1], [one.gray.value(at: 10), near(one.gray.value(at: 10.45)), one.gray.value(at: 10.9)])
check("changes: needs you: then the bubble pops in", [0, 1], [flight.ask.value(at: 10.9), flight.ask.value(at: 11.15)])
check("changes: needs you: its clock stops, so its path waits for it", flight.flown(at: 10.6), flight.flown(at: 30))
check("changes: needs you: the bench brakes, it does not stop dead", [10.244, 10.3], [near(flight.flown(at: 10.3)), near(flight.flown(at: 10.6))])
check("changes: a bench that was not blocked has no part in it", [0, 0], [one["site"]!.hover.value(at: 11), one["site"]!.ask.value(at: 11)])

// Answered after it settled: the bubble goes, the color comes back, and the bench flies on from its hover place.
var answered = one
answered.note(cast(("cart", .busy), ("site", .busy)), muted: false, at: 20)
check("changes: answered: the bubble goes and the color comes back", [0, 0], [answered["cart"]!.ask.value(at: 20.2), answered.gray.value(at: 20.9)])
check("changes: answered: the bench flies on from its hover place, never from its old path",
      .row(before: .own, left: 10, slot: 0.5, amount: 1, clock: flight.flown(at: 20)), answered["cart"]!.anchor)
check("changes: answered: nothing jumps at that moment", [1, near(flight.flown(at: 20))], [answered["cart"]!.hover.value(at: 20), near(answered["cart"]!.flown(at: 20))])
check("changes: answered: it is back at its height after 1.5 seconds", 0, answered["cart"]!.hover.value(at: 21.5))

// Answered during the flight in: the bench turns from where it is.
var early = one
early.note(cast(("cart", .busy), ("site", .busy)), muted: false, at: 10.6)
let turned = early["cart"]!
check("changes: answered during the flight in: the bench is where it was", [near(flight.hover.value(at: 10.6)), near(flight.flown(at: 10.6))],
      [near(turned.hover.value(at: 10.6)), near(turned.flown(at: 10.6))])
check("changes: answered during the flight in: its path runs on from that place", .row(before: .own, left: 10, slot: 0.5, amount: flight.pull.value(at: 10.6), clock: flight.flown(at: 10.6)), turned.anchor)
check("changes: answered during the flight in: it was not half way yet", true, flight.pull.value(at: 10.6) > 0.3 && flight.pull.value(at: 10.6) < 0.5)
check("changes: answered during the flight in: it goes back, and the bubble never shows", [1, 0, 0],
      [turned.hover.value(at: 10.9) < turned.hover.value(at: 10.6) ? 1 : 0, turned.hover.value(at: 11.2), turned.ask.value(at: 11.2)])
check("changes: answered during the flight in: the sky gets its color back from the gray it had", [near(one.gray.value(at: 10.6)), 0],
      [near(early.gray.value(at: 10.6)), early.gray.value(at: 11.5)])
check("changes: answered during the flight in: its mood before is the blocked one", [.blocked, .busy], [turned.before!, turned.mood])

// Blocked again during the flight out: the bench turns back from where it is.
var again = answered
again.note(cast(("cart", .blocked), ("site", .busy)), muted: true, at: 20.5)
let back = again["cart"]!
check("changes: blocked again during the flight out: the bench is where it was", [near(answered["cart"]!.hover.value(at: 20.5)), near(answered["cart"]!.flown(at: 20.5))],
      [near(back.hover.value(at: 20.5)), near(back.flown(at: 20.5))])
check("changes: blocked again during the flight out: it was on its way", true, back.hover.value(at: 20.5) > 0.5 && back.hover.value(at: 20.5) < 1)
check("changes: blocked again during the flight out: it flies back to its hover place", [1, 1], [back.hover.value(at: 22), back.pull.value(at: 22)])
check("changes: blocked again during the flight out: the bubble comes back after the gray", [0, 1], [back.ask.value(at: 21.4), back.ask.value(at: 21.65)])
check("changes: blocked again during the flight out: it keeps the path it flew on", answered["cart"]!.anchor, back.anchor)

// Finished: the robot celebrates for 4.5 seconds, once. The bench slows down for it.
var done = WorkshopChanges(cast(("cart", .busy), ("site", .busy)), muted: false, at: 0)
done.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 10)
let party = done["site"]!
check("changes: finished: the robot celebrates for 4.5 seconds", [0, 2.5, nil, nil], [party.celebrating(at: 10), party.celebrating(at: 12.5), party.celebrating(at: 14.5), party.celebrating(at: 9.9)])
check("changes: finished: the birdhouse is built", 1, party.built)
check("changes: finished: the bench slows down, and never flies back", [true, true],
      [party.flown(at: 14.5) - party.flown(at: 10) < 3, stride(from: 10.0, to: 16, by: 0.05).allSatisfy { party.flown(at: $0 + 0.05) > party.flown(at: $0) }])
check("changes: finished: then it flies at its speed again", 1, near(party.flown(at: 17) - party.flown(at: 16)))
check("changes: finished: it does not leave its path", [true, true], [party.hover.value(at: 11) == 0, party.anchor == .own])
done.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 12)
check("changes: finished: the same cast again changes nothing", party, done["site"]!)

// Finished out of view: the celebration waits until the bench is in clear view for all of it.
// A made-up sky: the bench is in clear view from 12 to 14 (too short) and from 20 to 30.
func inView(_ changes: WorkshopChanges, _ time: Double) -> Bool { (12...14).contains(time) || (20...30).contains(time) }
var seen = WorkshopChanges(cast(("cart", .busy), ("site", .busy)), muted: false, at: 0)
seen.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 25)
check("changes: finished in clear view: it is not sung yet", ["site"], seen.unsung(at: 25))
seen.hold("site", at: 25) { inView($0, $1) }
check("changes: finished in clear view: the celebration starts at once, as before", [0, 0.5], [seen["site"]!.celebrating(at: 25), seen["site"]!.celebrating(at: 25.5)])
check("changes: finished in clear view: nothing waits", false, seen["site"]!.holds(at: 25))

var unseen = WorkshopChanges(cast(("cart", .busy), ("site", .busy)), muted: false, at: 0)
unseen.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 10)
unseen.hold("site", at: 10) { inView($0, $1) }
let held = unseen["site"]!
check("changes: finished out of view: the celebration waits for room for all of it, not the first glimpse", [nil, nil, 0], [held.celebrating(at: 10), held.celebrating(at: 13), held.celebrating(at: 20)])
check("changes: finished out of view: the robot works on at its mood before", [.busy, .busy, .done], [held.mood(at: 10), held.mood(at: 19.9), held.mood(at: 20)])
check("changes: finished out of view: its hand works till the celebration", [1, 1, 0], [held.work.value(at: 10.5), held.work.value(at: 19.9), held.work.value(at: 20.3)])
check("changes: finished out of view: the bench flies at its speed till then", 1, near(held.flown(at: 19) - held.flown(at: 18)))
check("changes: finished out of view: it keeps when the session finished", 10, held.at)
check("changes: finished out of view: its clock never runs back", true, stride(from: 10.0, to: 26, by: 0.05).allSatisfy { held.flown(at: $0 + 0.05) > held.flown(at: $0) })
unseen.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 15)
check("changes: finished out of view: a new cast keeps the wait", held, unseen["site"]!)
check("changes: finished out of view: while it waits, it is not sung yet", ["site"], unseen.unsung(at: 15))
check("changes: finished out of view: once it starts, it is sung", [String](), unseen.unsung(at: 20.1))
var working = unseen
working.note(cast(("cart", .busy), ("site", .busy)), muted: false, at: 15)
check("changes: finished out of view: a session that works again before its turn never celebrates", [nil, nil], [working["site"]!.celebrating(at: 20), working["site"]!.celebrating(at: 22)])
var asleep = WorkshopChanges(cast(("cart", .busy), ("site", .stalled)), muted: false, at: 0)
asleep.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 10)
let resting = asleep["site"]!.work
asleep.hold("site", at: 10) { inView($0, $1) }
check("changes: finished out of view while asleep: the robot sleeps on", [.stalled, .done], [asleep["site"]!.mood(at: 15), asleep["site"]!.mood(at: 20)])
check("changes: finished out of view while asleep: its hand stays at rest", [resting.value(at: 10), 0, 0], [asleep["site"]!.work.value(at: 10), asleep["site"]!.work.value(at: 20), asleep["site"]!.work.value(at: 20.1)])
check("changes: finished out of view: the birdhouse stays as it was till the celebration", [0.3, 0.3, 1], [held.built(at: 10), held.built(at: 19.9), held.built(at: 20)])
var waved = one
waved.note(cast(("cart", .done), ("site", .busy)), muted: false, at: 20)
waved.hold("cart", at: 20) { _, t in t >= 30 }
check("changes: finished out of view while blocked: the bench flies on at a steady pace", .steady, waved["cart"]!.mood(at: 25))
check("changes: finished out of view while blocked: its hand stays at rest", [0, 0], [waved["cart"]!.work.value(at: 20), waved["cart"]!.work.value(at: 30)])
var never = WorkshopChanges(cast(("cart", .busy), ("site", .busy)), muted: false, at: 0)
never.note(cast(("cart", .busy), ("site", .done)), muted: false, at: 10)
never.hold("site", at: 10) { _, _ in false }
check("changes: finished, and never in clear view: it celebrates at once, as before", 0, never["site"]!.celebrating(at: 10))

// Done before the screen opened: no move, as before.
var before = WorkshopChanges(cast(("cart", .busy), ("site", .done)), muted: false, at: 0)
check("changes: done before the screen opened: nothing to sing", [String](), before.unsung(at: 0))
before.hold("site", at: 0) { inView($0, $1) }
check("changes: done before the screen opened: no celebration, ever", [nil, nil], [before["site"]!.celebrating(at: 0), before["site"]!.celebrating(at: 21)])

// Finished while blocked: the bubble goes, the bench flies on, and the robot celebrates on the way.
var both = one
both.note(cast(("cart", .done), ("site", .busy)), muted: false, at: 20)
let last = both["cart"]!
check("changes: finished while blocked: its mood before is the blocked one", [.blocked, .done], [last.before!, last.mood])
check("changes: finished while blocked: the robot celebrates", 0.5, last.celebrating(at: 20.5))
check("changes: finished while blocked: the bench leaves the row from where it is", [1, 0], [last.hover.value(at: 20), last.hover.value(at: 21.5)])
check("changes: finished while blocked: the bubble goes and the color comes back", [0, 0], [last.ask.value(at: 20.2), both.gray.value(at: 20.9)])
check("changes: finished while blocked: its clock never runs back", true, stride(from: 20.0, to: 26, by: 0.05).allSatisfy { last.flown(at: $0 + 0.05) >= last.flown(at: $0) })

// Two block together: each takes the place in the row that is on its way, so they do not cross.
var two = WorkshopChanges(cast(("cart", .busy), ("site", .busy), ("docs", .busy)), muted: false, at: 0)
let wherever = ["cart": 900.0, "site": 200.0, "docs": 500.0]
two.note(cast(("cart", .blocked), ("site", .blocked), ("docs", .busy)), muted: true, at: 10, places: { wherever[$0] })
check("changes: two that block together settle side by side, the left one on the left", ["site", "cart"], two.order)
check("changes: each has its own place in the row", [0.75, 0.25], [two["cart"]!.slot.to, two["site"]!.slot.to])
two.note(cast(("cart", .blocked), ("site", .blocked), ("docs", .blocked)), muted: true, at: 20, places: { wherever[$0] })
check("changes: a third one goes between them, and they make room", ["site", "docs", "cart"], two.order)
check("changes: they make room in 0.9 seconds", [0.75, near(5.0 / 6)], [two["cart"]!.slot.value(at: 20), near(two["cart"]!.slot.value(at: 20.9))])
check("changes: the row knows how many share it", [2, 3], [two.row.value(at: 20), two.row.value(at: 20.9)])
two.note(cast(("cart", .blocked), ("site", .busy), ("docs", .blocked)), muted: true, at: 30)
check("changes: a session that is answered leaves the row", ["docs", "cart"], two.order)

// A session the screen never saw, and it waits already: its bench flies in.
var fresh = WorkshopChanges(cast(("cart", .busy)), muted: false, at: 0)
fresh.note(cast(("cart", .busy), ("site", .blocked)), muted: true, at: 10)
check("changes: a new session that waits flies in from its path", [0, 1, 0, 1], [fresh["site"]!.hover.value(at: 10), fresh["site"]!.hover.value(at: 11.5), fresh["site"]!.ask.value(at: 10.5), fresh["site"]!.ask.value(at: 11.2)])
fresh.note(cast(("cart", .busy), ("site", .blocked), ("docs", .done)), muted: true, at: 20)
check("changes: a new session that is done already does not celebrate", true, fresh["docs"]!.celebrating(at: 20.5) == nil)
fresh.note(cast(("cart", .busy)), muted: false, at: 30)
check("changes: a session that is gone is forgotten", ["cart"], fresh.sessions.keys.sorted())

// Plan limits.
do {
let plan = file.limits!
check("limits: the sample has both", [62, 83], plan.shown(at: now).map(\.percent))
check("limits: 80% is amber, under it plain", [PlanLimits.Tone.plain, .high], plan.shown(at: now).map(\.tone))
check("limits: the board shows them, the 5-hour one first", ["5-hour", "Week"], board.limits.map(\.label))
check("limits: a reading of 2 minutes is not old", false, board.limitsOld)
check("limits: a reading of 40 minutes is old", true, Board(file, now: now.addingTimeInterval(40 * 60)).limitsOld)
check("limits: a limit past its reset is gone", ["Week"], plan.shown(at: now.addingTimeInterval(3 * 3600)).map(\.label))
check("limits: none left, none shown, and the panel is as before", [true, false],
      [Board(file, now: now.addingTimeInterval(4 * 86400)).limits.isEmpty, Board(file, now: now.addingTimeInterval(4 * 86400)).limitsOld])
var noLimits = file; noLimits.limits = nil
check("limits: no reading takes no room", true, Board(noLimits, now: now).limits.isEmpty)
check("limits: their line takes room from the lists", true,
      Board(noLimits, now: now).layout(room: 420).workers >= board.layout(room: 420).workers)
func tones(_ used: Double) -> PlanLimits.Tone {
    PlanLimits(at: now, fiveHour: .init(used: used, resetsAt: now.addingTimeInterval(60)), sevenDay: nil).shown(at: now)[0].tone
}
check("limits: amber at 80, red at 95; 79.9 is not 80", [.plain, .high, .high, .full, .full], [79.9, 80, 94.9, 95, 120].map(tones))
let us = Locale(identifier: "en_US"), utcZone = TimeZone(identifier: "UTC")!
check("limits: a reset within the day is a time", "9:10 PM", PlanLimits.resets(plan.fiveHour!.resetsAt, from: now, locale: us, timeZone: utcZone).replacingOccurrences(of: "\u{202F}", with: " "))
check("limits: a later reset has its day; a whole hour has no minutes", "Mon 5 PM",
      PlanLimits.resets(plan.sevenDay!.resetsAt, from: now, locale: us, timeZone: utcZone).replacingOccurrences(of: "\u{202F}", with: " "))
let line = Data(#"{"session_id":"s","transcript_path":"/t.jsonl","rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1738425600},"seven_day":{"used_percentage":41}}}"#.utf8)
let read = PlanLimits.statusLine(line, at: now)
check("status line: the 5-hour limit reads", 23.5, read?.fiveHour?.used ?? 0)
check("status line: a limit with no reset is none", true, read?.sevenDay == nil)
check("status line: the reset is in Unix seconds", Date(timeIntervalSince1970: 1738425600), read?.fiveHour?.resetsAt ?? .distantPast)
check("status line: its transcript", "/t.jsonl", PlanLimits.transcript(in: line) ?? "")
check("status line: no limits, no reading", true, PlanLimits.statusLine(Data(#"{"session_id":"s"}"#.utf8), at: now) == nil)
let older = PlanLimits(at: now.addingTimeInterval(-60), fiveHour: nil, sevenDay: nil)
check("limits: the newer reading wins, either way round", [older.at, older.at, plan.at],
      [PlanLimits.newer(older, plan), PlanLimits.newer(plan, older), PlanLimits.newer(nil, plan)].map { $0?.at })
// The status line step: in, and out again as it was.
let step = "sh \"/x/status-line.sh\""
let mine = Data(#"{"model":"opus","statusLine":{"type":"command","command":"my-line","padding":2}}"#.utf8)
let (stepped, before) = try StatusLineEdit.on(mine, step: step)
check("step: on runs the step", true, StatusLineEdit.isOn(stepped, step: step))
check("step: on keeps the other settings and the line's own", ["model": "opus", "padding": "2"],
      { let j = try! JSONSerialization.jsonObject(with: stepped) as! [String: Any]
        return ["model": j["model"] as! String, "padding": "\((j["statusLine"] as! [String: Any])["padding"]!)"] }())
check("step: it runs the old command", "my-line", StatusLineEdit.command(in: before) ?? "")
let back = try StatusLineEdit.off(stepped, step: step, before: before)!
check("step: off puts the old line back", "my-line",
      ((try! JSONSerialization.jsonObject(with: back) as! [String: Any])["statusLine"] as! [String: Any])["command"] as! String)
let (fromNone, noneBefore) = try StatusLineEdit.on(nil, step: step)
check("step: with no line before, off takes it out", true,
      (try! JSONSerialization.jsonObject(with: try StatusLineEdit.off(fromNone, step: step, before: noneBefore)!) as! [String: Any])["statusLine"] == nil)
check("step: a line changed since stays", true, try StatusLineEdit.off(mine, step: step, before: before) == nil)
check("step: settings that are no JSON are left alone", StatusLineEdit.Problem.notJSON,
      { do { _ = try StatusLineEdit.on(Data("{oops".utf8), step: step); return nil } catch { return error as? StatusLineEdit.Problem } }() ?? nil)
}

// Hide names: the screen shows no title, project, question, issue number or computer, and the counts stay.
let hidden = board.hidingNames()
let shown = hidden.blocked.flatMap { [$0.title, $0.origin] } + hidden.workers.flatMap { [$0.line, $0.project] }
    + hidden.finished.map(\.title) + hidden.fleets.flatMap { [$0.name, $0.host ?? ""] } + hidden.repos.map(\.name)
let secrets = Set(file.items.map(\.title) + file.agents.map(\.name) + ["shop", "site", "docs", "feeds", "news", "mini", "#"])
check("hide names: no name is left on the panel", [String](), shown.filter { text in secrets.contains { !$0.isEmpty && text.contains($0) } })
check("hide names: each session is numbered, top to bottom",
      (1...(board.blocked.count + board.workers.count + board.finished.count)).map { "Session \($0)" },
      hidden.blocked.map(\.title) + hidden.workers.map(\.task) + hidden.finished.map(\.title))
check("hide names: the counts stay", [board.blocked.count, board.workers.count, board.finished.count, board.decisions, board.queued, board.shipped, board.waitingCount],
      [hidden.blocked.count, hidden.workers.count, hidden.finished.count, hidden.decisions, hidden.queued, hidden.shipped, hidden.waitingCount])
check("hide names: the states and what each agent does stay", board.workers.map { "\($0.stalled) \($0.action ?? "") \($0.fleet != nil)" },
      hidden.workers.map { "\($0.stalled) \($0.action ?? "") \($0.fleet != nil)" })
check("hide names: the agents share one list, with no project above it", [""], hidden.groups.map(\.project))
check("hide names: no project's name under a bench", [""], Array(Set(Workshop(board, now: now).hidingNames().benches.map(\.label))))
check("hide names: a bench keeps its craft and its name", Workshop(board, now: now).benches.map { "\($0.name) \($0.craft)" },
      Workshop(board, now: now).hidingNames().benches.map { "\($0.name) \($0.craft)" })

// The sound: once as a session starts to wait on the owner while the screen shows.
func waiting(_ ids: [String], since: Date? = nil, done: [String] = []) -> [Board.Wait] {
    let items = ids.map { StatusFile.Item(id: "session:\($0)", title: $0, kind: .question, state: .waitingUser, agent: $0, waitingSince: since) }
        + done.map { StatusFile.Item(id: "session:\($0)", title: $0, kind: .question, state: .done, agent: $0, completedAt: now) }
    return Board(StatusFile(updatedAt: now, items: items, agents: []), now: now).blocked
}
var chime = Chime(blocked: waiting(["a"]), now: now)
check("sound: none while nothing changes", false, chime.update(blocked: waiting(["a"]), now: now.addingTimeInterval(15)))
check("sound: plays once as a session blocks", [true, false], [chime.update(blocked: waiting(["a", "b"]), now: now.addingTimeInterval(120)),
                                                         chime.update(blocked: waiting(["a", "b"]), now: now.addingTimeInterval(135))])
var blockedBefore = Chime(blocked: [], now: now)
check("sound: not for a session that was blocked before the screen came up", false,
      blockedBefore.update(blocked: waiting(["old"], since: now.addingTimeInterval(-300)), now: now.addingTimeInterval(15)))
var finishing = Chime(blocked: [], now: now)
check("sound: not for a finished session", false, finishing.update(blocked: waiting([], done: ["x"]), now: now.addingTimeInterval(15)))
var quick = Chime(blocked: [], now: now)
check("sound: not more than once a minute", [true, false, false, true],
      [quick.update(blocked: waiting(["a"]), now: now.addingTimeInterval(10)),
       quick.update(blocked: waiting(["a", "b"]), now: now.addingTimeInterval(40)),
       quick.update(blocked: waiting(["a", "b"]), now: now.addingTimeInterval(80)),
       quick.update(blocked: waiting(["a", "b", "c"]), now: now.addingTimeInterval(90))])
var reopened = Chime(blocked: [], now: now.addingTimeInterval(20), lastPlayed: quick.lastPlayed)
check("sound: a screen closed and opened again keeps the minute", [false, true],
      [reopened.update(blocked: waiting(["d"]), now: now.addingTimeInterval(120)),
       reopened.update(blocked: waiting(["d", "e"]), now: now.addingTimeInterval(160))])
var asksAgain = Chime(blocked: [], now: now)
check("sound: a session that asks again after an answer plays again", [true, false, true],
      [asksAgain.update(blocked: waiting(["a"]), now: now.addingTimeInterval(10)),
       asksAgain.update(blocked: [], now: now.addingTimeInterval(80)),
       asksAgain.update(blocked: waiting(["a"]), now: now.addingTimeInterval(95))])

// Keep the Mac awake, and the low battery's line.
func working(_ names: [String], blocked: [String] = [], at: Date = now) -> Board {
    let items = names.map { StatusFile.Item(id: "w:\($0)", title: $0, kind: .task, state: .working, agent: $0, startedAt: at) }
        + blocked.map { StatusFile.Item(id: "session:\($0)", title: $0, kind: .question, state: .waitingUser, agent: $0) }
    let agents = names.map { StatusFile.Agent(name: $0, currentItemId: "w:\($0)", lastHeartbeat: at, activity: "Bash", toolCalls: 1) }
    return Board(StatusFile(updatedAt: at, items: items, agents: agents), now: at)
}
check("awake: holds while a session works", true, Power.holdsAwake(isOn: true, board: working(["a"]), now: now))
check("awake: not with the switch off", false, Power.holdsAwake(isOn: false, board: working(["a"]), now: now))
check("awake: not when no session works", false, Power.holdsAwake(isOn: true, board: working([]), now: now))
check("awake: a blocked session does not count", false, Power.holdsAwake(isOn: true, board: working([], blocked: ["b"]), now: now))
check("awake: lets go on old data", false, Power.holdsAwake(isOn: true, board: working(["a"]), now: now.addingTimeInterval(600)))
check("awake: lets go with no status", false, Power.holdsAwake(isOn: true, board: nil, now: now))
let low = Battery(percent: 18, onBattery: true)
check("battery: the line, as the issue words it", "Battery 18%. 2 agents work. Plug in.", Power.warning(battery: low, working: 2))
check("battery: one agent", "Battery 20%. 1 agent works. Plug in.", Power.warning(battery: Battery(percent: 20, onBattery: true), working: 1))
check("battery: none above 20%", nil, Power.warning(battery: Battery(percent: 21, onBattery: true), working: 2))
check("battery: none on the charger", nil, Power.warning(battery: Battery(percent: 5, onBattery: false), working: 2))
check("battery: none with no agent at work", nil, Power.warning(battery: low, working: 0))
check("battery: none on a Mac with no battery", nil, Power.warning(battery: nil, working: 2))
check("battery: the sample has agents at work for the line", true, Power.warning(battery: low, working: board.workers.count) != nil)
check("battery: its line takes room from the lists", true,
      board.layout(room: 300, battery: true).finished + board.layout(room: 300, battery: true).repos
        <= board.layout(room: 300).finished + board.layout(room: 300).repos)

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
