import Foundation

/// What makes a game to come stand out in the list of a day's games.
public enum Tonight {
    /// Why a game to come is worth a look: "Top teams" when both win six games in ten, "Toss-up" when the
    /// betting line gives it within 2.5 points. Nothing for a game that has started.
    public static func reasons(_ game: Game) -> [String] {
        guard game.state == .pre, game.statusName == "STATUS_SCHEDULED" else { return [] }
        var reasons: [String] = []
        if let away = share(game.away.record), let home = share(game.home.record), away >= 0.6, home >= 0.6 {
            reasons.append("Top teams")
        }
        if let spread = spread(game.odds), spread <= 2.5 {
            reasons.append("Toss-up")
        }
        return reasons
    }

    /// Whether a game to come tips off at an hour it can be watched live without an alarm in the middle of
    /// the night: from noon to 11 pm by the clock of `zone`. In Europe that is the afternoon games of the
    /// American weekend, not the 1 am tip-offs of the other nights.
    public static func decentHour(_ game: Game, in zone: TimeZone = .current) -> Bool {
        guard game.state == .pre, game.statusName == "STATUS_SCHEDULED", game.timeValid else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return (12..<23).contains(calendar.component(.hour, from: game.date))
    }

    /// "17-8" -> 0.68, and "7-5-1" with a tie that counts for half a win; nil before a team has played.
    static func share(_ record: String) -> Double? {
        let parts = record.split(separator: "-").compactMap { Double($0) }
        guard parts.count == 2 || parts.count == 3, parts.reduce(0, +) > 0 else { return nil }
        return (parts[0] + (parts.count == 3 ? parts[2] / 2 : 0)) / parts.reduce(0, +)
    }

    /// "DEN -11.5" -> 11.5, "EVEN" -> 0; nil when there is no line.
    static func spread(_ odds: String) -> Double? {
        if odds.uppercased().contains("EVEN") { return 0 }
        return odds.split(separator: " ").last.flatMap { Double($0) }.map(abs)
    }
}
