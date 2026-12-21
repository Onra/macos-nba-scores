import SwiftUI

/// The page of an NFL route, or of college football's, whose model stands for the NFL's here.
struct NFLRouteView: View {
    let route: NFLRoute
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        switch route {
        case .game(let id): NFLGameView(id: id)
        case .team(let id): NFLTeamView(id: id)
        case .player(let id): AthleteView(id: id).environment(nfl as LeagueStore)
        case .week(let id): NFLWeekView(week: id)
        }
    }
}
