import Foundation

/// Whether a player can still be voted the season's awards. Since 2023-24 the MVP, the Defensive Player,
/// the Most Improved Player, the All-NBA and the All-Defensive teams ask for 65 games of the regular
/// season, a game counting from 20 minutes played, and two games of 15 to 19 minutes counting too.
/// Left out: the player hurt for the rest of the season, who is let in from 62 games.
public struct AwardEligibility: Codable, Hashable, Sendable {
    public static let needed = 65
    public static let season = 82

    public enum Status: String, Codable, Sendable {
        case eligible, open, out
    }

    /// The games that count.
    public var counted = 0
    /// The games he played too little of to count.
    public var short = 0
    /// The games his team still has to play.
    public var left = 0

    public init(counted: Int = 0, short: Int = 0, left: Int = 0) {
        self.counted = counted
        self.short = short
        self.left = left
    }

    /// From his minutes, game by game, and the games his team has left.
    public init(minutes: [Int], left: Int) {
        let full = minutes.count { $0 >= 20 }
        let near = min(2, minutes.count { $0 >= 15 && $0 < 20 })
        self.init(counted: full + near, short: minutes.count - full - near, left: left)
    }

    /// From his game log and his team's season. Nil before the team's first game, and for a past season.
    public init?(gamelog: JSON?, team: TeamPage) {
        let games = team.games.filter { $0.phase == 2 && $0.cup != .final }
        guard team.current, games.contains(where: { $0.state == .post }) else { return nil }
        // The Cup final is in ESPN's regular season, and counts for nothing.
        let finals = Set(team.games.filter { $0.cup == .final }.map(\.id))
        self.init(minutes: AwardEligibility.minutes(gamelog: gamelog, season: Season.label(team.season), without: finals),
                  left: games.count { $0.state != .post })
    }

    /// The most games he can end the season with.
    public var reach: Int { counted + left }
    /// The games he can still miss.
    public var spare: Int { reach - AwardEligibility.needed }
    /// The games gone by without counting, whoever he played for.
    public var missed: Int { max(0, AwardEligibility.season - reach) }

    public var status: Status {
        counted >= AwardEligibility.needed ? .eligible : spare >= 0 ? .open : .out
    }

    /// His minutes in each game of `season`'s regular season ("2026-27"): the log of a player yet to play
    /// this season is last season's.
    public static func minutes(gamelog: JSON?, season: String, without: Set<String> = []) -> [Int] {
        guard let gamelog, let column = gamelog["labels"].array.firstIndex(where: { $0.text == "MIN" }) else { return [] }
        var minutes: [Int] = []
        for type in gamelog["seasonTypes"].array {
            let name = type["displayName"].text
            guard name.hasPrefix(season), name.contains("Regular") else { continue }
            for category in type["categories"].array {
                for event in category["events"].array where !without.contains(event["eventId"].text) {
                    minutes.append(Int(event["stats"][column].text) ?? 0)
                }
            }
        }
        return minutes
    }
}
