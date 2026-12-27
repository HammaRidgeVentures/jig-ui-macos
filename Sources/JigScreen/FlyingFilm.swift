import AppKit
import SwiftUI
import JigScreenCore

/// Films the flying workbenches: 16 seconds, from made-up sessions, with no logo. It needs no display and no
/// permission, and it never reads a real session.
///
///   JigScreen --film <folder> --flying
///
/// The story: the flock, one robot at work, its session needs you and its bench comes to you, you answer, and
/// another session finishes. The frames are the app's own screen, and nothing else.
/// It writes one PNG a frame, and `frames.txt` with the second each one belongs to and where the two benches of
/// the story are. `scripts/flying-film.py` makes the video from them: it moves the camera, and nothing more.
/// A frame is not filmed as it happens. It is drawn for its own second, so no frame is lost and a slow Mac makes
/// the same film.
enum FlyingFilm {
    private static var window: NSWindow?

    /// The seconds at which a session needs you, gets its answer, and another one finishes.
    /// `scripts/flying-film.py` moves the camera at the same times.
    static let blocksAt = 5.0, answeredAt = 9.0, finishesAt = 11.0, length = 16.0
    /// The seconds before the film's start that are drawn too. The script fades the film's end into them, so the film loops.
    static let lead = 0.5
    static let perSecond = 30.0
    /// The session that needs you, and the one that finishes.
    static let asks = "cart", finishes = "site"
    /// The second of the sky at the film's start. At this one the benches of the story are in view when their turn comes.
    static let sky = 1390.5

    /// One moment of a film: its second, the status then, and the second of the sky.
    struct Frame {
        var second: Double
        var status: StatusFile
        var sky: Double
        /// The frame is from before the story: nothing has changed yet.
        var isLead = false
    }

