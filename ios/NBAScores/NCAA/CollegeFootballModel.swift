import LeagueKit
import NBAKit
import NFLKit
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The tables of a college football season.
enum CollegeFootballTable: String, CaseIterable, Hashable {
    case rankings = "Rankings"
    case conference = "Conference"
    case playoff = "Playoff"
    case players = "Players"
}

/// College football, the FBS: the NFL's weeks, games, teams and players asked of the colleges' league,
/// with what the colleges have of their own (`CollegeBoard`) in place of the NFL's standings, and the
/// twelve-team playoff in place of its playoffs.
@MainActor @Observable
final class CollegeFootballModel: NFLModel {
    private let board: CollegeBoard
    /// The table of the standings picked, once one is.
    var table: CollegeFootballTable?

    init() {
        let league = League.collegeFootball
        board = CollegeBoard(sport: .cfb, shared: LeagueLibrary(league))
        super.init(sport: .cfb, league: league)
    }

    override var college: CollegeBoard? { board }

    override func route(_ route: NFLRoute) -> Route { .cfb(route) }

    /// The games of the ranked teams, of a conference or of everyone, and the favourites' always.
    override func listed(_ week: String) -> [NFLGame]? {
        games[week]?.filter { board.shows($0.game, favorites: favoriteTeams) }
    }

    /// A week's summary reads the summary of each of its games: of all the FBS that would be sixty of
    /// them, so it keeps to the ranked teams then.
    override func recapGames(_ week: String) -> [NFLGame]? {
        guard board.filter == .everyone else { return listed(week) }
        return games[week]?.filter { $0.game.away.rank != nil || $0.game.home.rank != nil || favoriteTeams.contains($0.game.away.team.id) || favoriteTeams.contains($0.game.home.team.id) }
    }

    /// The colleges have no divisions for a game to be marked by.
    override var divisions: [String: String] { [:] }

    /// The postseason, which is one week: the bowls, and the playoff among them.
    var postseason: String { "\(season)-3-1" }

    /// The playoff as a tree, from the games of the postseason and the committee's seeds.
    var playoff: PlayoffTree? {
        guard let games = games[postseason] else { return nil }
        return CFPBracket.tree(games: CFPBracket.games(games), seeds: board.polls.first { $0.seeding }?.ranks ?? [])
    }

    override func refresh() async {
        await super.refresh()
        await board.fetchPolls()
    }

    /// The colleges' standings are their conferences'.
    override func fetchStandings(_ season: Int, force: Bool = false) async {
        await board.fetchConferences(force: force)
    }

    /// The playoff is read from the games of the postseason, with the committee's seeds.
    override func fetchPlayoffs(_ season: Int, force: Bool = false) async {
        if weeks.isEmpty { await fetchCurrent() }
        await load(postseason, force: force)
        await board.fetchPolls(force: force)
    }

    /// The colleges have no channel of their own for their highlights: YouTube's search finds them.
    override func openRecap(_ id: String) async {
        let box = boxes[id], listed = game(id)
        guard let away = listed?.game.away.team ?? box?.away.team, let home = listed?.game.home.team ?? box?.home.team else { return }
        let year = listed?.season ?? box?.season ?? season
        if let url = YouTube.search("\(away.fullName) vs \(home.fullName) highlights \(year)") { await UIApplication.shared.open(url) }
    }

    override func suggestion(_ tab: AppTab, favorites: [SearchResult]) -> Route? {
        if let found = super.suggestion(tab, favorites: favorites) { return found }
        // The first of the poll, where the NFL has the first of its standings.
        return tab == .standings ? board.poll?.ranks.first.map { route(.team($0.team.id)) } : nil
    }
}
