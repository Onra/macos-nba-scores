import Foundation

/// A figure the players of the league are ranked on.
public enum LeaderStat: String, CaseIterable, Codable, Hashable, Sendable {
    case points, rebounds, assists, steals, blocks, threes
    case fieldGoalPct, threePointPct, freeThrowPct
    case doubleDoubles, tripleDoubles, minutes

    public var title: String {
        switch self {
        case .points: "Points"
        case .rebounds: "Rebounds"
        case .assists: "Assists"
        case .steals: "Steals"
        case .blocks: "Blocks"
        case .threes: "Threes"
        case .fieldGoalPct: "FG%"
        case .threePointPct: "3P%"
        case .freeThrowPct: "FT%"
        case .doubleDoubles: "Double-doubles"
        case .tripleDoubles: "Triple-doubles"
        case .minutes: "Minutes"
        }
    }

    /// What the figure is, beside it: "PPG".
    public var unit: String {
        switch self {
        case .points: "PPG"
        case .rebounds: "RPG"
        case .assists: "APG"
        case .steals: "SPG"
        case .blocks: "BPG"
        case .threes: "3PM"
        case .fieldGoalPct: "FG%"
        case .threePointPct: "3P%"
        case .freeThrowPct: "FT%"
        case .doubleDoubles: "DD"
        case .tripleDoubles: "TD"
        case .minutes: "MPG"
        }
    }

    /// Where ESPN's table of players has it: the group of columns, and the column.
    var column: (group: String, name: String) {
        switch self {
        case .points: ("offensive", "avgPoints")
        case .rebounds: ("general", "avgRebounds")
        case .assists: ("offensive", "avgAssists")
        case .steals: ("defensive", "avgSteals")
        case .blocks: ("defensive", "avgBlocks")
        case .threes: ("offensive", "avgThreePointFieldGoalsMade")
        case .fieldGoalPct: ("offensive", "fieldGoalPct")
        case .threePointPct: ("offensive", "threePointFieldGoalPct")
        case .freeThrowPct: ("offensive", "freeThrowPct")
        case .doubleDoubles: ("general", "doubleDouble")
        case .tripleDoubles: ("general", "tripleDouble")
        case .minutes: ("general", "avgMinutes")
        }
    }
}

/// One player of a ranking.
public struct Leader: Codable, Hashable, Sendable, Identifiable {
    public var rank = 0
    /// ESPN's athlete id.
    public var athlete = ""
    public var name = ""
    public var pos = ""
    /// His team's abbreviation and ESPN id.
    public var team = ""
    public var teamID = ""
    public var logo: URL?
    public var headshot: URL?
    /// The figure he is ranked on, as ESPN writes it: "35.9".
    public var value = ""
    public var games = ""

    public var id: String { athlete.isEmpty ? name : athlete }
}

extension Leader {
    /// For the kits of the other leagues, which fill the rest themselves.
    public init(athlete: String, name: String) { self.init(rank: 0, athlete: athlete, name: name) }
}

public enum Leaders {
    /// The players of one of ESPN's tables of athletes, in its order, each with the figure `name` of the
    /// group `group`: what every league's ranking is read from.
    public static func parse(_ json: JSON, group: String, name: String) -> [Leader] {
        func index(_ group: String, _ name: String) -> Int? {
            json["categories"].array.first { $0["name"].text.lowercased() == group.lowercased() }?["names"].array.firstIndex { $0.text == name }
        }
        guard let at = index(group, name) else { return [] }
        let games = index("general", "gamesPlayed")
        return json["athletes"].array.enumerated().compactMap { position, row in
            let a = row["athlete"]
            func figures(_ group: String) -> JSON {
                row["categories"].array.first { $0["name"].text.lowercased() == group.lowercased() } ?? JSON(nil)
            }
            let value = figures(group)["totals"][at].text
            guard a["id"].exists, !value.isEmpty, value != "-" else { return nil }
            // ESPN gives the rank, which two players may share; without it, the place in the table.
            let rank = figures(group)["ranks"][at].int ?? position + 1
            return Leader(rank: rank, athlete: a["id"].text, name: a["displayName"].text,
                          pos: a["position"]["abbreviation"].text, team: a["teamShortName"].text, teamID: a["teamId"].text,
                          logo: URL(string: a["teamLogos"][0]["href"].text), headshot: URL(string: a["headshot"]["href"].text),
                          value: value, games: games.map { figures("general")["totals"][$0].text } ?? "")
        }
    }

    /// ESPN's table of the players who have played enough to be ranked, sorted on a figure, the best first.
    /// `season`: the year it ends; 0 for the current one. `league`: ESPN's name of the basketball league.
    public static func url(_ stat: LeaderStat, season: Int = 0, limit: Int = 25, league: String = "nba") -> URL {
        let column = stat.column
        var address = "https://site.web.api.espn.com/apis/common/v3/sports/basketball/\(league)/statistics/byathlete"
            + "?isqualified=true&page=1&limit=\(limit)&sort=\(column.group).\(column.name)%3Adesc"
        if season > 0 { address += "&season=\(season)&seasontype=2" }
        return URL(string: address)!
    }

    /// The players of ESPN's table, in its order, each with the figure asked for.
    public static func parse(_ json: JSON, stat: LeaderStat) -> [Leader] {
        parse(json, group: stat.column.group, name: stat.column.name)
    }
}
