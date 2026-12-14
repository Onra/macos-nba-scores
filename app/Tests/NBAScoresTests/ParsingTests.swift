import Foundation
import Testing
@testable import NBAKit

func fixture(_ name: String) throws -> JSON {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSON(data: Data(contentsOf: url))
}

@Suite struct GameDayTests {
    @Test func keyFromISO() {
        #expect(GameDay.key(fromISO: "2026-10-12") == "20261012")
        #expect(GameDay.key(fromISO: "2026-10-12T07:00Z") == "20261012")
        #expect(GameDay.key(fromISO: "") == "")
    }

    @Test func label() {
        #expect(GameDay.label("20261114") == "Sat 14 Nov")
        #expect(GameDay.label("20270101") == "Fri 1 Jan")
        #expect(GameDay.label("nope") == "")
    }

    @Test func mergeKeepsEveryKnownDaySorted() {
        #expect(GameDay.merge(["20261113", "20261115"], ["20261114", "20261113", ""]) == ["20261113", "20261114", "20261115"])
    }

    @Test func seasonLabel() {
        #expect(Season.label(2026) == "2025-26")
        #expect(Season.label(2000) == "1999-00")
        #expect(Season.label(0) == "")
    }
}

@Suite struct ScoreboardTests {
    @Test func currentDay() throws {
        let board = Scoreboard(try fixture("scoreboard-current"))
        // Fetched on the morning of 14 Nov in Paris: the NBA day is still the 13th.
        #expect(board.day == "20261113")
        #expect(board.seasonYear == 2027)
        #expect(board.seasonType == 2)
        #expect(board.days.count == 174)
        #expect(board.days.first == "20261003")
        #expect(board.days == board.days.sorted())
        #expect(board.games.count == 9)
        #expect(board.games.allFinal)
        #expect(board.games.liveCount == 0)
        #expect(board.games.subtitle == "Regular season · 9 games")
    }

    @Test func finalGame() throws {
        let board = Scoreboard(try fixture("scoreboard-current"))
        let game = try #require(board.games.first { $0.id == "401909296" })
        #expect(game.state == .post)
        #expect(game.status == .text("Final"))
        #expect(game.away.team.abbr == "NY")
        #expect(game.away.score == 104)
        #expect(game.home.team.abbr == "IND")
        #expect(game.home.score == 106)
        #expect(game.home.team.name == "Pacers")
        #expect(game.home.team.logo != nil)
        #expect(game.lost(game.away))
        #expect(!game.lost(game.home))
        #expect(game.cup == .group)
        #expect(game.note == "")
        #expect(game.network == "Prime Video")
        #expect(game.hasBoxScore)
        #expect(game.recapURL?.absoluteString == "https://www.nba.com/watch/video/game-recap-pacers-106-knicks-104")
    }

    @Test func overtime() throws {
        let board = Scoreboard(try fixture("scoreboard-current"))
        let game = try #require(board.games.first { $0.id == "401909299" })
        #expect(game.status == .text("Final/OT"))
    }

    @Test func scheduledDay() throws {
        let board = Scoreboard(try fixture("scoreboard-20261114"))
        // A dated answer does not say what today is.
        #expect(board.day == "")
        let game = try #require(board.games.first { $0.id == "401909980" })
        #expect(game.state == .pre)
        #expect(game.status == .tipoff(try Date("2026-11-15T00:00:00Z", strategy: .iso8601)))
        #expect(game.away.team.abbr == "DEN")
        #expect(game.away.record == "6-4")
        #expect(game.home.record == "4-9")
        #expect(game.odds == "DEN -11.5")
        #expect(game.overUnder == "O/U 234.5")
        #expect(game.network == "GCSEN")
        #expect(game.venue == "Smoothie King Center")
        #expect(!game.hasBoxScore)
        #expect(game.recapURL == nil)
        #expect(!board.games.allFinal)
        #expect(board.games == board.games.sorted { $0.date < $1.date })
    }

    @Test func cupRounds() {
        #expect(CupRound(headline: "NBA Cup - Group Play") == .group)
        #expect(CupRound(headline: "NBA Cup - Quarterfinals") == .quarterfinal)
        #expect(CupRound(headline: "NBA Cup - Semifinals") == .semifinal)
        #expect(CupRound(headline: "NBA Cup Championship") == .final)
        #expect(CupRound(headline: "In-Season Tournament - Group Play") == .group)
        #expect(CupRound(headline: "NBA Cup") == .other)
        #expect(CupRound(headline: "Paris Game") == nil)
        #expect(CupRound(headline: "") == nil)
    }

