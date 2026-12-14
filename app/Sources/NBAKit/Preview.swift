import Foundation

/// A player who may miss a game, as the game's page lists him.
public struct PreviewInjury: Identifiable, Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    public var name = ""
    public var pos = ""
    public var headshot: URL?
    public var injury = Injury()
    /// "Left wrist (bruise)", "Rest".
    public var what = ""

    public var id: String { athlete.isEmpty ? name : athlete }

    /// "Left wrist (bruise)" from ESPN's "Wrist", "Left" and "Bruise"; a reason that is no body part stands alone.
    static func what(type: String, side: String, detail: String) -> String {
        guard !type.isEmpty else { return "" }
        let sided = side == "Left" || side == "Right"
        let part = sided ? "\(side) \(type.lowercased())" : type
        let more = detail.isEmpty || detail == "Not Specified" ? "" : " (\(detail.lowercased()))"
        return part + more
    }
}

/// A team's best player in a category, this season.
public struct PreviewLeader: Identifiable, Hashable, Sendable {
    /// "Points", "Rebounds", "Assists"
    public var category = ""
    public var value = ""
    public var athlete = ""
    /// "J. Tatum"
    public var name = ""
    public var headshot: URL?
    /// "Out", "Day-To-Day", or empty when he is fit.
    public var status = ""

    public var id: String { category }
}

/// One of a team's last games, seen from that team.
public struct RecentGame: Identifiable, Hashable, Sendable {
    public var id = ""
    public var date: Date?
    public var atHome = false
    public var opp = ""
    public var oppLogo: URL?
    public var us = ""
    public var them = ""
    /// "W" or "L"
    public var result = ""
}

/// A game between the two teams this season, played or to come.
public struct Meeting: Identifiable, Hashable, Sendable {
    public var id = ""
    public var date: Date?
    public var state = Game.State.pre
    public var away = ""
    public var home = ""
    public var awayScore = ""
    public var homeScore = ""
    public var awayWon = false
    public var homeWon = false
}

/// One team before a game.
public struct PreviewSide: Sendable {
    public var teamID = ""
    public var abbr = ""
    /// ESPN's chance that it wins, out of 100; nil when ESPN gives none.
    public var chance: Double?
    /// "+241", "-296"
    public var moneyLine = ""
    public var injuries: [PreviewInjury] = []
    public var leaders: [PreviewLeader] = []
    /// Oldest first.
    public var recent: [RecentGame] = []
    /// The season's figures, by ESPN's label: "Points Per Game" -> "111.4".
    public var stats: [String: String] = [:]

    public init() {}
}

/// What ESPN says of a game before it is played: who is hurt, who to watch, how the teams have done.
public struct GamePreview: Sendable {
    public var away = PreviewSide()
    public var home = PreviewSide()
    /// "BOS leads series 1-0"
    public var series = ""
    /// The games between the two teams this season, in order.
    public var meetings: [Meeting] = []

    /// The figures two teams are compared on. For some, the lower the better.
    public static let comparisons: [(title: String, label: String, lowerIsBetter: Bool)] = [
        ("Points", "Points Per Game", false), ("Points allowed", "Points Against", true),
        ("Field goal %", "Field Goal %", false), ("Three-point %", "Three Point %", false),
        ("Rebounds", "Rebounds Per Game", false), ("Assists", "Assists Per Game", false),
        ("Steals", "Steals Per Game", false), ("Blocks", "Blocks Per Game", false),
        ("Turnovers", "Total Turnovers Per Game", true),
    ]

    public init() {}

