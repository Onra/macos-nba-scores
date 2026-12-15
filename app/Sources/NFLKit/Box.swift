import Foundation
import NBAKit

/// A play that put points on the board.
public struct ScoringPlay: Identifiable, Hashable, Sendable {
    public var id = ""
    public var teamID = ""
    public var abbr = ""
    public var logo: URL?
    public var period = 0
    public var clock = ""
    /// "TD", "FG", "SF"
    public var kind = ""
    /// "Jordan Mason 3 Yd Rush (Will Reichard Kick)"
    public var text = ""
    public var awayScore = 0
    public var homeScore = 0
}

/// A figure of the game for both teams: "Total Yards", 323, 201.
public struct TeamStatLine: Identifiable, Hashable, Sendable {
    public var name = ""
    public var label = ""
    public var away = ""
    public var home = ""
    public var id: String { name }
}

/// A player's line in one of the tables of the box score.
public struct PlayerStatLine: Identifiable, Hashable, Sendable {
    public var athlete = ""
    public var name = ""
    public var jersey = ""
    public var values: [String] = []
    public var id: String { athlete.isEmpty ? name : athlete }

    public init(athlete: String = "", name: String = "", jersey: String = "", values: [String] = []) {
        self.athlete = athlete
        self.name = name
        self.jersey = jersey
        self.values = values
    }
}

/// One table of a team's box score: its passers, its runners, its receivers, its defence…
public struct StatGroup: Identifiable, Hashable, Sendable {
    /// "passing"
    public var name = ""
    /// "Passing"
    public var title = ""
    public var labels: [String] = []
    public var players: [PlayerStatLine] = []
    public var totals: [String] = []
    public var id: String { name }
}

public struct NFLPlay: Identifiable, Hashable, Sendable {
    public var id = ""
    public var text = ""
    /// Where the play started: "2nd & 9 at NE 27". Empty for a kick-off.
    public var start = ""
    public var clock = ""
    public var period = 0
    public var scoring = false
}

/// A drive: one team's turn with the ball, from where it got it to how it gave it up.
public struct Drive: Identifiable, Hashable, Sendable {
    public var id = ""
    public var teamID = ""
    public var abbr = ""
    public var logo: URL?
    /// "Touchdown", "Punt", "Downs", "Interception"; empty while the drive goes on.
    public var result = ""
    public var scored = false
    /// "10 plays, 62 yards, 5:42"
    public var summary = ""
    /// "MIN 25"
    public var start = ""
    public var period = 0
    public var clock = ""
    public var plays: [NFLPlay] = []

    init(_ json: JSON) {
        id = json["id"].text
        teamID = json["team"]["id"].text
        abbr = json["team"]["abbreviation"].text
        logo = URL(string: json["team"]["logos"][0]["href"].text)
        result = json["displayResult"].text
        scored = json["isScore"].bool == true
        summary = json["description"].text
        start = json["start"]["text"].text
        period = json["start"]["period"]["number"].int ?? 0
        clock = json["start"]["clock"]["displayValue"].text
        plays = json["plays"].array.map { play in
            NFLPlay(id: play["id"].text, text: play["text"].text, start: play["start"]["downDistanceText"].text,
                    clock: play["clock"]["displayValue"].text, period: play["period"]["number"].int ?? 0,
                    scoring: play["scoringPlay"].bool == true)
        }
    }
}

/// A game in full, from ESPN's summary: the score by quarter, how the points came, the figures of both
/// teams and of their players, the drives, and before kick-off what there is to know.
public struct NFLBox: Identifiable, Sendable {
    public var id = ""
    public var state = Game.State.pre
    public var detail = ""
    public var date: Date?
    public var timeValid = true
    /// The season, by the year it starts.
    public var season = 0
    public var week = 0
    public var seasonType = 0
    public var away = Side()
    public var home = Side()
    /// "1", "2", "3", "4", "OT"
    public var periods: [String] = []
    public var venue = ""
    /// "Foxborough, MA"
    public var city = ""
    public var indoor = false
    public var attendance: Int?
    /// The temperature at the stadium in Fahrenheit, when ESPN has it.
    public var temperature: Int?
    public var network = ""
    public var note = ""
    public var referee = ""
    public var scoring: [ScoringPlay] = []
    public var teamStats: [TeamStatLine] = []
    /// The tables of the away team, then of the home team.
    public var players: [[StatGroup]] = [[], []]
    /// The drives that are over, in order.
    public var drives: [Drive] = []
    /// The drive being played.
    public var current: Drive?
    public var situation: Situation?
    public var winProbability: [WinPoint] = []
    public var periodStarts: [Int] = []
    public var preview: GamePreview?
    /// ESPN's own article about the game: a preview before it, a recap after.
    public var article: Article?

