import AppKit
import ServiceManagement
import SwiftUI
import Combine
import JigScreenCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let store = StatusStore()
    private lazy var saver = SaverController(store: store)
    private let monitor = IdleMonitor()
    private var statusItem: NSStatusItem?
    private var icon: MenuBarIcon?
    private let hotKeys = HotKeyCenter()
    private let corner = HotCornerWatcher()
    private let awake = KeepAwake()
    private var watching: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--snapshot"), arguments.count > flag + 1 {
            Snapshot.run(to: arguments[flag + 1], arguments: arguments, store: store)
            return
        }
        if let flag = arguments.firstIndex(of: "--film"), arguments.count > flag + 1 {
            // With `--flying`: the frames of the flying workbenches' film.
            if arguments.contains("--flying") {
                FlyingFilm.run(to: arguments[flag + 1], store: store)
            } else {
                Film.run(to: arguments[flag + 1], store: store)
            }
            return
        }
        if let flag = arguments.firstIndex(of: "--icon-frames"), arguments.count > flag + 1 {
            exit(MenuBarIcon.writeFrames(to: arguments[flag + 1]) ? 0 : 1)
        }

        // One copy is enough. Homebrew's service and "Launch at login" can both start one.
        if !arguments.contains("--check-menu"), !arguments.contains("--status"), !OneCopy.claim() {
            FileHandle.standardError.write(Data("Jig Screen runs already. Look for its icon in the menu bar.\n".utf8))
            exit(0)
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        icon = MenuBarIcon(button: item.button)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        if arguments.contains("--check-menu") {
            // A smoke test: build the menu once, print its rows, and quit.
            menuNeedsUpdate(menu)
            for row in menu.items { print(row.isSeparatorItem ? "---" : row.title, row.submenu.map { "(\($0.items.count) choices)" + ($0.items.first { $0.state == .on }.map { ": \($0.title)" } ?? "") } ?? "") }
            exit(0)
        }

        if arguments.contains("--status") {
            // What the app reads from its source, in one line. For a check, and for a bug report.
            store.$status.compactMap { $0 }.sink { status in
                let board = Board(status, now: Date())
                print("\(Settings.shared.source.label): \(board.blocked.count) blocked, \(board.workers.count) working, \(board.finished.count) done")
                exit(0)
            }.store(in: &watching)
            store.$problem.compactMap { $0 }.sink { print("\(Settings.shared.source.label): \($0)"); exit(1) }.store(in: &watching)
            store.refresh()
            return
        }

        monitor.isShowing = { [weak self] in self?.saver.isShowing ?? false }
        monitor.onAlmostIdle = { [weak self] in self?.store.refresh() }
        monitor.onIdle = { [weak self] since in self?.saver.show(idleSince: since) }
        monitor.start()

        // The menu bar icon follows the status, also while the screen is away.
        store.$status.receive(on: DispatchQueue.main).sink { [weak self] status in self?.showAgents(status) }.store(in: &watching)
        store.startPolling(showing: false)
        // The hold follows the status and the switch. The status comes once a minute while the screen is away.
        store.$status.combineLatest(settings.$keepsAwake).receive(on: DispatchQueue.main)
            .sink { [weak self] status, isOn in self?.holdAwake(status, isOn: isOn) }.store(in: &watching)
        // A failed load brings no new status. Look again each minute, so a hold on old data lets go.
        Timer.publish(every: 60, tolerance: 5, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in guard let self else { return }; self.holdAwake(self.store.status, isOn: self.settings.keepsAwake) }
            .store(in: &watching)

        hotKeys.onPress = { [weak self] in self?.toggle() }
        hotKeys.register(settings.hotKey)
        corner.onTrigger = { [weak self] in
            guard let self, !self.saver.isShowing, !Idle.screenIsLocked() else { return }
            self.preview()
        }
        corner.set(settings.hotCorner)

        if arguments.contains("--inbox") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.openInbox() } }
        if arguments.contains("--preview") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.preview() } }
    }

    /// The app was opened again while it runs, from Finder or with `jig-screen`. There is no window to bring
    /// forward, and a crowded menu bar can hide the icon. So show the screen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !saver.isShowing { preview() }
        return false
    }

    // MARK: The menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(action("Open Jig Screen", #selector(preview)))
        if let status = store.status, status.hasInbox {
            let waiting = Board(status, now: Date()).waitingCount
            menu.addItem(action(waiting > 0 ? "What waits on you (\(waiting))…" : "What waits on you…", #selector(openInbox)))
        }
        menu.addItem(.separator())

        let idle = NSMenu()
        for minutes in Settings.idleChoices {
            let item = action(minutes == 1 ? "1 minute" : "\(minutes) minutes", #selector(pickIdle(_:)))
            item.tag = minutes
            item.state = settings.idleMinutes == minutes ? .on : .off
            idle.addItem(item)
        }
        menu.addItem(submenu("Start after", idle, detail: "\(settings.idleMinutes) min"))

        let source = NSMenu()
        let sample = action("Sample data", #selector(pickSample))
        sample.state = settings.source == .sample ? .on : .off
        source.addItem(sample)
        let crowd = action("Sample data, 12 agents", #selector(pickCrowd))
        crowd.state = settings.source == .crowd ? .on : .off
        source.addItem(crowd)
        let claude = action("Claude Code on this Mac", #selector(pickClaude))
        claude.state = settings.source == .claude ? .on : .off
        source.addItem(claude)
        let jig = action("Jig on this Mac", #selector(pickJig))
        jig.state = settings.source == .jig ? .on : .off
        source.addItem(jig)
        var fileTitle = "A file…", urlTitle = "A web address…"
        var fileOn = false, urlOn = false
        if case .file(let path) = settings.source { fileTitle = "File: \((path as NSString).abbreviatingWithTildeInPath)…"; fileOn = true }
        if case .url(let url) = settings.source { urlTitle = "Address: \(url)…"; urlOn = true }
        let file = action(fileTitle, #selector(pickFile))
        file.state = fileOn ? .on : .off
        source.addItem(file)
        let url = action(urlTitle, #selector(pickURL))
        url.state = urlOn ? .on : .off
        source.addItem(url)
        menu.addItem(submenu("Data source", source, detail: settings.source.label))
        if !JigTool.isHere {
            menu.addItem(action("What is Jig?…", #selector(aboutJig)))
            let tip = action("Jig line on the screen", #selector(toggleJigTip))
            tip.state = settings.showsJigTip ? .on : .off
            menu.addItem(tip)
        }

        let limits = NSMenu()
        let stepOn = StatusLineStep.isOn
        let fromJig = !stepOn && settings.source == .jig && store.status?.limits != nil
        if fromJig {
            limits.addItem(note("Jig's status line gives them. Nothing to turn on."))
        } else {
            let toggle = action("Show Claude's plan limits", #selector(toggleLimits))
            toggle.state = stepOn ? .on : .off
            limits.addItem(toggle)
            limits.addItem(.separator())
            limits.addItem(note("Claude Code tells only its status line how much of your"))
            limits.addItem(note("5-hour and weekly limits you used. On adds a step to"))
            limits.addItem(note("the status line in ~/.claude/settings.json. Your own"))
            limits.addItem(note("line still shows. Off puts your own line back."))
            limits.addItem(note("Needs a Pro or Max plan."))
        }
        menu.addItem(submenu("Plan limits", limits, detail: fromJig ? "From Jig" : stepOn ? "On" : "Off"))

        let names = action("Hide names", #selector(toggleNames))
        names.state = settings.hidesNames ? .on : .off
        menu.addItem(names)

        let sounds = NSMenu()
        let silent = action("Off", #selector(pickSound(_:)))
        silent.state = settings.sound == nil ? .on : .off
        sounds.addItem(silent)
        sounds.addItem(.separator())
        for name in Settings.sounds {
            let item = action(name, #selector(pickSound(_:)))
            item.representedObject = name
            item.state = settings.sound == name ? .on : .off
            sounds.addItem(item)
        }
        sounds.addItem(.separator())
        sounds.addItem(note("Plays once as a session starts to wait on you"))
        sounds.addItem(note("while the screen shows. Once a minute at most."))
        menu.addItem(submenu("Sound", sounds, detail: settings.sound ?? "Off"))

        // The screensavers first, then what each one can change.
        let background = NSMenu()
        for kind in [BackgroundKind.flying, .builtIn, .slideshow] {
            let item = action(kind.label, #selector(pickScreensaver(_:)))
            item.representedObject = kind.rawValue
            item.state = settings.background == kind ? .on : .off
            background.addItem(item)
        }
        let colors = NSMenu()
        for color in Settings.colors {
            let item = action(color.name, #selector(pickColor(_:)))
            item.representedObject = color.hex
            item.state = settings.background == .solid && settings.solidColor == color.hex ? .on : .off
            colors.addItem(item)
        }
        let plain = submenu(BackgroundKind.solid.label, colors, detail: Settings.colors.first { $0.hex == settings.solidColor }?.name ?? "")
        plain.state = settings.background == .solid ? .on : .off
        background.addItem(plain)
        background.addItem(.separator())
        let folderName = settings.photoFolder.map { ($0 as NSString).lastPathComponent }
        background.addItem(action(folderName.map { "Photo folder: \($0)…" } ?? "Choose a photo folder…", #selector(pickFolder)))
        let pace = NSMenu()
        for seconds in Settings.photoChoices {
            let item = action("\(seconds) seconds", #selector(pickPace(_:)))
            item.tag = seconds
            item.state = settings.secondsPerPhoto == seconds ? .on : .off
            pace.addItem(item)
        }
        background.addItem(submenu("Each picture stays", pace, detail: "\(settings.secondsPerPhoto) s"))
        menu.addItem(submenu("Screensaver", background, detail: settings.background.label))

        let logo = NSMenu()
        logo.addItem(action(settings.logoPath == nil ? "Choose a logo…" : "Change the logo…", #selector(pickLogo)))
        if settings.logoPath != nil { logo.addItem(action("Remove the logo", #selector(removeLogo))) }
        menu.addItem(submenu("Logo", logo, detail: settings.logoPath.map { ($0 as NSString).lastPathComponent } ?? "None"))

        let keys = NSMenu()
        keys.addItem(action(settings.hotKey == nil ? "Set a hot key…" : "Change the hot key…", #selector(recordHotKey)))
        if settings.hotKey != nil { keys.addItem(action("Remove the hot key", #selector(removeHotKey))) }
        menu.addItem(submenu("Hot key", keys, detail: settings.hotKey?.label ?? "None"))

        let corners = NSMenu()
        for choice in Corner.allCases {
            let item = action(choice.label, #selector(pickCorner(_:)))
            item.representedObject = choice.rawValue
            item.state = settings.hotCorner == choice ? .on : .off
            corners.addItem(item)
        }
        menu.addItem(submenu("Hot corner", corners, detail: settings.hotCorner.label))

        menu.addItem(.separator())
        let awake = action("Keep the Mac awake while agents work", #selector(toggleAwake))
        awake.state = settings.keepsAwake ? .on : .off
        menu.addItem(awake)
        let login = action("Launch at login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Jig Screen", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// A line of words in a menu, which does nothing.
    private func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    private func submenu(_ title: String, _ menu: NSMenu, detail: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        // The current choice, shown at the right of the row.
        if #available(macOS 14.4, *) { item.subtitle = detail } else { item.title = "\(title): \(detail)" }
        return item
    }

    // MARK: Actions

    @objc private func preview() {
        // As if the Mac had just reached the idle time.
        store.refresh()
        saver.show(idleSince: Date().addingTimeInterval(-TimeInterval(settings.idleMinutes * 60)))
    }

    /// Jig's own page: its repo is open to buyers only.
    @objc private func aboutJig() { NSWorkspace.shared.open(JigPage.url(from: .menu)) }

    @objc private func toggleJigTip() { settings.showsJigTip.toggle() }

    @objc private func toggleLimits() {
        do {
            if StatusLineStep.isOn { try StatusLineStep.turnOff() } else { try StatusLineStep.turnOn() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Jig Screen could not change Claude Code's status line"
            alert.informativeText = error is StatusLineEdit.Problem
                ? "~/.claude/settings.json is not in a shape it can read. Nothing changed."
                : error.localizedDescription
            alert.runModal()
        }
        store.refresh()
    }

    @objc private func toggleNames() { settings.hidesNames.toggle() }

    @objc private func toggleAwake() { settings.keepsAwake.toggle() }

    /// Holds off idle sleep while a session on this Mac works, with the switch on. A file or a web address
    /// shows agents on another computer, so this Mac's sleep does not stop them.
    /// `isOn` comes from the publisher: the setting itself changes only after it publishes.
    private func holdAwake(_ status: StatusFile?, isOn: Bool) {
        let now = Date()
        let board = settings.source.isThisMac ? status.map { Board($0, now: now) } : nil
        awake.hold(Power.holdsAwake(isOn: isOn, board: board, now: now))
    }

    /// Picks the sound, and plays it once so the owner hears it.
    @objc private func pickSound(_ item: NSMenuItem) {
        settings.sound = item.representedObject as? String
        if let name = settings.sound { NSSound(named: name)?.play() }
    }

    @objc private func openInbox() { InboxWindow.show(store) }

    /// The hot key shows the screen, or closes it.
    private func toggle() {
        if saver.isShowing { saver.dismiss(); return }
        // The key press itself may have just closed it: don't open it again.
        if Date().timeIntervalSince(saver.lastDismissed) < 1 { return }
        preview()
    }

    private func showAgents(_ status: StatusFile?) {
        let now = Date()
        guard let status else { icon?.update(running: nil, waiting: nil); return }
        let board = Board(status, now: now)
        // Old data says nothing about now: show the icon at rest.
        if board.isStale(now: now) { icon?.update(running: nil, waiting: nil); return }
        icon?.update(running: board.running, waiting: board.waitingCount)
    }

    @objc private func recordHotKey() {
        NSApp.activate(ignoringOtherApps: true)
        hotKeys.register(nil)   // so the old hot key can be pressed again as the new one
        let alert = NSAlert()
        alert.messageText = "Press the hot key"
        alert.informativeText = "Hold Control, Option or Command, and press a key. For example ⌃⌥⌘J."
        alert.addButton(withTitle: "Cancel")
        var picked: HotKey?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { NSApp.abortModal(); return nil }   // Esc
            guard let key = HotKey(event: event) else { NSSound.beep(); return nil }
            picked = key
            NSApp.stopModal()
            return nil
        }
        alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        alert.window.orderOut(nil)

        guard let picked else { hotKeys.register(settings.hotKey); return }
        if hotKeys.register(picked) {
            settings.hotKey = picked
        } else {
            hotKeys.register(settings.hotKey)
            tell("\(picked.label) is taken.", "Another app or macOS uses it. Pick a different one.")
        }
    }

    @objc private func removeHotKey() {
        settings.hotKey = nil
        hotKeys.register(nil)
    }

    @objc private func pickCorner(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let choice = Corner(rawValue: raw) else { return }
        settings.hotCorner = choice
        corner.set(choice)
    }

    @objc private func pickIdle(_ sender: NSMenuItem) { settings.idleMinutes = sender.tag }
    @objc private func pickSample() { settings.source = .sample; store.refresh() }
    @objc private func pickCrowd() { settings.source = .crowd; store.refresh() }
    @objc private func pickClaude() { settings.source = .claude; store.refresh() }
    @objc private func pickJig() { settings.source = .jig; store.refresh() }

    @objc private func pickFile() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = "Choose the status file (status.json)."
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: ("~/.claude/jig" as NSString).expandingTildeInPath)
        if panel.runModal() == .OK, let url = panel.url {
            settings.source = .file(url.path)
            store.refresh()
        }
    }

    @objc private func pickURL() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Where is the status?"
        alert.informativeText = "A web address that answers with the status JSON. For a Mac on your tailnet: http://mac-mini:8787/status.json"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
        if case .url(let current) = settings.source { field.stringValue = current }
        field.placeholderString = "http://mac-mini:8787/status.json"
        alert.accessoryView = field
        alert.addButton(withTitle: "Use it")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme ?? ""), url.host != nil else {
            tell("That is not a web address.", "It starts with http:// or https://.")
            return
        }
        settings.source = .url(text)
        store.refresh()
    }

    @objc private func pickColor(_ sender: NSMenuItem) {
        guard let hex = sender.representedObject as? String else { return }
        settings.solidColor = hex
        settings.background = .solid
    }

    @objc private func pickScreensaver(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = BackgroundKind(rawValue: raw) else { return }
        // Your photos need a folder first.
        if kind == .slideshow, settings.photoFolder == nil { pickFolder() } else { settings.background = kind }
    }

    @objc private func pickFolder() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = "Choose a folder of photos."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url {
            settings.photoFolder = url.path
            settings.background = .slideshow
        }
    }

    @objc private func pickLogo() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.message = "Choose a logo. It shows to the left of the time."
        panel.allowedContentTypes = [.image, .pdf]
        panel.canChooseDirectories = false
        if let path = settings.logoPath { panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent() }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard Logo.load(url.path) != nil else {
            tell("That picture can't be read.", "Pick a PNG, JPEG, SVG or PDF file.")
            return
        }
        settings.logoPath = url.path
    }

    @objc private func removeLogo() { settings.logoPath = nil }

    @objc private func pickPace(_ sender: NSMenuItem) { settings.secondsPerPhoto = sender.tag }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            tell("Launch at login could not be changed.",
                 "Move Jig Screen to the Applications folder, open it from there, and try again. (\(error.localizedDescription))")
        }
    }

    private func tell(_ message: String, _ detail: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.runModal()
    }
}
