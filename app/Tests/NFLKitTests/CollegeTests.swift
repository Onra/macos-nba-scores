import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

/// College football, from ESPN's answers of 20 December 2026: the first round of the playoff is over.
@Suite struct CollegeFootballTests {
    @Test func thePostseasonIsOneWeek() throws {
        let weeks = NFLWeek.calendar(try fixture("cfb-postseason"))
        // 15 weeks of regular season, then the bowls: the playoff ESPN lists apart is among them.
        #expect(weeks.count == 16)
        #expect(weeks.last?.label == "Bowls")
        #expect(weeks.last?.short == "BOWL")
        #expect(weeks.last?.id == "2026-3-1")
    }

    @Test func whatIsAsked() {
        let week = NFLWeek(season: 2026, type: 2, number: 14)
        #expect(NFLAPI.scoreboardURL(week: week).absoluteString
            == "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard?dates=2026&seasontype=2&week=14")
        #expect(NFLAPI.scoreboardURL(week: week, league: .collegeFootball).absoluteString
            == "https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard?dates=2026&seasontype=2&week=14&groups=80&limit=300")
        #expect(NFLAPI.scoreboardURL(league: .collegeFootball).absoluteString
            == "https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard?groups=80&limit=300")
        #expect(NFLAPI.scoreboardURL().absoluteString == "https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard")
        #expect(NFLLeaderStat.passingYards.url(league: .collegeFootball).absoluteString.contains("/football/college-football/statistics/byathlete"))
    }

    @Test func aGameHasItsRanksAndItsBowl() throws {
        let board = NFLScoreboard(try fixture("cfb-postseason"))
        let game = try #require(board.games.first { $0.game.home.team.abbr == "TEX" && $0.game.away.team.abbr == "BOIS" })
        #expect(game.game.home.rank == 5)
        #expect(game.game.away.rank == 12)
        #expect(game.game.note == "College Football Playoff First Round Game")
        // A team no poll ranks has no rank.
        let bowl = try #require(board.games.first { $0.game.note.contains("Salute to Veterans") })
        #expect(bowl.game.home.rank == nil)
        #expect(bowl.game.away.rank == nil)
    }

    @Test func thePolls() throws {
        let polls = Poll.parse(try fixture("cfb-rankings"))
        #expect(polls.map(\.kind) == ["cfp", "tournament", "ap", "usa"])
        #expect(polls.map(\.title) == ["CFP", "CFP Seedings", "AP Top 25", "Coaches"])
        let ap = try #require(polls.first { $0.kind == "ap" })
        #expect(ap.week == "Week 15")
        #expect(ap.ranks.count == 25)
        #expect(ap.ranks[0].team.shortName == "Georgia")
        #expect(ap.ranks[0].team.name == "Georgia Bulldogs")
        #expect(ap.ranks[0].record == "12-1")
        #expect(ap.ranks[0].firstPlaceVotes == 57)
        #expect(ap.ranks[0].moved == 0)
        #expect(ap.others.first?.team.abbr == "UK")
        #expect(polls[1].seeding)
        #expect(polls[1].ranks.map(\.team.abbr) == ["UGA", "UTAH", "ND", "WAKE", "TEX", "TENN", "MIA", "BYU", "IU", "TTU", "IOWA", "BOIS"])
    }

    @Test func theConferences() throws {
        let tables = ConferenceTable.parse(try fixture("cfb-standings"))
        #expect(tables.map(\.short) == ["FBS Indep.", "SEC"])
        let sec = try #require(tables.last)
        #expect(sec.id == "8")
        #expect(sec.teams.count == 16)
        // The best record against the conference first.
        let shares = sec.teams.map { ConferenceLine.share($0.conference) }
        #expect(shares == shares.sorted(by: >))
        #expect(tables.byTeam[sec.teams[0].team.id] == "8")
        let first = sec.teams[0]
        #expect(!first.overall.isEmpty && !first.home.isEmpty && !first.away.isEmpty && first.pointsFor > 0)
    }

    @Test func thePlayoffAsATree() throws {
        let board = NFLScoreboard(try fixture("cfb-postseason"))
        let games = CFPBracket.games(board.games)
        #expect(games.count == 11)
        let seeds = try #require(Poll.parse(try fixture("cfb-rankings")).first { $0.seeding }).ranks
        let tree = CFPBracket.tree(games: games, seeds: seeds)
        #expect(tree.rounds.map(\.title) == ["First Round", "Quarterfinals", "Semifinals", "Championship"])
        #expect(tree.rounds.map(\.slots.count) == [8, 4, 2, 1])
        // The first four rest, each above the game whose winner it plays.
        let first = tree.rounds[0].slots
        #expect(first.map(\.bye) == [true, false, true, false, true, false, true, false])
        #expect(first.map { $0.top?.seed } == [1, 8, 4, 5, 2, 7, 3, 6])
        #expect(first.map { $0.bottom?.seed } == [nil, 9, nil, 12, nil, 10, nil, 11])
        #expect(first[1].winner?.abbr == "BYU")
        #expect(first[1].top?.figure == "31")
        #expect(first[7].winner?.abbr == "IOWA")
        // The quarterfinals: the team that rested on top, the winner under it.
        let quarters = tree.rounds[1].slots
        #expect(quarters.map { $0.top?.abbr } == ["UGA", "WAKE", "UTAH", "ND"])
        #expect(quarters.map { $0.bottom?.abbr } == ["BYU", "TEX", "MIA", "IOWA"])
        #expect(quarters.allSatisfy { !$0.game.isEmpty && $0.state == .pre && $0.top?.figure == "" })
        // The semifinals have their day before they have their teams.
        let semis = tree.rounds[2].slots
        #expect(semis.allSatisfy { $0.top == nil && $0.bottom == nil && $0.date != nil })
        #expect(tree.rounds[3].slots[0].date != nil)
        #expect(tree.champion == nil)
    }

    @Test func theTreeWithoutTheCommitteesList() throws {
        let board = NFLScoreboard(try fixture("cfb-postseason"))
        let tree = CFPBracket.tree(games: CFPBracket.games(board.games), seeds: [])
        #expect(tree.rounds[0].slots.map { $0.top?.seed } == [1, 8, 4, 5, 2, 7, 3, 6])
        #expect(tree.rounds[1].slots.map { $0.top?.abbr } == ["UGA", "WAKE", "UTAH", "ND"])
    }
}