    static func run(to folder: String, store: StatusStore) {
        // The film's clock: this minute, from its 20th second. The time on the screen never changes in 16 seconds.
        let start = Date(timeIntervalSinceReferenceDate: (Date().timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 20)
        let first = Int(-lead * perSecond), last = Int(length * perSecond)
        let frames = (first..<last).map { n -> Frame in
            let second = Double(n) / perSecond
            return Frame(second: second, status: story(at: max(0, second), from: start), sky: sky + second, isLead: n < 0)
        }
        film(frames, from: start, names: [asks, finishes], to: folder, store: store)
    }

    /// Draws each frame into the folder. `names`: the sessions whose benches' places go into `frames.txt`.
    static func film(_ frames: [Frame], from start: Date, names: [String], size: CGSize = CGSize(width: 1920, height: 1080),
                     to folder: String, store: StatusStore) {
        let settings = Settings.shared
        settings.background = .flying
        settings.logoPath = nil
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

        let host = NSHostingView(rootView: SaverRootView(screenIndex: 0, hasJig: false)
            .environmentObject(store)
            .environmentObject(SaverSession(idleSince: start.addingTimeInterval(-300)))
            .environmentObject(CPUMeter(fixed: 0.34))
            .environmentObject(settings))
        host.sizingOptions = []
        let frame = NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        FlyingFilm.window = window

        var lines: [String] = []
        var changes = WorkshopChanges()
        var cast: Workshop?
        var shown: StatusFile?
        let writers = OperationQueue()
        writers.maxConcurrentOperationCount = 6

        func draw(_ index: Int) {
            guard index < frames.count else {
                writers.waitUntilAllOperationsAreFinished()
                try? lines.joined(separator: "\n").write(toFile: folder + "/frames.txt", atomically: true, encoding: .utf8)
                print("\(lines.count) frames")
                exit(0)
            }
            let frame = frames[index]
            let now = start.addingTimeInterval(max(0, frame.second))
            let shop = Workshop(Board(frame.status, now: now), now: now)
            let muted = frame.status.items.contains { $0.state == .waitingUser }
            // The first frame of the story is the screen as it opens. Each later cast is a change.
            if frame.isLead {
                changes = WorkshopChanges()
            } else if shop != cast {
                changes.note(shop, muted: muted, at: frame.sky,
                             places: cast.map { FlyingScene(shop: $0, changes: changes, time: frame.sky, size: size).places })
                FlyingScene.hold(&changes, shop: shop, at: frame.sky, size: size)
                cast = shop
            }
            FlyingView.staged = frame.isLead ? WorkshopChanges(shop, muted: muted, at: frame.sky) : changes
            FlyingView.frozenAt = frame.sky
            SaverRootView.frozenNow = now
            if frame.status != shown {
                store.set(frame.status, history: bars)
                shown = frame.status
            } else {
                store.objectWillChange.send()
            }
            // The views take the new moment on the next turn of the run loop. Then the picture is right.
            DispatchQueue.main.async {
                DispatchQueue.main.async {
                    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let name = String(format: "%04d.png", index)
                    let scene = FlyingScene(shop: shop, changes: FlyingView.staged!, time: frame.sky, size: size)
                    let places = names.map { scene.spot(of: $0).map { String(format: "%.1f %.1f %.3f", $0.at.x, $0.at.y, $0.u) } ?? "0 0 0" }
                    lines.append(([name, String(format: "%.4f", frame.second)] + places).joined(separator: " "))
                    writers.addOperation { try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name)) }
                    // A picture is big. Never keep more than a few that wait to be written.
                    if writers.operationCount > 12 { writers.waitUntilAllOperationsAreFinished() }
                    draw(index + 1)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { draw(0) }
    }

    private static let bars: [String: [Int]] = [
        "auth": [3, 5, 2, 6, 4, 7, 3, 5, 6, 4, 6, 5], "cart": [1, 0, 2, 3, 1, 4, 2, 3, 1, 3, 2, 4],
        "site": [2, 4, 3, 1, 5, 4, 6, 2, 3, 5, 4, 3], "sync": [0, 1, 1, 2, 0, 3, 5, 4, 6, 5, 7, 6],
    ]

    /// The made-up sessions, `second` seconds into the story.
    static func story(at second: Double, from start: Date) -> StatusFile {
        let now = start.addingTimeInterval(second)
        var items: [StatusFile.Item] = [], agents: [StatusFile.Agent] = []
        // A session at work calls a tool now and then, so its birdhouse grows as you watch.
        func work(_ agent: String, _ title: String, _ minutes: Double, _ tool: String, calls: Double, shown: Bool = true) {
            if shown {
                items.append(.init(id: "work:\(agent)", title: title, kind: .task, state: .working, agent: agent,
                                   startedAt: start.addingTimeInterval(-minutes * 60)))
            }
            agents.append(.init(name: agent, currentItemId: "work:\(agent)", lastHeartbeat: now, activity: tool, toolCalls: Int(calls)))
        }
        work("auth", "Drop the old session cookie", 41, "Edit", calls: 9 + second / 2)
        if second >= blocksAt, second < answeredAt {
            items.append(.init(id: "session:cart", title: "Fix the cart total", kind: .approval, state: .waitingUser, agent: asks,
                               waitingSince: start.addingTimeInterval(blocksAt), reason: "needs your permission"))
            work(asks, "Fix the cart total", 24, "Bash", calls: 26 + blocksAt * 2, shown: false)
        } else {
            work(asks, "Fix the cart total", 24, "Bash", calls: 26 + (min(second, blocksAt) + max(0, second - answeredAt)) * 2)
        }
        if second >= finishesAt {
            items.append(.init(id: "session:site", title: "Speed up the pricing page", kind: .task, state: .done, agent: finishes,
                               completedAt: start.addingTimeInterval(finishesAt)))
        } else {
            work(finishes, "Speed up the pricing page", 12, "Read", calls: 76 + second * 3)
        }
        work("sync", "Sync stock every 5 minutes", 6, "Bash", calls: 140)
        return StatusFile(updatedAt: now, items: items, agents: agents, queue: false)
    }
}
