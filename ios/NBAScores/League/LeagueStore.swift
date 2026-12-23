import LeagueKit
import NBAKit
import Observation
import SwiftUI

/// What the app keeps the same way for every league that ESPN alone feeds: its teams, their pages, its
/// players' cards, its news. Each league's model adds its own: its scores, its games, its standings.
@MainActor @Observable
class LeagueStore {
    let sport: Sport
    let shared: LeagueLibrary

    /// The teams of today, by ESPN id.
    private(set) var teams: [String: TeamRef] = [:]
    private(set) var teamList: [TeamRef] = []
    private(set) var teamPages: [String: ClubPage] = [:]
    private(set) var failedTeams: Set<String> = []
    private(set) var players: [String: AthleteCard] = [:]
    private(set) var failedPlayers: Set<String> = []
    /// The news of the league, for the top of its scores.
    private(set) var headlines: [Article] = []
    /// The articles that go with a game, by ESPN's id of the game.
    var articles: [String: [Article]] = [:]
    /// The teams the user keeps, by ESPN's id: a college league always lists their games.
    var favoriteTeams: Set<String> = []
    /// The game whose recap is being looked for, by ESPN's id: its button turns meanwhile.
    var openingRecap: String?

    init(sport: Sport, league: League) {
        self.sport = sport
        shared = LeagueLibrary(league)
    }

    /// What a college league has of its own: its polls, its conferences, which games its scores list.
    var college: CollegeBoard? { nil }

    /// The season a team's games are asked for, by ESPN's number; 0 for the one ESPN takes for the
    /// current one. Baseball in winter asks for the season that ended, not for the one to come.
    var scheduleSeason: Int { 0 }

    func fetchTeams() async {
        let list = await shared.teams()
        if !list.isEmpty {
            teamList = list
            teams = Dictionary(list.map { ($0.id, $0) }) { first, _ in first }
        }
    }

    func fetchTeam(_ id: String, force: Bool = false) async {
        if let page = await shared.team(id, season: scheduleSeason, force: force) {
            teamPages[id] = page
            failedTeams.remove(id)
        } else if teamPages[id] == nil {
            failedTeams.insert(id)
        }
    }

    func fetchPlayer(_ id: String, force: Bool = false) async {
        if !force, players[id] != nil { return }
        if let player = await shared.player(id, force: force) {
            players[id] = player
            failedPlayers.remove(id)
        } else if players[id] == nil {
            failedPlayers.insert(id)
        }
    }

    func fetchHeadlines() async {
        let list = await shared.headlines()
        if !list.isEmpty { headlines = list }
    }

    func search(_ text: String) async -> [SearchResult] {
        await shared.search(text)
    }

    func colors(team id: String) -> TeamColors {
        TeamColors(teams[id]) ?? .neutral
    }

    /// Opens the highlights of a game that is over. Each league knows where its own are.
    func openRecap(_ id: String) async {}

    // MARK: Pages

    func route(team id: String) -> Route {
        switch sport {
        case .nhl: .nhl(.team(id))
        case .mlb: .mlb(.team(id))
        case .cfb: .cfb(.team(id))
        case .cbb: .cbb(.team(id))
        case .wnba: .wnba(.team(id))
        case .ucl: .ucl(.team(id))
        default: .nfl(.team(id))
        }
    }

    func route(player id: String) -> Route {
        switch sport {
        case .nhl: .nhl(.player(id))
        case .mlb: .mlb(.player(id))
        case .cfb: .cfb(.player(id))
        case .cbb: .cbb(.player(id))
        case .wnba: .wnba(.player(id))
        case .ucl: .ucl(.player(id))
        default: .nfl(.player(id))
        }
    }

    func route(game id: String) -> Route {
        switch sport {
        case .nhl: .nhl(.game(id))
        case .mlb: .mlb(.game(id))
        case .cfb: .cfb(.game(id))
        case .cbb: .cbb(.game(id))
        case .wnba: .wnba(.game(id))
        case .ucl: .ucl(.match(id))
        default: .nfl(.game(id))
        }
    }
}
