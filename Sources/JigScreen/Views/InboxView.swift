import SwiftUI
import JigScreenCore

/// What waits on the owner, one card each, then what was decided without asking. It has the look of the
/// screen's panel: its colors, its three counts on top, and a colored heading over each list.
struct InboxView: View {
    @ObservedObject var model: InboxModel
    /// The picks to show at first. A button shows the rest.
    private static let picks = 8
    /// The widest the lists get. A wide window keeps each line short enough to read.
    private static let column: CGFloat = 660
    /// The window's color: the panel is white on dark, and so is this.
    static let ground = NSColor(white: 0.105, alpha: 1)

    var body: some View {
        // The times count up while the window is open.
        TimelineView(.periodic(from: Date(), by: 30)) { timeline in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let inbox = model.inbox {
                        lists(inbox, now: timeline.date)
                    } else {
                        Text("Reading what waits on you…").font(.system(size: 15)).foregroundStyle(Ink.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: InboxView.column, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(nsColor: InboxView.ground))
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func lists(_ inbox: Inbox, now: Date) -> some View {
        let questions = inbox.cards.filter { model.notes[$0.id]?.isOver != true }.count
        HStack(spacing: 8) {
            CountTile(count: questions, label: questions == 1 ? "Question" : "Questions", color: Ink.amber, breathes: false, scale: 0.86)
            CountTile(count: inbox.sessions.count, label: "Blocked", color: Ink.blocked, breathes: false, scale: 0.86)
            CountTile(count: inbox.decided.count, label: "Decided", color: Ink.done, breathes: false, scale: 0.86)
        }
        if model.left == 0 { clear }
        if !inbox.cards.isEmpty {
            section("Questions", Ink.amber, side: questions > 0 && inbox.minutes > 0 ? "about \(inbox.minutes) min of your time" : nil) {
                ForEach(inbox.cards) { card in question(card, now: now) }
            }
        }
        if !inbox.sessions.isEmpty {
            section("Blocked on you", Ink.blocked, side: nil) {
                ForEach(inbox.sessions) { session in stopped(session, now: now) }
            }
        }
        if !inbox.decided.isEmpty {
            rule
            section("Decided for you", Ink.done, side: "this week") {
                Text("Picks made without asking. Nothing to do, and you can change any of them.")
                    .font(.system(size: 13))
                    .foregroundStyle(Ink.label)
                    .fixedSize(horizontal: false, vertical: true)
                picks(inbox.decided, now: now)
            }
        }
    }

    // MARK: The parts

    private var rule: some View {
        Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
    }

    /// A list with its heading in the list's color, as on the panel. `side` is a quiet note at the right.
    private func section<Content: View>(_ name: String, _ color: Color, side: String?, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(name.uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(color)
                Spacer()
                if let side {
                    Text(side).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Ink.label)
                }
            }
            content()
        }
    }

    /// Nothing waits: one green line says so, in place of the lists.
    private var clear: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Ink.done)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nothing waits on you").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.primary)
                Text("A question or a blocked session shows here.").font(.system(size: 13)).foregroundStyle(Ink.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.done.opacity(0.10)))
        .accessibilityElement(children: .combine)
    }

    /// A card: a mark in the list's color, the words beside it, and how long it has waited at the right.
    private func card<Content: View>(_ symbol: String, _ color: Color, _ title: String, since: Date?, now: Date,
                                     @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    wrapped(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.primary)
                    Spacer(minLength: 6)
                    Text(Elapsed.short(from: since, to: now))
                        .font(.system(size: 14, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(color)
                        .fixedSize()
                        .accessibilityLabel("waiting \(Elapsed.short(from: since, to: now))")
                }
                content()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(plate)
    }

    private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return shape.fill(Color.white.opacity(0.05)).overlay(shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    private func wrapped(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }

    private func small(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Ink.label)
    }

    @ViewBuilder
    private func said(_ id: String) -> some View {
        if let note = model.notes[id] {
            Text((note.isOver ? "✓ " : "") + note.text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(note.isFailed ? Ink.blocked : note.isOver ? Ink.done : Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: A question

    private func question(_ card: Inbox.Card, now: Date) -> some View {
        let note = model.notes[card.id]
        let options = card.ask?.options ?? [Ask.decide]
        let isWide = model.unfolded == card.id
        let isOver = note?.isOver == true
        let due = card.ask?.due ?? ""
        return self.card(isOver ? "checkmark.circle.fill" : "questionmark.circle.fill", isOver ? Ink.done : Ink.amber,
                         card.ask?.question ?? card.title, since: isOver ? nil : card.since, now: now) {
            if !isOver, note?.isBusy != true {
                wrapped(card.ask?.why ?? "No question is written on this issue.").font(.system(size: 14)).foregroundStyle(Ink.secondary)
                Flow(spacing: 8) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                        if index == 0 {
                            Button(option.label) { model.answer(card, option.id) }.buttonStyle(.borderedProminent)
                        } else {
                            Button(option.label) { model.answer(card, option.id) }.buttonStyle(.bordered)
                        }
                    }
                    Button("Later") { model.answer(card, "later") }.buttonStyle(.borderless)
                    Button(isWide ? "Less" : "More") { model.unfolded = isWide ? "" : card.id }.buttonStyle(.borderless)
                }
                if isWide { details(card, options) }
            }
            said(card.id)
            // A date is the one part of the line that asks for a look.
            (Text([card.name, card.ask?.crosses ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") + (due.isEmpty ? "" : " · "))
                .foregroundColor(Ink.label)
                + Text(due.isEmpty ? "" : "by \(due)").foregroundColor(Ink.amber))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private func details(_ card: Inbox.Card, _ options: [Ask.Option]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(options, id: \.id) { option in
                (Text(option.label).fontWeight(.semibold).foregroundColor(Ink.primary) + Text("  \(option.then)").foregroundColor(Ink.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if let ask = card.ask {
                if !ask.more.isEmpty { wrapped(ask.more).foregroundStyle(Ink.primary) }
                if !ask.tried.isEmpty { wrapped("Tried first: \(ask.tried)").foregroundStyle(Ink.secondary) }
                ForEach(ask.links, id: \.url) { link in Link(link.label, destination: link.url) }
            }
            if let url = card.url { Link("Open \(card.name)", destination: url) }
        }
        .font(.system(size: 13))
        .tint(Ink.working)
        .padding(.vertical, 2)
        field("Or say it in your own words", card.id) { model.answer(card, "other", note: $0) }
    }

    private func field(_ prompt: String, _ id: String, send: @escaping (String) -> Void) -> some View {
        let text = Binding(get: { model.typed[id] ?? "" }, set: { model.typed[id] = $0 })
        let submit = {
            let words = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !words.isEmpty { send(words) }
        }
        return HStack {
            TextField(prompt, text: text).textFieldStyle(.roundedBorder).onSubmit(submit)
            Button("Send", action: submit)
        }
    }

    // MARK: A session that stopped

    private func stopped(_ session: Inbox.Stopped, now: Date) -> some View {
        card(session.isApproval ? "checkmark.circle.fill" : "questionmark.circle.fill", Ink.blocked, session.title,
             since: session.since, now: now) {
            Button("Open the session") { model.open(session) }.buttonStyle(.bordered)
            said(session.id)
            small(["A session stopped for you", session.agent ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
        }
    }

    // MARK: The picks made without asking

    /// One plate for all of them, with a thin line between two.
    private func picks(_ all: [Inbox.Pick], now: Date) -> some View {
        let shown = model.showsAllPicks ? all : Array(all.prefix(InboxView.picks))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, pick in
                if index > 0 { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.leading, 38) }
                decided(pick, now: now)
            }
            if all.count > InboxView.picks {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                Button(model.showsAllPicks ? "Show fewer" : "Show all \(all.count)") { model.showsAllPicks.toggle() }
                    .buttonStyle(Chip())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
        .background(plate)
    }

    private func decided(_ pick: Inbox.Pick, now: Date) -> some View {
        let isWide = model.unfolded == pick.id
        let isFresh = model.notes[pick.id].map { $0.isFailed } ?? true
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Ink.done.opacity(isFresh ? 1 : 0.5))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        wrapped(pick.pick).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.primary)
                        small([pick.name, Inbox.ago(pick.at, at: now) ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                    Spacer(minLength: 6)
                    if isFresh {
                        Button(isWide ? "Less" : "Change") { model.unfolded = isWide ? "" : pick.id }.buttonStyle(Chip())
                    }
                }
                said(pick.id)
                if isFresh, isWide {
                    (Text("Why  ").fontWeight(.semibold).foregroundColor(Ink.primary) + Text(pick.why).foregroundColor(Ink.secondary))
                        .font(.system(size: 13))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    field("What do you want instead?", pick.id) { model.change(pick, to: $0) }
                    Button("Put it back as it was") { model.change(pick) }.buttonStyle(.bordered).padding(.bottom, 2)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// A small quiet button in a list's row: "Change".
struct Chip: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Ink.secondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.20 : 0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .contentShape(Capsule())
    }
}

extension Ask {
    /// The one answer of an issue with no question written on it.
    static let decide = Option(id: "decide", label: "You decide", then: "An agent takes its own pick.")
}

/// Buttons in a row that goes on to a new line when the window is narrow.
struct Flow: Layout {
    var spacing: CGFloat

    private func places(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            row = max(row, size.height)
        }
        return (points, CGSize(width: widest, height: y + row))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        places(proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, places(bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }
}
