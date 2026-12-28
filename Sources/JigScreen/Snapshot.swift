import AppKit
import SwiftUI
import JigScreenCore

/// Draws the screen into a PNG with no display and no permission. For the README and for checks.
///
///   JigScreen --snapshot out.png [--size 1440x900] [--source status.json|claude] [--no-queue] [--photos <folder> | --new | --flying [--at 12.5]] [--clear] [--agents 12] [--cpu 0.38] [--logo logo.png] [--hide-names] [--battery 18] [--inbox [--unfold shop#42] [--all-picks]]
///
/// `--clear` empties the waiting list, to show the screen with nothing waiting.
/// `--new` keeps the background a new install starts with. Without it, the background is black.
/// `--flying` draws the flying workbenches. `--at S` draws them S seconds into their moves, so two runs match.
/// `--source claude` draws this Mac's own Claude Code sessions.
/// `--no-queue` draws the sample as a Mac with no Jig shows it.
/// `--agents N` fills the sample until N agents are at work.
/// `--cpu L` draws the processor line at load L, from 0 to 1.
/// `--logo F` draws the picture in file F beside the clock.
/// `--hide-names` draws the screen with the menu's **Hide names** on.
/// `--battery P` draws it as a Mac on its battery at P percent. Without it, the picture has no battery.
/// `--inbox` draws the window with what waits on you, in place of the screen. `--unfold shop#42` opens
/// that issue's question, or its pick made without asking. `--all-picks` shows every pick, as **Show all** does.
enum Snapshot {
    private static var window: NSWindow?

    static func run(to path: String, arguments: [String], store: StatusStore) {
        func value(_ flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), arguments.count > i + 1 else { return nil }
            return arguments[i + 1]
        }
        var size = CGSize(width: 1440, height: 900)
        if let parts = value("--size")?.split(separator: "x").compactMap({ Double($0) }), parts.count == 2 {
            size = CGSize(width: parts[0], height: parts[1])
        }
        let settings = Settings.shared
        if let photos = value("--photos") {
            settings.photoFolder = photos
            settings.background = .slideshow
        } else if arguments.contains("--flying") {
            settings.background = .flying
            FlyingView.frozenAt = value("--at").flatMap { Double($0) } ?? 12.5
        } else if !arguments.contains("--new") {
            settings.background = .solid
        }
        settings.logoPath = value("--logo")
        settings.hidesNames = arguments.contains("--hide-names")
        do {
            if value("--source") == "claude" {
                let (file, history) = try ClaudeTool.load()
                store.set(file, history: history)
                show(settings, store, size, value, path, hasJig: JigTool.isHere)
                return
            }
            var file = try StatusStore.load(value("--source").map { DataSource.file($0) } ?? .sample)
            if value("--source") != nil { file = file.moved(to: Date()) }
            if arguments.contains("--no-queue") { file = StatusStore.sessionsOnly(file) }
            if arguments.contains("--clear") {
                let waits = file.items.filter { $0.state == .waitingUser }
                let gone = Set(waits.map(\.id)), names = Set(waits.compactMap(\.agent))
                file.items.removeAll { gone.contains($0.id) || ($0.agent.map(names.contains) ?? false) }
                file.agents.removeAll { names.contains($0.name) }
            }
            if let count = value("--agents").flatMap({ Int($0) }) {
                file = StatusStore.enliven(StatusStore.crowded(file, workers: count, at: Date()), at: Date())
            }
            store.set(file)
            store.battery = value("--battery").flatMap { Int($0) }.map { Battery(percent: $0, onBattery: true) }
        } catch {
            FileHandle.standardError.write(Data("snapshot: \(error.localizedDescription)\n".utf8))
            exit(1)
        }

        if arguments.contains("--inbox") {
            let model = InboxModel(store: store)
            model.showsAllPicks = arguments.contains("--all-picks")
            if let first = value("--unfold") {
                let inbox = Inbox(store.status!)
                // A question's card, or else the first pick made without asking on that issue.
                model.unfolded = inbox.cards.first(where: { $0.name == first })?.id ?? inbox.decided.first(where: { $0.name == first })?.id ?? ""
            }
            let host = NSHostingView(rootView: InboxView(model: model))
            host.appearance = NSAppearance(named: .darkAqua)
            draw(host,
                 size: value("--size") == nil ? CGSize(width: 480, height: 640) : size, to: path, after: 1)
            return
        }

        show(settings, store, size, value, path, hasJig: JigTool.isHere && !arguments.contains("--no-queue"))
    }

    private static func show(_ settings: Settings, _ store: StatusStore, _ size: CGSize,
                             _ value: (String) -> String?, _ path: String, hasJig: Bool) {
        SlideshowModel.loadsGray = store.status.map(Board.turnsGray) ?? false
        let root = SaverRootView(screenIndex: 0, hasJig: hasJig)
            .environmentObject(store)
            .environmentObject(SaverSession(idleSince: Date().addingTimeInterval(-300)))
            // A fixed value, so the picture is the same on every run.
            .environmentObject(CPUMeter(fixed: min(1, max(0, value("--cpu").flatMap { Double($0) } ?? 0.38))))
            .environmentObject(settings)
        // Give a photo time to load and fade in.
        draw(NSHostingView(rootView: root), size: size, to: path, after: [.solid, .flying].contains(settings.background) ? 1 : 4)
    }

    private static func draw<Content: View>(_ host: NSHostingView<Content>, size: CGSize, to path: String, after seconds: Double) {
        host.sizingOptions = []
        let frame = NSRect(origin: NSPoint(x: -20_000, y: -20_000), size: size)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        Snapshot.window = window
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { exit(1) }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
            do { try png.write(to: URL(fileURLWithPath: path)) } catch { exit(1) }
            exit(0)
        }
    }
}
