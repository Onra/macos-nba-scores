import Foundation
import NBAKit

public extension Comparison {
    /// The figures of a match that are better low.
    static let soccerLower: Set<String> = ["YC", "RC", "FC", "OFF", "GA"]

    /// Two football players: who they are, and their Champions League season. `names` says what ESPN's
    /// short names of the figures stand for; `season` names the season.
    init(_ a: SoccerPlayer, _ b: SoccerPlayer, names: [String: String], season: String) {
        func fact(_ label: String, _ path: KeyPath<SoccerPlayer, String>) -> Row {
            Row(label, a[keyPath: path], b[keyPath: path], rule: .none)
        }
        let profile = [
            fact("Position", \.position), fact("Nationality", \.country),
            Row("Age", a.age.map(String.init) ?? "", b.age.map(String.init) ?? "", rule: .none),
            fact("Height", \.height), fact("Weight", \.weight),
        ]
        var labels = a.labels
        for label in b.labels where !labels.contains(label) { labels.append(label) }
        func total(_ card: SoccerPlayer, _ label: String) -> String {
            guard !card.matches.isEmpty, let index = card.labels.firstIndex(of: label), index < card.totals.count else { return "" }
            return card.totals[index]
        }
        func played(_ card: SoccerPlayer) -> String { card.matches.isEmpty ? "" : "\(card.matches.count)" }
        // A season neither has played a match of says nothing.
        let figures = a.matches.isEmpty && b.matches.isEmpty ? [] : [Row("Matches", played(a), played(b))] + labels.map { label in
            Row(names[label] ?? label, total(a, label), total(b, label), rule: Comparison.soccerLower.contains(label) ? .lower : .higher)
        }
        self.init([Section("Profile", profile, facts: true), Section(season, figures)])
    }
}
