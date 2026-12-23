import Foundation
@testable import NBAKit
import Testing
@testable import LeagueKit
@testable import SoccerKit

func fixture(_ name: String) throws -> JSON {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSON(data: Data(contentsOf: url))
}

/// The Champions League, from ESPN's answers of 23 December 2026 and its knockout rounds of 2025-26.
@Suite struct MatchTests {
    @Test func whatIsAsked() {
        #expect(SoccerLibrary.league.site == "https://site.api.espn.com/apis/site/v2/sports/soccer/uefa.champions")
        #expect(SoccerLibrary.months(2026) == ["202609", "202610", "202611", "202612", "202701", "202702", "202703", "202704", "202705", "202706"])
    }

    @Test func theMatchesOfADay() throws {
        let board = MatchBoard(try fixture("scoreboard"))
        #expect(board.day == "20261209")
        #expect(board.season == 2026)
        #expect(board.matches.count == 9)
        let match = try #require(board.matches.first { $0.id == "401915283" })
        #expect(match.home.team.name == "Real Betis")
        #expect(match.away.team.abbr == "COMO")
        #expect(match.home.score == 0 && match.away.score == 0)
        #expect(match.over && match.detail == "FT")
        #expect(match.round == .league)
        #expect(match.stage == "League phase")
        #expect(match.day == "20261209")
        #expect(match.winner == nil)
        #expect(match.result(for: "244") == "D")
        #expect(match.home.record == "4-1-1")
        #expect(match.venue == "Estadio La Cartuja")
    }

    @Test func theKnockoutRounds() throws {
        let matches = MatchBoard(try fixture("knockout")).matches
        let rounds = Knockout.rounds(matches)
        #expect(rounds.map(\.round) == [.playoffs, .roundOf16, .quarterfinals, .semifinals, .final])
        #expect(rounds.map(\.ties.count) == [8, 8, 4, 2, 1])
        // Arsenal 1-1 at Atlético, then 1-0 at home: 2-1 over the two legs.
        let semi = try #require(rounds[3].ties.first { $0.first.abbr == "ATM" })
        #expect(semi.second.abbr == "ARS")
        #expect(semi.legs.count == 2)
        #expect(semi.firstGoals == 1 && semi.secondGoals == 2)
        #expect(semi.winner == semi.second.id)
        #expect(semi.legs[1].stage == "Semi-finals · 2nd leg")
        #expect(semi.legs[1].outcome == "Arsenal advance 2-1 on aggregate")
        #expect(semi.legs[0].outcome == "")
        // The final went to penalties.
        let final = try #require(rounds[4].ties.first)
        #expect(final.legs.count == 1)
        #expect(final.firstGoals == 1 && final.secondGoals == 1)
        #expect(final.firstPenalties == 4 && final.secondPenalties == 3)
        #expect(final.winner == final.first.id)
        #expect(final.first.abbr == "PSG")
        let match = final.legs[0]
        #expect(match.onPenalties)
        #expect(match.winner?.team.abbr == "PSG")
        // Lost on penalties: a draw in the books.
        #expect(match.result(for: final.second.id) == "D")
        #expect(match.outcome == "Paris Saint-Germain win 4-3 on penalties")
    }

    @Test func theTree() throws {
        let rounds = Knockout.rounds(MatchBoard(try fixture("knockout")).matches)
        let tree = try #require(Knockout.tree(rounds))
        #expect(tree.map(\.count) == [8, 4, 2, 1])
        #expect(tree.allSatisfy { $0.allSatisfy { $0 != nil } })
        // Each tie sits under the one its winner went to.
        for level in 0..<3 {
            for (place, tie) in tree[level].enumerated() {
                let next = try #require(tree[level + 1][place / 2])
                let winner = try #require(tie?.winner)
                #expect((place % 2 == 0 ? next.first.id : next.second.id) == winner)
            }
        }
        #expect(tree[2].map { $0?.winner == $0?.first.id ? $0?.first.abbr : $0?.second.abbr } == ["PSG", "ARS"])
        // With the round of 16 alone, the places of the league phase lay it out: 1 and 7 or 8, 5 or 6 and 3 or 4.
        let first = rounds.filter { $0.round == .roundOf16 }
        let ids = first[0].ties.map { [$0.first.id, $0.second.id] }
        var ranks: [String: Int] = [:]
        for (index, pair) in ids.enumerated() {
            ranks[pair[0]] = index + 1
            ranks[pair[1]] = index + 9
        }
        let drawn = try #require(Knockout.tree(first, ranks: ranks))
        #expect(drawn[0].map { $0.map { ranks[$0.first.id] ?? 0 } } == [1, 7, 5, 3, 2, 8, 6, 4])
        #expect(drawn[1].allSatisfy { $0 == nil })
        #expect(Knockout.tree(rounds.filter { $0.round == .playoffs }) == nil)
    }

