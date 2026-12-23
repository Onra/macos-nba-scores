import Foundation
@testable import NBAKit
import Testing
@testable import HoopsKit
@testable import LeagueKit

func fixture(_ name: String) throws -> JSON {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSON(data: Data(contentsOf: url))
}

/// College basketball, from ESPN's answers of 20 December 2026 and its games of the 2026 tournament.
@Suite struct HoopsTests {
    @Test func whatIsAsked() {
        #expect(HoopsLibrary.scoreboardURL().absoluteString
            == "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?groups=50&limit=400")
        #expect(HoopsLibrary.scoreboardURL(day: "20260319", group: 100).absoluteString
            == "https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?dates=20260319&groups=100&limit=400")
        #expect(Leaders.url(.points, league: "mens-college-basketball").absoluteString.contains("/basketball/mens-college-basketball/statistics/byathlete"))
        #expect(Leaders.url(.points).absoluteString.contains("/basketball/nba/statistics/byathlete"))
        #expect(!HoopsLibrary.leaderStats.contains(.tripleDoubles))
    }

    @Test func theGamesOfADay() throws {
        let board = Scoreboard(try fixture("scoreboard"))
        #expect(board.day == "20261219")
        // The season is the league's, by the year it ends.
        #expect(board.seasonYear == 2027)
        #expect(board.days.first == "20261101")
        #expect(board.days.contains("20261219"))
        let game = try #require(board.games.first { $0.home.team.abbr == "MSU" })
        #expect(game.home.rank == 4)
        #expect(game.away.rank == nil)
        #expect(game.away.team.name == "Gonzaga")
        #expect(game.note == "Acrisure Series")
        #expect(game.state == .post)
    }

    @Test func aGameOfTwoHalves() throws {
        let box = BoxScore(try fixture("summary-final"), regulation: 2)
        #expect(box.periods == ["1", "2"])
        #expect(box.teams.count == 2)
        #expect(box.teams[1].side.team.abbr == "MSU")
        #expect(box.teams[1].side.rank == 4)
        #expect(box.teams[1].side.lines == ["32", "44"])
        #expect(box.teams[1].side.score == 76)
        #expect(box.teams[0].starters.count == 5)
        #expect(box.teams[0].totals["PTS"] == "74")
        // Every column the colleges' table shows is there.
        let line = try #require(box.teams[0].starters.first)
        #expect(HoopsLibrary.columns.allSatisfy { line.stats[$0] != nil })
        // The NBA's games keep their four quarters.
        #expect(BoxScore(try fixture("summary-final")).periods == ["1", "2", "3", "4"])
    }

    @Test func overtimeAfterTwoHalves() {
        let sides = [["30", "40", "10", "8"], ["30", "40", "10", "9"]].enumerated().map { index, lines in
            ["homeAway": index == 0 ? "away" : "home", "team": ["id": "\(index + 1)"], "linescores": lines.map { ["displayValue": $0] }] as [String: Any]
        }
        let box = BoxScore(JSON(["header": ["id": "1", "competitions": [["competitors": sides]]]] as [String: Any]), regulation: 2)
        #expect(box.periods == ["1", "2", "OT", "OT2"])
    }

    @Test func thePlayersWhoCount() {
        func leader(_ name: String, team: String, games: String, value: String) -> Leader {
            Leader(rank: 0, athlete: name, name: name, team: team, teamID: team, value: value, games: games)
        }
        let table = [leader("One game", team: "9", games: "1", value: "35.0"), leader("A", team: "1", games: "11", value: "26.3"),
                     leader("B", team: "2", games: "11", value: "26.3"), leader("Elsewhere", team: "7", games: "12", value: "26.0"),
                     leader("C", team: "1", games: "13", value: "25.5"), leader("Hurt", team: "2", games: "5", value: "25.0")]
        let kept = HoopsLibrary.qualified(table, teams: ["1", "2", "9"])
        #expect(kept.map(\.name) == ["A", "B", "C"])
        #expect(kept.map(\.rank) == [1, 1, 3])
    }

    @Test func aRosterThatIsOneList() throws {
        let page = ClubPage(id: "2250", info: JSON(["team": ["id": "2250", "displayName": "Gonzaga Bulldogs"]] as [String: Any]),
                            roster: try fixture("roster"), schedules: [])
        #expect(page.roster.count == 1)
        #expect(page.roster[0].title == "Players")
        #expect(page.roster[0].players.count == 4)
        #expect(page.roster[0].players[0].name == "Izan Almansa")
        #expect(page.coach == "Mark Few")
    }
}