    /// The figures of the two teams worth a line, in the order they are read, with what to call them.
    static let shown: [(name: String, label: String)] = [
        ("totalYards", "Total yards"), ("netPassingYards", "Passing yards"), ("rushingYards", "Rushing yards"),
        ("yardsPerPlay", "Yards per play"), ("firstDowns", "First downs"), ("thirdDownEff", "Third downs"),
        ("fourthDownEff", "Fourth downs"), ("redZoneAttempts", "Red zone"), ("turnovers", "Turnovers"),
        ("sacksYardsLost", "Sacks allowed"), ("totalPenaltiesYards", "Penalties"), ("possessionTime", "Possession"),
    ]

    /// The figures for which the lower is the better.
    public static let lowerIsBetter: Set<String> = ["turnovers", "sacksYardsLost", "totalPenaltiesYards"]

    /// What two teams are compared on before a game, as ESPN labels it there.
    public static let comparisons: [(title: String, label: String, lowerIsBetter: Bool)] = [
        ("Points", "Points Per Game", false), ("Points allowed", "Points Allowed Per Game", true),
        ("Total yards", "Total Yards", false), ("Passing yards", "Yards Passing", false),
        ("Rushing yards", "Yards Rushing", false), ("Yards allowed", "Yards Allowed", true),
        ("Passing yards allowed", "Pass Yards Allowed", true), ("Rushing yards allowed", "Rush Yards Allowed", true),
    ]

    public init() {}

