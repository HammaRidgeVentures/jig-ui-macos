import SwiftUI
import JigScreenCore

/// The whole screen on one display: a background, the clock top left (with the logo
/// beside it), the panel bottom right,
/// and the processor line along the bottom edge.
struct SaverRootView: View {
    let screenIndex: Int
    /// Jig is on this Mac, so the screen does not say what Jig adds.
    var hasJig = JigTool.isHere
    /// Off for the film: its script puts the photos behind the frames.
    var showsBackground = true
    @EnvironmentObject private var store: StatusStore
    @EnvironmentObject private var session: SaverSession
    @EnvironmentObject private var settings: Settings
    /// A film stops the clock at this moment, so each of its frames can be drawn again.
    static var frozenNow: Date?

    var body: some View {
        GeometryReader { geo in
            // Everything grows and shrinks with the display's height, so the panel takes the same
            // share of any screen: a full panel fits a small laptop, and a big display reads from far off.
            let scale = min(1.6, max(0.85, geo.size.height / 980))
            let background = Backgrounds.current(settings)
            let someoneWaits = store.status?.items.contains { $0.state == .waitingUser } ?? false
            ZStack {
                if showsBackground { background.view(screenIndex: screenIndex, muted: someoneWaits) }
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let now = SaverRootView.frozenNow ?? timeline.date
                    let drift = Drift.offset(at: now)
                    let board = store.status.map { settings.hidesNames ? Board($0, now: now).hidingNames() : Board($0, now: now) }
                    let tip = board?.showsTip(hasJig: hasJig, isOn: settings.showsJigTip) ?? false
                    ZStack {
                        ClockView(now: now, logo: settings.logo, screenWidth: geo.size.width, scale: scale, backed: background.needsBacking)
                            .offset(drift)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        StatusPanel(board: board,
                                    log: store.log, problem: store.problem, now: now, scale: scale, backed: background.needsBacking,
                                    room: Board.Layout.room(height: geo.size.height, scale: scale),
                                    // With names hidden, a click from someone who walks by opens no question and no log.
                                    // The menu bar still opens the inbox.
                                    openInbox: store.status?.hasInbox == true && !settings.hidesNames ? session.openInbox : nil,
                                    showLog: settings.hidesNames ? nil : session.showLog,
                                    aboutJig: tip ? session.aboutJig : nil,
                                    startWork: hasJig ? session.startWork : nil,
                                    lowBattery: board.flatMap { Power.warning(battery: store.battery, working: $0.workers.count) })
                            .offset(x: -drift.width, y: -drift.height)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    }
                    .padding(44 * scale)
                    .animation(.easeInOut(duration: 4), value: drift)
                }
                CPUBar(width: geo.size.width, scale: scale, backed: background.needsBacking)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                if session.pointerShown {
                    CloseHint(inbox: !settings.hidesNames && store.status.map { $0.hasInbox && Board($0, now: Date()).waitingCount > 0 } ?? false,
                              fleet: !settings.hidesNames && store.status.map { Board($0, now: Date()).workers.contains { $0.fleet != nil } } ?? false,
                              start: hasJig && store.status.map { Board($0, now: Date()).start != nil } ?? false,
                              scale: scale, backed: background.needsBacking)
                        .padding(44 * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .transition(.opacity)
                }
            }
            .environment(\.backingStrength, background.backing)
            .animation(.easeInOut(duration: 0.3), value: session.pointerShown)
            .frame(width: geo.size.width, height: geo.size.height)
            // A click on any place that is not a link closes the screen.
            .contentShape(Rectangle())
            .onTapGesture { session.close() }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}

/// Bottom left, while the pointer shows: how to close the screen, and what a click opens.
struct CloseHint: View {
    /// Something waits on the owner: a click on it opens the inbox.
    let inbox: Bool
    /// A fleet worker shows: a click on it opens its log.
    var fleet: Bool = false
    /// There are issues to do in a repo a session can open in: a click on the count starts on them.
    var start: Bool = false
    let scale: CGFloat
    let backed: Bool

    static func words(inbox: Bool, fleet: Bool, start: Bool = false) -> String {
        var parts: [String] = []
        if inbox { parts.append("click what waits on you to answer it") }
        if fleet { parts.append("click a fleet worker for its log") }
        if start { parts.append("click a to-do count to start on it") }
        if parts.isEmpty { return "Click anywhere or press a key to close" }
        let words = (parts + ["click anywhere else or press a key to close"]).joined(separator: " · ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    var body: some View {
        Text(CloseHint.words(inbox: inbox, fleet: fleet, start: start))
            .font(.system(size: 15 * scale, weight: .medium))
            .foregroundStyle(Ink.secondary)
            .padding(.horizontal, 14 * scale)
            .padding(.vertical, 9 * scale)
            .modifier(Backing(backed: backed, scale: scale))
    }
}

/// Burn-in guard: the clock and the panel move a few points every 3 minutes.
enum Drift {
    static let every: TimeInterval = 180

    static func offset(at date: Date) -> CGSize {
        let step = Int(date.timeIntervalSinceReferenceDate / every)
        // Two step sizes that share no factor with their ranges, so the path covers the whole box.
        return CGSize(width: CGFloat((step * 5) % 13) - 6, height: CGFloat((step * 7) % 11) - 5)
    }
}

/// The colors of the screen. It is white on dark. The three session colors are the three session
/// lights: red is blocked on the owner, blue is working, green is done. Amber marks an issue that
/// waits on the owner. A count of zero has no color.
enum Ink {
    static let primary = Color.white
    static let secondary = Color.white.opacity(0.74)
    static let label = Color.white.opacity(0.66)
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.0)
    static let blocked = Color(red: 1.0, green: 0.36, blue: 0.32)
    static let working = Color(red: 0.42, green: 0.72, blue: 1.0)
    static let done = Color(red: 0.36, green: 0.86, blue: 0.52)
    static let stalled = blocked
    /// A plan limit at 95% or more. A red apart from the session colors: a limit is no session.
    static let limitFull = Color(red: 1.0, green: 0.20, blue: 0.62)
}

/// How dark the backing is over the screensaver that shows now. See `SaverBackground.backing`.
private struct BackingStrength: EnvironmentKey {
    static let defaultValue = 0.72
}

extension EnvironmentValues {
    var backingStrength: Double {
        get { self[BackingStrength.self] }
        set { self[BackingStrength.self] = newValue }
    }
}

/// The backing behind text. Over a photo it is dark enough for white text to pass WCAG AA
/// (4.5 to 1) on a pure white picture. Over a solid color it is a faint card.
struct Backing: ViewModifier {
    let backed: Bool
    let scale: CGFloat
    @Environment(\.backingStrength) private var strength

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20 * scale, style: .continuous)
        content.background(
            shape.fill(backed ? Color.black.opacity(strength) : Color.white.opacity(0.045))
                .overlay(shape.strokeBorder(Color.white.opacity(backed ? 0.16 : 0.09), lineWidth: 1))
        )
    }
}
