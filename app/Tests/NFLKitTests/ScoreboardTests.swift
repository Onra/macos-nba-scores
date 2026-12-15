import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

func fixture(_ name: String) throws -> JSON {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSON(data: Data(contentsOf: url))
}

private func date(_ text: String) -> Date { Game.tipoff(text)! }

@Suite struct WeekTests {
    @Test func calendarListsTheWeeksOfTheSeason() throws {
        let weeks = NFLWeek.calendar(try fixture("scoreboard-week14"))
        // 4 weeks of preseason, 18 of regular season, 4 rounds of playoffs.
        #expect(weeks.count == 26)
        #expect(weeks.filter { $0.type == 2 }.map(\.number) == Array(1...18))
        #expect(weeks.first?.label == "Hall of Fame Weekend")
        #expect(weeks.last?.label == "Super Bowl")
        #expect(weeks.allSatisfy { $0.season == 2026 })
        #expect(Set(weeks.map(\.id)).count == 26)
    }

    @Test func shortNames() throws {
        let weeks = NFLWeek.calendar(try fixture("scoreboard-week14"))
        #expect(weeks.prefix(4).map(\.short) == ["HOF", "P1", "P2", "P3"])
        #expect(weeks.suffix(4).map(\.short) == ["WC", "DIV", "CONF", "SB"])
        #expect(weeks.first { $0.id == "2026-2-15" }?.short == "15")
        #expect(weeks.prefix(2).map(\.title) == ["Hall of Fame", "Preseason 1"])
        #expect(weeks.suffix(4).map(\.title) == ["Wild Card", "Divisional", "Championships", "Super Bowl"])
        #expect(weeks.first { $0.id == "2026-2-15" }?.title == "Week 15")
    }

    @Test func theWeekBeingPlayed() throws {
        let weeks = NFLWeek.calendar(try fixture("scoreboard-week14"))
        #expect(weeks.current(at: date("2026-12-20T18:00Z"))?.id == "2026-2-15")
        // Before the season, its first week; after it, its last.
        #expect(weeks.current(at: date("2026-06-01T12:00Z"))?.label == "Hall of Fame Weekend")
        #expect(weeks.current(at: date("2027-05-01T12:00Z"))?.label == "Super Bowl")
    }

