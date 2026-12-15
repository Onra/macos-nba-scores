import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

@Suite struct NFLBracketTests {
    private func rounds() throws -> [NFLRound] {
        let weeks = try fixture("playoffs-2025")
        var boards: [Int: NFLScoreboard] = [:]
        for week in 1...5 { boards[week] = NFLScoreboard(weeks[String(week)]) }
        return NFLRound.rounds(boards)
    }

    private func tree() throws -> PlayoffTree {
        NFLBracket.tree(rounds: try rounds(), standings: NFLStandings(try fixture("standings-2025")))
    }

    private func names(_ slot: PlayoffSlot) -> String {
        slot.bye ? "\(slot.top?.abbr ?? "?") bye" : "\(slot.top?.abbr ?? "TBD")-\(slot.bottom?.abbr ?? "TBD")"
    }

    @Test func theRoundsOfAPostseason() throws {
        let rounds = try rounds()
        // The week of the Pro Bowl is not a round.
        #expect(rounds.map(\.label) == ["Wild Card", "Divisional Round", "Conference Championships", "Super Bowl"])
        #expect(rounds.map(\.games.count) == [6, 4, 2, 1])
    }

    @Test func theFirstRoundIsLaidOutAsTheSecondWasPlayed() throws {
        let tree = try tree()
        #expect(!tree.projected)
        #expect(tree.rounds.map(\.title) == ["Wild Card", "Divisional", "Conference", "Super Bowl"])
        #expect(tree.rounds.map(\.slots.count) == [8, 4, 2, 1])
        // Denver, first seed, rested and then hosted Buffalo, the worst seed left: Buffalo's game is beside it.
        #expect(tree.rounds[0].slots.map(names) == ["DEN bye", "JAX-BUF", "NE-LAC", "PIT-HOU", "SEA bye", "PHI-SF", "CHI-GB", "CAR-LAR"])
        #expect(tree.rounds[1].slots.map(names) == ["DEN-BUF", "NE-HOU", "SEA-SF", "CHI-LAR"])
        #expect(tree.rounds[2].slots.map(names) == ["DEN-NE", "SEA-LAR"])
        // Every winner goes to the slot of half its place.
        for round in 0..<3 {
            for (index, slot) in tree.rounds[round].slots.enumerated() {
                let next = tree.rounds[round + 1].slots[index / 2]
                let winner = try #require(slot.winner)
                #expect([next.top?.id, next.bottom?.id].contains(winner.id), "\(names(slot)) -> \(names(next))")
            }
        }
    }

    @Test func aGameOfTheTree() throws {
        let tree = try tree()
        let game = tree.rounds[0].slots[1]
        #expect(game.top?.seed == 3)
        #expect(game.bottom?.seed == 6)
        #expect(game.top?.figure == "24")
        #expect(game.bottom?.figure == "27")
        #expect(game.bottom?.won == true)
        #expect(game.top?.lost == true)
        #expect(game.state == .post)
        #expect(!game.game.isEmpty)
        #expect(tree.rounds[1].slots[0].detail == "Final/OT")
        #expect(tree.rounds[0].slots[0].top?.seed == 1)
    }

    @Test func theSuperBowlAndTheChampion() throws {
        let tree = try tree()
        let final = try #require(tree.rounds.last?.slots.first)
        // The first conference's champion on top.
        #expect(final.top?.abbr == "NE")
        #expect(final.bottom?.abbr == "SEA")
        #expect(Set([final.top?.figure, final.bottom?.figure]) == ["13", "29"])
        let champion = try #require(tree.champion)
        #expect(champion.id == final.winner?.id)
        #expect(champion.figure.isEmpty)
    }

    @Test func beforeThePlayoffsTheStandingsGiveTheFirstRound() throws {
        let tree = NFLBracket.tree(rounds: [], standings: NFLStandings(try fixture("standings")))
        #expect(tree.projected)
        #expect(tree.champion == nil)
        let first = tree.rounds[0].slots
        #expect(first.count == 8)
        // In each conference: the first seed rests, then 4 hosts 5, 3 hosts 6, 2 hosts 7.
        #expect(first[0].bye)
        #expect(first[0].top?.seed == 1)
        #expect(first.prefix(4).dropFirst().map { [$0.top?.seed, $0.bottom?.seed] } == [[4, 5], [3, 6], [2, 7]])
        #expect(first.allSatisfy { $0.projected })
        // The team that rests hosts a game of the next round; the rest is to be known.
        #expect(tree.rounds[1].slots[0].top?.id == first[0].top?.id)
        #expect(tree.rounds[1].slots[1].top == nil)
        #expect(tree.rounds[3].slots[0].top == nil)
    }
}