    @Test func recapSlugsNicknames() {
        var game = Game()
        game.state = .post
        game.away.team.nick = "Trail Blazers"
        game.away.score = 103
        game.home.team.nick = "76ers"
        game.home.score = 124
        #expect(game.recapURL?.absoluteString == "https://www.nba.com/watch/video/game-recap-76ers-124-trail-blazers-103")
    }

    @Test func emptyAnswer() throws {
        let board = Scoreboard(try JSON(data: Data("{}".utf8)))
        #expect(board.games.isEmpty)
        #expect(board.day == "")
        #expect(!board.games.allFinal)
        #expect(board.games.subtitle == "")
    }
}

@Suite struct BoxScoreTests {
    @Test func overtimeGame() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        #expect(box.id == "401909299")
        #expect(box.state == .post)
        #expect(box.detail == "Final/OT")
        #expect(box.venue == "United Center")
        #expect(box.periods == ["1", "2", "3", "4", "OT"])
        #expect(box.teams.map(\.side.team.abbr) == ["ATL", "CHI"])
        #expect(box.teams[0].side.score == 117)
        #expect(box.teams[0].side.lines == ["24", "29", "30", "27", "7"])
        #expect(box.teams[0].side.record == "7-6")
        #expect(box.teams[1].side.team.fullName == "Chicago Bulls")
    }

    @Test func players() throws {
        let team = BoxScore(try fixture("summary-401909299")).teams[0]
        #expect(team.starters.count == 5)
        let okongwu = try #require(team.starters.first { $0.name == "O. Okongwu" })
        #expect(okongwu.athlete == "4431680")
        #expect(okongwu.pos == "F")
        #expect(okongwu.stats["MIN"] == "35")
        #expect(okongwu.stats["FG"] == "7-13")
        #expect(okongwu.stats["+/-"] == "+2")
        #expect(okongwu.points == 17)
        let dennis = try #require(team.dnp.first { $0.name == "R. Dennis" })
        #expect(dennis.reason == "Coach's decision")
        // The players' points add up to the team's.
        #expect((team.starters + team.bench).map(\.points).reduce(0, +) == 117)
        // One top scorer at least, and he has the most points.
        let top = (team.starters + team.bench).filter(\.top)
        #expect(!top.isEmpty)
        #expect(top.allSatisfy { $0.points == (team.starters + team.bench).map(\.points).max() })
        #expect(team.totals["PTS"] == "117")
        #expect(team.totals["FG"] == "47-107")
        #expect(team.summary == "FG 44% · 3PT 20% · FT 75% · Paint 66 · Fast break 26 · Largest lead 2")
    }
}

@Suite struct StandingsTests {
    @Test func season() throws {
        let standings = Standings(try fixture("standings-2026"))
        #expect(standings.seasonLabel == "2025-26")
        #expect(standings.played)
        #expect(standings.conferences.map(\.name) == ["Eastern Conference", "Western Conference"])
        let east = standings.conferences[0].teams
        #expect(east.count == 15)
        #expect(east.map(\.seed) == Array(1...15))
        #expect(east[0].team.name == "Pistons")
        #expect(east[0].record == "60-22")
        #expect(east[0].gamesBehind == "-")
        #expect(east[0].home == "31-9")
        #expect(east[0].road == "28-13")
        #expect(east[0].lastTen == "8-2")
        #expect(east[0].streak == "W3")
        #expect(east[0].team.logo != nil)
    }
}

@Suite struct WinProbabilityTests {
    @Test func curveAndPeriods() throws {
        let (points, starts) = BoxScore.winProbability(try fixture("summary-winprobability"))
        #expect(points.count == 517)
        #expect(abs(points[0].home - 0.235) < 1e-6)
        // The home team won, 106-104.
        #expect(points.last?.home == 1)
        #expect(points.last?.awayScore == 104)
        #expect(points.last?.homeScore == 106)
        #expect(points.last?.when == "Q4 0.0")
        #expect(points[5].when == "Q1 11:07")
        #expect(points[starts[1]].period == 3)
        // Three quarters start after the first, in order.
        #expect(starts.count == 3)
        #expect(starts == starts.sorted())
        #expect(starts.allSatisfy { $0 > 0 && $0 < 517 })
    }

