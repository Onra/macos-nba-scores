import SwiftUI

/// The page of an NFL route.
struct NFLRouteView: View {
    let route: NFLRoute

    var body: some View {
        switch route {
        case .game(let id): NFLGameView(id: id)
        case .team(let id): NFLTeamView(id: id)
        case .player(let id): NFLPlayerView(id: id)
        case .week(let id): NFLWeekView(week: id)
        }
    }
}
