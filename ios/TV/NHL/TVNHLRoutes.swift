import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// The page of an NHL route on Apple TV.
struct TVNHLRouteView: View {
    let route: NHLRoute
    @Environment(NHLModel.self) private var nhl

    var body: some View {
        switch route {
        case .game(let id): TVNHLGamePage(id: id)
        case .team(let id): TVNHLTeamPage(id: id)
        case .player(let id): TVAthletePage(store: nhl, id: id)
        case .day(let day): TVNHLDayPage(day: day)
        }
    }
}

/// What the NHL pages share: where a player's photo is, how a figure reads.
enum TVNHL {
    /// ESPN's photo of a player, by his id there.
    static func headshot(_ athlete: String) -> URL? {
        athlete.isEmpty ? nil : URL(string: "https://a.espncdn.com/i/headshots/nhl/players/full/\(athlete).png")
    }

    /// Where a line about a player leads: his page, when ESPN says who he is.
    static func player(_ athlete: String) -> Route? {
        athlete.isEmpty ? nil : .nhl(.player(athlete))
    }

    /// 1 -> "1st", 22 -> "22nd"
    static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }
}
