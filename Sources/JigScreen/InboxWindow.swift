import AppKit
import Combine
import SwiftUI
import JigScreenCore

/// What the window knows besides the status: what the owner pressed, typed and unfolded.
/// The Command Line Tools have no `@State`, so the view keeps it all here.
final class InboxModel: ObservableObject {
    struct Note: Equatable {
        var text: String
        var isBusy = false
        var isOver = false
        var isFailed = false
    }

    @Published private(set) var inbox: Inbox?
    /// By a card's id. A card that is over stays, with its words, until the status has dropped it.
    @Published private(set) var notes: [String: Note] = [:]
    @Published var unfolded = ""
    /// False: the list of picks stops after the first few.
    @Published var showsAllPicks = false
    @Published var typed: [String: String] = [:]

    private let store: StatusStore
    private var watching: AnyCancellable?

    init(store: StatusStore) {
        self.store = store
        watching = store.$status.receive(on: DispatchQueue.main).sink { [weak self] in self?.took($0) }
    }

    private func took(_ status: StatusFile?) {
        guard let status else { return }
        let now = Inbox(status)
        inbox = now
        let there = Set(now.cards.map(\.id) + now.sessions.map(\.id) + now.decided.map(\.id))
        notes = notes.filter { there.contains($0.key) }
    }

    /// What still waits: the cards that are not over, and the sessions.
    var left: Int {
        guard let inbox else { return 0 }
        return inbox.cards.filter { notes[$0.id]?.isOver != true }.count + inbox.sessions.count
    }

    func answer(_ card: Inbox.Card, _ choice: String, note: String? = nil) {
        var arguments = ["answer", card.repo, "\(card.number)", choice]
        if let at = card.ask?.at, !at.isEmpty { arguments += ["--at", at] }
        if let note { arguments += ["--note", note] }
        run(arguments, for: card.id)
    }

    func change(_ pick: Inbox.Pick, to words: String? = nil) {
        run(["change", pick.repo, "\(pick.issue)"] + (words.map { [$0] } ?? []), for: pick.id)
    }

    func open(_ session: Inbox.Stopped) { run(["open", session.id], for: session.id) }

    private func run(_ arguments: [String], for id: String) {
        guard notes[id]?.isBusy != true else { return }
        let source = Settings.shared.source
        if source == .sample || source == .crowd {
            notes[id] = Note(text: "This is sample data. Nothing was sent.")
            return
        }
        notes[id] = Note(text: "Saving…", isBusy: true)
        JigTool.ask(arguments) { [weak self] said in
            guard let self else { return }
            self.notes[id] = Note(text: (said.ok ? said.say : said.why) ?? (said.ok ? "Done." : "It did not work. Try again."),
                                  isOver: said.isOver, isFailed: !said.ok)
            guard said.isOver else { return }
            if self.unfolded == id { self.unfolded = "" }
            self.typed[id] = nil
            self.store.refresh()
        }
    }
}

/// A window with what waits on the owner: each question with its answers as buttons. A press writes the
/// answer on the issue at once (`jig answer`). One window serves the app.
final class InboxWindow: NSObject, NSWindowDelegate {
    private static var current: InboxWindow?
    private let panel: NSPanel
    private let store: StatusStore

    static func show(_ store: StatusStore) {
        let window = current ?? InboxWindow(store)
        current = window
        store.startPolling(showing: true)
        window.panel.makeKeyAndOrderFront(nil)
        window.panel.orderFrontRegardless()
    }

    static var isOpen: Bool { current?.panel.isVisible ?? false }

    private init(_ store: StatusStore) {
        self.store = store
        // A panel that does not activate the app: macOS may refuse to bring the app to the front.
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 700),
                        styleMask: [.titled, .closable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Waits on you"
        // The window is dark like the screen's panel, also on a Mac that is set to light.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = InboxView.ground
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.minSize = NSSize(width: 360, height: 280)
        super.init()
        let host = NSHostingView(rootView: InboxView(model: InboxModel(store: store)))
        host.sizingOptions = []
        panel.contentView = host
        panel.center()
        panel.setFrameAutosaveName("Inbox")
        panel.delegate = self
        InboxWindow.addEditKeys()
    }

    func windowWillClose(_ notification: Notification) { store.startPolling(showing: false) }

    /// The app has no menu bar of its own, and a text field gets ⌘V, ⌘C and ⌘A from one.
    private static func addEditKeys() {
        guard NSApp.mainMenu == nil else { return }
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let item = NSMenuItem()
        item.submenu = edit
        let bar = NSMenu()
        bar.addItem(item)
        NSApp.mainMenu = bar
    }
}