    @Test func theSundayOfAWeek() throws {
        let weeks = NFLWeek.calendar(try fixture("scoreboard-week14"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = NFLWeek.eastern
        func sunday(_ id: String) -> DateComponents {
            calendar.dateComponents([.month, .day, .weekday], from: weeks.first { $0.id == id }!.sunday)
        }
        #expect(sunday("2026-2-1") == DateComponents(month: 9, day: 13, weekday: 1))
        #expect(sunday("2026-2-15") == DateComponents(month: 12, day: 20, weekday: 1))
        // The Super Bowl's week is longer: its Sunday is still its last.
        #expect(sunday("2026-3-4") == DateComponents(month: 2, day: 14, weekday: 1))
    }
}

@Suite struct NFLScoreboardTests {
    @Test func aFinishedWeek() throws {
        let board = NFLScoreboard(try fixture("scoreboard-week14"))
        #expect(board.weekID == "2026-2-14")
        #expect(board.games.count == 15)
        #expect(board.games.allFinal)
        #expect(board.byes.map(\.abbr) == ["DAL", "ARI"])
        let first = try #require(board.games.first)
        #expect(first.game.away.team.abbr == "MIN")
        #expect(first.game.home.team.abbr == "NE")
        #expect(first.game.away.score == 10)
        #expect(first.game.home.score == 9)
        #expect(first.game.away.record == "10-3")
        #expect(first.game.lost(first.game.home))
        #expect(first.game.network == "Prime Video")
        #expect(first.week == 14)
        #expect(first.headline == "Patriots' offense sputters in 10-9 loss to Vikings")
    }

    @Test func theNightsTheLeagueWatches() throws {
        let board = NFLScoreboard(try fixture("scoreboard-week14"))
        let nights = board.games.compactMap { game in game.primeTime.map { "\(game.game.away.team.abbr) \($0)" } }
        #expect(nights == ["MIN Thursday Night Football", "BUF Sunday Night Football", "PIT Monday Night Football"])
    }

    @Test func gamesByDay() throws {
        let board = NFLScoreboard(try fixture("scoreboard-week14"))
        let days = board.games.byDay(in: NFLWeek.eastern)
        // Thursday, Sunday, Monday.
        #expect(days.map(\.games.count) == [1, 13, 1])
        // By the clock of Paris the Sunday night game is a Monday game.
        #expect(board.games.byDay(in: TimeZone(identifier: "Europe/Paris")!).map(\.games.count) == [1, 12, 1, 1])
    }

    @Test func aWeekToCome() throws {
        let board = NFLScoreboard(try fixture("scoreboard-week15"))
        let game = try #require(board.games.first)
        #expect(game.game.state == .pre)
        #expect(game.game.odds == "SF -11.5")
        #expect(game.weather == "Mostly clear")
        #expect(game.temperature == 67)
        #expect(game.situation == nil)
    }

    @Test func aGameBeingPlayed() throws {
        let text = """
        {"id":"1","date":"2026-12-20T18:00Z","season":{"year":2026,"type":2},"week":{"number":15},
         "status":{"type":{"state":"in","name":"STATUS_IN_PROGRESS","shortDetail":"4:12 - 3rd"}},
         "competitions":[{"competitors":[
           {"homeAway":"home","team":{"id":"12","abbreviation":"KC"},"score":"17"},
           {"homeAway":"away","team":{"id":"17","abbreviation":"NE"},"score":"13"}],
          "situation":{"possession":"17","downDistanceText":"2nd & 7 at KC 34","isRedZone":false,
                       "lastPlay":{"text":"D.Maye pass short right"},"homeTimeouts":3,"awayTimeouts":2}}]}
        """
        let game = NFLGame(try JSON(data: Data(text.utf8)))
        #expect(game.game.state == .live)
        #expect(game.situation?.possession == "17")
        #expect(game.situation?.downDistance == "2nd & 7 at KC 34")
        #expect(game.situation?.awayTimeouts == 2)
        #expect(game.primeTime == nil)
    }
}

@Suite struct NFLStandingsTests {
    @Test func conferencesAndDivisions() throws {
        let standings = NFLStandings(try fixture("standings"))
        #expect(standings.conferences.map(\.name) == ["AFC", "NFC"])
        #expect(standings.conferences[0].divisions.map(\.name) == ["AFC East", "AFC North", "AFC South", "AFC West"])
        #expect(standings.conferences.allSatisfy { $0.divisions.allSatisfy { $0.teams.count == 4 } })
        #expect(standings.conferences[0].divisions[0].short == "East")
    }

    @Test func aTeamsLine() throws {
        let standings = NFLStandings(try fixture("standings"))
        let dolphins = try #require(standings.line(team: "15"))
        #expect(dolphins.record == "1-12")
        #expect(dolphins.pct == ".077")
        #expect(dolphins.diff == -141)
        #expect(dolphins.streak == "L7")
        #expect(dolphins.division == "1-3")
        #expect(dolphins.clincher == "e")
        #expect(dolphins.seed == 16)
        #expect(dolphins.team.logo != nil)
    }

    @Test func seedsRunFromOneToSixteen() throws {
        let standings = NFLStandings(try fixture("standings"))
        for conference in standings.conferences {
            #expect(conference.seeds.map(\.seed) == Array(1...16))
            // The first four seeds lead their divisions.
            let leaders = Set(conference.divisions.compactMap { $0.teams.first?.team.id })
            #expect(Set(conference.seeds.prefix(4).map(\.team.id)) == leaders)
        }
    }

    @Test func divisionGamesAreMarked() throws {
        let divisions = NFLStandings(try fixture("standings")).divisions
        #expect(divisions.count == 32)
        #expect(divisions["16"] == "NFC North")
        let board = NFLScoreboard(try fixture("scoreboard-week15"))
        let marked = board.games.filter { Kickoff.reasons($0, divisions: divisions).contains("Division") }
            .map { "\($0.game.away.team.abbr)@\($0.game.home.team.abbr)" }
        #expect(marked == ["IND@TEN"])
    }
}
