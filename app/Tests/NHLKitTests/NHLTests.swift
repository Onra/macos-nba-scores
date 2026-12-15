import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NHLKit

func fixture(_ name: String) throws -> JSON {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSON(data: Data(contentsOf: url))
}

private func date(_ text: String) -> Date { Game.tipoff(text)! }

@Suite struct NHLScoreboardTests {
    @Test func theDayItIs() throws {
        let board = NHLScoreboard(try fixture("scoreboard-now"))
        #expect(board.day == "20261214")
        // The 2026-27 season, by the year it ends.
        #expect(board.season == 2027)
        #expect(board.seasonType == 2)
        #expect(board.days.count == 193)
        #expect(board.days.first == "20260919")
        #expect(board.days.contains("20261214"))
        #expect(board.games.count == 5)
    }

    @Test func aDayOfGames() throws {
        let board = NHLScoreboard(try fixture("scoreboard-day"))
        #expect(board.day.isEmpty)
        #expect(board.games.count == 13)
        #expect(board.games.allFinal)
        let game = try #require(board.games.first { $0.game.home.team.abbr == "BOS" })
        #expect(game.game.away.team.abbr == "NJ")
        #expect(game.game.away.score == 5)
        #expect(game.game.home.score == 3)
        #expect(game.win?.name == "C. Hellebuyck")
        #expect(game.win?.line == "17 SV, .850")
        #expect(!game.extraTime)
        #expect(board.games.filter(\.extraTime).count == 6)
        #expect(board.games.filter(\.shootout).count == 2)
    }
}

@Suite struct NHLBoxTests {
    @Test func aFinishedGame() throws {
        let box = NHLBox(try fixture("summary-final"))
        #expect(box.id == "401892909")
        #expect(box.state == .post)
        #expect(box.season == 2027)
        #expect(box.away.team.abbr == "NJ")
        #expect(box.home.team.abbr == "BOS")
        #expect(box.away.score == 5)
        #expect(box.periods == ["1st", "2nd", "3rd"])
        #expect(box.home.lines == ["1", "1", "1"])
        #expect(box.venue == "TD Garden")
        #expect(box.city == "Boston, MA")
        #expect(box.attendance == 17850)
        #expect(box.win?.name == "C. Hellebuyck")
    }

    @Test func theGoals() throws {
        let box = NHLBox(try fixture("summary-final"))
        #expect(box.goals.count == 8)
        let first = try #require(box.goals.first)
        #expect(first.scorer == "Marc McLaughlin")
        #expect(first.assists == ["L. Hameenaho", "B. Steeves"])
        #expect(first.when == "1st 2:56")
        #expect(first.teamID == box.away.team.id)
        #expect(first.awayScore == 1)
        #expect(box.goals.last.map { [$0.awayScore, $0.homeScore] } == [5, 3])
    }

    @Test func theFiguresOfTheTeams() throws {
        let box = NHLBox(try fixture("summary-final"))
        #expect(box.stats.first == NHLTeamStat(label: "Shots", away: "24", home: box.stats[0].home))
        #expect(box.stats.first { $0.label == "Power play" }?.away == "1/5")
        #expect(box.stats.map(\.label).contains("Hits"))
    }

    @Test func skatersAndGoalies() throws {
        let box = NHLBox(try fixture("summary-final"))
        let devils = box.teams[0]
        #expect(devils.forwards.labels == ["G", "A", "+/-", "S", "HT", "BS", "PIM", "TOI"])
        let first = try #require(devils.forwards.lines.first)
        #expect(first.name == "J. Boqvist" || first.name == "Jesper Boqvist")
        #expect(first.pos == "C")
        #expect(first.values == ["0", "0", "-1", "2", "3", "0", "0", "10:06"])
        #expect(!devils.defense.isEmpty)
        #expect(devils.goalies.labels == ["SA", "GA", "SV", "SV%", "TOI"])
        #expect(devils.goalies.lines.first?.values == ["20", "3", "17", ".850", "60:00"])
    }

