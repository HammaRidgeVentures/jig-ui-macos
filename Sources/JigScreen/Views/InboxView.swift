import SwiftUI
import JigScreenCore

/// What waits on the owner, one card each, then what was decided without asking.
struct InboxView: View {
    @ObservedObject var model: InboxModel
    /// The picks to show: `jig decided` has them all.
    private static let picks = 8

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let inbox = model.inbox {
                    Text(heading(inbox)).foregroundStyle(.secondary)
                    ForEach(inbox.cards) { card in box { question(card) } }
                    ForEach(inbox.sessions) { session in box { stopped(session) } }
                    if !inbox.decided.isEmpty {
                        Text("Decided for you this week. Nothing to do.").foregroundStyle(.secondary).padding(.top, 8)
                        ForEach(inbox.decided.prefix(InboxView.picks)) { pick in decided(pick) }
                        if inbox.decided.count > InboxView.picks {
                            Text("And \(inbox.decided.count - InboxView.picks) more").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text("Reading what waits on you…").foregroundStyle(.secondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func heading(_ inbox: Inbox) -> String {
        if model.left == 0 { return "Nothing waits on you." }
        let time = inbox.minutes > 0 && model.left == inbox.cards.count + inbox.sessions.count ? " · about \(inbox.minutes) min" : ""
        return "\(model.left) \(model.left == 1 ? "waits" : "wait") on you\(time)"
    }

    private func box<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func wrapped(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }

    @ViewBuilder
    private func said(_ id: String) -> some View {
        if let note = model.notes[id] {
            Text((note.isOver ? "✓ " : "") + note.text)
                .foregroundStyle(note.isFailed ? Color.red : note.isOver ? Color.green : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: A question

    @ViewBuilder
    private func question(_ card: Inbox.Card) -> some View {
        let note = model.notes[card.id]
        let options = card.ask?.options ?? [Ask.decide]
        let isWide = model.unfolded == card.id
        wrapped(card.ask?.question ?? card.title).font(.headline)
        if note?.isOver != true, note?.isBusy != true {
            wrapped(card.ask?.why ?? "No question is written on this issue.")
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
        Text([card.name, card.ask?.crosses ?? "", (card.ask?.due).map { $0.isEmpty ? "" : "by \($0)" } ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func details(_ card: Inbox.Card, _ options: [Ask.Option]) -> some View {
        ForEach(options, id: \.id) { option in wrapped("\(option.label) → \(option.then)").foregroundStyle(.secondary) }
        if let ask = card.ask {
            if !ask.more.isEmpty { wrapped(ask.more) }
            if !ask.tried.isEmpty { wrapped("Tried first: \(ask.tried)").foregroundStyle(.secondary) }
            ForEach(ask.links, id: \.url) { link in Link(link.label, destination: link.url) }
        }
        if let url = card.url { Link("Open \(card.name)", destination: url) }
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

    @ViewBuilder
    private func stopped(_ session: Inbox.Stopped) -> some View {
        wrapped(session.title).font(.headline)
        Button("Open the session") { model.open(session) }.buttonStyle(.bordered)
        said(session.id)
        Text(["A session stopped for you", session.agent ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // MARK: A pick made without asking

    @ViewBuilder
    private func decided(_ pick: Inbox.Pick) -> some View {
        let isWide = model.unfolded == pick.id
        let isFresh = model.notes[pick.id].map { $0.isFailed } ?? true
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                (Text(pick.pick) + Text("  \(pick.name)").foregroundColor(.secondary)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if isFresh {
                    Button(isWide ? "Less" : "Change") { model.unfolded = isWide ? "" : pick.id }.buttonStyle(.borderless)
                }
            }
            said(pick.id)
            if isFresh, isWide {
                wrapped("Why: \(pick.why)").foregroundStyle(.secondary)
                field("What do you want instead?", pick.id) { model.change(pick, to: $0) }
                Button("Put it back as it was") { model.change(pick) }.buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 14)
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
