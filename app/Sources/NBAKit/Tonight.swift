import Foundation

/// A game to come that is worth a look, and why.
public struct TonightPick: Identifiable, Hashable, Sendable {
    public var game = Game()
    /// Why it stands out, the strongest reason first: "Your team", "Top teams", "Toss-up".
    public var reasons: [String] = []
    /// What ranks it among the others.
    public var weight = 0.0

    public var id: String { game.id }
}

/// The games of the night to come, and which of them matter.
public enum Tonight {
    /// US networks that show a game to the whole country: the league puts its best games there.
    static let national: Set<String> = ["ESPN", "ABC", "NBC", "TNT", "Peacock", "Prime Video", "NBA TV"]

    /// The games to come, the most worth a look first, each with its reasons. A game comes first because a
    /// favourite team plays it, then because it is a knockout game, because both teams win, because it
    /// should be close. `favorites`: ESPN ids of the favourite teams.
    public static func picks(_ games: [Game], favorites: Set<String> = [], limit: Int = 4) -> [TonightPick] {
        let upcoming = games.filter { $0.state == .pre && $0.statusName == "STATUS_SCHEDULED" }
        let picks = upcoming.map { game in
            var pick = TonightPick(game: game)
            if favorites.contains(game.away.team.id) || favorites.contains(game.home.team.id) {
                pick.reasons.append("Your team")
                pick.weight += 100
            }
            if let cup = game.cup, cup != .group, cup != .other {
                pick.reasons.append(cup == .final ? "Cup final" : "Cup \(cup.rawValue)")
                pick.weight += cup == .final ? 90 : 60
            } else if game.seasonType == 3 || game.seasonType == 5 {
                pick.reasons.append(game.seasonType == 3 ? "Playoffs" : "Play-in")
                pick.weight += 60
            }
            let away = share(game.away.record), home = share(game.home.record)
            if let away, let home {
                if away >= 0.6, home >= 0.6 {
                    pick.reasons.append("Top teams")
                    pick.weight += 40
                }
                // Among equals, the better teams first.
                pick.weight += (away + home) * 10
            }
            if let spread = spread(game.odds) {
                if spread <= 2.5 {
                    pick.reasons.append("Toss-up")
                    pick.weight += 25
                } else if spread <= 4.5 {
                    pick.weight += 10
                }
            }
            if national.contains(game.network) { pick.weight += 10 }
            return pick
        }
        return Array(picks.sorted { $0.weight != $1.weight ? $0.weight > $1.weight : $0.game.date < $1.game.date }.prefix(limit))
    }

    /// "17-8" -> 0.68; nil before a team has played.
    static func share(_ record: String) -> Double? {
        let parts = record.split(separator: "-").compactMap { Double($0) }
        guard parts.count == 2, parts[0] + parts[1] > 0 else { return nil }
        return parts[0] / (parts[0] + parts[1])
    }

    /// "DEN -11.5" -> 11.5, "EVEN" -> 0; nil when there is no line.
    static func spread(_ odds: String) -> Double? {
        if odds.uppercased().contains("EVEN") { return 0 }
        return odds.split(separator: " ").last.flatMap { Double($0) }.map(abs)
    }
}
