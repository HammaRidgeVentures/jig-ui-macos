import AppKit
import SwiftUI
import JigScreenCore

/// Films the screen for the README: a short story, from made-up sessions. It needs no display and no permission,
/// and it never reads a real session.
///
///   JigScreen --film <folder>
///
/// It writes one PNG a frame, and `frames.txt` with the second each one belongs to. `scripts/film.py` makes the
/// video from them. The changes show the way the app shows them: at once.
/// The frames have no background: the script puts the photos behind them, and moves them as `Slideshow.swift` does.
enum Film {
    private static var window: NSWindow?

    /// The seconds at which a session needs a permission, another one ends its turn, the first one gets its answer,
    /// and the film ends. `scripts/film.py` cuts to the same times.
    private static let blocksAt = 6.4, endsAt = 10.0, answeredAt = 15.7, length = 20.0

    static func run(to folder: String, store: StatusStore) {
        let size = CGSize(width: 1280, height: 800)
        let settings = Settings.shared
        settings.background = .slideshow      // the clock and the panel get the backing they have over a photo
        settings.photoFolder = nil
        settings.logoPath = "mock/your-logo.png"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)

        let start = Date()
        var history = bars
        store.set(story(from: start, blocked: nil, done: nil), history: history)
        DispatchQueue.main.asyncAfter(deadline: .now() + blocksAt) {
            history["shop"] = nil
            store.set(story(from: start, blocked: start.addingTimeInterval(blocksAt), done: nil), history: history)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + endsAt) {
            history["docs"] = nil
            store.set(story(from: start, blocked: start.addingTimeInterval(blocksAt), done: start.addingTimeInterval(endsAt)), history: history)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + answeredAt) {
            history["shop"] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 4]
            store.set(story(from: start, blocked: nil, done: start.addingTimeInterval(endsAt)), history: history)
        }

        let host = NSHostingView(rootView: SaverRootView(screenIndex: 0, hasJig: false, showsBackground: false)
            .environmentObject(store)
            .environmentObject(SaverSession(idleSince: start.addingTimeInterval(-300)))
            .environmentObject(CPUMeter(fixed: 0.34))
            .environmentObject(settings))
        host.sizingOptions = []
        let frame = NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        Film.window = window

        var times: [String] = []
        let writers = OperationQueue()
        writers.maxConcurrentOperationCount = 6
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { timer in
            let second = Date().timeIntervalSince(start)
            if second > length {
                timer.invalidate()
                writers.waitUntilAllOperationsAreFinished()
                try? times.joined(separator: "\n").write(toFile: folder + "/frames.txt", atomically: true, encoding: .utf8)
                print("\(times.count) frames in \(Int(length)) seconds")
                exit(0)
            }
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let name = String(format: "%04d.png", times.count)
            times.append(String(format: "%@ %.4f", name, second))
            writers.addOperation { try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name)) }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private static let bars: [String: [Int]] = [
        "shop": [3, 5, 2, 6, 4, 7, 3, 5, 6, 4, 6, 5], "site": [1, 0, 2, 3, 1, 4, 2, 0, 1, 3, 2, 4],
        "docs": [2, 4, 3, 1, 5, 4, 6, 2, 3, 5, 4, 3], "api": [0, 1, 1, 2, 0, 3, 5, 4, 6, 5, 7, 6],
    ]

    private static func story(from start: Date, blocked: Date?, done: Date?) -> StatusFile {
        let now = Date()
        var items: [StatusFile.Item] = [], agents: [StatusFile.Agent] = []
        func work(_ agent: String, _ title: String, _ minutes: Double, _ tool: String) {
            items.append(.init(id: "session:\(agent)", title: title, kind: .task, state: .working, agent: agent,
                               startedAt: start.addingTimeInterval(-minutes * 60)))
            agents.append(.init(name: agent, currentItemId: "session:\(agent)", lastHeartbeat: now, activity: tool, toolCalls: 1))
        }
        if let blocked {
            items.append(.init(id: "session:shop", title: "Fix the cart total", kind: .approval, state: .waitingUser, agent: "shop",
                               waitingSince: blocked, reason: "needs your permission"))
        } else {
            work("shop", "Fix the cart total", 24, "Bash")
        }
        work("site", "Speed up the pricing page", 41, "Edit")
        if let done {
            items.append(.init(id: "session:docs", title: "Write the install guide", kind: .task, state: .done, agent: "docs", completedAt: done))
        } else {
            work("docs", "Write the install guide", 12, "Read")
        }
        work("api", "Add rate limits", 6, "Bash")
        return StatusFile(updatedAt: now, items: items, agents: agents, queue: false)
    }
}