    /// From a game's summary; the sides are those of its header.
    public init(_ json: JSON, away awaySide: Side, home homeSide: Side) {
        away.teamID = awaySide.team.id
        away.abbr = awaySide.team.abbr
        home.teamID = homeSide.team.id
        home.abbr = homeSide.team.abbr
        away.chance = json["predictor"]["awayTeam"]["gameProjection"].double
        home.chance = json["predictor"]["homeTeam"]["gameProjection"].double
        let line = json["pickcenter"][0]
        away.moneyLine = GamePreview.signed(line["awayTeamOdds"]["moneyLine"].int)
        home.moneyLine = GamePreview.signed(line["homeTeamOdds"]["moneyLine"].int)

        func fill(_ side: inout PreviewSide) {
            let id = side.teamID
            func block(_ key: String) -> JSON {
                json[key].array.first { $0["team"]["id"].text == id } ?? JSON(nil)
            }
            side.injuries = block("injuries")["injuries"].array.map { entry in
                let a = entry["athlete"], details = entry["details"]
                var injury = PreviewInjury()
                injury.athlete = a["id"].text
                injury.name = a["displayName"].text
                injury.pos = a["position"]["abbreviation"].text
                injury.headshot = URL(string: a["headshot"]["href"].text)
                injury.injury = Injury(entry)
                injury.what = PreviewInjury.what(type: details["type"].text, side: details["side"].text, detail: details["detail"].text)
                return injury
            }
            side.leaders = block("leaders")["leaders"].array.compactMap { category in
                let best = category["leaders"][0], a = best["athlete"]
                guard a["id"].exists else { return nil }
                // A fit player has the status "Active": nothing to say.
                let status = a["injuries"]["status"].string ?? ""
                return PreviewLeader(category: category["displayName"].text, value: best["displayValue"].text,
                                     athlete: a["id"].text, name: a["shortName"].string ?? a["displayName"].text,
                                     headshot: URL(string: a["headshot"]["href"].text), status: status)
            }
            side.recent = block("lastFiveGames")["events"].array.map { event in
                let atHome = event["homeTeamId"].text == id
                return RecentGame(id: event["id"].text, date: Game.parseDate(event["gameDate"].text), atHome: atHome,
                                  opp: event["opponent"]["abbreviation"].text, oppLogo: URL(string: event["opponentLogo"].text),
                                  us: event[atHome ? "homeTeamScore" : "awayTeamScore"].text,
                                  them: event[atHome ? "awayTeamScore" : "homeTeamScore"].text,
                                  result: event["gameResult"].text)
            }
            .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
            for stat in block2(json["boxscore"]["teams"], id)["statistics"].array {
                side.stats[stat["label"].string ?? stat["name"].text] = stat["displayValue"].text
            }
        }
        func block2(_ list: JSON, _ id: String) -> JSON {
            list.array.first { $0["team"]["id"].text == id } ?? JSON(nil)
        }
        fill(&away)
        fill(&home)

        let season = json["seasonseries"].array.first { $0["type"].text == "season" } ?? json["seasonseries"][0]
        series = season["summary"].text
        meetings = season["events"].array.map { event in
            var meeting = Meeting(id: event["id"].text, date: Game.parseDate(event["date"].text),
                                  state: Game.State(rawValue: event["statusType"]["state"].string ?? event["status"].text) ?? .pre)
            for c in event["competitors"].array {
                let abbr = c["team"]["abbreviation"].text, score = c["score"].text, won = c["winner"].bool == true
                if c["homeAway"].text == "home" {
                    (meeting.home, meeting.homeScore, meeting.homeWon) = (abbr, score, won)
                } else {
                    (meeting.away, meeting.awayScore, meeting.awayWon) = (abbr, score, won)
                }
            }
            return meeting
        }
        .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }

    /// Nothing worth a section.
    public var isEmpty: Bool {
        away.chance == nil && [away, home].allSatisfy {
            $0.injuries.isEmpty && $0.leaders.isEmpty && $0.recent.isEmpty && $0.stats.isEmpty
        } && meetings.isEmpty
    }

    /// 241 -> "+241", -296 -> "-296"
    static func signed(_ value: Int?) -> String {
        guard let value else { return "" }
        return value > 0 ? "+\(value)" : "\(value)"
    }

    /// Which side a figure favours: -1 the away team, 1 the home team, 0 neither.
    public static func better(away: String, home: String, lowerIsBetter: Bool) -> Int {
        guard let a = Double(away), let h = Double(home), a != h else { return 0 }
        return (a > h) != lowerIsBetter ? -1 : 1
    }
}
