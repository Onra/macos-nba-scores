import Foundation
import NBAKit
import Testing
@testable import MLBKit

@Suite struct MLBScoreboardTests {
    @Test func aDayOfTheSeason() throws {
        let board = MLBScoreboard(try fixture("scoreboard-day"))
        #expect(board.day.isEmpty)
        #expect(board.season == 2026)
        #expect(board.games.count == 15)
        let game = try #require(board.games.first { $0.game.home.team.abbr == "TB" })
        #expect(game.game.away.team.abbr == "ATH")
        #expect(game.game.away.score == 1)
        #expect(game.game.home.score == 2)
        #expect(game.game.home.record == "91-59")
        #expect(game.homeHits == 6)
        #expect(game.homeErrors == 0)
        #expect(game.season == 2026)
        #expect(!game.extras)
        #expect(board.games.filter(\.extras).count == 2)
    }

    @Test func thePitchersOfAGame() throws {
        let board = MLBScoreboard(try fixture("scoreboard-day"))
        let game = try #require(board.games.first { $0.game.home.team.abbr == "TB" })
        #expect(game.win?.name == "B. Baker")
        #expect(game.win?.line == "3-2, 1.52")
        #expect(game.loss?.name == "E. Alvarado")
        #expect(game.save == nil)
        #expect(game.homeStarter?.name == "G. Jax")
        #expect(game.homeStarter?.line == "8-10, 3.53")
        #expect(game.diamond == nil)
    }

    @Test func theCalendarListsTheDaysWithoutAGame() throws {
        let board = MLBScoreboard(try fixture("scoreboard-day"))
        #expect(board.first == "20260219")
        #expect(board.last == "20261111")
        #expect(board.off.count == 24)
        #expect(board.days.first == "20260219")
        #expect(board.days.last == "20261111")
        // The day before and the day after the All-Star Game.
        #expect(!board.gameDays.contains("20260713"))
        #expect(board.gameDays.contains("20260915"))
        #expect(board.gameDays.count == board.days.count - 24)
    }

    @Test func inWinterTheDayIsTheFirstOfSpringTraining() throws {
        let board = MLBScoreboard(try fixture("scoreboard-winter"))
        #expect(board.day == "20270219")
        #expect(board.season == 2027)
        #expect(board.first == "20270218")
        #expect(board.games.first?.game.state == .pre)
    }

    @Test func aGameOfTheWorldSeries() throws {
        let board = MLBScoreboard(try fixture("scoreboard-world-series"))
        let game = try #require(board.games.first)
        #expect(game.round == "World Series - Game 5")
        #expect(game.game.note == "MIL wins series 4-1")
        #expect(game.game.seasonType == 3)
    }
}

@Suite struct MLBStandingsTests {
    @Test func leaguesAndDivisions() throws {
        let standings = MLBStandings(try fixture("standings"))
        #expect(standings.season == 2026)
        #expect(standings.leagues.map(\.name) == ["AL", "NL"])
        #expect(standings.leagues[0].divisions.map(\.name) == ["AL East", "AL Central", "AL West"])
        #expect(standings.leagues.allSatisfy { $0.divisions.allSatisfy { $0.teams.count == 5 } })
        // ESPN's order is not the standings': the best record comes first.
        #expect(standings.leagues[0].divisions[0].teams.map(\.team.abbr) == ["TB", "NYY", "BOS", "BAL", "TOR"])
    }

    @Test func aTeamsLine() throws {
        let standings = MLBStandings(try fixture("standings"))
        let place = try #require(standings.place(team: "10"))
        #expect(place.line.team.abbr == "NYY")
        #expect(place.division == "AL East")
        #expect(place.rank == 2)
        #expect(place.line.record == "93-68")
        #expect(place.line.pct == ".578")
        #expect(place.line.gamesBehind == "4.5")
        #expect(place.line.diff == 138)
        #expect(place.line.lastTen == "5-5")
        #expect(place.line.seed == 4)
    }

