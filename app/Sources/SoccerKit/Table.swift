import Foundation
import NBAKit

/// A team's line in the table of the league phase.
public struct TableLine: Identifiable, Hashable, Codable, Sendable {
    /// Where the line leads once the league phase is over.
    public enum Zone: String, Codable, Sendable {
        /// The first eight: straight to the round of 16.
        case direct
        /// From the 9th to the 24th: the knockout play-offs.
        case playoff
        case out
    }

    public var team = TeamRef()
    public var rank = 0
    public var played = 0
    public var wins = 0
    public var draws = 0
    public var losses = 0
    public var goalsFor = 0
    public var goalsAgainst = 0
    /// "+12"
    public var difference = ""
    public var points = 0

    public var id: String { team.id }

    public var zone: Zone { rank <= Table.direct ? .direct : rank <= Table.through ? .playoff : .out }

    /// "6-0-0": wins, draws, losses.
    public var record: String { "\(wins)-\(draws)-\(losses)" }
}

public enum Table {
    /// The teams that skip the play-offs, and those that are still in after the league phase.
    public static let direct = 8
    public static let through = 24

    /// ESPN's standings of the league phase, in the order of the table.
    public static func parse(_ json: JSON) -> [TableLine] {
        let entries = json["children"][0]["standings"]["entries"].array
        let lines = entries.enumerated().map { index, entry -> TableLine in
            var stats: [String: JSON] = [:]
            for stat in entry["stats"].array { stats[stat["name"].text] = stat }
            func value(_ name: String) -> Int { stats[name]?["value"].int ?? 0 }
            let t = entry["team"]
            var line = TableLine()
            line.team = TeamRef(id: t["id"].text, abbr: t["abbreviation"].text, name: t["displayName"].text,
                                shortName: t["shortDisplayName"].string, logo: URL(string: t["logos"][0]["href"].text))
            line.rank = stats["rank"]?["value"].int ?? index + 1
            line.played = value("gamesPlayed")
            line.wins = value("wins")
            line.draws = value("ties")
            line.losses = value("losses")
            line.goalsFor = value("pointsFor")
            line.goalsAgainst = value("pointsAgainst")
            line.difference = stats["pointDifferential"]?["displayValue"].text ?? ""
            line.points = value("points")
            return line
        }
        return lines.sorted { $0.rank < $1.rank }
    }
}

/// What the players are ranked on.
public enum ScorerStat: String, CaseIterable, Sendable {
    case goals = "goalsLeaders"
    case assists = "assistsLeaders"

    public var title: String { self == .goals ? "Goals" : "Assists" }
    public var unit: String { self == .goals ? "GOALS" : "ASSISTS" }
}

public enum Scorers {
    /// The players of one of the rankings of ESPN's statistics of the league. Those level share a rank.
    public static func parse(_ json: JSON, stat: ScorerStat, keep: Int = 30) -> [Leader] {
        let listed = json["stats"].array.first { $0["name"].text == stat.rawValue }?["leaders"].array ?? []
        var leaders: [Leader] = []
        for entry in listed.prefix(keep) {
            guard let value = entry["value"].int, value > 0 else { continue }
            let a = entry["athlete"]
            var leader = Leader(athlete: a["id"].text, name: a["displayName"].text)
            leader.team = a["team"]["abbreviation"].text
            leader.teamID = a["team"]["id"].text
            leader.logo = URL(string: a["team"]["logos"][0]["href"].text)
            leader.headshot = URL(string: a["headshot"]["href"].text)
            leader.value = String(value)
            // "Matches: 6, Goals: 8"
            leader.games = entry["displayValue"].text.firstMatch(of: /Matches: (\d+)/).map { String($0.1) } ?? ""
            leader.rank = leaders.last.map { $0.value == leader.value ? $0.rank : leaders.count + 1 } ?? 1
            leaders.append(leader)
        }
        return leaders
    }
}