    @Test func periodNames() {
        func when(_ period: Int) -> String { WinPoint(home: 0.5, period: period, clock: "4:00", awayScore: 0, homeScore: 0).when }
        #expect(when(1) == "Q1 4:00")
        #expect(when(5) == "OT 4:00")
        #expect(when(6) == "2OT 4:00")
    }

    @Test func gameWithoutIt() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        #expect(box.winProbability.isEmpty)
        #expect(box.periodStarts.isEmpty)
    }
}

@Suite struct OnCourtTests {
    @Test func liveGameMarksTheFiveOnTheCourt() throws {
        let box = BoxScore(try fixture("summary-live"))
        #expect(box.state == .live)
        for team in box.teams {
            #expect((team.starters + team.bench).filter(\.onCourt).count == 5)
        }
        let charlotte = try #require(box.teams.first { $0.side.team.abbr == "CHA" })
        #expect(charlotte.starters.first { $0.name == "N. Reid" }?.onCourt == false)
        #expect(charlotte.bench.first { $0.name == "R. O'Neale" }?.onCourt == true)
    }

    @Test func finishedGameMarksNobody() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        #expect(box.teams.allSatisfy { ($0.starters + $0.bench).allSatisfy { !$0.onCourt } })
    }
}

@Suite struct GameHeaderTests {
    @Test func finishedGame() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        #expect(box.date == Game.tipoff("2026-11-14T01:00Z"))
        #expect(box.timeValid)
        #expect(box.note == "NBA Cup - Group Play")
        #expect(box.network == "")
    }

    @Test func liveGame() throws {
        let box = BoxScore(try fixture("summary-live"))
        #expect(box.network == "ClipperVision")
        #expect(box.note == "")
    }
}

@Suite struct PeriodStartTests {
    /// A play of the first quarter filed after the second has begun does not start the second again.
    @Test func aPeriodStartsOnce() {
        let periods = [1, 1, 2, 2, 1, 2, 3, 2, 3, 4]
        let plays: [[String: Any]] = periods.enumerated().map { index, period in
            ["id": "\(index)", "period": ["number": period], "clock": ["displayValue": "1:00"], "awayScore": index, "homeScore": index]
        }
        let chances: [[String: Any]] = periods.indices.map { ["playId": "\($0)", "homeWinPercentage": 0.5] }
        let (points, starts) = BoxScore.winProbability(JSON(["plays": plays, "winprobability": chances]))
        #expect(points.count == 10)
        #expect(starts == [2, 6, 9])
    }
}

@Suite struct PreviewTests {
    func preview() throws -> GamePreview {
        let box = BoxScore(try fixture("summary-pre"))
        #expect(box.state == .pre)
        return try #require(box.preview)
    }

    @Test func aFinishedGameHasNone() throws {
        #expect(BoxScore(try fixture("summary-401909299")).preview == nil)
    }

    @Test func prediction() throws {
        let preview = try preview()
        #expect(preview.away.abbr == "WSH")
        #expect(preview.home.abbr == "BOS")
        #expect(preview.away.chance == 21.5)
        #expect(preview.home.chance == 78.5)
        #expect(preview.away.moneyLine == "+241")
        #expect(preview.home.moneyLine == "-296")
    }

    @Test func injuries() throws {
        let preview = try preview()
        #expect(preview.home.injuries.map(\.name) == ["Mitchell Robinson", "Payton Pritchard", "Jayson Tatum"])
        #expect(preview.away.injuries.count == 4)
        let george = try #require(preview.away.injuries.first)
        #expect(george.name == "Kyshawn George")
        #expect(george.athlete == "5174563")
        #expect(george.pos == "F")
        #expect(george.injury.status == "Day-To-Day")
        #expect(george.what == "Left wrist (bruise)")
        #expect(george.injury.returnDay == "20261214")
        #expect(preview.home.injuries[0].what == "Rest")
        #expect(preview.away.injuries[2].what == "Right foot")
        #expect(PreviewInjury.what(type: "", side: "Left", detail: "Bruise") == "")
    }

    @Test func leaders() throws {
        let preview = try preview()
        #expect(preview.home.leaders.map(\.category) == ["Points", "Assists", "Rebounds"])
        let tatum = try #require(preview.home.leaders.first)
        #expect(tatum.name == "J. Tatum")
        #expect(tatum.value == "26.7")
        #expect(tatum.status == "Out")
    }

