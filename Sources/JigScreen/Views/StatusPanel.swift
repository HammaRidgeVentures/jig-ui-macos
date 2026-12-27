import SwiftUI
import JigScreenCore

/// The panel, bottom right. Top to bottom, in the owner's order: the three counts of sessions
/// (blocked, working, done), a list for each, then the issues outside the sessions.
struct StatusPanel: View {
    let board: Board?
    let log: ActivityLog
    let problem: String?
    let now: Date
    let scale: CGFloat
    let backed: Bool
    /// The room for the three lists, in points before scaling.
    var room: Double = Board.Layout.room
    /// A click on the blocked list or on "Decisions" shows the inbox. Nil: they are no links.
    var openInbox: (() -> Void)? = nil
    /// A click on a fleet worker shows its log. Nil: a row is no link.
    var showLog: ((Board.Worker) -> Void)? = nil
    /// A click on the line that says what Jig adds opens Jig's page. Nil: the line does not show.
    var aboutJig: (() -> Void)? = nil
    /// A click on a to-do count opens a new session in that repo, with `/jig:next` typed in. Nil: no link.
    var startWork: ((Board.Start) -> Void)? = nil
    /// The amber line for a low battery while agents work: "Battery 18%. 2 agents work. Plug in." Nil: none.
    var lowBattery: String? = nil

    private func size(_ points: CGFloat) -> CGFloat { points * scale }

    var body: some View {
        VStack(alignment: .leading, spacing: size(16)) {
            if let board {
                let layout = board.layout(room: room, tip: aboutJig != nil, battery: lowBattery != nil)
                counts(board)
                if layout.blocked > 0 {
                    VStack(alignment: .leading, spacing: size(9)) {
                        link(blocked(board, show: layout.blocked), to: openInbox)
                        if let aboutJig { link(tip, to: aboutJig) }
                    }
                }
                rule
                working(board, layout: layout)
                if layout.finished > 0 {
                    rule
                    finished(board, show: layout.finished)
                }
                rule
                footer(board, show: layout.repos)
            } else {
                Text(problem == nil ? "Reading the status…" : "No status yet")
                    .font(.system(size: size(20), weight: .semibold))
                    .foregroundStyle(Ink.primary)
                if let problem {
                    Text(problem).font(.system(size: size(15))).foregroundStyle(Ink.secondary)
                }
            }
        }
        .padding(size(22))
        .frame(width: size(340), alignment: .leading)
        .modifier(Backing(backed: backed, scale: scale))
        // Old data is dimmed, so nobody trusts it from across the room.
        .opacity(board?.isStale(now: now) == true ? 0.42 : 1)
        .animation(.easeInOut(duration: 0.6), value: board?.isStale(now: now))
    }

    private var rule: some View {
        Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
    }

    private func heading(_ text: String, _ color: Color = Ink.label) -> some View {
        Text(text.uppercased())
            .font(.system(size: size(13), weight: .bold))
            .tracking(size(1.4))
            .foregroundStyle(color)
    }

    private func more(_ count: Int, _ what: String? = nil) -> some View {
        Text("+ \(count) more\(what.map { " \($0)" } ?? "")")
            .font(.system(size: size(15), weight: .medium))
            .foregroundStyle(Ink.secondary)
    }

    /// A part of the panel that does something on a click. Nil: it is no link.
    @ViewBuilder
    private func link<Content: View>(_ view: Content, to open: (() -> Void)?) -> some View {
        if let open {
            view
                .contentShape(Rectangle())
                .onTapGesture { open() }
                .onHover { inside in inside ? NSCursor.pointingHand.push() : NSCursor.pop() }
        } else {
            view
        }
    }

    // MARK: The three counts

    private func counts(_ board: Board) -> some View {
        HStack(spacing: size(8)) {
            CountTile(count: board.blocked.count, label: "Blocked", color: Ink.blocked, breathes: true, scale: scale)
            CountTile(count: board.workers.count, label: "Working", color: Ink.working, breathes: false, scale: scale)
            CountTile(count: board.finished.count, label: "Done", color: Ink.done, breathes: false, scale: scale)
        }
    }

    // MARK: Blocked on you

