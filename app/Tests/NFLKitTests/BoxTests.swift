import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

@Suite struct NFLBoxTests {
    @Test func aFinishedGame() throws {
        let box = NFLBox(try fixture("summary-final"))
        #expect(box.id == "401873109")
        #expect(box.state == .post)
        #expect(box.week == 14)
        #expect(box.away.team.abbr == "MIN")
        #expect(box.home.team.abbr == "NE")
        #expect(box.away.score == 10)
        #expect(box.home.score == 9)
        #expect(box.periods == ["1", "2", "3", "4"])
        #expect(box.home.lines == ["0", "3", "0", "6"])
        #expect(box.venue == "Gillette Stadium")
        #expect(box.city == "Foxborough, MA")
        #expect(box.attendance == 64628)
        #expect(box.referee == "Bill Vinovich")
        #expect(box.network == "Prime Video")
        #expect(box.preview == nil)
        #expect(box.article?.title == "Patriots' offense sputters in 10-9 loss to Vikings")
    }

    @Test func howThePointsCame() throws {
        let box = NFLBox(try fixture("summary-final"))
        #expect(box.scoring.count == 5)
        let first = try #require(box.scoring.first)
        #expect(first.abbr == "NE")
        #expect(first.kind == "FG")
        #expect(first.period == 2)
        #expect(first.clock == "2:41")
        #expect(first.homeScore == 3)
        #expect(box.scoring[1].text == "Jordan Mason 3 Yd Rush (Will Reichard Kick)")
        #expect(box.scoring.last.map { [$0.awayScore, $0.homeScore] } == [10, 9])
    }

    @Test func theFiguresOfTheTeams() throws {
        let box = NFLBox(try fixture("summary-final"))
        #expect(box.teamStats.first == TeamStatLine(name: "totalYards", label: "Total yards", away: "323", home: box.teamStats[0].home))
        #expect(box.teamStats.map(\.name).contains("possessionTime"))
        #expect(box.teamStats.first { $0.name == "turnovers" }?.away == "3")
        #expect(box.teamStats.first { $0.name == "thirdDownEff" }?.away == "3-13")
    }

    @Test func theTablesOfThePlayers() throws {
        let box = NFLBox(try fixture("summary-final"))
        let vikings = box.players[0]
        #expect(vikings.map(\.title).prefix(5) == ["Passing", "Rushing", "Receiving", "Fumbles", "Defense"])
        #expect(vikings.map(\.title).contains("Kick returns"))
        let passing = try #require(vikings.first)
        #expect(passing.labels == ["C/ATT", "YDS", "AVG", "TD", "INT", "SACKS", "QBR", "RTG"])
        #expect(passing.players.first?.name == "Kirk Cousins")
        #expect(passing.players.first?.values.prefix(2) == ["24/38", "266"])
        #expect(box.players[1].first?.players.first?.name == "Tommy DeVito")
    }

    @Test func theDrives() throws {
        let box = NFLBox(try fixture("summary-final"))
        #expect(box.drives.count == 26)
        #expect(box.current == nil)
        let first = try #require(box.drives.first)
        #expect(first.abbr == "MIN")
        #expect(first.result == "Downs")
        #expect(first.summary == "10 plays, 62 yards, 5:42")
        #expect(first.start == "MIN 25")
        #expect(!first.scored)
        #expect(first.plays.count > 5)
        #expect(box.drives.filter(\.scored).count == 5)
        #expect(box.drivesByPeriod.map(\.period) == [1, 2, 3, 4])
    }

    @Test func theChancesPlayAfterPlay() throws {
        let box = NFLBox(try fixture("summary-final"))
        #expect(box.winProbability.count == 185)
        #expect(box.periodStarts.count == 3)
        #expect(box.winProbability.first?.clock == "15:00")
        #expect(box.winProbability.last.map { [$0.awayScore, $0.homeScore] } == [10, 9])
        // The Vikings, away, won.
        #expect((box.winProbability.last?.home ?? 1) < 0.05)
    }

    @Test func beforeKickoff() throws {
        let box = NFLBox(try fixture("summary-pre"))
        #expect(box.state == .pre)
        #expect(box.away.team.abbr == "SF")
        #expect(box.home.team.abbr == "LAC")
        #expect(box.periods.isEmpty)
        #expect(box.teamStats.isEmpty)
        #expect(box.temperature == 67)
        let preview = try #require(box.preview)
        #expect(preview.away.chance == 85.8)
        #expect(preview.home.injuries.count == 5)
        #expect(preview.away.leaders.first?.name == "B. Purdy")
        #expect(preview.away.leaders.first?.value == "3,149 YDS, 29 TD")
        #expect(preview.away.leaders.last?.value == "118")
        #expect(preview.home.recent.count == 5)
        // The figures of the season the two teams are compared on are all there.
        for row in NFLBox.comparisons {
            #expect(preview.away.stats[row.label] != nil, "\(row.label)")
        }
    }
}