@Suite struct MarchMadnessTests {
    private func tournament() throws -> MarchMadness {
        MarchMadness(games: try fixture("tournament-2026")["events"].array.map { Game($0) })
    }

    @Test func itsGames() throws {
        let games = try fixture("tournament-2026")["events"].array.map { Game($0) }
        #expect(games.count == 67)
        #expect(games.allSatisfy(MarchMadness.isGame))
        let final = try #require(games.last)
        #expect(MarchMadness.round(of: final) == "National Championship")
        #expect(MarchMadness.round(of: games[0]).hasSuffix("Region · First Four"))
    }

    @Test func fourRegionsOfSixteen() throws {
        let tournament = try tournament()
        #expect(tournament.regions.map(\.name) == ["East", "Midwest", "South", "West"])
        #expect(tournament.firstFour.count == 4)
        for region in tournament.regions {
            #expect(region.tree.rounds.map(\.title) == ["First Round", "Second Round", "Sweet 16", "Elite 8"])
            #expect(region.tree.rounds.map(\.slots.count) == [8, 4, 2, 1])
            // The first round in the order of the tree, the better seed on top.
            #expect(region.tree.rounds[0].slots.map { $0.top?.seed } == [1, 8, 5, 4, 6, 3, 7, 2])
            #expect(region.tree.rounds[0].slots.map { $0.bottom?.seed } == [16, 9, 12, 13, 11, 14, 10, 15])
            // Every winner is in the game it led to.
            for (index, round) in region.tree.rounds.dropLast().enumerated() {
                for (place, slot) in round.slots.enumerated() {
                    let winner = try #require(slot.winner)
                    let next = region.tree.rounds[index + 1].slots[place / 2]
                    #expect(next.top?.id == winner.id || next.bottom?.id == winner.id)
                    // The winner of the upper game stands on top.
                    #expect((place % 2 == 0 ? next.top : next.bottom)?.id == winner.id)
                }
            }
            #expect(region.tree.champion != nil)
        }
    }

    @Test func theEast() throws {
        let east = try #require(try tournament().regions.first)
        let first = east.tree.rounds[0].slots
        #expect(first[0].top?.abbr == "DUKE")
        #expect(first[0].top?.figure == "71")
        #expect(first[0].bottom?.abbr == "SIE")
        #expect(first[1].winner?.abbr == "TCU")
        #expect(east.tree.rounds[3].slots[0].top?.abbr == "DUKE")
        #expect(east.tree.rounds[3].slots[0].bottom?.abbr == "CONN")
        #expect(east.tree.champion?.abbr == "CONN")
        #expect(east.tree.champion?.figure == "")
    }

    @Test func theFinalFour() throws {
        let tournament = try tournament()
        let rounds = tournament.finalFour.rounds
        #expect(rounds.map(\.title) == ["Final Four", "Championship"])
        #expect(rounds[0].slots.map { $0.winner?.abbr } == ["MICH", "CONN"])
        #expect(rounds[1].slots[0].top?.abbr == "MICH")
        #expect(rounds[1].slots[0].bottom?.abbr == "CONN")
        #expect(rounds[1].slots[0].top?.figure == "69")
        #expect(tournament.champion?.abbr == "MICH")
        // Each team of the Final Four won its region.
        let champions = Set(tournament.regions.compactMap { $0.tree.champion?.id })
        #expect(Set(rounds[0].slots.flatMap { [$0.top?.id, $0.bottom?.id].compactMap { $0 } }) == champions)
    }

