import Foundation

public struct PlayerLine: Identifiable, Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    public var name = ""
    public var pos = ""
    /// Why he did not play, when he did not.
    public var reason = ""
    /// By ESPN label: MIN, PTS, REB…
    public var stats: [String: String] = [:]
    /// The team's top scorer.
    public var top = false
    /// On the court right now, while the game is live.
    public var onCourt = false

    public init() {}

    public var id: String { athlete.isEmpty ? name : athlete }
    public var points: Int { Int(stats["PTS"] ?? "") ?? 0 }
}

public struct TeamBox: Hashable, Sendable {
    public var side = Side()
    public var starters: [PlayerLine] = []
    public var bench: [PlayerLine] = []
    public var dnp: [PlayerLine] = []
    public var totals: [String: String] = [:]
    /// "FG 44% · 3PT 20% · FT 75% · Paint 66 · Fast break 26 · Largest lead 2"
    public var summary = ""

    public var hasPlayers: Bool { !starters.isEmpty || !bench.isEmpty }
}

/// The home team's chance to win after a play, and where the game stood then.
public struct WinPoint: Sendable, Equatable {
    /// 0 to 1.
    public var home: Double
    public var period: Int
    public var clock: String
    public var awayScore: Int
    public var homeScore: Int

    public init(home: Double, period: Int, clock: String, awayScore: Int, homeScore: Int) {
        self.home = home
        self.period = period
        self.clock = clock
        self.awayScore = awayScore
        self.homeScore = homeScore
    }

    /// `Q3 7:42`, `OT 0:12`, `2OT 4:00`.
    public var when: String {
        let name = period <= 4 ? "Q\(period)" : period == 5 ? "OT" : "\(period - 4)OT"
        return "\(name) \(clock)"
    }
}

public struct BoxScore: Identifiable, Sendable {
    /// The player columns, as ESPN labels them.
    public static let columns = ["MIN", "PTS", "REB", "AST", "STL", "BLK", "TO", "FG", "3PT", "FT", "+/-"]

    public var id = ""
    public var state = Game.State.pre
    public var detail = ""
    public var venue = ""
    /// The tip-off.
    public var date: Date?
    /// False when the time of the game is not set yet.
    public var timeValid = true
    /// The national broadcast when there is one, else the first one.
    public var network = ""
    /// The state of a playoff series, else ESPN's note: "NBA Cup - Group Play".
    public var note = ""
    /// "1"…"4", then "OT", "OT2"…
    public var periods: [String] = []
    /// Away first.
    public var teams: [TeamBox] = []
    /// The home team's chance to win after each play.
    public var winProbability: [WinPoint] = []
    /// Where each period after the first starts in `winProbability`.
    public var periodStarts: [Int] = []
    /// Before tip-off: who is hurt, who to watch, how the teams have done.
    public var preview: GamePreview?
    /// ESPN's own article about the game: a preview before it, a recap after.
    public var article: Article?

