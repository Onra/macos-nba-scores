import Foundation
import NBAKit

/// A play that brought a run home.
public struct MLBScoringPlay: Identifiable, Hashable, Sendable {
    public var id = ""
    public var teamID = ""
    public var inning = 0
    /// The top of an inning is the visitors' turn at bat, the bottom the home team's.
    public var top = true
    public var text = ""
    public var awayScore = 0
    public var homeScore = 0

    /// "Top 2nd", "Bot 9th"
    public var when: String { "\(top ? "Top" : "Bot") \(MLBBox.ordinal(inning))" }
}

/// A player's line in the box score.
public struct BoxLine: Identifiable, Hashable, Sendable {
    public var athlete = ""
    public var name = ""
    public var pos = ""
    /// In the line-up from the first pitch; the others came in for one of them.
    public var starter = true
    public var values: [String] = []
    public var id: String { athlete.isEmpty ? name : athlete }

    public init(athlete: String = "", name: String = "", pos: String = "", starter: Bool = true, values: [String] = []) {
        self.athlete = athlete
        self.name = name
        self.pos = pos
        self.starter = starter
        self.values = values
    }
}

/// One table of a team's box score: its batters in the order of the line-up, or its pitchers in the
/// order they came in.
public struct BoxTable: Hashable, Sendable {
    public var labels: [String] = []
    public var lines: [BoxLine] = []
    public var totals: [String] = []
    public var isEmpty: Bool { lines.isEmpty }
}

/// What a team's box score adds in words: "HR", "Caminero (30, 9th inning off Alvarado, 0 on, 0 out)".
public struct BoxNote: Identifiable, Hashable, Sendable {
    public var label = ""
    public var text = ""
    public var id: String { label }
}

/// One team's side of a game.
public struct MLBTeamBox: Sendable {
    public var side = Side()
    public var hits: Int?
    public var errors: Int?
    public var batting = BoxTable()
    public var pitching = BoxTable()
    public var notes: [BoxNote] = []
    /// The pitcher expected to start, before the game.
    public var starter: Pitcher?
}

/// A game in full, from ESPN's summary: the runs inning by inning, how they came, the batters and the
/// pitchers of both teams, and before the first pitch what there is to know.
public struct MLBBox: Identifiable, Sendable {
    public var id = ""
    public var state = Game.State.pre
    public var detail = ""
    public var date: Date?
    public var timeValid = true
    /// The season, by the year it is played in.
    public var season = 0
    public var seasonType = 0
    /// The away team, then the home team.
    public var teams = [MLBTeamBox(), MLBTeamBox()]
    /// "1" … "9", and the extra innings.
    public var innings: [String] = []
    public var venue = ""
    public var city = ""
    public var attendance: Int?
    /// "2:31"
    public var duration = ""
    public var umpire = ""
    public var network = ""
    /// The round and the game of a playoff series, or how the series between the two teams stands.
    public var note = ""
    public var win: Pitcher?
    public var loss: Pitcher?
    public var save: Pitcher?
    public var scoring: [MLBScoringPlay] = []
    public var diamond: Diamond?
    public var winProbability: [WinPoint] = []
    /// Where each inning after the first starts in `winProbability`.
    public var inningStarts: [Int] = []
    public var preview: GamePreview?
    /// ESPN's own article about the game: a preview before it, a recap after.
    public var article: Article?

    /// The columns of the batters and of the pitchers that are shown, among those ESPN sends.
    static let batting = ["AB", "R", "H", "RBI", "HR", "BB", "K", "AVG", "OBP", "SLG"]
    static let pitching = ["IP", "H", "R", "ER", "BB", "K", "HR", "PC-ST", "ERA"]
    /// What is kept of a team's notes, in this order.
    static let notes = ["2B", "3B", "HR", "SB", "CS", "SF", "E", "DP"]

    public var away: Side { teams[0].side }
    public var home: Side { teams[1].side }

    public init() {}

