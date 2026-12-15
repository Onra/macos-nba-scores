import Foundation
import NBAKit
import Testing
@testable import LeagueKit
@testable import NFLKit

@Suite struct NFLTeamPageTests {
    private func page() throws -> ClubPage {
        ClubPage(id: "16", info: try fixture("team"), roster: try fixture("team-roster"), schedules: [try fixture("team-schedule")])
    }

    @Test func whoTheTeamIs() throws {
        let page = try page()
        #expect(page.team.name == "Minnesota Vikings")
        #expect(page.team.abbr == "MIN")
        #expect(page.team.color == "4f2683")
        #expect(page.record == "10-3")
        #expect(page.standing == "5th in National Football Conference")
        #expect(page.venue == "U.S. Bank Stadium")
        #expect(page.coach == "Kevin O'Connell")
        #expect(page.season == 2026)
        #expect(page.bye == 6)
    }

    @Test func itsSeasonGameByGame() throws {
        let page = try page()
        #expect(page.games.count == 17)
        let first = try #require(page.games.first)
        #expect(first.week == 1)
        #expect(first.atHome)
        #expect(first.opp.abbr == "GB")
        #expect(first.us == "39")
        #expect(first.result == "W")
        #expect(first.opp.logo != nil)
        #expect(page.next?.state == "pre")
        #expect(page.games.filter { $0.state == "post" }.count == 13)
    }

    @Test func itsRoster() throws {
        let page = try page()
        #expect(page.roster.map(\.title) == ["Offense", "Defense", "Special teams", "Injured reserve", "Practice squad"])
        let first = try #require(page.roster.first?.players.first)
        #expect(first.name == "Jordan Addison")
        #expect(first.pos == "WR")
        #expect(first.jersey == "3")
        #expect(first.college == "USC")
        #expect(page.roster[3].players.first?.injury == "Injured Reserve")
    }
}

@Suite struct NFLPlayerTests {
    private func player() throws -> AthleteCard {
        AthleteCard(id: "4262921", bio: try fixture("athlete"), overview: try fixture("athlete-overview"),
                  stats: try fixture("athlete-stats"), gamelog: try fixture("athlete-gamelog"))
    }

    @Test func whoHeIs() throws {
        let player = try player()
        #expect(player.name == "Justin Jefferson")
        #expect(player.tag == "#18 · WR")
        #expect(player.team == "Minnesota Vikings")
        #expect(player.teamID == "16")
        #expect(player.college == "LSU")
        #expect(player.draft == "2020: Rd 1, Pk 22 (MIN)")
        #expect(player.experience == "7th Season")
        #expect(player.status == "Active")
        #expect(player.awards.first == AthleteAward(name: "Offensive Player of the Year", seasons: ["2022"]))
    }

    @Test func hisSeason() throws {
        let player = try player()
        #expect(player.highlightsTitle == "2026 regular season stats")
        #expect(player.highlights.first == AthleteHighlight(label: "Receptions", value: "75", rank: "8th"))
        #expect(player.highlights.count >= 3)
    }

    @Test func hisCareerKeepsTheTablesThatSaySomething() throws {
        let player = try player()
        // A receiver: his receiving, the few times he ran or threw, and no kicking.
        #expect(player.career.map(\.name) == ["receiving", "rushing", "passing"])
        let receiving = try #require(player.career.first)
        #expect(receiving.labels.prefix(4) == ["GP", "REC", "TGTS", "YDS"])
        #expect(receiving.seasons.count == 7)
        #expect(receiving.seasons.last?.season == 2026)
        #expect(receiving.seasons.last?.team == "MIN")
        #expect(receiving.totals[3] == "9,409")
    }

    @Test func hisGames() throws {
        let player = try player()
        #expect(player.logLabels.prefix(3) == ["REC", "TGTS", "YDS"])
        #expect(player.log.count == 12)
        let last = try #require(player.log.first)
        #expect(last.week == 14)
        #expect(last.opp == "NE")
        #expect(!last.atHome)
        #expect(last.result == "W")
        #expect(last.score == "10-9")
        #expect(last.values.prefix(3) == ["7", "14", "83"])
    }

    @Test func whatALineOfTotalsSays() {
        #expect(AthleteCard.meaningful(["106", "654", "991"]))
        #expect(!AthleteCard.meaningful(["106", "0-0", "0.0", "0"]))
        #expect(!AthleteCard.meaningful(["106", "-", "-"]))
    }
}

@Suite struct NFLLeadersTests {
    @Test func thePassers() throws {
        let leaders = NFLLeaderStat.passingYards.parse(try fixture("leaders-passing"))
        #expect(leaders.count == 10)
        let first = try #require(leaders.first)
        #expect(first.name == "Joe Burrow")
        #expect(first.rank == 1)
        #expect(first.value == "3,759")
        #expect(first.team == "CIN")
        #expect(first.pos == "QB")
        #expect(first.games == "13")
        // Another figure of the same table.
        #expect(NFLLeaderStat.passingTouchdowns.parse(try fixture("leaders-passing")).first?.value == "30")
    }

    @Test func whereTheFiguresAre() {
        let url = NFLLeaderStat.sacks.url(season: 2025).absoluteString
        #expect(url.contains("category=defense&sort=defensive.sacks%3Adesc"))
        #expect(url.hasSuffix("&season=2025&seasontype=2"))
        #expect(NFLLeaderStat.receivingYards.url().absoluteString.contains("category=offense%3Areceiving"))
    }
}

@Suite struct NFLSearchTests {
    @Test func onlyTheNFL() throws {
        let results = LeagueSearch.parse(try fixture("search"), league: "nfl")
        #expect(results.first?.name == "Justin Jefferson")
        #expect(results.first?.target == "4262921")
        #expect(results.first?.subtitle == "Minnesota Vikings")
        #expect(results.first?.kind == .player)
        #expect(!results.contains { $0.subtitle == "Brooklyn Nets" })
    }

    @Test func aQueryNeedsTwoLetters() {
        #expect(LeagueSearch.url("j") == nil)
        #expect(LeagueSearch.url("justin jefferson")?.absoluteString.hasSuffix("query=justin%20jefferson") == true)
    }
}
