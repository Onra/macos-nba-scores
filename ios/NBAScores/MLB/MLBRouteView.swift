import SwiftUI

/// A page of Major League Baseball pushed on a tab's stack.
enum MLBRoute: Hashable {
    case game(String)
    case team(String)
    case player(String)
    /// What stood out in the games of a day, by the day's key.
    case day(String)
}

/// The page of an MLB route.
struct MLBRouteView: View {
    let route: MLBRoute
    @Environment(MLBModel.self) private var mlb

    var body: some View {
        switch route {
        case .game(let id): MLBGameView(id: id)
        case .team(let id): MLBTeamView(id: id)
        case .player(let id): AthleteView(id: id).environment(mlb as LeagueStore)
        case .day(let day): MLBDayView(day: day)
        }
    }
}