    @Test func thePeriodsOfALongGame() {
        #expect((1...5).map { NHLBox.periodName($0) } == ["1st", "2nd", "3rd", "OT", "2OT"])
        #expect(NHLBox.periodName(5, shootout: true) == "SO")
    }
}

@Suite struct NHLStandingsTests {
    @Test func conferencesAndDivisions() throws {
        let standings = NHLStandings(try fixture("standings"))
        #expect(standings.season == 2027)
        #expect(standings.conferences.map(\.name) == ["Eastern", "Western"])
        #expect(standings.conferences[0].divisions.map(\.name) == ["Atlantic", "Metropolitan"])
        #expect(standings.conferences.allSatisfy { $0.divisions.allSatisfy { $0.teams.count == 8 } })
    }

    @Test func aTeamsLine() throws {
        let standings = NHLStandings(try fixture("standings"))
        let place = try #require(standings.place(team: standings.conferences[0].divisions[0].teams[0].team.id))
        #expect(place.line.team.abbr == "OTT")
        #expect(place.division == "Atlantic")
        #expect(place.rank == 1)
        #expect(place.line.record == "22-9-5")
        #expect(place.line.points == 49)
        #expect(place.line.games == 36)
        #expect(place.line.lastTen == "6-2-2")
        #expect(place.line.diff == 19)
    }

    @Test func theWildCards() throws {
        let east = try #require(NHLStandings(try fixture("standings")).conferences.first)
        #expect(east.divisions[0].top.map(\.team.abbr) == ["OTT", "FLA", "TB"])
        // Tampa Bay and Montreal have 40 points: Tampa Bay's regulation wins put it third.
        #expect(east.wildCard.prefix(4).map(\.team.abbr) == ["MTL", "BOS", "NYI", "BUF"])
        // Carolina has the better record of the two division leaders.
        #expect(east.seeded.map(\.name) == ["Metropolitan", "Atlantic"])
    }
}

@Suite struct NHLBracketTests {
    private func games(_ standings: NHLStandings) throws -> [String: [ClubGame]] {
        let schedules = try fixture("playoff-schedules-2026")
        var games: [String: [ClubGame]] = [:]
        for id in NHLBracket.teams(standings) { games[id] = ClubPage.games(schedules[id], team: id) }
        return games
    }

    private func names(_ slot: PlayoffSlot) -> String { "\(slot.top?.abbr ?? "TBD")-\(slot.bottom?.abbr ?? "TBD")" }

    @Test func thePlayoffsOf2026() throws {
        let standings = NHLStandings(try fixture("standings-2026"))
        #expect(NHLBracket.teams(standings).count == 16)
        let tree = NHLBracket.tree(standings: standings, games: try games(standings))
        #expect(!tree.projected)
        #expect(tree.rounds.map(\.title) == ["First Round", "Second Round", "Conf. Finals", "Stanley Cup"])
        // Each division's winner and its wild card, then its second and its third.
        #expect(tree.rounds[0].slots.map(names) == ["CAR-OTT", "PIT-PHI", "BUF-BOS", "TB-MTL", "COL-LA", "DAL-MIN", "VGK-UTA", "EDM-ANA"])
        #expect(tree.rounds[0].slots.map(\.detail) == ["CAR wins 4-0", "PHI wins 4-2", "BUF wins 4-2", "MTL wins 4-3",
                                                      "COL wins 4-0", "MIN wins 4-2", "VGK wins 4-2", "ANA wins 4-2"])
        #expect(tree.rounds[1].slots.map(names) == ["CAR-PHI", "BUF-MTL", "COL-MIN", "VGK-ANA"])
        #expect(tree.rounds[1].slots.map(\.detail) == ["CAR wins 4-0", "MTL wins 4-3", "COL wins 4-1", "VGK wins 4-2"])
        #expect(tree.rounds[2].slots.map(names) == ["CAR-MTL", "COL-VGK"])
        #expect(tree.rounds[2].slots.map(\.detail) == ["CAR wins 4-1", "VGK wins 4-0"])
        let final = try #require(tree.rounds[3].slots.first)
        #expect(names(final) == "CAR-VGK")
        #expect(final.detail == "CAR wins 4-2")
        #expect(tree.champion?.abbr == "CAR")
    }

    @Test func beforeThePlayoffsTheStandingsGiveTheFirstRound() throws {
        let tree = NHLBracket.tree(standings: NHLStandings(try fixture("standings")), games: [:])
        #expect(tree.projected)
        #expect(tree.champion == nil)
        // In the East: Carolina, the better leader, takes the second wild card; Ottawa the first.
        #expect(tree.rounds[0].slots.prefix(4).map(names) == ["CAR-BOS", "NJ-NYR", "OTT-MTL", "FLA-TB"])
        #expect(tree.rounds[0].slots.allSatisfy { $0.projected })
        #expect(tree.rounds[1].slots.allSatisfy { $0.top == nil && $0.bottom == nil })
    }
}