    /// `regulation`: the periods of a game that does not go to overtime: four quarters, or the two
    /// halves of a college game.
    public init(_ json: JSON, regulation: Int = 4) {
        let comp = json["header"]["competitions"][0]
        let type = comp["status"]["type"]
        id = json["header"]["id"].text
        state = Game.State(rawValue: type["state"].text) ?? .pre
        detail = type["detail"].string ?? type["shortDetail"].text
        venue = json["gameInfo"]["venue"]["fullName"].text
        date = Game.parseDate(comp["date"].text)
        timeValid = json["header"]["timeValid"].bool != false
        let broadcasts = comp["broadcasts"].array
        network = (broadcasts.first { $0["isNational"].bool == true } ?? broadcasts.first)?["media"]["shortName"].text ?? ""
        note = comp["series"].array.first { $0["type"].text == "playoff" }?["summary"].string
            ?? json["header"]["gameNote"].text

        var away: Side?, home: Side?
        for c in comp["competitors"].array {
            if c["homeAway"].text == "home" { home = Side(c) } else { away = Side(c) }
        }
        let sides = [away, home].compactMap { $0 }
        let count = max(sides.map(\.lines.count).max() ?? 0, regulation)
        periods = (0..<count).map { $0 < regulation ? "\($0 + 1)" : $0 == regulation ? "OT" : "OT\($0 - regulation + 1)" }

        let box = json["boxscore"]
        teams = sides.map { side in
            var team = TeamBox()
            team.side = side
            let block = box["players"].array.first { $0["team"]["id"].text == side.team.id }?["statistics"][0] ?? JSON(nil)
            let labels = (block["labels"].exists ? block["labels"] : block["names"]).array.map(\.text)
            func map(_ values: JSON) -> [String: String] {
                var stats: [String: String] = [:]
                for (label, value) in zip(labels, values.array) { stats[label] = value.text }
                return stats
            }
            var top = 0
            for a in block["athletes"].array {
                var line = PlayerLine()
                line.athlete = a["athlete"]["id"].text
                line.name = a["athlete"]["shortName"].string ?? a["athlete"]["displayName"].text
                line.pos = a["athlete"]["position"]["abbreviation"].text
                line.stats = map(a["stats"])
                // ESPN marks the five on the court "active" during a game, and everyone who played after it.
                line.onCourt = state == .live && a["active"].bool == true
                if a["didNotPlay"].bool == true || a["stats"].array.isEmpty {
                    line.reason = BoxScore.sentence(a["reason"].text)
                    team.dnp.append(line)
                } else {
                    top = max(top, line.points)
                    if a["starter"].bool == true { team.starters.append(line) } else { team.bench.append(line) }
                }
            }
            if top > 0 {
                for i in team.starters.indices { team.starters[i].top = team.starters[i].points == top }
                for i in team.bench.indices { team.bench[i].top = team.bench[i].points == top }
            }
            team.totals = map(block["totals"])

            let stats = box["teams"].array.first { $0["team"]["id"].text == side.team.id }?["statistics"].array ?? []
            func stat(_ label: String) -> String? {
                let value = stats.first { $0["label"].text == label || $0["name"].text == label }?["displayValue"].text
                return value.flatMap { $0.isEmpty ? nil : $0 }
            }
            var bits: [String] = []
            if let fg = stat("Field Goal %") { bits.append("FG \(fg)%") }
            if let three = stat("Three Point %") { bits.append("3PT \(three)%") }
            if let ft = stat("Free Throw %") { bits.append("FT \(ft)%") }
            if let paint = stat("Points in Paint") { bits.append("Paint \(paint)") }
            if let fast = stat("Fast Break Points") { bits.append("Fast break \(fast)") }
            if let lead = stat("Largest Lead") { bits.append("Largest lead \(lead)") }
            team.summary = bits.joined(separator: " · ")
            return team
        }
        (winProbability, periodStarts) = BoxScore.winProbability(json, firstClock: regulation == 2 ? "20:00" : "12:00")
        article = News.espn(json["article"])
        if state == .pre, sides.count == 2 {
            let preview = GamePreview(json, away: sides[0], home: sides[1])
            if !preview.isEmpty { self.preview = preview }
        }
    }

    /// ESPN's win probability, play after play; the plays say where each period starts.
    /// `plays`: the plays of the game when the summary does not list them at its root (football files
    /// them drive by drive); `firstClock`: what the clock says when the game starts.
    public static func winProbability(_ json: JSON, plays list: [JSON]? = nil, firstClock: String = "12:00") -> (points: [WinPoint], periodStarts: [Int]) {
        var plays: [String: JSON] = [:]
        for play in list ?? json["plays"].array { plays[play["id"].text] = play }
        var points: [WinPoint] = [], starts: [Int] = []
        var last = WinPoint(home: 0.5, period: 1, clock: firstClock, awayScore: 0, homeScore: 0)
        var reached = 1
        for (index, item) in json["winprobability"].array.enumerated() {
            var point = last
            point.home = item["homeWinPercentage"].double ?? last.home
            if let play = plays[item["playId"].text] {
                point.period = play["period"]["number"].int ?? last.period
                point.clock = play["clock"]["displayValue"].text
                point.awayScore = play["awayScore"].int ?? last.awayScore
                point.homeScore = play["homeScore"].int ?? last.homeScore
            }
            // ESPN files a play late now and then, under the period before: a period starts once.
            if point.period > reached {
                starts.append(index)
                reached = point.period
            }
            points.append(point)
            last = point
        }
        return (points, starts)
    }

    /// NBA.com's recap video, once the game is over.
    public var recapURL: URL? {
        guard state == .post, teams.count == 2 else { return nil }
        return Game.recapURL(away: teams[0].side, home: teams[1].side)
    }

    /// "COACH'S DECISION" -> "Coach's decision"
    static func sentence(_ text: String) -> String {
        guard let first = text.first else { return "" }
        return first.uppercased() + text.dropFirst().lowercased()
    }
}
