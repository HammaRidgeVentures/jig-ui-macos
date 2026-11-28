import AppKit
import JigScreenCore

/// A small window with a fleet worker's two logs: the worker's own, then its Claude session's.
/// It reads them again every 5 seconds while it shows. One window serves every worker.
final class LogWindow: NSObject, NSWindowDelegate {
    private static var current: LogWindow?

    private let panel: NSPanel
    private let text: NSTextView
    private var worker: Board.Worker
    private var timer: Timer?

    static func show(_ worker: Board.Worker) {
        let window = current ?? LogWindow(worker)
        current = window
        window.worker = worker
        window.reload()
        window.panel.title = "\(worker.name) · \(worker.issue ?? "no issue") — log"
        window.panel.makeKeyAndOrderFront(nil)
        window.panel.orderFrontRegardless()
        window.start()
    }

    private init(_ worker: Board.Worker) {
        self.worker = worker
        // A panel that does not activate the app: macOS may refuse to bring the app to the front.
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
                        styleMask: [.titled, .closable, .resizable, .miniaturizable, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        let scroll = NSTextView.scrollableTextView()
        text = scroll.documentView as! NSTextView
        text.isEditable = false
        text.isSelectable = true
        text.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        text.textContainerInset = NSSize(width: 8, height: 8)
        panel.contentView = scroll
        panel.center()
        super.init()
        panel.delegate = self
    }

    private func start() {
        timer?.invalidate()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.reload() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
    }

    private func reload() {
        let atEnd = (text.enclosingScrollView?.verticalScroller?.floatValue ?? 1) > 0.98
        text.string = FleetLog.words(for: worker)
        if atEnd { text.scrollToEndOfDocument(nil) }
    }
}