    public init(_ json: JSON) {
        let header = json["header"], comp = header["competitions"][0], type = comp["status"]["type"]
        id = header["id"].text
        state = Game.State(rawValue: type["state"].text) ?? .pre
        detail = type["shortDetail"].text
        date = Game.tipoff(comp["date"].text)
        timeValid = header["timeValid"].bool != false
        season = header["season"]["year"].int ?? 0
        week = header["week"].int ?? 0
        seasonType = header["season"]["type"].int ?? 0
        for c in comp["competitors"].array {
            if c["homeAway"].text == "home" { home = Side(c) } else { away = Side(c) }
        }
        let count = max(away.lines.count, home.lines.count, state == .pre ? 0 : 4)
        periods = (0..<count).map { $0 < 4 ? "\($0 + 1)" : $0 == 4 ? "OT" : "OT\($0 - 3)" }
        let info = json["gameInfo"], place = info["venue"]
        venue = place["fullName"].text
        city = [place["address"]["city"].text, place["address"]["state"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        indoor = place["indoor"].bool == true
        attendance = info["attendance"].int.flatMap { $0 > 0 ? $0 : nil }
        temperature = info["weather"]["temperature"].int
        network = comp["broadcasts"][0]["media"]["shortName"].text
        note = header["gameNote"].string ?? comp["notes"][0]["headline"].text
        referee = info["officials"].array.first { $0["position"]["name"].text == "Referee" }?["displayName"].text ?? ""

        scoring = json["scoringPlays"].array.map { play in
            ScoringPlay(id: play["id"].text, teamID: play["team"]["id"].text, abbr: play["team"]["abbreviation"].text,
                        logo: URL(string: play["team"]["logo"].text), period: play["period"]["number"].int ?? 0,
                        clock: play["clock"]["displayValue"].text,
                        kind: play["scoringType"]["abbreviation"].string ?? play["type"]["abbreviation"].text,
                        text: play["text"].text, awayScore: play["awayScore"].int ?? 0, homeScore: play["homeScore"].int ?? 0)
        }

        // Before kick-off the teams' figures are those of their season, under other names: not these.
        if state != .pre {
            var figures: [String: [String: String]] = [:]
            for team in json["boxscore"]["teams"].array {
                var values: [String: String] = [:]
                for stat in team["statistics"].array { values[stat["name"].text] = stat["displayValue"].text }
                figures[team["team"]["id"].text] = values
            }
            teamStats = NFLBox.shown.compactMap { stat in
                guard let a = figures[away.team.id]?[stat.name], let h = figures[home.team.id]?[stat.name] else { return nil }
                return TeamStatLine(name: stat.name, label: stat.label, away: a, home: h)
            }
        }
        for team in json["boxscore"]["players"].array {
            let groups = team["statistics"].array.compactMap { group -> StatGroup? in
                let lines = group["athletes"].array.map { line in
                    PlayerStatLine(athlete: line["athlete"]["id"].text, name: line["athlete"]["displayName"].text,
                                   jersey: line["athlete"]["jersey"].text, values: line["stats"].array.map(\.text))
                }
                guard !lines.isEmpty else { return nil }
                let name = group["name"].text
                return StatGroup(name: name, title: NFLBox.title(name), labels: group["labels"].array.map(\.text),
                                 players: lines, totals: group["totals"].array.map(\.text))
            }
            players[team["team"]["id"].text == home.team.id ? 1 : 0] = groups
        }

        drives = json["drives"]["previous"].array.map { Drive($0) }
        if json["drives"]["current"].exists {
            let drive = Drive(json["drives"]["current"])
            // Once a drive is over ESPN files it among the others and still calls it the current one.
            if state == .live, !drives.contains(where: { $0.id == drive.id && !$0.result.isEmpty }) {
                current = drive
                drives.removeAll { $0.id == drive.id }
            }
        }
        if state == .live {
            situation = Situation(json["situation"])
            if situation == nil, let last = json["drives"]["current"]["plays"].array.last {
                var now = Situation()
                now.possession = last["end"]["team"]["id"].string ?? current?.teamID ?? ""
                now.downDistance = last["end"]["downDistanceText"].text
                now.lastPlay = last["text"].text
                now.redZone = (last["end"]["yardsToEndzone"].int ?? 100) <= 20
                situation = now
            }
        }

        let plays = (json["drives"]["previous"].array + [json["drives"]["current"]]).flatMap { $0["plays"].array }
        (winProbability, periodStarts) = BoxScore.winProbability(json, plays: plays, firstClock: "15:00")
        article = News.espn(json["article"])
        if state == .pre {
            var preview = GamePreview(json, away: away, home: home)
            for index in preview.away.leaders.indices { preview.away.leaders[index].value = NFLBox.brief(preview.away.leaders[index].value) }
            for index in preview.home.leaders.indices { preview.home.leaders[index].value = NFLBox.brief(preview.home.leaders[index].value) }
            if !preview.isEmpty { self.preview = preview }
        }
    }

    /// A leader's line cut to what counts: "251/352, 3,149 YDS, 29 TD, 5 INT" -> "3,149 YDS, 29 TD".
    static func brief(_ line: String) -> String {
        let kept = line.components(separatedBy: ", ").filter { $0.hasSuffix(" YDS") || $0.hasSuffix(" TD") }
        return kept.isEmpty ? line : kept.joined(separator: ", ")
    }

    /// "kickReturns" -> "Kick returns"
    static func title(_ name: String) -> String {
        switch name {
        case "defensive": return "Defense"
        default:
            let spaced = name.replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2.lowercased())" }
            return spaced.prefix(1).uppercased() + spaced.dropFirst()
        }
    }

    /// The drives quarter by quarter, the latest first: what is read while a game is played.
    public var drivesByPeriod: [(period: Int, drives: [Drive])] {
        var groups: [(period: Int, drives: [Drive])] = []
        for drive in drives {
            if let last = groups.indices.last, groups[last].period == drive.period { groups[last].drives.append(drive) } else { groups.append((drive.period, [drive])) }
        }
        return groups
    }

    /// "Q3", "OT"
    public static func periodName(_ period: Int) -> String {
        period <= 4 ? "Q\(period)" : period == 5 ? "OT" : "\(period - 4)OT"
    }
}