    @Test func aPortrait() throws {
        let answer = """
        {"squadMemberSuggest":[{"options":[
          {"text":"Kylian Mbappé|701154","payload":{"id":"701154","isCoach":false,"teamName":"Real Madrid"}},
          {"text":"Ethan Mbappé|1426809","payload":{"id":"1426809","isCoach":false,"teamName":"Lille"}}]}]}
        """
        let json = try JSON(data: Data(answer.utf8))
        #expect(Portraits.pick(json, name: "Kylian Mbappe", club: "Real Madrid") == "701154")
        #expect(Portraits.pick(json, name: "Ethan Mbappé", club: "") == "1426809")
        // Another spelling of the name: the first answer, when the club is his.
        #expect(Portraits.pick(json, name: "K. Mbappé", club: "Real Madrid") == "701154")
        #expect(Portraits.pick(json, name: "K. Mbappé", club: "Arsenal") == nil)
        #expect(Portraits.picture("701154")?.absoluteString == "https://images.fotmob.com/image_resources/playerimages/701154.png")
    }

    @Test func aMatchInFull() throws {
        let detail = MatchDetail(try fixture("summary-final"))
        #expect(detail.match.round == .final)
        #expect(detail.match.home.team.abbr == "PSG")
        #expect(detail.match.home.shootout == 4 && detail.match.away.shootout == 3)
        #expect(detail.match.detail == "FT-Pens")
        #expect(detail.match.venue == "Puskás Aréna")
        #expect(detail.referee == "Daniel Siebert")
        let goals = detail.events.filter(\.isGoal)
        #expect(goals.map(\.player) == ["Kai Havertz", "Ousmane Dembélé"])
        #expect(goals.map(\.kind) == [.goal, .penalty])
        #expect(goals.map(\.home) == [false, true])
        #expect(goals[0].minute == "6'" && goals[0].other == "Leandro Trossard")
        #expect(detail.events.filter { $0.kind == .yellow }.count == 6)
        #expect(detail.events.contains { $0.kind == .substitution && $0.player == "Jurriën Timber" && $0.other == "Cristhian Mosquera" })
        let possession = try #require(detail.stats.first)
        #expect(possession.label == "Possession" && possession.home == "75%")
        #expect(possession.share > 0.7)
        #expect(detail.lineups.count == 2)
        let paris = detail.lineups[0]
        #expect(paris.formation == "4-3-3")
        #expect(paris.starters.count == 11)
        #expect(paris.starters.first?.name == "Matvei Safonov")
        #expect(paris.starters.first { $0.name == "Ousmane Dembélé" }?.goals == 1)
        #expect(paris.starters.first { $0.name == "Marquinhos" }?.off == "105'")
        #expect(paris.bench.first?.on.isEmpty == false)
        #expect(paris.starters.first { $0.name == "Nuno Mendes" }?.yellow == true)
    }
}

@Suite struct TableTests {
    @Test func theLeaguePhase() throws {
        let lines = Table.parse(try fixture("standings"))
        #expect(lines.count == 36)
        let first = try #require(lines.first)
        #expect(first.team.name == "Real Madrid")
        #expect(first.rank == 1 && first.points == 18 && first.played == 6)
        #expect(first.record == "6-0-0")
        #expect(first.goalsFor == 22 && first.goalsAgainst == 10 && first.difference == "+12")
        #expect(lines.map(\.rank) == Array(1...36))
        #expect(lines[7].zone == .direct && lines[8].zone == .playoff && lines[23].zone == .playoff && lines[24].zone == .out)
    }

    @Test func theScorers() throws {
        let json = try fixture("statistics")
        let goals = Scorers.parse(json, stat: .goals)
        #expect(goals.first?.name == "Kylian Mbappé")
        #expect(goals.first?.value == "8" && goals.first?.games == "6" && goals.first?.team == "RMA")
        #expect(goals.first?.rank == 1)
        // Those level share a rank.
        for (a, b) in zip(goals, goals.dropFirst()) where a.value == b.value { #expect(a.rank == b.rank) }
        #expect(Scorers.parse(json, stat: .assists).first?.name == "Nico Paz")
    }
}

@Suite struct ClubTests {
    @Test func aSquad() throws {
        let squad = Squad(id: "86", info: try fixture("team"), roster: try fixture("roster"))
        #expect(squad.team.name == "Real Madrid")
        #expect(squad.coach == "Jose Mourinho")
        #expect(squad.lines.map(\.title).prefix(4) == ["Goalkeepers", "Defenders", "Midfielders", "Forwards"])
        let keepers = try #require(squad.lines.first)
        #expect(keepers.players.first?.name == "Thibaut Courtois")
        #expect(keepers.players.first?.country == "Belgium")
    }

    @Test func aPlayer() throws {
        let player = SoccerPlayer(id: "231388", bio: try fixture("player"), gamelog: try fixture("gamelog"), season: 2026)
        #expect(player.name == "Kylian Mbappé")
        #expect(player.team.abbr == "RMA")
        #expect(player.position == "Forward")
        #expect(player.country == "France")
        #expect(player.height == "1.78 m" && player.weight == "74 kg")
        #expect(player.labels.prefix(2) == ["G", "A"])
        #expect(player.matches.count == 6)
        #expect(player.totals.first == "8")
        let dates = player.matches.compactMap(\.date)
        #expect(dates.count == 6 && dates == dates.sorted(by: >))
    }

    @Test func theSearch() throws {
        let found = SoccerLibrary.players(try fixture("search"))
        #expect(found.first?.name == "Kylian Mbappé")
        #expect(found.first?.target == "231388")
        #expect(found.first?.subtitle == "Real Madrid")
        #expect(SoccerLibrary.plain("Atlético ") == "atletico")
    }
}
