import Foundation

/// Two players of a league side by side: what is known of both, figure by figure, and who has the better
/// of each.
public struct Comparison: Hashable, Sendable {
    /// Which way a figure is read.
    public enum Rule: Sendable {
        /// The higher the better: points, goals, wins.
        case higher
        /// The lower the better: turnovers, an ERA, goals against.
        case lower
        /// Neither is better: an age, a height, minutes in the box.
        case none
    }

    /// A figure of the two players.
    public struct Row: Hashable, Sendable, Identifiable {
        public var id = ""
        public var label = ""
        public var left = ""
        public var right = ""
        /// What goes under a figure: a rank in the league.
        public var leftNote = ""
        public var rightNote = ""
        /// -1 when the left player has the better figure, 1 when the right one has, 0 when neither.
        public var lead = 0
        /// The left player's part of the two figures, from 0 to 1; nil when they are not both numbers.
        public var share: Double?

        /// `leftValue` and `rightValue` are the figures as numbers, where the text does not say them: "$40.8M".
        public init(_ label: String, _ left: String, _ right: String, rule: Rule = .higher,
                    leftNote: String = "", rightNote: String = "", leftValue: Double? = nil, rightValue: Double? = nil) {
            self.label = label
            self.left = Comparison.shown(left)
            self.right = Comparison.shown(right)
            self.leftNote = leftNote
            self.rightNote = rightNote
            guard rule != .none, let a = leftValue ?? Comparison.number(left), let b = rightValue ?? Comparison.number(right) else { return }
            if a != b { lead = ((a > b) == (rule == .higher)) ? -1 : 1 }
            if a >= 0, b >= 0, a + b > 0 { share = a / (a + b) }
        }
    }

    /// The rows that go together: who they are, their season, their career.
    public struct Section: Hashable, Sendable, Identifiable {
        public var title = ""
        public var rows: [Row] = []
        /// What is said of each, with no figure to set against the other's: the rows have no bar.
        public var facts = false
        public var id: String { title }

        /// A row that says nothing of either player is left out.
        public init(_ title: String, _ rows: [Row], facts: Bool = false) {
            self.title = title
            self.facts = facts
            self.rows = rows.filter { $0.left != "–" || $0.right != "–" }.enumerated().map { index, row in
                var row = row
                row.id = "\(index):\(row.label)"
                return row
            }
        }

        /// How many figures each player has the better of.
        public var tally: (left: Int, right: Int) {
            (rows.count { $0.lead < 0 }, rows.count { $0.lead > 0 })
        }
    }

    public var sections: [Section] = []

    /// The sections with nothing in them are left out.
    public init(_ sections: [Section]) {
        self.sections = sections.filter { !$0.rows.isEmpty }
    }

    /// How many figures each player has the better of, over the whole page.
    public var tally: (left: Int, right: Int) {
        sections.reduce((0, 0)) { ($0.0 + $1.tally.left, $0.1 + $1.tally.right) }
    }

    /// What a row shows for a figure: a dash for what ESPN leaves empty.
    static func shown(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty || text == "-" || text == "--" ? "–" : text
    }

    /// A figure as a number: "1,042" is 1042, ".281" is 0.281, "66.0%" is 66 and "21:57" is 21.95 minutes.
    /// What holds two figures ("6.4-15.2", "16-6-0") is not one number.
    public static func number(_ text: String) -> Double? {
        var text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        if text.hasSuffix("%") { text.removeLast() }
        if text.hasPrefix("+") { text.removeFirst() }
        let parts = text.split(separator: ":")
        if parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) { return minutes + seconds / 60 }
        guard !text.isEmpty, text.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }), !text.dropFirst().contains("-") else { return nil }
        return Double(text)
    }

    /// The awards of two players, one row an award: how many times each won it. Those of the left player
    /// come first, in his order.
    public static func awards(_ left: [(name: String, count: Int)], _ right: [(name: String, count: Int)]) -> [Row] {
        var names = left.map(\.name)
        for award in right where !names.contains(award.name) { names.append(award.name) }
        return names.map { name in
            let a = left.first { $0.name == name }?.count ?? 0
            let b = right.first { $0.name == name }?.count ?? 0
            return Row(name, a > 0 ? "\(a)" : "", b > 0 ? "\(b)" : "", leftValue: Double(a), rightValue: Double(b))
        }
    }

    /// What two players' contracts add up to: this season's pay, what is earned, what is to come.
    public static func pay(_ left: Earnings?, _ right: Earnings?, leftNow: Int, rightNow: Int) -> [Row] {
        guard left != nil || right != nil else { return [] }
        func row(_ label: String, _ a: Int, _ b: Int) -> Row {
            Row(label, Format.money(a), Format.money(b), leftValue: Double(a), rightValue: Double(b))
        }
        return [row("This season", leftNow, rightNow), row("Earned so far", left?.earned ?? 0, right?.earned ?? 0),
                row("To come", left?.toCome ?? 0, right?.toCome ?? 0), row("Contracts in all", left?.total ?? 0, right?.total ?? 0)]
    }
}

public extension Comparison {
    /// Two NBA players: who they are, their season, their career, what they won and what they are paid.
    init(_ a: PlayerCard, _ b: PlayerCard, now: Date = Date()) {
        func fact(_ label: String, _ path: KeyPath<PlayerCard, String>) -> Row {
            Row(label, a[keyPath: path], b[keyPath: path], rule: .none)
        }
        let profile = [
            fact("Position", \.position), Row("Age", a.age.map(String.init) ?? "", b.age.map(String.init) ?? "", rule: .none),
            fact("Height", \.height), fact("Weight", \.weight), fact("Experience", \.experience),
            fact("Draft", \.draft), fact("College", \.college),
        ]
        func figures(_ left: [String: String]?, _ right: [String: String]?) -> [Row] {
            guard let left, let right else { return [] }
            return PlayerCard.columns.map { Row($0, left[$0] ?? "", right[$0] ?? "", rule: $0 == "TO" ? .lower : .higher) }
        }
        func split(_ card: PlayerCard, _ name: String) -> [String: String]? {
            card.retired ? nil : card.splits.first { $0.label == name }?.stats
        }
        func won(_ card: PlayerCard) -> [(name: String, count: Int)] {
            (card.titles + card.awards).map { ($0.name, $0.seasons.count) }
        }
        func current(_ card: PlayerCard) -> Int {
            card.salaries.first { !$0.future && $0.amount > 0 && $0.year == PayClock.nba(now: now).season }?.amount ?? 0
        }
        self.init([
            Section("Profile", profile, facts: true),
            Section(a.seasonTitle == b.seasonTitle ? a.seasonTitle : "This season", figures(split(a, "Regular Season"), split(b, "Regular Season"))),
            Section("Playoffs", figures(split(a, "Postseason"), split(b, "Postseason"))),
            Section("Career", figures(a.careerTotal, b.careerTotal)),
            Section("Titles and awards", Comparison.awards(won(a), won(b))),
            Section("Contracts", Comparison.pay(a.earnings(now: now), b.earnings(now: now), leftNow: current(a), rightNow: current(b))),
        ])
    }
}
