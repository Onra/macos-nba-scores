import Foundation
import NBAKit

public extension Comparison {
    /// The figures of a career table that are better low, by the table's name as ESPN has it. A figure
    /// that is neither good nor bad (penalty minutes, ties) is compared on nothing.
    static func rule(table: String, label: String) -> Rule {
        let table = table.lowercased()
        let lower: Set<String>, none: Set<String>
        switch true {
        case table.contains("passing"): (lower, none) = (["INT", "SACK"], [])
        case table.contains("rushing"), table.contains("receiving"): (lower, none) = (["FUM", "LST"], [])
        case table.contains("pitching"): (lower, none) = (["L", "ERA", "WHIP", "H", "R", "ER", "HR", "BB", "HBP", "BLSV", "OBA"], [])
        case table.contains("batting"): (lower, none) = (["SO", "K", "CS", "GIDP"], ["HBP", "P", "GO", "FO", "GO/FO"])
        case table.contains("goal"): (lower, none) = (["L", "OTL", "GA", "GAA"], ["T", "SA"])
        default: (lower, none) = (["TO", "PF", "TECH", "FLAG", "DQ", "EJECT"], ["PIM"])
        }
        return none.contains(label) ? .none : lower.contains(label) ? .lower : .higher
    }

    /// The figures of a season's summary that are better low; an interception is a quarterback's loss
    /// and a defender's gain, so it is compared on nothing.
    static func rule(highlight label: String) -> Rule {
        let label = label.lowercased()
        if label == "int" || label.contains("interception") || label.contains("wins-losses") { return .none }
        let lower = ["era", "whip", "gaa", "goals against", "earned run", "turnover", "topg", "to"]
        return lower.contains { label == $0 || ($0.count > 3 && label.contains($0)) } ? .lower : .higher
    }

    /// Two players of a league ESPN feeds: who they are, their season, the tables of their careers that
    /// both have, what they won and what they are paid.
    init(_ a: AthleteCard, _ b: AthleteCard, now: Date = Date()) {
        func fact(_ label: String, _ path: KeyPath<AthleteCard, String>) -> Row {
            Row(label, a[keyPath: path], b[keyPath: path], rule: .none)
        }
        let profile = [
            fact("Position", \.position), Row("Age", a.age.map(String.init) ?? "", b.age.map(String.init) ?? "", rule: .none),
            fact("Height", \.height), fact("Weight", \.weight), fact("Experience", \.experience),
            fact("Draft", \.draft), fact("College", \.college),
        ]
        // The season's figures are those of a position: a quarterback and a receiver share none.
        var labels = a.highlights.map(\.label)
        for figure in b.highlights where !labels.contains(figure.label) { labels.append(figure.label) }
        func rank(_ figure: AthleteHighlight?) -> String {
            guard let rank = figure?.rank, rank != "-" else { return "" }
            return rank
        }
        let season = labels.map { label in
            let left = a.highlights.first { $0.label == label }, right = b.highlights.first { $0.label == label }
            return Row(label, left?.value ?? "", right?.value ?? "", rule: Comparison.rule(highlight: label),
                       leftNote: rank(left), rightNote: rank(right))
        }
        // A table of one is set against the other's of the same name, or of the same columns: hockey names
        // a skater's table after his position.
        var sections: [Section] = [Section("Profile", profile, facts: true),
                                   Section(Comparison.seasonTitle(a.highlightsTitle, b.highlightsTitle), season)]
        for table in a.career {
            guard let other = b.career.first(where: { $0.name == table.name }) ?? b.career.first(where: { $0.labels == table.labels }),
                  other.labels == table.labels else { continue }
            let rows = table.labels.indices.map { index in
                Row(table.labels[index], index < table.totals.count ? table.totals[index] : "", index < other.totals.count ? other.totals[index] : "",
                    rule: Comparison.rule(table: table.name, label: table.labels[index]))
            }
            let title = table.title.trimmingCharacters(in: .whitespaces)
            sections.append(Section(title.lowercased().contains("career") || title.lowercased().contains("season") ? title : "Career · \(title)", rows))
        }
        func won(_ card: AthleteCard) -> [(name: String, count: Int)] { card.awards.map { ($0.name, $0.seasons.count) } }
        func current(_ card: AthleteCard) -> Int {
            (card.salaries ?? []).first { $0.year == PayClock.nfl(now: now).season }?.amount ?? 0
        }
        sections.append(Section("Awards", Comparison.awards(won(a), won(b))))
        sections.append(Section("Contracts", Comparison.pay(a.earnings(now: now), b.earnings(now: now), leftNow: current(a), rightNow: current(b))))
        self.init(sections)
    }

    /// "2026 regular season stats" for both is "2026 regular season"; two seasons are "This season".
    static func seasonTitle(_ a: String, _ b: String) -> String {
        let title = a.isEmpty ? b : a
        guard !title.isEmpty, a.isEmpty || b.isEmpty || a == b else { return "This season" }
        return title.replacingOccurrences(of: " stats", with: "").replacingOccurrences(of: " Stats", with: "")
    }
}