    @Test func beforeItIsNamed() {
        let tournament = MarchMadness(games: [])
        #expect(tournament.isEmpty)
        #expect(tournament.champion == nil)
    }
}

/// The WNBA, from ESPN's standings of its 2026 season.
@Suite struct WNBATests {
    @Test func whatIsAsked() {
        #expect(HoopsLibrary.scoreboardURL(league: .wnba).absoluteString == "https://site.api.espn.com/apis/site/v2/sports/basketball/wnba/scoreboard")
        #expect(HoopsLibrary.scoreboardURL(day: "20260601", league: .wnba).absoluteString.hasSuffix("/wnba/scoreboard?dates=20260601"))
        #expect(HoopsLibrary.scoreboardURL(league: .collegeBasketball) == HoopsLibrary.scoreboardURL())
        #expect(HoopsLibrary(league: .wnba).regulation == 4)
        #expect(HoopsLibrary().regulation == 2)
    }

    @Test func theLeagueAsOneTable() throws {
        let standings = WNBAStandings(try fixture("wnba-standings"))
        #expect(standings.season == 2026)
        #expect(standings.conferences.map(\.name) == ["Eastern", "Western"])
        #expect(standings.league.count == 15)
        #expect(standings.league.prefix(8).map(\.team.abbr) == ["MIN", "GS", "LV", "ATL", "WSH", "IND", "DAL", "NY"])
        #expect(standings.league.map(\.seed) == Array(1...15))
        #expect(standings.league[0].record == "33-11")
        #expect(standings.league[0].clincher == "*")
        #expect(standings.conferences[0].teams.first?.team.abbr == "ATL")
    }

    @Test func theTree() throws {
        let standings = WNBAStandings(try fixture("wnba-standings"))
        let ids = Dictionary(standings.league.map { ($0.team.abbr, $0.team) }, uniquingKeysWith: { a, _ in a })
        #expect(WNBABracket.teams(standings).count == 8)
        // Before a game: what the standings give.
        let projected = WNBABracket.tree(standings: standings, games: [:])
        #expect(projected.projected)
        #expect(projected.rounds.map(\.slots.count) == [4, 2, 1])
        #expect(projected.rounds[0].slots.map { "\($0.top?.abbr ?? "")-\($0.bottom?.abbr ?? "")" } == ["MIN-NY", "ATL-WSH", "GS-DAL", "LV-IND"])
        // The eighth seed takes the first: two wins are enough in the first round.
        func game(_ id: String, _ opp: String, won: Bool) -> ClubGame {
            var game = ClubGame()
            game.id = id
            game.opp = ids[opp]!
            game.state = "post"
            (game.us, game.them, game.won) = (won ? "80" : "70", won ? "70" : "80", won)
            return game
        }
        let games = [ids["MIN"]!.id: [game("1", "NY", won: false), game("2", "NY", won: false)],
                     ids["ATL"]!.id: [game("3", "WSH", won: true), game("4", "WSH", won: true), game("5", "NY", won: true)],
                     ids["NY"]!.id: [game("1", "MIN", won: true), game("2", "MIN", won: true), game("5", "ATL", won: false)]]
        let tree = WNBABracket.tree(standings: standings, games: games)
        #expect(!tree.projected)
        #expect(tree.rounds[0].slots[0].winner?.abbr == "NY")
        #expect(tree.rounds[0].slots[0].detail == "NY wins 2-0")
        #expect(tree.rounds[1].slots[0].top?.abbr == "NY")
        #expect(tree.rounds[1].slots[0].bottom?.abbr == "ATL")
        #expect(tree.rounds[1].slots[0].detail == "ATL leads 1-0")
        #expect(tree.champion == nil)
    }
}
