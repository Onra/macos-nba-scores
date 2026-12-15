import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import MLBKit

@Suite struct MLBBracketTests {
    private func standings() throws -> MLBStandings { MLBStandings(try fixture("standings")) }

    private func games() throws -> [String: [ClubGame]] {
        let schedules = try fixture("playoff-schedules-2026")
        var games: [String: [ClubGame]] = [:]
        for id in MLBBracket.teams(try standings()) { games[id] = ClubPage.games(schedules[id], team: id) }
        return games
    }

    private func names(_ slot: PlayoffSlot) -> String {
        slot.bye ? "\(slot.top?.abbr ?? "?") bye" : "\(slot.top?.abbr ?? "TBD")-\(slot.bottom?.abbr ?? "TBD")"
    }

    @Test func theTwelveSeeds() throws {
        let standings = try standings()
        #expect(MLBBracket.teams(standings).count == 12)
        #expect(MLBBracket.seeds(standings.leagues[0]).map(\.team.abbr) == ["TB", "CLE", "HOU", "NYY", "BOS", "CHW"])
        #expect(MLBBracket.seeds(standings.leagues[1]).map(\.team.abbr) == ["MIL", "LAD", "ATL", "SD", "CHC", "PHI"])
    }

    @Test func thePlayoffsOf2026() throws {
        let tree = MLBBracket.tree(standings: try standings(), games: try games())
        #expect(!tree.projected)
        #expect(tree.rounds.map(\.title) == ["Wild Card", "Division", "League", "World Series"])
        #expect(tree.rounds[0].slots.map(names) == ["TB bye", "NYY-BOS", "CLE bye", "HOU-CHW", "MIL bye", "SD-CHC", "LAD bye", "ATL-PHI"])
        #expect(tree.rounds[0].slots.map(\.detail) == ["", "NYY wins 2-0", "", "CHW wins 2-0", "", "SD wins 2-0", "", "ATL wins 2-1"])
        #expect(tree.rounds[1].slots.map(names) == ["TB-NYY", "CLE-CHW", "MIL-SD", "LAD-ATL"])
        #expect(tree.rounds[1].slots.map(\.detail) == ["TB wins 3-0", "CLE wins 3-2", "MIL wins 3-1", "LAD wins 3-1"])
        #expect(tree.rounds[2].slots.map(names) == ["TB-CLE", "MIL-LAD"])
        #expect(tree.rounds[2].slots.map(\.detail) == ["TB wins 4-2", "MIL wins 4-0"])
        let final = try #require(tree.rounds[3].slots.first)
        #expect(names(final) == "TB-MIL")
        #expect(final.detail == "MIL wins 4-1")
        #expect(final.top?.figure == "1")
        #expect(final.bottom?.figure == "4")
        #expect(final.bottom?.won == true)
        #expect(final.state == .post)
        #expect(!final.game.isEmpty)
        #expect(tree.champion?.abbr == "MIL")
        #expect(tree.champion?.seed == 1)
    }

    @Test func beforeThePlayoffsTheStandingsGiveTheFirstRound() throws {
        let tree = MLBBracket.tree(standings: try standings(), games: [:])
        #expect(tree.projected)
        #expect(tree.champion == nil)
        #expect(tree.rounds[0].slots.prefix(4).map(names) == ["TB bye", "NYY-BOS", "CLE bye", "HOU-CHW"])
        #expect(tree.rounds[0].slots.allSatisfy { $0.projected })
        // The teams that rest are known to play the next round.
        #expect(tree.rounds[1].slots.map(names) == ["TB-TBD", "CLE-TBD", "MIL-TBD", "LAD-TBD"])
        #expect(tree.rounds[3].slots[0].top == nil)
    }

    @Test func aSeriesBeingPlayed() throws {
        var games = try games()
        // The World Series after three games, with the fourth to come: one team leads.
        for id in ["30", "8"] {
            let against = id == "30" ? "8" : "30"
            var series = (games[id] ?? []).filter { $0.opp.id == against }
            for index in series.indices.dropFirst(3) { series[index].state = "pre"; series[index].won = nil }
            games[id] = (games[id] ?? []).filter { $0.opp.id != against } + Array(series.prefix(4))
        }
        let final = try #require(MLBBracket.tree(standings: try standings(), games: games).rounds[3].slots.first)
        #expect(final.detail.contains(" leads "))
        #expect((Int(final.top?.figure ?? "") ?? 0) + (Int(final.bottom?.figure ?? "") ?? 0) == 3)
        #expect(final.state == .pre)
        #expect(final.winner == nil)
        #expect(final.date != nil)
    }
}
