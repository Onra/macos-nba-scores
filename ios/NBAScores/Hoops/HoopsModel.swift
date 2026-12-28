import HoopsKit
import LeagueKit
import NBAKit
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// A page of a basketball league pushed on a tab's stack.
enum HoopsRoute: Hashable {
    case game(String)
    case team(String)
    case player(String)
}

/// What the app shows the same way of basketball outside the NBA, the colleges' and the WNBA's: the
/// games by day, as the NBA's are read, a game in full, the players ranked on a figure. Each league's
/// model adds its own: how its season's days are had, its standings, its tournament or its playoffs.
@MainActor @Observable
class HoopsModel: DailyStore {
    var games: [String: [Game]] = [:]
    var loadedAt: [String: Date] = [:]

    // Pages
    private(set) var boxes: [String: BoxScore] = [:]
    private(set) var failedBoxes: Set<String> = []
    private(set) var leaders: [LeaderStat: [Leader]] = [:]
    private(set) var failedLeaders: Set<LeaderStat> = []

    /// The figure the players are ranked on.
    var leaderStat = LeaderStat.points

    let library: HoopsLibrary

    override init(sport: Sport, league: League) {
        library = HoopsLibrary(league: league)
        super.init(sport: sport, league: league)
    }

    // MARK: What a league says its own way

    /// A page of the league.
    func route(_ route: HoopsRoute) -> Route {
        sport == .wnba ? .wnba(route) : .cbb(route)
    }

    /// The games of a day the scores list: all of them, unless the league has too many.
    func listed(_ day: String) -> [Game]? { games[day] }

    /// What a game is part of, as the scores say it.
    func note(of game: Game) -> String { game.note }
    func note(_ text: String) -> String { text }

    /// The player columns of a box score.
    var boxColumns: [String] { BoxScore.columns }

    /// What a period is called, from 0: four quarters, then the overtimes.
    func period(_ index: Int) -> String {
        index < 4 ? "Q\(index + 1)" : index == 4 ? "OT" : "\(index - 3)OT"
    }

    /// What the league's games are counted among, when the scores list a part of them.
    var whole: String { "" }

    // MARK: Scores

    var liveCount: Int { listed(currentDay)?.liveCount ?? 0 }

    /// A game the scores already know, whatever its day.
    func game(_ id: String) -> Game? {
        for list in games.values {
            if let game = list.first(where: { $0.id == id }) { return game }
        }
        return nil
    }

    /// The games of a day. A day that is over is asked for once; the others again after a minute, or at
    /// once when `force` is set.
    override func load(_ day: String, force: Bool = false) async {
        guard GameDay.isKey(day) else { return }
        if !force, let list = games[day] {
            if list.allFinal { return }
            if let at = loadedAt[day], Date().timeIntervalSince(at) < 60 { return }
        }
        if let board = await library.scoreboard(day: day) {
            games[day] = board.games
            loadedAt[day] = Date()
            failedDays.remove(day)
        } else if games[day] == nil {
            failedDays.insert(day)
        }
    }

    // MARK: Games

    func fetchBox(_ id: String, force: Bool = false) async {
        // A finished game's summary never changes.
        if !force, boxes[id]?.state == .post { return }
        if let box = await library.box(game: id) {
            boxes[id] = box
            failedBoxes.remove(id)
        } else if boxes[id] == nil {
            failedBoxes.insert(id)
        }
    }

    /// ESPN's own article about a game, then what the news of its two teams say around it.
    func fetchArticles(game id: String) async {
        guard let box = boxes[id], box.teams.count == 2 else { return }
        let sides = box.teams.map(\.side.team)
        var others: [Article] = []
        if let date = box.date, abs(date.timeIntervalSinceNow) < 5 * 86400 {
            async let away = shared.news(team: sides[0].id)
            async let home = shared.news(team: sides[1].id)
            others = await away + home
        }
        let nicknames = Dictionary(sides.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        articles[id] = News.forGame(own: box.article, others: others, tipoff: box.date, nicknames: nicknames)
    }

    /// The highlights of a game: YouTube's search finds them.
    override func openRecap(_ id: String) async {
        let sides = boxes[id]?.teams.map(\.side.team) ?? game(id).map { [$0.away.team, $0.home.team] } ?? []
        guard sides.count == 2, let date = boxes[id]?.date ?? game(id)?.date else { return }
        let when = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "en_US")))
        if let url = YouTube.search("\(sides[0].fullName) vs \(sides[1].fullName) highlights \(when)") { await UIApplication.shared.open(url) }
    }

    // MARK: Rankings

    /// The best players of the season on a figure.
    func fetchLeaders(_ stat: LeaderStat, force: Bool = false) async {
        if !force, leaders[stat] != nil { return }
        if teams.isEmpty { await fetchTeams() }
        if let list = await library.leaders(stat, teams: Set(teams.keys)) {
            leaders[stat] = list
            failedLeaders.remove(stat)
        } else if leaders[stat] == nil {
            failedLeaders.insert(stat)
        }
    }
}