    @Test func recentGamesAreSeenFromTheTeam() throws {
        let preview = try preview()
        #expect(preview.home.recent.map(\.result) == ["W", "W", "W", "W", "W"])
        #expect(preview.away.recent.map(\.result) == ["L", "L", "W", "W", "L"])
        // Washington lost 103-115 at Charlotte: ESPN writes the score of every game winner first.
        let first = try #require(preview.away.recent.first)
        #expect(first.opp == "CHA")
        #expect(!first.atHome)
        #expect(first.us == "103")
        #expect(first.them == "115")
    }

    @Test func seasonSeries() throws {
        let preview = try preview()
        #expect(preview.series == "BOS leads series 1-0")
        #expect(preview.meetings.count == 4)
        let played = try #require(preview.meetings.first)
        #expect(played.state == .post)
        #expect(played.away == "BOS")
        #expect(played.awayScore == "131")
        #expect(played.awayWon)
        #expect(played.homeScore == "116")
        #expect(preview.meetings[1].state == .pre)
    }

    @Test func figures() throws {
        let preview = try preview()
        #expect(preview.home.stats["Points Per Game"] == "111.4")
        #expect(preview.away.stats["Points Against"] == "115.1")
        #expect(preview.home.stats["Streak"] == "W5")
        // Fewer points allowed is better: Boston's 102.8 beats Washington's 115.1.
        #expect(GamePreview.better(away: "115.1", home: "102.8", lowerIsBetter: true) == 1)
        #expect(GamePreview.better(away: "46", home: "45", lowerIsBetter: false) == -1)
        #expect(GamePreview.better(away: "46", home: "46", lowerIsBetter: false) == 0)
        #expect(GamePreview.better(away: "", home: "46", lowerIsBetter: false) == 0)
    }
}

@Suite struct NightTests {
    func game(_ id: String, away: Int, home: Int, detail: String = "Final", state: Game.State = .post) -> Game {
        var game = Game()
        game.id = id
        game.state = state
        game.detail = detail
        game.away.score = away
        game.home.score = home
        return game
    }

    @Test func aNightFromItsBoxScores() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        let games = [
            game("401909299", away: 121, home: 125, detail: "Final/OT"),
            game("blowout", away: 90, home: 120),
            game("tight", away: 101, home: 99),
            game("later", away: 0, home: 0, state: .pre),
        ]
        let night = NightRecap(games: games, boxes: ["401909299": box])
        #expect(night.games.count == 3)
        // One box score is in: the two other games are known by their score alone.
        #expect(night.counted == 1)
        #expect(night.scorers.map(\.name) == ["N. Powell", "J. Johnson", "C. McCollum", "O. Okongwu", "N. Alexander-Walker"])
        #expect(night.scorers[0].points == 33)
        #expect(night.scorers[0].team.abbr == "CHI")
        #expect(night.scorers[0].line == "33 PTS · 5 REB · 2 AST")
        // The better scorer first: Johnson had 27-11-10, Giddey 15-10-14.
        #expect(night.tripleDoubles.map(\.name) == ["J. Johnson", "J. Giddey"])
        #expect(night.tripleDoubles[0].line == "27 PTS · 11 REB · 10 AST")
        #expect(night.rebounder?.name == "J. Smith")
        #expect(night.rebounder?.rebounds == 12)
        #expect(night.passer?.name == "J. Giddey")
        #expect(night.passer?.assists == 14)
        // The closest first: two points, then four in overtime. Thirty is not close.
        #expect(night.close.map(\.id) == ["tight", "401909299"])
    }

    @Test func whoWon() throws {
        let box = BoxScore(try fixture("summary-401909299"))
        let night = NightRecap(games: [game("401909299", away: 121, home: 125, detail: "Final/OT")], boxes: ["401909299": box])
        let winner = try #require(box.teams.max { ($0.side.score ?? 0) < ($1.side.score ?? 0) }).side.team.abbr
        #expect(night.scorers.allSatisfy { $0.won == ($0.team.abbr == winner) })
    }

    @Test func feats() {
        #expect(Performance(points: 10, rebounds: 10, assists: 9).tripleDouble == false)
        #expect(Performance(points: 12, rebounds: 9, assists: 11, blocks: 10).tripleDouble)
        #expect(Performance(points: 12, rebounds: 9, assists: 11, blocks: 10).line == "12 PTS · 9 REB · 11 AST · 10 BLK")
    }

    @Test func theNightToTellOf() {
        let days = ["20261212", "20261213", "20261214"]
        // Nothing over yet today: last night is the day before.
        #expect(NightRecap.day(today: "20261214", games: [game("a", away: 0, home: 0, state: .pre)], days: days) == "20261213")
        #expect(NightRecap.day(today: "20261214", games: [game("a", away: 99, home: 90)], days: days) == "20261214")
        #expect(NightRecap.day(today: "20261214", games: nil, days: days) == "20261213")
        #expect(NightRecap.day(today: "20261212", games: [], days: days) == nil)
    }

    @Test func emptyNight() {
        let night = NightRecap(games: [], boxes: [:])
        #expect(night.games.isEmpty && night.scorers.isEmpty && night.rebounder == nil && night.close.isEmpty)
    }
}

