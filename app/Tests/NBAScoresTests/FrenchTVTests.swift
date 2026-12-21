import Foundation
import Testing
@testable import NBAKit

@Suite struct FrenchTVTests {
    private func game(_ away: String, _ awayNick: String, _ home: String, _ homeNick: String, _ date: String) -> Game {
        var game = Game()
        game.date = Game.tipoff(date)!
        game.away.team.fullName = away
        game.away.team.nick = awayNick
        game.away.team.name = awayNick
        game.home.team.fullName = home
        game.home.team.nick = homeNick
        game.home.team.name = homeNick
        return game
    }

    private func airings() throws -> [Airing] {
        FrenchTV.airings(try fixture("french-guide"))
    }

    @Test func theLiveGamesOfADay() throws {
        let airings = try airings()
        // Reruns, the RedZone, the Euroleague and the German RTL are left out.
        #expect(airings.map(\.event) == [
            "Minnesota Wild / Montréal Canadiens", "Chicago Blackhawks / Ottawa Senators",
            "New York Giants / Cleveland Browns", "Toronto Raptors / Houston Rockets",
            "Las Vegas Raiders / Denver Broncos", "Miami Heat / Sacramento Kings",
        ])
        #expect(airings.map(\.channel) == ["beIN MAX 4", "beIN MAX 8", "beIN 2", "beIN 3", "beIN 2", "beIN 1"])
        #expect(airings.map(\.league) == ["NHL", "NHL", "NFL", "NBA", "NFL", "NBA"])
        #expect(airings[3].start == Game.tipoff("2026-12-20T20:40Z"))
    }

    @Test func theChannelOfAGame() throws {
        let airings = try airings()
        // The programme starts ten minutes after the hour ESPN gives.
        let raptors = game("Houston Rockets", "Rockets", "Toronto Raptors", "Raptors", "2026-12-20T20:30Z")
        #expect(FrenchTV.channels(for: raptors, league: .nba, in: airings) == ["beIN 3"])
        let heat = game("Sacramento Kings", "Kings", "Miami Heat", "Heat", "2026-12-20T23:00Z")
        #expect(FrenchTV.channels(for: heat, league: .nba, in: airings) == ["beIN 1"])
        // The guide writes Montreal with its accent, and the visitors first here.
        let wild = game("Montreal Canadiens", "Canadiens", "Minnesota Wild", "Wild", "2026-12-20T00:00Z")
        #expect(FrenchTV.channels(for: wild, league: .nhl, in: airings) == ["beIN MAX 4"])
        let senators = game("Chicago Blackhawks", "Blackhawks", "Ottawa Senators", "Senators", "2026-12-20T13:00Z")
        #expect(FrenchTV.channels(for: senators, league: .nhl, in: airings) == ["beIN MAX 8"])
        let raiders = game("Denver Broncos", "Broncos", "Las Vegas Raiders", "Raiders", "2026-12-20T21:25Z")
        #expect(FrenchTV.channels(for: raiders, league: .nfl, in: airings) == ["beIN 2"])
    }

    @Test func aGameNoChannelShows() throws {
        let airings = try airings()
        let nets = game("Washington Wizards", "Wizards", "Brooklyn Nets", "Nets", "2026-12-20T20:00Z")
        #expect(FrenchTV.channels(for: nets, league: .nba, in: airings).isEmpty)
        // Only RTL shows this one, in German.
        let panthers = game("Cincinnati Bengals", "Bengals", "Carolina Panthers", "Panthers", "2026-12-20T18:00Z")
        #expect(FrenchTV.channels(for: panthers, league: .nfl, in: airings).isEmpty)
        // The Kings of another league, and the same teams on another day.
        let kings = game("Los Angeles Kings", "Kings", "Miami Heat", "Heat", "2026-12-20T23:00Z")
        #expect(FrenchTV.channels(for: kings, league: .nhl, in: airings).isEmpty)
        let later = game("Sacramento Kings", "Kings", "Miami Heat", "Heat", "2026-12-22T23:00Z")
        #expect(FrenchTV.channels(for: later, league: .nba, in: airings).isEmpty)
    }

    @Test func teamsAsTheGuideWritesThem() {
        let lakers = game("Los Angeles Lakers", "Lakers", "Philadelphia 76ers", "76ers", "2026-12-26T01:00Z")
        #expect(FrenchTV.names("LA Lakers / Philadelphia 76ers", lakers))
        // A nickname cut short: the city tells the team, the other one's nickname the game.
        let vikings = game("Minnesota Vikings", "Vikings", "New England Patriots", "Patriots", "2026-12-25T22:15Z")
        #expect(FrenchTV.names("New England Patriots / Minnesota Viking", vikings))
        // "Kings" is not in "Vikings".
        let sacramento = game("Sacramento Kings", "Kings", "New England Patriots", "Patriots", "2026-12-25T22:15Z")
        #expect(!FrenchTV.names("New England Patriots / Minnesota Vikings", sacramento))
        // Two cities are not enough.
        let clippers = game("LA Clippers", "Clippers", "New York Knicks", "Knicks", "2026-12-25T22:15Z")
        #expect(!FrenchTV.names("New York Giants / LA Rams", clippers))
    }

    @Test func theDaysOfTheGuide() {
        // 00:10 in Paris on the 20th is still the 19th in Greenwich.
        #expect(FrenchTV.days(for: Game.tipoff("2026-12-19T23:10Z")!) == ["20261219", "20261220"])
        #expect(FrenchTV.days(for: Game.tipoff("2026-12-20T02:00Z")!) == ["20261220"])
        // A programme that starts before midnight for a game that starts at midnight.
        #expect(FrenchTV.days(for: Game.tipoff("2026-12-20T00:00Z")!) == ["20261219", "20261220"])
    }

    @Test func theGamesTheGuideCanHave() {
        let now = Game.tipoff("2026-12-19T22:00Z")!
        var game = game("Sacramento Kings", "Kings", "Miami Heat", "Heat", "2026-12-20T23:00Z")
        #expect(FrenchTV.covers(game, now: now))
        game.state = .post
        #expect(!FrenchTV.covers(game, now: now))
        game.state = .pre
        game.date = Game.tipoff("2027-01-05T23:00Z")!
        #expect(!FrenchTV.covers(game, now: now))
    }
}