    public init(_ json: JSON) {
        let header = json["header"], comp = header["competitions"][0], type = comp["status"]["type"]
        id = header["id"].text
        state = Game.State(rawValue: type["state"].text) ?? .pre
        detail = type["shortDetail"].text
        date = Game.tipoff(comp["date"].text)
        timeValid = header["timeValid"].bool != false
        season = header["season"]["year"].int ?? 0
        seasonType = header["season"]["type"].int ?? 0
        for c in comp["competitors"].array {
            let index = c["homeAway"].text == "home" ? 1 : 0
            teams[index].side = Side(c)
            teams[index].hits = c["hits"].int
            teams[index].errors = c["errors"].int
            teams[index].starter = c["probables"].array.first.flatMap { Pitcher($0) }
        }
        let count = max(away.lines.count, home.lines.count, state == .pre ? 0 : 9)
        innings = (1...max(count, 1)).prefix(count).map(String.init)
        let info = json["gameInfo"], place = info["venue"]
        venue = place["fullName"].text
        city = [place["address"]["city"].text, place["address"]["state"].text].filter { !$0.isEmpty }.joined(separator: ", ")
        attendance = info["attendance"].int.flatMap { $0 > 0 ? $0 : nil }
        duration = info["gameDuration"].text
        umpire = info["officials"].array.first { $0["position"]["name"].text.contains("Home Plate") }?["displayName"].text ?? ""
        network = comp["broadcasts"][0]["media"]["shortName"].text
        let series = comp["series"].array
        note = comp["notes"][0]["headline"].string
            ?? (series.first { $0["type"].text == "playoff" } ?? series.first { $0["type"].text == "current" })?["summary"].text ?? ""
        for featured in comp["status"]["featuredAthletes"].array {
            switch featured["name"].text {
            case "winningPitcher": win = Pitcher(featured)
            case "losingPitcher": loss = Pitcher(featured)
            case "savingPitcher": save = Pitcher(featured)
            default: break
            }
        }

        for team in json["boxscore"]["players"].array {
            let index = team["team"]["id"].text == home.team.id ? 1 : 0
            for group in team["statistics"].array {
                let labels = group["labels"].array.map(\.text)
                let batting = labels.contains("AB")
                let shown = (batting ? MLBBox.batting : MLBBox.pitching).filter(labels.contains)
                let columns = shown.compactMap { labels.firstIndex(of: $0) }
                func pick(_ values: [String]) -> [String] { columns.map { $0 < values.count ? values[$0] : "" } }
                let lines = group["athletes"].array.map { line in
                    BoxLine(athlete: line["athlete"]["id"].text,
                            name: line["athlete"]["shortName"].string ?? line["athlete"]["displayName"].text,
                            pos: line["position"]["abbreviation"].text, starter: line["starter"].bool != false,
                            values: pick(line["stats"].array.map(\.text)))
                }
                let table = BoxTable(labels: shown, lines: lines, totals: pick(group["totals"].array.map(\.text)))
                if batting { teams[index].batting = table } else { teams[index].pitching = table }
            }
        }
        for team in json["boxscore"]["teams"].array {
            let index = team["team"]["id"].text == home.team.id ? 1 : 0
            var found: [String: String] = [:]
            for detail in team["details"].array {
                for stat in detail["stats"].array { found[stat["abbreviation"].text] = stat["displayValue"].text.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            teams[index].notes = MLBBox.notes.compactMap { label in found[label].map { BoxNote(label: label, text: $0) } }
        }

        scoring = json["plays"].array.filter { $0["scoringPlay"].bool == true }.map { play in
            MLBScoringPlay(id: play["id"].text, teamID: play["team"]["id"].text, inning: play["period"]["number"].int ?? 0,
                           top: play["period"]["type"].text != "Bottom", text: play["text"].text,
                           awayScore: play["awayScore"].int ?? 0, homeScore: play["homeScore"].int ?? 0)
        }
        diamond = state == .live ? Diamond(json["situation"]) : nil
        (winProbability, inningStarts) = MLBBox.chances(json)
        article = News.espn(json["article"])
        if state == .pre {
            let preview = GamePreview(json, away: away, home: home)
            if !preview.isEmpty { self.preview = preview }
        }
    }

    /// The home team's chance to win play after play. A point's clock says the half of the inning.
    static func chances(_ json: JSON) -> (points: [WinPoint], inningStarts: [Int]) {
        var plays: [String: JSON] = [:]
        for play in json["plays"].array { plays[play["id"].text] = play }
        var points: [WinPoint] = [], starts: [Int] = []
        var last = WinPoint(home: 0.5, period: 1, clock: "Top", awayScore: 0, homeScore: 0)
        for (index, item) in json["winprobability"].array.enumerated() {
            var point = last
            point.home = item["homeWinPercentage"].double ?? last.home
            if let play = plays[item["playId"].text] {
                point.period = max(play["period"]["number"].int ?? last.period, last.period)
                point.clock = play["period"]["type"].text == "Bottom" ? "Bot" : "Top"
                point.awayScore = play["awayScore"].int ?? last.awayScore
                point.homeScore = play["homeScore"].int ?? last.homeScore
            }
            if point.period > last.period { starts.append(index) }
            points.append(point)
            last = point
        }
        return (points, starts)
    }

    /// 1 -> "1st", 11 -> "11th"
    public static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }
}
