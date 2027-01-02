import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// The pages of MLB on Apple TV.
struct TVMLBRouteView: View {
    let route: MLBRoute
    @Environment(MLBModel.self) private var mlb

    var body: some View {
        switch route {
        case .game(let id): TVMLBGamePage(id: id)
        case .team(let id): TVMLBTeamPage(id: id)
        case .player(let id): TVAthletePage(store: mlb, id: id)
        case .day(let day): TVMLBDayPage(day: day)
        }
    }
}

/// What the pages of baseball share.
enum TVMLB {
    /// ESPN's photo of a player, by his id there.
    static func headshot(_ athlete: String) -> URL? {
        athlete.isEmpty ? nil : URL(string: "https://a.espncdn.com/i/headshots/mlb/players/full/\(athlete).png")
    }

    /// The page of a player, when ESPN says who he is.
    static func player(_ athlete: String) -> Route? {
        athlete.isEmpty ? nil : .mlb(.player(athlete))
    }
}