    private func blocked(_ board: Board, show: Int) -> some View {
        VStack(alignment: .leading, spacing: size(9)) {
            heading("Blocked on you", Ink.blocked)
            ForEach(board.blocked.prefix(show)) { wait in
                HStack(alignment: .firstTextBaseline, spacing: size(8)) {
                    Image(systemName: wait.kind == .approval ? "checkmark.circle.fill" : "questionmark.circle.fill")
                        .font(.system(size: size(15), weight: .semibold))
                        .foregroundStyle(Ink.blocked)
                    VStack(alignment: .leading, spacing: size(2)) {
                        Text(wait.title)
                            .font(.system(size: size(17), weight: .semibold))
                            .foregroundStyle(Ink.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if !wait.origin.isEmpty {
                            Text(wait.origin)
                                .font(.system(size: size(14)))
                                .foregroundStyle(Ink.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: size(6))
                    Text(Elapsed.short(from: wait.since, to: now))
                        .font(.system(size: size(17), weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Ink.blocked)
                        .fixedSize()
                }
            }
            if board.blocked.count > show { more(board.blocked.count - show) }
        }
    }

    /// What Jig adds to the list above it. It names only what is true of every row: a permission prompt
    /// gets no answer buttons from Jig, so the line does not promise them.
    private var tip: some View {
        Text("With Jig, the question itself shows here ›")
            .font(.system(size: size(13), weight: .medium))
            .foregroundStyle(Ink.label)
            .lineLimit(1)
    }

    // MARK: Working

    @ViewBuilder
    private func working(_ board: Board, layout: Board.Layout) -> some View {
        // More agents, less room each: two-line rows, then one-line rows, then a grid for the projects of one.
        let density = layout.density
        let groups = board.groups(showing: layout.workers, density: density)
        let shown = groups.reduce(0) { $0 + $1.workers.count }
        let rate = log.rate(at: now)
        VStack(alignment: .leading, spacing: size(density == .full ? 12 : 10)) {
            HStack(alignment: .firstTextBaseline) {
                heading("Working", Ink.working)
                Spacer()
                if rate > 0 {
                    Text("\(rate) tool calls a min")
                        .font(.system(size: size(13), weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Ink.label)
                }
            }
            if board.workers.isEmpty {
                Text("No agent is working")
                    .font(.system(size: size(16)))
                    .foregroundStyle(Ink.secondary)
            }
            if density == .compact {
                // A project of one gets no name above it: those agents share one grid.
                ForEach(groups.filter { $0.workers.count > 1 }) { group in named(group, .medium) }
                let alone = groups.filter { $0.workers.count == 1 }.flatMap(\.workers)
                if !alone.isEmpty {
                    let columns = [GridItem(.flexible(), spacing: size(16), alignment: .leading),
                                   GridItem(.flexible(), alignment: .leading)]
                    LazyVGrid(columns: columns, alignment: .leading, spacing: size(11)) {
                        ForEach(alone) { worker in row(worker, .compact) }
                    }
                }
            } else {
                ForEach(groups) { group in named(group, density) }
            }
            if board.workers.count > shown { more(board.workers.count - shown) }
            ForEach(board.fleets.prefix(Board.Layout.fleetLimit)) { fleet in line(fleet) }
            if board.fleets.count > Board.Layout.fleetLimit { more(board.fleets.count - Board.Layout.fleetLimit, "fleets") }
        }
    }

    /// One fleet: where it runs, how many of its slots are at work, and how many are empty.
    /// The empty ones turn amber when that is time lost.
    private func line(_ fleet: Board.FleetLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size(8)) {
            Text("🚢 \(fleet.name)\(fleet.host.map { " · \($0)" } ?? "")")
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            (Text("\(fleet.working)/\(fleet.width)").foregroundColor(Ink.secondary)
                + Text(fleet.empty > 0 ? " · " : "").foregroundColor(Ink.label)
                + Text(fleet.empty > 0 ? "\(fleet.empty) empty" : "")
                    .foregroundColor(fleet.losesTime(at: now) ? Ink.amber : Ink.label)
                + Text(fleet.stopping ? " · stopping" : "").foregroundColor(Ink.label))
                .monospacedDigit()
                .fixedSize()
        }
        .font(.system(size: size(14), weight: .medium))
    }

    /// A project's name, once, with a row for each of its agents under it.
    private func named(_ group: Board.Group, _ density: Board.Density) -> some View {
        VStack(alignment: .leading, spacing: size(density == .full ? 9 : 7)) {
            // The name sits close to its first agent, so a project of one is no taller than a row with a name in it.
            VStack(alignment: .leading, spacing: size(density == .full ? 4 : 3)) {
                // With names hidden, the agents have no project to stand under.
                if !group.project.isEmpty {
                    Text(group.project)
                        .font(.system(size: size(16), weight: .bold))
                        .foregroundStyle(Ink.primary)
                        .lineLimit(1)
                }
                if let first = group.workers.first { row(first, density) }
            }
            ForEach(Array(group.workers.dropFirst())) { worker in row(worker, density) }
        }
    }

    /// One agent's row. A fleet worker's row is a link to its log.
    @ViewBuilder
    private func row(_ worker: Board.Worker, _ density: Board.Density) -> some View {
        let view = WorkerRow(worker: worker, bars: log.bars(for: worker.agent ?? worker.name, at: now), now: now,
                             scale: scale, density: density)
        if worker.fleet != nil, let showLog {
            view
                .contentShape(Rectangle())
                .onTapGesture { showLog(worker) }
                .onHover { inside in inside ? NSCursor.pointingHand.push() : NSCursor.pop() }
        } else {
            view
        }
    }

    // MARK: Done

    private func finished(_ board: Board, show: Int) -> some View {
        VStack(alignment: .leading, spacing: size(8)) {
            heading(board.hasQueue ? "Done · ready to archive" : "Done · your turn", Ink.done)
            ForEach(board.finished.prefix(show)) { session in
                HStack(alignment: .firstTextBaseline, spacing: size(8)) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: size(14), weight: .semibold))
                        .foregroundStyle(Ink.done)
                    Text(session.title)
                        .font(.system(size: size(15)))
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                    Spacer(minLength: size(6))
                    Text(Elapsed.short(from: session.since, to: now))
                        .font(.system(size: size(14), weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Ink.label)
                        .fixedSize()
                }
            }
            if board.finished.count > show { more(board.finished.count - show) }
        }
    }

    // MARK: Footer: the issues outside the sessions

    private func footer(_ board: Board, show: Int) -> some View {
        VStack(alignment: .leading, spacing: size(8)) {
            if board.hasQueue { HStack(alignment: .top, spacing: size(8)) {
                link(stat(board.decisions, board.decisions == 1 ? "Decision" : "Decisions", board.decisions > 0 ? Ink.amber : nil), to: openInbox)
                link(stat(board.queued, "To do", nil), to: starts(board.start))
                stat(board.shipped, "Shipped today", nil)
            } }
            if show > 0 {
                VStack(alignment: .leading, spacing: size(5)) {
                    ForEach(board.repos.prefix(show)) { repo in row(repo) }
                    if board.repos.count > show {
                        Text("+ \(board.repos.count - show) more")
                            .font(.system(size: size(14), weight: .medium))
                            .foregroundStyle(Ink.label)
                    }
                }
            }
            if !board.limits.isEmpty { limits(board) }
            if let lowBattery {
                Text(lowBattery)
                    .font(.system(size: size(15), weight: .semibold))
                    .foregroundStyle(Ink.amber)
            }
            Text("updated \(Elapsed.short(from: board.updatedAt, to: now)) ago" + (board.failed > 0 ? " · \(board.failed) failed" : "")
                 + (board.limitsOld ? " · limits \(board.limitsAt.map { Elapsed.short(from: $0, to: now) + " old" } ?? "old")" : ""))
                .font(.system(size: size(14)))
                .monospacedDigit()
                .foregroundStyle(Ink.label)
        }
    }

    /// Claude's plan limits: the percent used of each, and when it resets. An old reading is dim.
    private func limits(_ board: Board) -> some View {
        HStack(alignment: .top, spacing: size(8)) {
            ForEach(board.limits) { limit in
                VStack(alignment: .leading, spacing: size(1)) {
                    HStack(alignment: .firstTextBaseline, spacing: size(5)) {
                        Text("\(limit.percent)%")
                            .font(.system(size: size(20), weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(tone(limit.tone))
                        Text(limit.label == "Week" ? "this week" : "5-hour limit")
                            .font(.system(size: size(13), weight: .medium))
                            .foregroundStyle(limit.tone == .plain ? Ink.secondary : tone(limit.tone))
                            .lineLimit(1)
                    }
                    Text("resets \(PlanLimits.resets(limit.resetsAt, from: now))")
                        .font(.system(size: size(12)))
                        .monospacedDigit()
                        .foregroundStyle(Ink.label)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .opacity(board.limitsOld ? 0.5 : 1)
    }

    private func tone(_ tone: PlanLimits.Tone) -> Color {
        switch tone {
        case .plain: return Ink.primary
        case .high: return Ink.amber
        case .full: return Ink.limitFull
        }
    }

    /// One repo's issues: its alerts, the ones that wait on the owner, and the ones to do. A zero is left out.
    private func row(_ repo: Board.RepoCount) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size(8)) {
            Text(repo.name)
                .foregroundStyle(Ink.primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Group {
                if repo.alerts > 0 {
                    HStack(spacing: size(3)) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: size(12)))
                        Text("\(repo.alerts)")
                    }
                    .foregroundStyle(Ink.blocked)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(repo.alerts) \(repo.alerts == 1 ? "alert" : "alerts")")
                }
                if repo.decisions > 0 {
                    Text("\(repo.decisions) \(repo.decisions == 1 ? "decision" : "decisions")").foregroundStyle(Ink.amber)
                }
                if repo.ready > 0 { link(Text("\(repo.ready) to do").foregroundStyle(Ink.secondary), to: starts(repo.start)) }
            }
            .monospacedDigit()
            .fixedSize()
        }
        .font(.system(size: size(14), weight: .medium))
    }

    /// What a click on a to-do count does. Nil: nothing can start there.
    private func starts(_ start: Board.Start?) -> (() -> Void)? {
        guard let start, let startWork else { return nil }
        return { startWork(start) }
    }

    /// One number of the footer with its label under it. A zero is dim. `color` marks a number that asks for the owner:
    /// "Decisions" are the issues that wait on the owner, in amber.
    private func stat(_ count: Int, _ label: String, _ color: Color?) -> some View {
        VStack(alignment: .leading, spacing: size(1)) {
            Text("\(count)")
                .font(.system(size: size(24), weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(count == 0 ? Color.white.opacity(0.4) : (color ?? Ink.primary))
            Text(label)
                .font(.system(size: size(13), weight: .medium))
                .foregroundStyle(count == 0 ? Ink.label : (color ?? Ink.secondary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
