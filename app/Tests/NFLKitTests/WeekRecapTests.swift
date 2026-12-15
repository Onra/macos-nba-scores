import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

@Suite struct WeekRecapTests {
    private func recap() throws -> WeekRecap {
        let board = NFLScoreboard(try fixture("scoreboard-week14"))
        let box = NFLBox(try fixture("summary-final"))
        return WeekRecap(games: board.games, boxes: [box.id: box])
    }

    @Test func theGamesThatAreOver() throws {
        let recap = try recap()
        #expect(recap.games.count == 15)
        // One summary only was had: the lists are made of what is there.
        #expect(recap.counted == 1)
    }

    @Test func theBestByYards() throws {
        let recap = try recap()
        let passer = try #require(recap.passers.first)
        #expect(passer.name == "Kirk Cousins")
        #expect(passer.team.abbr == "MIN")
        #expect(passer.won)
        #expect(passer.value == 266)
        #expect(passer.line == "24/38 · 266 YDS · 0 TD · 2 INT")
        #expect(recap.passers.count == 2)
        #expect(recap.passers[1].name == "Tommy DeVito")
        #expect(!recap.passers[1].won)
        #expect(recap.receivers.first?.name == "Justin Jefferson")
        #expect(recap.receivers.first?.line == "7 REC · 83 YDS")
        #expect(recap.rushers.count == 3)
        #expect(recap.rushers.contains { $0.line == "12 CAR · 38 YDS · 1 TD" })
    }

    @Test func theFeats() throws {
        let recap = try recap()
        // Nobody scored twice in a 10-9 game.
        #expect(recap.scorer == nil)
        #expect((recap.tackler?.value ?? 0) >= 8)
        #expect(recap.tackler?.line.hasSuffix("TKL") == true || recap.tackler?.line.contains("TKL ·") == true)
        // Two field goals of 57 and 60 yards: the longer one.
        #expect(recap.kicker?.value == 60)
        #expect(recap.kicker?.line.hasPrefix("60-yard field goal") == true)
    }

    @Test func theCloseGamesAndTheWidestWin() throws {
        let recap = try recap()
        #expect(recap.close.first.flatMap(WeekRecap.margin) == 1)
        #expect(recap.close.allSatisfy { (WeekRecap.margin($0) ?? 99) <= 3 || NightRecap.overtime($0.game) })
        #expect(recap.close.contains { $0.game.detail == "Final/OT" })
        let blowout = try #require(recap.blowout)
        #expect((WeekRecap.margin(blowout) ?? 0) >= 17)
        #expect(recap.games.allSatisfy { (WeekRecap.margin($0) ?? 0) <= (WeekRecap.margin(blowout) ?? 0) })
    }

    @Test func whichWeekToTellOf() throws {
        let board = NFLScoreboard(try fixture("scoreboard-week14"))
        let next = NFLScoreboard(try fixture("scoreboard-week15"))
        #expect(WeekRecap.week(current: "2026-2-14", games: board.games, weeks: board.weeks) == "2026-2-14")
        // Nothing of week 15 is played yet: the week before.
        #expect(WeekRecap.week(current: "2026-2-15", games: next.games, weeks: board.weeks) == "2026-2-14")
        #expect(WeekRecap.week(current: board.weeks[0].id, games: [], weeks: board.weeks) == nil)
    }
}