@Suite struct NHLOtherTests {
    @Test func theBestScorers() throws {
        let leaders = NHLLeaderStat.points.parse(try fixture("leaders-points"))
        #expect(leaders.first?.name == "Connor McDavid")
        #expect(leaders.first?.value == "75")
        #expect(leaders.first?.team == "EDM")
        #expect(NHLLeaderStat.goals.parse(try fixture("leaders-points")).first?.value == "22")
        #expect(NHLLeaderStat.points.url().absoluteString.hasSuffix("sort=offensive.points%3Adesc"))
        #expect(NHLLeaderStat.wins.url(season: 2026).absoluteString.hasSuffix("sort=general.wins%3Adesc&season=2026&seasontype=2"))
    }

    @Test func theGamesOwnVideo() {
        let videos = [Video(id: "aaaaaaaaaaa", title: "Red Wings vs. Devils | NHL Highlights | Dec 9, 2026"),
                      Video(id: "bbbbbbbbbbb", title: "Devils vs. Bruins | NHL Highlights | Dec 12, 2026"),
                      Video(id: "ccccccccccc", title: "One Hughes Goal Wasn't Enough!")]
        let day = date("2026-12-12T18:00Z")
        #expect(NHLHighlights.query(away: "Devils", home: "Bruins", date: day) == "Devils vs. Bruins NHL Highlights Dec 12, 2026")
        #expect(NHLHighlights.pick(videos, away: "Devils", home: "Bruins", date: day)?.id == "bbbbbbbbbbb")
        #expect(NHLHighlights.pick(videos, away: "Devils", home: "Bruins", date: date("2026-12-13T18:00Z")) == nil)
        // A night game in the West is still the East Coast's day.
        #expect(NHLHighlights.query(away: "A", home: "B", date: date("2026-12-13T03:00Z")).hasSuffix("Dec 12, 2026"))
    }

    @Test func whatStoodOutInADay() throws {
        let board = NHLScoreboard(try fixture("scoreboard-day"))
        let box = NHLBox(try fixture("summary-final"))
        let recap = NHLDayRecap(games: board.games, boxes: [box.id: box])
        #expect(recap.games.count == 13)
        #expect(recap.counted == 1)
        #expect(recap.extraTime.count == 6)
        #expect(recap.close.allSatisfy { NightRecap.margin($0.game) == 1 && !$0.extraTime })
        #expect((recap.blowout.flatMap { NightRecap.margin($0.game) } ?? 0) >= 4)
        // The skaters of the one game read: two points at least, the most points first.
        #expect(!recap.scorers.isEmpty)
        #expect(recap.scorers.allSatisfy { $0.value >= 200 })
        #expect(recap.scorers.first?.line.contains("G") == true || recap.scorers.first?.line.contains("A") == true)
        #expect(recap.goalies.first?.line.contains("SV") == true)
        #expect(NHLDayRecap.day(today: "20261213", games: [], gameDays: board.days.isEmpty ? ["20261212"] : ["20261212"]) == "20261212")
    }
}