    @Test func theRaceForTheWildCards() throws {
        let league = try #require(MLBStandings(try fixture("standings")).leagues.first)
        #expect(league.leaders.map(\.team.abbr) == ["TB", "CLE", "HOU"])
        let race = league.wildCard
        #expect(race.count == 12)
        #expect(race.prefix(4).map(\.standing.team.abbr) == ["NYY", "BOS", "CHW", "TEX"])
        // The Yankees are 9.5 games clear of the last wild card, the White Sox hold it, Texas is 4 behind.
        #expect(race.prefix(4).map(\.behind) == ["+9.5", "+3", "-", "4"])
    }
}

@Suite struct MLBBoxTests {
    @Test func aFinishedGame() throws {
        let box = MLBBox(try fixture("summary-final"))
        #expect(box.id == "401816943")
        #expect(box.state == .post)
        #expect(box.season == 2026)
        #expect(box.away.team.abbr == "ATH")
        #expect(box.home.team.abbr == "TB")
        #expect(box.innings == ["1", "2", "3", "4", "5", "6", "7", "8", "9"])
        #expect(box.home.lines == ["0", "1", "0", "0", "0", "0", "0", "0", "1"])
        #expect(box.teams[1].hits == 6)
        #expect(box.teams[0].errors == 0)
        #expect(box.venue == "Tropicana Field")
        #expect(box.attendance == 16102)
        #expect(box.umpire == "Alex MacKay")
        #expect(box.note == "TB wins series 3-0")
        #expect(box.win?.name == "B. Baker")
        #expect(box.win?.line == "3-2")
        #expect(box.loss?.name == "E. Alvarado")
        #expect(box.article?.title.hasPrefix("Junior Caminero's 2nd walk-off homer") == true)
    }

    @Test func battersAndPitchers() throws {
        let box = MLBBox(try fixture("summary-final"))
        let athletics = box.teams[0]
        #expect(athletics.batting.labels == ["AB", "R", "H", "RBI", "HR", "BB", "K", "AVG", "OBP", "SLG"])
        let first = try #require(athletics.batting.lines.first)
        #expect(first.name == "H. Bolte")
        #expect(first.pos == "CF")
        #expect(first.starter)
        #expect(first.values == ["4", "1", "1", "0", "0", "0", "3", ".275", ".358", ".396"])
        // A pinch hitter is not a starter.
        #expect(athletics.batting.lines.first { $0.name == "T. White" }?.starter == false)
        #expect(athletics.batting.totals.prefix(3) == ["31", "1", "4"])
        #expect(athletics.pitching.labels == ["IP", "H", "R", "ER", "BB", "K", "HR", "PC-ST", "ERA"])
        #expect(athletics.pitching.lines.first?.name == "J. Perkins")
        #expect(athletics.pitching.lines.first?.values.prefix(6) == ["6.2", "4", "1", "0", "1", "8"])
        #expect(athletics.notes.first == BoxNote(label: "2B", text: "Williams (18, Jax)"))
        #expect(athletics.notes.contains { $0.label == "DP" })
    }

    @Test func howTheRunsCame() throws {
        let box = MLBBox(try fixture("summary-final"))
        #expect(box.scoring.count == 5)
        let first = try #require(box.scoring.first)
        #expect(first.when == "Bot 2nd")
        #expect(first.text == "Simpson scored on a passed ball by Heim.")
        #expect(first.homeScore == 1)
        #expect(box.scoring.last?.when == "Bot 9th")
        #expect(box.scoring.last.map { [$0.awayScore, $0.homeScore] } == [1, 2])
    }

    @Test func theChancesPlayAfterPlay() throws {
        let box = MLBBox(try fixture("summary-final"))
        #expect(box.winProbability.count == 61)
        #expect(box.inningStarts.count == 8)
        #expect(box.winProbability.first?.clock == "Top")
        #expect(box.winProbability.last?.period == 9)
        #expect((box.winProbability.last?.home ?? 0) > 0.95)
    }

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21].map(MLBBox.ordinal) == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st"])
    }
}
