import Foundation
import LeagueKit
import NBAKit
import Testing
@testable import MLBKit

private func date(_ text: String) -> Date { Game.tipoff(text)! }

@Suite struct MLBLeadersTests {
    @Test func theBestPitchersGiveUpTheFewestRuns() throws {
        let leaders = MLBLeaderStat.era.parse(try fixture("leaders-era"))
        #expect(leaders.count == 5)
        #expect(leaders.first?.name == "Jacob Misiorowski")
        #expect(leaders.first?.value == "1.80")
        #expect(leaders.first?.team == "MIL")
        #expect(leaders.first?.rank == 1)
        // Another figure of the same table.
        #expect(MLBLeaderStat.wins.parse(try fixture("leaders-era")).first?.value == "16")
    }

    @Test func whereTheFiguresAre() {
        let era = MLBLeaderStat.era.url(season: 2026).absoluteString
        #expect(era.contains("category=pitching&sort=pitching.ERA%3Aasc&season=2026&seasontype=2"))
        #expect(MLBLeaderStat.homeRuns.url(season: 2026).absoluteString.contains("category=batting&sort=batting.homeRuns%3Adesc"))
        #expect(MLBLeaderStat.saves.url(season: 2026).absoluteString.contains("isqualified=false"))
    }
}

@Suite struct MLBHighlightsTests {
    private let videos = [
        Video(id: "aaaaaaaaaaa", title: "Top 5 MLB Plays RANKED from 9/15/26!"),
        Video(id: "bbbbbbbbbbb", title: "ATHLETICS vs. RAYS: Official Full Game Highlights (September 14) | 2026 MLB Season"),
        Video(id: "ccccccccccc", title: "ATHLETICS vs. RAYS: Official Full Game Highlights (September 15) | 2026 MLB Season"),
        Video(id: "ddddddddddd", title: "MARLINS vs. D-BACKS: Official Full Game Highlights (September 15) | 2026 MLB Season"),
    ]

    @Test func whatIsAskedOfYouTube() {
        #expect(MLBHighlights.query(away: "Athletics", home: "Rays", date: date("2026-09-15T22:40Z"), season: 2026)
            == "Athletics vs. Rays Official Full Game Highlights (September 15) 2026 MLB Season")
        // A night game on the West Coast is still the East Coast's day.
        #expect(MLBHighlights.query(away: "Marlins", home: "Diamondbacks", date: date("2026-09-16T01:40Z"), season: 2026)
            == "Marlins vs. D-backs Official Full Game Highlights (September 15) 2026 MLB Season")
    }

    @Test func theGamesOwnVideo() {
        // Two teams play each other days in a row: the day tells the games apart.
        #expect(MLBHighlights.pick(videos, away: "Athletics", home: "Rays", date: date("2026-09-15T22:40Z"), season: 2026)?.id == "ccccccccccc")
        #expect(MLBHighlights.pick(videos, away: "Athletics", home: "Rays", date: date("2026-09-14T22:40Z"), season: 2026)?.id == "bbbbbbbbbbb")
        #expect(MLBHighlights.pick(videos, away: "Marlins", home: "Diamondbacks", date: date("2026-09-16T01:40Z"), season: 2026)?.id == "ddddddddddd")
        #expect(MLBHighlights.pick(videos, away: "Athletics", home: "Rays", date: date("2026-09-16T22:40Z"), season: 2026) == nil)
        #expect(MLBHighlights.pick(videos, away: "Athletics", home: "Rays", date: date("2025-09-15T22:40Z"), season: 2025) == nil)
    }
}

@Suite struct MLBDayRecapTests {
    private func recap() throws -> MLBDayRecap {
        let board = MLBScoreboard(try fixture("scoreboard-day"))
        let box = MLBBox(try fixture("summary-final"))
        return MLBDayRecap(games: board.games, boxes: [box.id: box])
    }

    @Test func theGamesThatAreOver() throws {
        let recap = try recap()
        #expect(recap.games.count == 15)
        #expect(recap.counted == 1)
    }

    @Test func theBattersAndTheStarts() throws {
        let recap = try recap()
        // Caminero's home run ended the game.
        let homer = try #require(recap.homers.first { $0.team.abbr == "TB" })
        #expect(homer.won)
        #expect(homer.line.hasPrefix("HR · "))
        #expect(homer.line.contains("RBI"))
        // The Athletics' starter: 6.2 innings, 4 hits, no earned run, 8 strikeouts.
        let start = try #require(recap.pitchers.first { $0.name == "J. Perkins" })
        #expect(start.line == "6.2 IP · 4 H · 0 ER · 8 K")
        #expect(!start.won)
        #expect(start.value == Double(MLBDayRecap.gameScore(outs: 20, hits: 4, runs: 1, earned: 0, walks: 1, strikeouts: 8)))
    }

    @Test func theCloseGamesTheShutoutsAndTheWidestWin() throws {
        let recap = try recap()
        #expect(recap.close.allSatisfy { NightRecap.margin($0.game) == 1 || $0.extras })
        #expect(recap.close.contains { $0.game.home.team.abbr == "TB" })
        #expect(recap.close.filter(\.extras).count == 2)
        // The Dodgers won 4-0 in Cincinnati.
        #expect(recap.shutouts.contains { $0.game.home.team.abbr == "CIN" })
        #expect((recap.blowout.flatMap { NightRecap.margin($0.game) } ?? 0) >= 8)
    }

    @Test func inningsAndGameScore() {
        #expect(MLBDayRecap.outs("6.2") == 20)
        #expect(MLBDayRecap.outs("9.0") == 27)
        #expect(MLBDayRecap.outs("0.1") == 1)
        // A perfect game with ten strikeouts: 50 + 27 + 10 + 10.
        #expect(MLBDayRecap.gameScore(outs: 27, hits: 0, runs: 0, earned: 0, walks: 0, strikeouts: 10) == 97)
    }

    @Test func whichDayToTellOf() throws {
        let board = MLBScoreboard(try fixture("scoreboard-day"))
        let days = board.gameDays.sorted()
        #expect(MLBDayRecap.day(today: "20260915", games: board.games, gameDays: days) == "20260915")
        #expect(MLBDayRecap.day(today: "20260916", games: [], gameDays: days) == "20260915")
        // In winter: the last day of the season that ended.
        #expect(MLBDayRecap.day(today: "20270219", games: [], gameDays: days) == days.last)
    }
}