@Suite struct TonightTests {
    func game(_ id: String, away: (String, String), home: (String, String), odds: String = "", network: String = "",
              state: Game.State = .pre, minutes: Double = 0) -> Game {
        var game = Game()
        game.id = id
        game.state = state
        game.statusName = state == .pre ? "STATUS_SCHEDULED" : "STATUS_FINAL"
        game.date = Date(timeIntervalSince1970: 1_000_000 + minutes * 60)
        game.away.team.id = away.0
        game.away.record = away.1
        game.home.team.id = home.0
        game.home.record = home.1
        game.odds = odds
        game.network = network
        return game
    }

    @Test func whatMatters() {
        #expect(Tonight.reasons(game("dull", away: ("1", "5-20"), home: ("2", "8-16"), odds: "ATL -9.5")).isEmpty)
        #expect(Tonight.reasons(game("top", away: ("3", "18-8"), home: ("4", "21-5"), odds: "SA -6.5")) == ["Top teams"])
        #expect(Tonight.reasons(game("close", away: ("5", "12-12"), home: ("6", "11-13"), odds: "CHA -1.5")) == ["Toss-up"])
        #expect(Tonight.reasons(game("both", away: ("7", "15-10"), home: ("8", "20-5"), odds: "EVEN")) == ["Top teams", "Toss-up"])
        // One good team is not two, and a game that is over stands out no more.
        #expect(Tonight.reasons(game("one", away: ("9", "20-5"), home: ("10", "10-15"), odds: "BOS -3.5")).isEmpty)
        #expect(Tonight.reasons(game("over", away: ("9", "20-5"), home: ("10", "20-5"), odds: "EVEN", state: .post)).isEmpty)
    }

    @Test func decentHours() throws {
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        func tipoff(_ text: String) throws -> Game {
            var game = game("g", away: ("1", "1-1"), home: ("2", "1-1"))
            game.date = try #require(Game.tipoff(text))
            return game
        }
        // 7 pm in New York is 1 am in Paris: an alarm, or no game.
        let night = try tipoff("2026-12-15T00:00Z")
        #expect(!Tonight.decentHour(night, in: paris))
        #expect(Tonight.decentHour(night, in: newYork))
        // A Sunday matinee: 3:30 pm in New York, 9:30 pm in Paris.
        #expect(Tonight.decentHour(try tipoff("2026-12-13T20:30Z"), in: paris))
        // Noon is in, 11 pm is out.
        #expect(Tonight.decentHour(try tipoff("2026-12-13T11:00Z"), in: paris))
        #expect(!Tonight.decentHour(try tipoff("2026-12-13T10:59Z"), in: paris))
        #expect(Tonight.decentHour(try tipoff("2026-12-13T21:59Z"), in: paris))
        #expect(!Tonight.decentHour(try tipoff("2026-12-13T22:00Z"), in: paris))
        // A game that is over, or whose hour is not set, is not one to plan for.
        var over = try tipoff("2026-12-13T20:30Z")
        over.state = .post
        #expect(!Tonight.decentHour(over, in: paris))
        var unset = try tipoff("2026-12-13T20:30Z")
        unset.timeValid = false
        #expect(!Tonight.decentHour(unset, in: paris))
    }

    @Test func figures() {
        #expect(Tonight.share("17-8") == 0.68)
        #expect(Tonight.share("0-0") == nil)
        #expect(Tonight.share("") == nil)
        #expect(Tonight.spread("DEN -11.5") == 11.5)
        #expect(Tonight.spread("EVEN") == 0)
        #expect(Tonight.spread("") == nil)
    }

    @Test func theSeasonsBestScorerComesWithAGameToCome() throws {
        let board = Scoreboard(try fixture("scoreboard-20261114"))
        let game = try #require(board.games.first)
        #expect(game.state == .pre)
        #expect(!game.home.scorer.isEmpty)
        #expect(Double(game.home.scorerPoints) != nil)
    }
}
