import Foundation

/// A question for the owner, as `jig ask` wrote it on the issue. The first option is the pick.
/// A key of the wrong type reads as empty, so one odd question never hides the whole status.
public struct Ask: Decodable, Equatable {
    public struct Option: Equatable {
        public var id: String
        public var label: String
        /// What happens when the owner picks it.
        public var then: String
        public init(id: String, label: String, then: String) { self.id = id; self.label = label; self.then = then }
    }
    public struct Link: Equatable {
        public var label: String
        public var url: URL
    }

    public var question: String
    public var why: String
    /// The part of the owner line it crosses: "moves money".
    public var crosses: String
    public var tried: String
    public var more: String
    /// A day, "2026-12-24". Empty: none.
    public var due: String
    /// When it was asked. An answer names it, so it never lands on a newer question.
    public var at: String
    public var minutes: Int
    public var options: [Option]
    public var links: [Link]

    private enum Key: String, CodingKey { case q, why, crosses, tried, more, due, at, minutes, options, links, id, label, then, url }

    public init(from decoder: Decoder) throws {
        let box = try? decoder.container(keyedBy: Key.self)
        func text(_ key: Key) -> String { Ask.text(box, key) }
        question = text(.q)
        why = text(.why)
        crosses = text(.crosses)
        tried = text(.tried)
        more = text(.more)
        due = text(.due)
        at = text(.at)
        minutes = (try? box?.decode(Int.self, forKey: .minutes)) ?? 2
        options = Ask.each(box, .options).compactMap { one in
            let option = Option(id: Ask.text(one, .id), label: Ask.text(one, .label), then: Ask.text(one, .then))
            return option.id.isEmpty || option.label.isEmpty ? nil : option
        }
        links = Ask.each(box, .links).compactMap { one in
            guard let url = URL(string: Ask.text(one, .url)), url.scheme == "https", url.host != nil else { return nil }
            let label = Ask.text(one, .label)
            return Link(label: label.isEmpty ? url.absoluteString : label, url: url)
        }
    }

    /// True when a screen can show it: it has words and at least one answer.
    var isWhole: Bool { !question.isEmpty && !options.isEmpty }

    private static func text(_ box: KeyedDecodingContainer<Key>?, _ key: Key) -> String {
        ((try? box?.decode(String.self, forKey: key)) ?? nil) ?? ""
    }

    private static func each(_ box: KeyedDecodingContainer<Key>?, _ key: Key) -> [KeyedDecodingContainer<Key>] {
        guard var list = try? box?.nestedUnkeyedContainer(forKey: key) else { return [] }
        var found: [KeyedDecodingContainer<Key>] = []
        while !list.isAtEnd {
            guard let one = try? list.nestedContainer(keyedBy: Key.self) else { break }
            found.append(one)
        }
        return found
    }
}

/// A pick Jig made without asking the owner.
public struct Decided: Decodable, Equatable {
    public var repo: String
    public var issue: Int
    public var pick: String
    public var why: String?
    /// When it was picked. Nil: an older Jig, or a time that does not read.
    public var at: Date?

    private enum Key: String, CodingKey { case repo, issue, pick, why, at }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        repo = try box.decode(String.self, forKey: .repo)
        issue = try box.decode(Int.self, forKey: .issue)
        pick = try box.decode(String.self, forKey: .pick)
        why = try box.decodeIfPresent(String.self, forKey: .why)
        at = try? box.decode(Date.self, forKey: .at)
    }
}

/// What waits on the owner, as cards with answers, and what was decided without asking. It is worked
/// out from the same status file as the panel, so the count there and the cards here are the same.
public struct Inbox: Equatable {
    /// An issue that waits on the owner. `ask` nil: no question is written on it.
    public struct Card: Equatable, Identifiable {
        public var repo: String
        public var number: Int
        public var title: String
        public var url: URL?
        public var ask: Ask?
        /// Since when it waits.
        public var since: Date?
        /// The issue and the time of its question: a new question on the issue is another card.
        public var id: String { "\(repo)#\(number)@\(ask?.at ?? "")" }
        public var name: String { "\(Inbox.short(repo))#\(number)" }
    }

    /// A session that stopped for the owner.
    public struct Stopped: Equatable, Identifiable {
        public var id: String
        public var title: String
        public var agent: String?
        /// It waits for a yes to a step, not for an answer to a question.
        public var isApproval = false
        public var since: Date?
    }

    public struct Pick: Equatable, Identifiable {
        public var repo: String
        public var issue: Int
        public var pick: String
        public var why: String
        public var at: Date?
        public var id: String { "pick:\(repo)#\(issue):\(pick)" }
        public var name: String { "\(Inbox.short(repo))#\(issue)" }
    }

    /// A question with a date comes first, then the longest wait.
    public var cards: [Card]
    public var sessions: [Stopped]
    public var decided: [Pick]
    /// The owner's own time for the questions, in minutes.
    public var minutes: Int

    public static func short(_ repo: String) -> String { repo.split(separator: "/").last.map(String.init) ?? repo }

    /// How long ago, in one unit: "just now", "12m ago", "5h ago", "2d ago". Nil: the time is not known.
    public static func ago(_ then: Date?, at now: Date) -> String? {
        guard let then else { return nil }
        let seconds = max(0, Int(now.timeIntervalSince(then)))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        if seconds < 86400 { return "\(seconds / 3600)h ago" }
        return "\(seconds / 86400)d ago"
    }

    public init(_ status: StatusFile) {
        let waits = status.items.filter { $0.state == .waitingUser }
            .sorted { ($0.waitingSince ?? .distantFuture) < ($1.waitingSince ?? .distantFuture) }
        sessions = waits.filter { $0.id.hasPrefix("session:") }
            .map { Stopped(id: String($0.id.dropFirst("session:".count)), title: $0.title, agent: $0.agent,
                           isApproval: $0.kind == .approval, since: $0.waitingSince) }
        let all: [Card] = waits.compactMap { item in
            guard !item.id.hasPrefix("session:"), let hash = item.id.lastIndex(of: "#"),
                  let number = Int(item.id[item.id.index(after: hash)...]) else { return nil }
            let link = item.url.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
            return Card(repo: String(item.id[..<hash]), number: number, title: item.title, url: link,
                        ask: item.ask.flatMap { $0.isWhole ? $0 : nil }, since: item.waitingSince)
        }
        let dated = all.filter { !($0.ask?.due ?? "").isEmpty }.sorted { $0.ask!.due < $1.ask!.due }
        cards = dated + all.filter { ($0.ask?.due ?? "").isEmpty }
        decided = (status.decided ?? []).map { Pick(repo: $0.repo, issue: $0.issue, pick: $0.pick, why: $0.why ?? "", at: $0.at) }
        minutes = cards.reduce(0) { $0 + ($1.ask?.minutes ?? 2) }
    }
}

/// What a `jig` command says it did: its one JSON line.
public struct Said: Decodable, Equatable {
    public var ok: Bool
    public var did: String?
    public var say: String?
    public var why: String?

    /// Reads the line. Anything else is a failure with words the owner can act on.
    public static func read(_ data: Data) -> Said {
        (try? JSONDecoder().decode(Said.self, from: data))
            ?? Said(ok: false, did: nil, say: nil, why: "GitHub can't be reached. Nothing changed. Try again.")
    }

    public init(ok: Bool, did: String?, say: String?, why: String?) {
        self.ok = ok
        self.did = did
        self.say = say
        self.why = why
    }

    /// The card is over. "Do it with me" and "Open the session" open one: the wait ends when the work does.
    public var isOver: Bool { ok && did != "with" && did != "open" }
}
