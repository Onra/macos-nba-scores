import Foundation
import Testing
@testable import NBAKit

func page(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "html", subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

func directory() throws -> [TeamRef] { Teams.parse(try fixture("teams")) }

func sga() throws -> PlayerCard {
    let abbrs = Dictionary(uniqueKeysWithValues: try directory().map { ($0.id, $0.abbr) })
    return PlayerCard(id: "4278073", bio: try fixture("player-bio"), overview: try fixture("player-overview"),
                      stats: try fixture("player-stats"), teams: abbrs)
}

@Suite struct TextTests {
    @Test func normalizedNames() {
        #expect(Text.normalizedName("Nikola Jokić") == "nikola jokic")
        #expect(Text.normalizedName("Jaren Jackson Jr.") == "jaren jackson")
        #expect(Text.normalizedName("De'Aaron Fox") == "de aaron fox")
        #expect(Text.normalizedName("Shai Gilgeous-Alexander") == "shai gilgeous alexander")
        #expect(Text.normalizedName("  Gary  Payton II ") == "gary payton")
    }

    @Test func unescape() {
        #expect(Text.unescape("De&#39;Aaron Fox") == "De'Aaron Fox")
        #expect(Text.unescape("A &amp; B") == "A & B")
        #expect(Text.unescape("plain") == "plain")
    }

    @Test func format() {
        #expect(Format.money(40_806_150) == "$40.8M")
        #expect(Format.money(950_000) == "$950K")
        #expect(Format.money(500) == "$500")
        #expect(Format.money(0) == "")
        #expect(Format.height("6' 6\"") == "6' 6\" (1.98 m)")
        #expect(Format.height("7'") == "7' (2.13 m)")
        #expect(Format.height("") == "")
        #expect(Format.weight("195 lbs") == "195 lbs (88 kg)")
        #expect(Format.weight("n/a") == "n/a")
    }
}

@Suite struct TeamsTests {
    @Test func directoryAndCodes() throws {
        let teams = try directory()
        #expect(teams.count == 30)
        #expect(Teams.resolve("OKC", in: teams) == "25")
        #expect(Teams.resolve("okc", in: teams) == "25")
        #expect(Teams.resolve("NYK", in: teams) == "18")
        #expect(Teams.resolve("13", in: teams) == "13")
        #expect(Teams.resolve("XXX", in: teams) == "")
    }
}

@Suite struct PlayerTests {
    @Test func bio() throws {
        let card = try sga()
        #expect(card.name == "Shai Gilgeous-Alexander")
        #expect(card.jersey == "#2")
        #expect(card.position == "Guard")
        #expect(card.team == "Oklahoma City Thunder")
        #expect(card.teamID == "25")
        #expect(card.teamAbbr == "OKC")
        #expect(card.age == 28)
        #expect(card.dob == "12/7/1998")
        #expect(card.birthplace == "Toronto, ON")
        #expect(card.draft == "2018: Rd 1, Pk 11 (CHA)")
        #expect(card.college == "Kentucky")
        #expect(card.experience == "9th Season")
        #expect(card.injury == "")
        #expect(card.headshot != nil)
        #expect(!card.retired)
        #expect(card.subtitle == "#2 · Guard · Oklahoma City Thunder")
        #expect(card.seasonTitle == "2026-27 season")
    }

    @Test func stats() throws {
        let card = try sga()
        #expect(card.seasonLines.map(\.label) == ["Regular season", "Career"])
        #expect(card.seasonLines[0].stats["PTS"] == "29.7")
        #expect(card.seasonLines[0].stats["GP"] == "12")
        #expect(card.career.count == 9)
        #expect(card.career.first?.label == "2026-27")
        #expect(card.career.first?.team == "OKC")
        #expect(card.career.last?.label == "2018-19")
        #expect(card.career.last?.team == "LAC")
        #expect(card.career.last?.stats["PTS"] == "10.8")
        #expect(card.careerTotal?["PTS"] == "25.4")
        #expect(Set(card.career[0].stats.keys) == Set(PlayerCard.columns))
    }

    @Test func trends() throws {
        let trends = try sga().seasonTrends
        #expect(trends["PTS"] == 1)
        #expect(trends["FG%"] == -1)
        #expect(trends["STL"] == -1)
        // Fewer turnovers than his career: better.
        #expect(trends["TO"] == 1)
        #expect(trends["GP"] == nil)
        #expect(PlayerCard.trends(["PTS": "20.0"], against: ["PTS": "20.0"]).isEmpty)
        #expect(PlayerCard.trends(["TO": "3.0"], against: ["TO": "2.0"]) == ["TO": -1])
    }

    @Test func awards() throws {
        let card = try sga()
        let mvp = try #require(card.awards.first { $0.name == "MVP" })
        #expect(mvp.seasons == ["2025-26", "2024-25"])
        #expect(mvp.label == "2× MVP")
        #expect(card.awards.first { $0.name == "Finals MVP" }?.label == "Finals MVP")
    }

    @Test func retiredAndFreeAgent() {
        var card = PlayerCard()
        card.team = "Chicago Bulls"
        card.status = "Inactive"
        card.splits = [StatLine(label: "Career")]
        #expect(card.teamText == "Retired")
        #expect(card.seasonLines.isEmpty)
        card.status = "Free Agent"
        #expect(card.teamText == "Free agent")
    }
}

@Suite struct SalaryTests {
    @Test func contractsTable() throws {
        let table = ContractsTable(html: try page("bbref-contracts"))
        #expect(table.players.map(\.name) == ["Shai Gilgeous-Alexander", "Jaren Jackson Jr.", "Nikola Jokić", "Jalen Suggs"])
        let future = table.future(name: "Shai Gilgeous-Alexander", team: "OKC", after: "2026-27")
        #expect(future.map(\.season) == ["2027-28", "2028-29", "2029-30", "2030-31"])
        #expect(future.map(\.amount) == [61_005_000, 65_885_400, 70_765_800, 75_646_200])
        #expect(future.map(\.option) == ["", "", "", "player option"])
        #expect(future.allSatisfy { $0.future })
        #expect(future[0].year == 2028)
        // Accents and suffixes do not matter.
        #expect(!table.future(name: "Nikola Jokic", team: "DEN", after: "").isEmpty)
        #expect(!table.future(name: "Jaren Jackson", team: "UTAH", after: "").isEmpty)
        #expect(table.future(name: "Nobody", team: "", after: "").isEmpty)
        #expect(table.players.flatMap(\.years).contains { $0.option == "team option" })
    }

    @Test func salaryRows() throws {
        var card = try sga()
        let contracts = [
            Salary(year: 2019, season: "2018-19", teamID: "25", amount: 3_375_360),
            Salary(year: 2027, season: "2026-27", teamID: "25", amount: 40_806_150, yearsRemaining: 5),
        ]
        card.setSalaries(contracts, table: ContractsTable(html: try page("bbref-contracts")), teams: ["25": "OKC"])
        let rows = card.salaryRows
        #expect(rows.map(\.season) == ["2030-31", "2029-30", "2028-29", "2027-28", "2026-27", "2018-19"])
        #expect(rows[0].note == "player option")
        #expect(rows[0].amount == "$75.6M")
        #expect(rows.map(\.current) == [false, false, false, false, true, false])
        // ESPN files every season under his current team; the career knows he was a Clipper then.
        #expect(rows[5].team == "LAC")
        #expect(rows[4].team == "OKC")
        #expect(rows[4].note == "")
    }

    @Test func tradedDuringTheSeason() {
        var card = PlayerCard()
        // Newest first: the whole season, then where he ended it, then where he started it.
        card.career = [StatLine(label: "2023-24"), StatLine(label: "2023-24", team: "NY", teamID: "18"),
                       StatLine(label: "2023-24", team: "TOR", teamID: "28")]
        card.setSalaries([Salary(year: 2024, season: "2023-24", teamID: "18", amount: 18_642_857)], table: nil, teams: [:])
        #expect(card.salaryRows.first?.team == "NY")
    }

    @Test func withoutTheSeasonsToCome() throws {
        var card = try sga()
        card.setSalaries([Salary(year: 2027, season: "2026-27", teamID: "25", amount: 40_806_150, yearsRemaining: 5)],
                         table: nil, teams: [:])
        #expect(card.salaryRows.map(\.note) == ["4 more years on the deal"])
        card.setSalaries([Salary(year: 2027, season: "2026-27", teamID: "25", amount: 0)], table: nil, teams: [:])
        #expect(card.salaryRows.map(\.amount) == ["n/a"])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func earnedAndToCome() {
        let years = [
            Earnings.Year(year: 2025, label: "2024-25", amount: 10_000_000),
            Earnings.Year(year: 2026, label: "2025-26", amount: 20_000_000),
            Earnings.Year(year: 2027, label: "2026-27", amount: 40_000_000),
            Earnings.Year(year: 2028, label: "2027-28", amount: 50_000_000, option: true),
            Earnings.Year(year: 2029, label: "2028-29", amount: 0),
        ]
        let sum = Earnings.sum(years, current: 2027, played: 0.25)
        #expect(sum?.earned == 40_000_000)
        #expect(sum?.toCome == 80_000_000)
        #expect(sum?.total == 120_000_000)
        #expect(sum?.from == "2024-25")
        #expect(sum?.through == "2027-28")
        #expect(sum?.options == true)
        // A retired player: all of it is earned.
        #expect(Earnings.sum(Array(years.prefix(2)), current: 2027, played: 0.25)?.toCome == 0)
        #expect(Earnings.sum([], current: 2027, played: 0) == nil)
    }

    @Test func payClocks() {
        #expect(PayClock.nba(now: date(2026, 12, 21)).season == 2027)
        #expect(PayClock.nba(now: date(2026, 8, 1)) == (2027, 0))
        #expect(PayClock.nba(now: date(2027, 5, 20)) == (2027, 1))
        let nba = PayClock.nba(now: date(2026, 12, 21)).played
        #expect(nba > 0.3 && nba < 0.4)
        #expect(PayClock.nfl(now: date(2026, 12, 21)).season == 2026)
        #expect(PayClock.nfl(now: date(2027, 2, 1)) == (2026, 1))
        #expect(PayClock.nfl(now: date(2027, 4, 1)) == (2027, 0))
    }

    @Test func awardEligibility() {
        // Two games of 15 to 19 minutes count, the third does not, and neither does a game of 9.
        let some = AwardEligibility(minutes: [34, 20, 19, 15, 17, 9], left: 60)
        #expect(some.counted == 4)
        #expect(some.short == 2)
        #expect(some.reach == 64)
        #expect(some.status == .out)
        #expect(AwardEligibility(counted: 5, left: 60).status == .open)
        #expect(AwardEligibility(counted: 20, left: 55).spare == 10)
        #expect(AwardEligibility(counted: 20, left: 55).missed == 7)
        #expect(AwardEligibility(counted: 65, left: 3).status == .eligible)
    }

    @Test func minutesOfTheSeason() throws {
        let log = JSON(try JSONSerialization.jsonObject(with: Data("""
        {"labels": ["MIN", "PTS"], "seasonTypes": [
          {"displayName": "2026-27 Regular Season", "categories": [
            {"events": [{"eventId": "1", "stats": ["37", "42"]}, {"eventId": "2", "stats": ["18", "9"]}]},
            {"events": [{"eventId": "3", "stats": ["31", "20"]}]}]},
          {"displayName": "2026-27 Preseason", "categories": [{"events": [{"eventId": "4", "stats": ["19", "15"]}]}]},
          {"displayName": "2025-26 Regular Season", "categories": [{"events": [{"eventId": "5", "stats": ["30", "15"]}]}]}]}
        """.utf8)))
        #expect(AwardEligibility.minutes(gamelog: log, season: "2026-27").sorted() == [18, 31, 37])
        #expect(AwardEligibility.minutes(gamelog: log, season: "2026-27", without: ["3"]).sorted() == [18, 37])
        #expect(AwardEligibility.minutes(gamelog: nil, season: "2026-27").isEmpty)
    }
}

@Suite struct TitlesTests {
    @Test func champions() throws {
        let champions = Titles.champions(html: try page("bbref-leagues"), teams: try directory())
        #expect(champions[2026] == "18")
        #expect(champions[2025] == "25")
        #expect(champions[2024] == "2")
        // The Sonics are the Thunder today.
        #expect(champions[1979] == "25")
        // The season being played has no champion, and the ABA's are not NBA titles.
        #expect(champions[2027] == nil)
        #expect(champions[1976] == nil)
    }

    @Test func gameLog() throws {
        let games = Titles.games(gamelog: try fixture("player-gamelog-2025"))
        #expect(!games.isEmpty)
        #expect(games == games.sorted { $0.date < $1.date })
        // All his games but the two of the All-Star weekend are the Thunder's.
        #expect(games.count { $0.teamID == "25" } >= games.count - 2)
        #expect(games.last?.teamID == "25")
        // The last game of 2024-25 is game 7 of the Finals, in June.
        #expect(games.last?.date.hasPrefix("2025-06") == true)
    }

    @Test func cupFinal() throws {
        let board = try JSON(data: Data("""
        {"events": [
          {"date": "2025-12-17T01:30Z", "competitions": [{"notes": [{"headline": "NBA Cup - Semifinals"}],
            "status": {"type": {"completed": true}}, "competitors": [{"winner": true, "team": {"id": "1"}}]}]},
          {"date": "2025-12-17T01:30Z", "competitions": [{"notes": [{"headline": "NBA Cup Championship"}],
            "status": {"type": {"completed": true}},
            "competitors": [{"winner": false, "team": {"id": "24"}}, {"winner": true, "team": {"id": "18"}}]}]}
        ]}
        """.utf8))
        #expect(Titles.cupFinal(scoreboard: board) == Titles.CupFinal(teamID: "18", date: "2025-12-17T01:30Z"))
        #expect(Titles.cupFinal(scoreboard: JSON(nil)) == nil)
    }

    @Test func wonWithHisTeam() throws {
        let card = try sga()
        let champions = [2025: "25", 2026: "18", 2019: "28"]
        let log = Titles.games(gamelog: try fixture("player-gamelog-2025"))
        let cups = [2025: Titles.CupFinal(teamID: "15", date: "2024-12-18T01:30Z"),
                    2026: Titles.CupFinal(teamID: "25", date: "2025-12-17T01:30Z")]
        #expect(Titles.candidates(career: card.career, champions: champions, cups: cups).nba == [2025])
        let titles = Titles.won(career: card.career, champions: champions, cups: cups, logs: [2025: log])
        #expect(titles.map(\.name) == ["NBA Champion", "NBA Cup Champion"])
        #expect(titles[0].seasons == ["2024-25"])
        // No game log for 2025-26: a season spent with that team only counts.
        #expect(titles[1].seasons == ["2025-26"])
    }

    @Test func tradedAwayBeforeTheTitle() {
        let career = [StatLine(label: "2024-25", teamID: "25"), StatLine(label: "2024-25", teamID: "7")]
        let log = [Titles.LogGame(date: "2024-11-01T00:00Z", teamID: "25"), Titles.LogGame(date: "2025-04-10T00:00Z", teamID: "7")]
        #expect(Titles.won(career: career, champions: [2025: "25"], cups: [:], logs: [2025: log]).isEmpty)
        // Traded to the champion: his.
        #expect(Titles.won(career: career, champions: [2025: "7"], cups: [:], logs: [2025: log]).map(\.name) == ["NBA Champion"])
        // The Cup counts where he was on the day of the final.
        let cup = [2025: Titles.CupFinal(teamID: "25", date: "2024-12-18T01:30Z")]
        #expect(Titles.won(career: career, champions: [:], cups: cup, logs: [2025: log]).map(\.name) == ["NBA Cup Champion"])
        // Without a log, two teams in the season is not enough to say.
        #expect(Titles.won(career: career, champions: [2025: "25"], cups: [:], logs: [:]).isEmpty)
    }

    @Test func oldSeasonsNamedByTheirEndYear() {
        let career = [StatLine(label: "1993", teamID: "4")]
        #expect(Titles.won(career: career, champions: [1993: "4"], cups: [:], logs: [:]).first?.seasons == ["1992-93"])
    }
}

@Suite struct TeamPageTests {
    func current() throws -> TeamPage {
        TeamPage(id: "25", info: try fixture("team-info"), roster: try fixture("team-roster"),
                 schedules: [2: try fixture("team-schedule2")], current: true)
    }

    @Test func page() throws {
        let page = try current()
        #expect(page.abbr == "OKC")
        #expect(page.name == "Oklahoma City Thunder")
        #expect(page.season == 2027)
        #expect(page.seasonLabel == "2026-27")
        #expect(page.record == "8-5")
        #expect(page.homeRecord == "5-0")
        #expect(page.roadRecord == "3-5")
        #expect(page.standing == "7th in Western Conference Division")
        #expect(page.subtitle == "8-5 · home 5-0 · away 3-5 · 7th in Western Conference Division")
        #expect(page.coach == "Mark Daigneault")
        #expect(!page.final)
    }

    @Test func roster() throws {
        let roster = try current().roster
        #expect(roster.count == 18)
        #expect(roster.first?.jersey == "2")
        // Players without a number come last.
        #expect(roster.suffix(2).allSatisfy { $0.jersey.isEmpty })
        #expect(roster.first?.name == "Shai Gilgeous-Alexander")
    }

    @Test func games() throws {
        let games = try current().games
        #expect(games.count == 80)
        let first = try #require(games.first)
        // Tipped off at 01:50 UTC on the 21st: the 20th for the NBA.
        #expect(first.day == "20261020")
        #expect(!first.atHome)
        #expect(first.opp.abbr == "SA")
        #expect(first.result == "W")
        #expect(first.resultText == "W 116–104")
        #expect(first.cupTag == nil)
        let cup = try #require(games.first { $0.cup != nil })
        #expect(cup.cupTag == "Cup")
        #expect(cup.opp.abbr == "MEM")
        let next = try #require(games.first { $0.state == .pre })
        #expect(next.resultText == nil)
        #expect(next.result == "")
    }

    @Test func pastSeason() throws {
        let page = TeamPage(id: "25", info: try fixture("team-info"), roster: try fixture("team-roster"),
                            schedules: [2: JSON(nil), 3: try fixture("team-schedule3-2026")], current: false)
        #expect(page.roster.isEmpty)
        #expect(page.standing == "")
        #expect(page.coach == "")
        #expect(page.games.count == 15)
        #expect(page.games.allSatisfy { $0.phase == 3 })
        #expect(page.games.first?.resultText == "W 119–84")
        // Playoff games are not in the record.
        #expect(page.record == "")
        #expect(page.final)
    }

    @Test func resultText() {
        var game = TeamGame(us: TeamGameSide(JSON(nil)), opp: TeamGameSide(JSON(nil)))
        game.us.score = "98"
        game.opp.score = "110"
        game.state = .post
        game.result = "L"
        game.detail = "Final/OT"
        #expect(game.resultText == "L 98–110 OT")
        game.state = .live
        game.detail = "Q3 5:12"
        #expect(game.resultText == "Q3 5:12  98–110")
        game.note = "NBA Cup Championship"
        #expect(game.cupTag == "Cup final")
        game.note = "NBA Cup - Quarterfinals"
        #expect(game.cupTag == "Cup QF")
    }

    @Test func easternDay() throws {
        let night = try Date("2026-10-22T02:00:00Z", strategy: .iso8601)
        let afternoon = try Date("2026-10-22T18:00:00Z", strategy: .iso8601)
        #expect(GameDay.eastern(night) == "20261021")
        #expect(GameDay.eastern(afternoon) == "20261022")
    }
}

@Suite struct InjuryTests {
    @Test func leagueList() throws {
        let injuries = Injuries.parse(try fixture("injuries"))
        let holmgren = try #require(injuries["4433255"])
        #expect(holmgren.status == "Out")
        #expect(holmgren.type == "Knee")
        #expect(holmgren.returnDay == "20270102")
        #expect(holmgren.summary == "Out · Knee")
        #expect(holmgren.returnText == "Sat 2 Jan")
        #expect(holmgren.short == "Out · 2 Jan")
        #expect(!holmgren.seasonEnding)
        let flemings = try #require(injuries["5149077"])
        #expect(flemings.short == "Day-To-Day · 15 Nov")
    }

    @Test func seasonEndingAndUnknown() throws {
        let ended = Injury(try JSON(data: Data(#"{"status": "Out", "details": {"type": "Knee", "returnDate": "2027-07-01", "fantasyStatus": {"abbreviation": "OFS"}}}"#.utf8)))
        #expect(ended.returnText == "Out for the season")
        #expect(ended.short == "Out · season")
        let unknown = Injury(try JSON(data: Data(#"{"status": "Out"}"#.utf8)))
        #expect(unknown.returnText == nil)
        #expect(unknown.short == "Out")
        #expect(unknown.summary == "Out")
    }

    @Test func onAPlayerCard() throws {
        let bio = try JSON(data: Data(#"""
        {"athlete": {"displayName": "Tyrese Haliburton", "injuries": [{"status": "Out", "date": "2026-11-11T22:29:00.000+00:00",
          "details": {"type": "Hamstring", "returnDate": "2026-11-22T00:00:00.000+00:00", "fantasyStatus": {"abbreviation": "OUT"}}}]}}
        """#.utf8))
        let card = PlayerCard(id: "1", bio: bio, overview: nil, stats: nil, teams: [:])
        #expect(card.injury == "Out · Hamstring")
        #expect(card.injuryReturn == "Sun 22 Nov")
        #expect(try sga().injuryReturn == nil)
    }

    @Test func onARoster() throws {
        let page = TeamPage(id: "25", info: try fixture("team-info"), roster: try fixture("team-roster"),
                            schedules: [2: try fixture("team-schedule2")], current: true,
                            injuries: Injuries.parse(try fixture("injuries")))
        #expect(page.roster.first { $0.name == "Chet Holmgren" }?.injury == "Out · 2 Jan")
        #expect(page.roster.first { $0.name == "Shai Gilgeous-Alexander" }?.injury == "")
        // Without the league's list, the roster still says who is hurt.
        let plain = TeamPage(id: "25", info: try fixture("team-info"), roster: try fixture("team-roster"),
                             schedules: [2: try fixture("team-schedule2")], current: true)
        #expect(plain.roster.first { $0.name == "Chet Holmgren" }?.injury == "Out")
    }
}

@Suite struct SearchTests {
    @Test func parse() throws {
        let found = Search.parse(try fixture("search-jordan"))
        // Only the NBA: no Jordan Love, no Jordan's soccer team.
        #expect(found.teams.isEmpty)
        #expect(found.players.count == 5)
        #expect(found.players[0].name == "Michael Jordan")
        #expect(found.players[0].target == "1035")
        #expect(found.players[0].subtitle == "Washington Wizards")
    }

    @Test func retiredPlayersSaySo() throws {
        let found = Search.parse(try fixture("search-jordan"))
        let results = Search.merge(teams: [], players: found.players, status: ["1035": "Inactive", "4277956": "Active"])
        #expect(results[0].subtitle == "Retired")
        #expect(results[1].subtitle == "New Orleans Pelicans")
        #expect(results.allSatisfy { $0.image != nil })
    }

    @Test func oldFranchiseNames() throws {
        let teams = try directory()
        let sonics = Search.aliases("Sonics", teams: teams, known: [])
        #expect(sonics.map(\.name) == ["Seattle SuperSonics"])
        #expect(sonics[0].target == "25")
        #expect(sonics[0].subtitle == "Now the Oklahoma City Thunder")
        #expect(Search.aliases("bobcats", teams: teams, known: []).first?.subtitle == "Now the Charlotte Hornets")
        #expect(Search.aliases("New Jersey Nets", teams: teams, known: []).map(\.name) == ["New Jersey Nets"])
        // The team is already in the results, or the query is too short to mean anything.
        #expect(Search.aliases("sonics", teams: teams, known: ["25"]).isEmpty)
        #expect(Search.aliases("ne", teams: teams, known: []).isEmpty)
        #expect(Search.aliases("lebron", teams: teams, known: []).isEmpty)
    }

    @Test func limit() {
        let players = (0..<20).map { SearchResult(kind: .player, target: "\($0)", name: "P\($0)") }
        #expect(Search.merge(teams: [], players: players, status: [:]).count == 10)
    }
}

@Suite struct DiskCacheTests {
    @Test func roundTrip() {
        let cache = DiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        #expect(cache.load([String].self, "a/b") == nil)
        cache.save(["x", "y"], "a/b")
        #expect(cache.load([String].self, "a/b")?.value == ["x", "y"])
        #expect(cache.fresh([String].self, "a/b", maxAge: 60) == ["x", "y"])
        #expect(cache.fresh([String].self, "a/b", maxAge: 0) == nil)
        try? FileManager.default.removeItem(at: cache.directory)
    }

    @Test func whatItWeighsAndClearing() {
        let cache = DiskCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        #expect(cache.sizes().isEmpty)
        cache.save(["x"], "teams")
        cache.save(Array(repeating: "x", count: 5000), "nfl/teams")
        cache.save(["y"], "nfl/players/1")
        let sizes = cache.sizes()
        #expect(Set(sizes.keys) == ["teams.json", "nfl"])
        #expect(sizes["nfl", default: 0] > sizes["teams.json", default: 0])
        cache.remove(["nfl"])
        #expect(Set(cache.sizes().keys) == ["teams.json"])
        #expect(cache.load([String].self, "teams")?.value == ["x"])
        cache.remove()
        #expect(cache.sizes().isEmpty)
        try? FileManager.default.removeItem(at: cache.directory)
    }
}

@Suite struct LocalSearchTests {
    func thunder() throws -> [SearchResult] {
        let team = try #require(try directory().first { $0.abbr == "OKC" })
        return Search.roster(try fixture("team-roster"), team: team)
    }

    @Test func rosterBecomesResults() throws {
        let everyone = try thunder()
        let players = everyone.filter { $0.kind == .player }
        #expect(players.count == 18)
        // The head coach comes with them, by his team: his page is found from it.
        let coach = try #require(everyone.last)
        #expect(coach.kind == .coach)
        #expect(coach.name == "Mark Daigneault")
        #expect(coach.target == "25")
        #expect(coach.subtitle == "Head coach · Thunder")
        let caruso = try #require(players.first { $0.name == "Alex Caruso" })
        #expect(caruso.target == "2991350")
        #expect(caruso.kind == .player)
        #expect(caruso.subtitle == "Thunder · #9 · G")
        #expect(caruso.image?.absoluteString == "https://a.espncdn.com/i/headshots/nba/players/full/2991350.png")
        // No number yet: the line does without it.
        #expect(players.first { $0.name == "Nique Clifford" }?.subtitle == "Thunder · G")
    }

    @Test func everyWordStartsAWordOfTheName() throws {
        let teams = try directory(), players = try thunder()
        func names(_ query: String) -> [String] {
            Search.local(query, teams: teams, players: players).filter { $0.kind == .player }.map(\.name)
        }
        // Last names first, then the others, by name.
        #expect(names("will") == ["Jalen Williams", "Jaylin Williams", "Kenrich Williams"])
        #expect(names("ja") == ["Jalen Williams", "Jared McCain", "Jaylin Williams"])
        #expect(names("ja wi") == ["Jalen Williams", "Jaylin Williams"])
        #expect(names("gilgeous") == ["Shai Gilgeous-Alexander"])
        #expect(names("SHAI  alex") == ["Shai Gilgeous-Alexander"])
        #expect(names("topić") == ["Nikola Topic"])
        #expect(names("s").isEmpty)
        #expect(names("zzz").isEmpty)
    }

    @Test func teamsComeFirst() throws {
        let teams = try directory(), players = try thunder()
        let found = Search.local("th", teams: teams, players: players)
        #expect(found.first?.name == "Oklahoma City Thunder")
        #expect(found.first?.kind == .team)
        #expect(found.dropFirst().map(\.name) == ["Thomas Sorber"])
        #expect(Search.local("okc", teams: teams, players: players).map(\.name) == ["Oklahoma City Thunder"])
        // Coaches after the players.
        #expect(Search.local("ma", teams: [], players: players).map(\.name) == ["Aday Mara", "Mark Daigneault"])
        #expect(Search.local("los ang", teams: teams, players: []).map(\.name) == ["Los Angeles Lakers"])
    }

    @Test func remoteGoesUnderLocal() throws {
        let local = [SearchResult(kind: .player, target: "1", name: "A"), SearchResult(kind: .team, target: "1", name: "T")]
        let remote = [SearchResult(kind: .player, target: "2", name: "B"), SearchResult(kind: .player, target: "1", name: "A again")]
        #expect(Search.join(local: local, remote: remote).map(\.name) == ["A", "T", "B"])
    }

    @Test func daySpans() {
        #expect(GameDay.key("20261231", plus: 1) == "20270101")
        #expect(GameDay.key("20270301", plus: -1) == "20270228")
        #expect(GameDay.month("20261114") == "November 2026")
        #expect(GameDay.parts("20261114").weekday == "Sat")
        #expect(GameDay.parts("20261114").day == 14)
    }

    @Test func teamColours() throws {
        let hawks = try #require(try directory().first { $0.abbr == "ATL" })
        #expect(hawks.color == "c8102e")
        #expect(hawks.alternateColor == "fdb927")
    }
}

@Suite struct NBAGamesTests {
    @Test func dayPage() {
        #expect(NBAGames.dayURL("20261213")?.absoluteString == "https://www.nba.com/games?date=2026-12-13")
        #expect(NBAGames.dayURL("today") == nil)
    }

    @Test func gamesOfTheDay() throws {
        let pages = NBAGames.pages(html: try page("nba-games-20261213"))
        #expect(pages.count == 6)
        #expect(pages[NBAGames.key(away: "Raptors", home: "Thunder")] == "https://www.nba.com/game/tor-vs-okc-0022600350")
        // ESPN says NO and SA where NBA.com says NOP and SAS: the nicknames are the same.
        #expect(pages[NBAGames.key(away: "Pelicans", home: "Kings")] == "https://www.nba.com/game/nop-vs-sac-0022600354")
        #expect(pages[NBAGames.key(away: "Thunder", home: "Raptors")] == nil)
    }

    @Test func aPageWithoutGames() {
        #expect(NBAGames.pages(html: "<html><body>Access Denied</body></html>").isEmpty)
        #expect(NBAGames.pages(html: "<script id=\"__NEXT_DATA__\" type=\"application/json\">{}</script>").isEmpty)
    }
}

func xml(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "xml", subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

@Suite struct NewsTests {
    @Test func espnTeamNews() throws {
        let articles = News.espnList(try fixture("news-team"), teamID: "2")
        // The video is left out.
        #expect(articles.count == 5)
        let first = try #require(articles.first)
        #expect(first.id == "espn:50776378")
        #expect(first.source == "ESPN")
        #expect(first.title == "How an NBA Cup run turned around the Boston Celtics' season")
        #expect(first.byline == "Jamal Collier")
        #expect(first.kind == "")
        #expect(first.teamID == "2")
        #expect(first.published == Game.tipoff("2026-12-14T13:28:44Z"))
        #expect(first.content?.absoluteString == "https://content.core.api.espn.com/v1/sports/news/50776378")
        #expect(first.link?.host() == "www.espn.com")
        #expect(first.image != nil)
        #expect(first.body == nil)
        #expect(articles.map(\.kind) == ["", "", "Preview", "Recap", ""])
    }

    @Test func headlinesLeaveOutPreviewsAndRecaps() throws {
        let headlines = News.headlines(try fixture("news-team"))
        #expect(headlines.map(\.id) == ["espn:50776378", "espn:50771971", "espn:50755606"])
        #expect(headlines.allSatisfy { $0.teamID.isEmpty })
        #expect(News.headlines(try fixture("news-team"), limit: 2).count == 2)
    }

    @Test func aGameHasItsOwnArticle() throws {
        let article = try #require(BoxScore(try fixture("summary-pre")).article)
        #expect(article.kind == "Preview")
        #expect(article.title == "Boston plays Washington, seeks 7th straight win")
        #expect(article.body?.contains("BOTTOM LINE") == true)
        #expect(BoxScore(try fixture("summary-401909299")).article == nil)
    }

    @Test func blogFeed() throws {
        let articles = News.atom(try xml("blog-feed"), source: "CelticsBlog", teamID: "2")
        #expect(articles.count == 3)
        let first = try #require(articles.first)
        #expect(first.title == "Celtics injury report reveals team will be shorthanded vs. Wizards")
        #expect(first.byline == "Noa Dalzell")
        #expect(first.source == "CelticsBlog")
        #expect(first.link?.absoluteString == "https://www.celticsblog.com/boston-celtics-news/152165/celtics-wizards-injury-report-payton-pritchard-jayson-tatum")
        #expect(first.published == Game.tipoff("2026-12-14T17:42:08Z"))
        #expect(first.summary.hasPrefix("BOSTON — The Celtics will be without Jayson Tatum"))
        #expect(first.summary.hasSuffix("…"))
        #expect(first.image?.host() == "platform.celticsblog.com")
        #expect(first.body?.contains("<p") == true)
        // Curly quotes in a title come as entities or as themselves.
        #expect(articles[2].title.contains("“banner,”"))
        #expect(News.blogFeed("BOS")?.absoluteString == "https://www.celticsblog.com/rss/index.xml")
        #expect(News.blogFeed("OKC") == nil)
    }

    @Test func articlesOfAGame() {
        func article(_ id: String, _ title: String, team: String, hours: Double) -> Article {
            var article = Article()
            article.id = id
            article.title = title
            article.teamID = team
            article.published = Date(timeIntervalSince1970: 1_000_000 + hours * 3600)
            return article
        }
        let tipoff = Date(timeIntervalSince1970: 1_000_000)
        let own = article("own", "Boston plays Washington", team: "", hours: -10)
        let others = [
            article("a", "Tatum rests again", team: "2", hours: -5),
            article("b", "Celtics visit the Wizards short-handed", team: "2", hours: -20),
            article("a", "Tatum rests again", team: "27", hours: -5),
            article("old", "A trade from last month", team: "27", hours: -24 * 20),
            article("c", "Wizards find a rhythm", team: "27", hours: -2),
            article("own", "Boston plays Washington", team: "2", hours: -10),
        ]
        let shown = News.forGame(own: own, others: others, tipoff: tipoff, nicknames: ["2": "Celtics", "27": "Wizards"])
        // The game's own first, then the one that names the other team, then the latest first.
        #expect(shown.map(\.id) == ["own", "b", "c", "a"])
    }
}

@Suite struct ArticleHTMLTests {
    @Test func paragraphsAndStress() {
        let blocks = ArticleHTML.blocks("<p>The <strong>Celtics</strong> won &mdash; <em>again</em>.</p>\n<p><photo1></p><h2>Next</h2><p>See <a href=\"http://www.espn.com/nba/player/_/id/4065648/jayson-tatum\">Jayson Tatum</a>&#8217;s night.</p>")
        #expect(blocks.count == 3)
        #expect(blocks[0] == .paragraph([
            ArticleSpan(text: "The "), ArticleSpan(text: "Celtics", bold: true), ArticleSpan(text: " won — "),
            ArticleSpan(text: "again", italic: true), ArticleSpan(text: "."),
        ]))
        #expect(blocks[1] == .heading([ArticleSpan(text: "Next")]))
        #expect(blocks[2] == .paragraph([
            ArticleSpan(text: "See "),
            ArticleSpan(text: "Jayson Tatum", link: URL(string: "https://www.espn.com/nba/player/_/id/4065648/jayson-tatum")),
            ArticleSpan(text: "’s night."),
        ]))
    }

    @Test func quotesListsAndRules() {
        let blocks = ArticleHTML.blocks("<blockquote><p>We played hard.</p></blockquote><hr><ul><li>One</li><li>Two</li></ul><script>var a = '<p>no</p>';</script><p>End</p>")
        #expect(blocks == [
            .quote([ArticleSpan(text: "We played hard.")]), .rule,
            .item([ArticleSpan(text: "One")]), .item([ArticleSpan(text: "Two")]),
            .paragraph([ArticleSpan(text: "End")]),
        ])
    }

    @Test func picturesAndCaptions() {
        let html = "<figure><img alt=\"\" src=\"https://example.com/a.jpg?quality=90&#038;strip=all\" /><figcaption>Tatum looks on. NOTE TO USER: legal text (Photo by X)</figcaption></figure><h2><img class=\"floatleft\" src=\"http://a.espncdn.com/i/teamlogos/nba/500/bos.png\" width=\"50\">Celtics</h2><p><img src=\"https://example.com/small.png\" width=\"40\"></p>"
        let blocks = ArticleHTML.blocks(html)
        #expect(blocks == [
            .image(URL(string: "https://example.com/a.jpg?quality=90&strip=all")!, "Tatum looks on."),
            .heading([ArticleSpan(text: "Celtics")]),
        ])
    }

    @Test func aStoryWithoutTags() throws {
        let article = try #require(BoxScore(try fixture("summary-pre")).article)
        let blocks = ArticleHTML.blocks(try #require(article.body))
        #expect(blocks.count > 5)
        #expect(blocks.allSatisfy { if case .paragraph = $0 { true } else { false } })
        #expect(blocks[0].text.hasPrefix("Washington Wizards (9-16, 12th in the Eastern Conference) vs. Boston Celtics"))
        #expect(blocks[1].text == "Boston; Monday, 7:30 p.m. EST")
    }

    @Test func espnStory() throws {
        let blocks = ArticleHTML.blocks(try #require(News.espnStory(try fixture("news-story"))))
        #expect(blocks.count > 20)
        // The text opens on its first photo.
        guard case .image(let url, let caption)? = blocks.first else {
            Issue.record("The story starts with its picture")
            return
        }
        #expect(url.absoluteString == "https://a.espncdn.com/photo/2026/1214/r1759991_1296x729_16-9.jpg")
        #expect(caption.hasPrefix("Daniss Jenkins is set up for success on Monday"))
        #expect(blocks[1].text.hasPrefix("The NBA tips off this week with a huge, 11-game slate."))
        #expect(blocks.contains(.rule))
        #expect(blocks.contains { if case .heading(let spans) = $0 { spans.first?.text == "Fantasy stream team" } else { false } })
        #expect(ArticleHTML.minutes(blocks) > 3)
    }

    @Test func photosSetInTheText() throws {
        let blocks = ArticleHTML.blocks(try #require(News.espnStory(try fixture("news-story-photos"))))
        // "<photo2>" is the second picture of the article, between two paragraphs.
        let index = try #require(blocks.firstIndex { if case .image = $0 { true } else { false } })
        guard case .image(let url, let caption) = blocks[index] else { return }
        #expect(url.absoluteString == "https://a.espncdn.com/photo/2026/1215/r1760212_600x400_3-2.jpg")
        #expect(caption.hasPrefix("\"I’m never starstruck,\" Grizzlies second-year guard Cedric Coward said"))
        #expect(caption.hasSuffix("Grant Burke/NBAE via Getty Images"))
        #expect(blocks[index - 1].text.hasSuffix("when Curry starts and finishes a game."))
        #expect(blocks[index + 1].text.hasPrefix("\"He was making shots from all over,\" Curry said"))
        #expect(blocks.filter { if case .image = $0 { true } else { false } }.count == 1)
    }

    @Test func graphicsSetInTheText() throws {
        let blocks = ArticleHTML.blocks(try #require(News.espnStory(try fixture("news-story-graphics"))))
        // Two of ESPN's own tables, shown as a browser would, then a chart that is also a picture.
        let embeds = blocks.compactMap { if case .embed(let html, let height) = $0 { (html, height) } else { nil } }
        #expect(embeds.count == 2)
        #expect(embeds[0].0.contains("<vs-heatmap") && embeds[0].0.contains("heatmap_nba-draft-starting-odds.json"))
        #expect(embeds[0].1 == 710)
        #expect(embeds[1].0.contains("heatmap_nba-draft-final-odds.json"))
        #expect(blocks.contains(.image(URL(string: "https://datawrapper.dwcdn.net/097h6/full.png")!, "")))
        // The bar ESPN draws between two parts is not a picture of the article.
        #expect(blocks.filter { if case .image = $0 { true } else { false } }.count == 1)
        // Each where the text calls for it.
        let chart = try #require(blocks.firstIndex(of: .image(URL(string: "https://datawrapper.dwcdn.net/097h6/full.png")!, "")))
        #expect(blocks[chart - 1].text.hasSuffix("in inverse order of their regular-season records."))
    }

    @Test func videosPostsAndTables() throws {
        let video = News.embed("<iframe width=\"560\" height=\"315\" src=\"https://www.youtube.com/embed/R_CcwUM-WU4?si=z1\" title=\"YouTube video player\"></iframe>", height: 315)
        #expect(ArticleHTML.blocks(video) == [.video(
            poster: URL(string: "https://i.ytimg.com/vi/R_CcwUM-WU4/hqdefault.jpg")!,
            link: URL(string: "https://www.youtube.com/watch?v=R_CcwUM-WU4")!)])

        let post = News.embed("<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">What a night.</p>&mdash; Someone (@someone) <a href=\"https://twitter.com/someone/status/1\">December 14, 2026</a></blockquote> <script async src=\"https://platform.twitter.com/widgets.js\"></script>", height: 0)
        let quoted = ArticleHTML.blocks(post)
        #expect(quoted.count == 2)
        #expect(quoted[0] == .quote([ArticleSpan(text: "What a night.")]))
        #expect(quoted[1].text == "— Someone (@someone) December 14, 2026")

        let json = try JSON(data: Data(#"{"type": "Module", "moduleType": "table", "headline": "DPOY Odds", "json": {"header": ["Player", "Odds"], "body": [["<a href=\"http://www.espn.com/nfl/player/_/id/1/a-b\">A B</a>", "+150"], ["C D", "+300"]]}}"#.utf8))
        guard case .embed(let html, let height)? = ArticleHTML.blocks(News.inline(json)).first else {
            Issue.record("A table is shown as the web would")
            return
        }
        #expect(height == 0)
        #expect(html.hasPrefix("<h4>DPOY Odds</h4>"))
        #expect(html.contains("<thead><tr><th>Player</th><th>Odds</th></tr></thead>"))
        #expect(html.contains("<td>C D</td><td>+300</td>"))

        // A box that only sends the reader elsewhere is left out.
        let promo = try JSON(data: Data(#"{"type": "Module", "moduleType": "default", "headline": "Try the new NBA trade builder"}"#.utf8))
        #expect(News.inline(promo).isEmpty)
    }

    @Test func aLargePhotoIsAskedForSmaller() throws {
        let json = try JSON(data: Data(#"{"type": "header", "width": 2000, "height": 2396, "url": "https://a.espncdn.com/photo/2026/1207/r1756841_2000x2396cc.jpg"}"#.utf8))
        #expect(ArticleHTML.blocks(News.photo(json)) == [
            .image(URL(string: "https://a.espncdn.com/combiner/i?img=/photo/2026/1207/r1756841_2000x2396cc.jpg&w=1080")!, ""),
        ])
    }

    @Test func onePictureInTwoSizes() throws {
        let small = try #require(URL(string: "https://a.espncdn.com/photo/2026/1215/r1760211_600x400_3-2.jpg"))
        let large = try #require(URL(string: "https://a.espncdn.com/photo/2026/1215/r1760211_1296x729_16-9.jpg"))
        let other = try #require(URL(string: "https://a.espncdn.com/photo/2026/1215/r1760212_600x400_3-2.jpg"))
        #expect(News.samePicture(small, large))
        #expect(!News.samePicture(small, other))
        #expect(News.storyURL(URL(string: "https://content.core.api.espn.com/v1/sports/news/50685952")!).absoluteString
            == "https://content.core.api.espn.com/v1/sports/news/50685952?enable=inlines")
    }

    @Test func blogArticle() throws {
        let article = try #require(News.atom(try xml("blog-feed"), source: "CelticsBlog", teamID: "2").first)
        let blocks = ArticleHTML.blocks(try #require(article.body))
        guard case .image(let url, let caption)? = blocks.first else {
            Issue.record("The article starts with its picture")
            return
        }
        #expect(url == article.image)
        #expect(caption.hasPrefix("WASHINGTON, DC - NOVEMBER 24: Jayson Tatum"))
        #expect(!caption.contains("NOTE TO USER"))
        #expect(blocks[1].text.hasPrefix("BOSTON — The Celtics will be without Jayson Tatum"))
    }

    @Test func entities() {
        #expect(ArticleHTML.decode("Jokic&#x107; &amp; Don&#269;i&cacute; &unknown;") == "Jokicć & Dončić &unknown;")
        #expect(ArticleHTML.plain("<b>Five straight</b>,  a &#8220;banner&#8221;") == "Five straight, a “banner”")
    }
}

@Suite struct LeadersTests {
    @Test func scorers() throws {
        let leaders = Leaders.parse(try fixture("leaders-points"), stat: .points)
        #expect(leaders.count == 6)
        let first = try #require(leaders.first)
        #expect(first.rank == 1)
        #expect(first.name == "Luka Doncic")
        #expect(first.athlete == "3945274")
        #expect(first.team == "LAL")
        #expect(first.teamID == "13")
        #expect(first.pos == "G")
        #expect(first.value == "35.9")
        #expect(first.games == "21")
        #expect(first.headshot?.absoluteString == "https://a.espncdn.com/i/headshots/nba/players/full/3945274.png")
        #expect(first.logo?.absoluteString == "https://a.espncdn.com/i/teamlogos/nba/500/lal.png")
        #expect(leaders.map(\.rank) == [1, 2, 3, 4, 5, 6])
    }

    @Test func anotherFigureOfTheSameTable() throws {
        // The table was sorted on points: its ranks are those of the points, so the place in it is used.
        let rebounders = Leaders.parse(try fixture("leaders-points"), stat: .rebounds)
        #expect(rebounders.count == 6)
        #expect(rebounders[0].name == "Luka Doncic")
        #expect(Double(rebounders[0].value) != nil)
        #expect(Leaders.parse(JSON(["athletes": [], "categories": []]), stat: .points).isEmpty)
    }

    @Test func addresses() {
        #expect(Leaders.url(.points).absoluteString.hasSuffix("?isqualified=true&page=1&limit=25&sort=offensive.avgPoints%3Adesc"))
        #expect(Leaders.url(.rebounds, season: 2016).absoluteString.hasSuffix("&sort=general.avgRebounds%3Adesc&season=2016&seasontype=2"))
        // Every figure has a title, a unit and a column of its own.
        #expect(Set(LeaderStat.allCases.map(\.title)).count == LeaderStat.allCases.count)
        #expect(Set(LeaderStat.allCases.map { "\($0.column.group).\($0.column.name)" }).count == LeaderStat.allCases.count)
    }
}
