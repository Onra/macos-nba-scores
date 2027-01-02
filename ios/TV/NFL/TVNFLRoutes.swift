import SwiftUI

/// The page of an NFL route on Apple TV, or of college football's, whose model stands for the NFL's here.
struct TVNFLRouteView: View {
    let route: NFLRoute
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        switch route {
        case .game(let id): TVNFLGamePage(id: id)
        case .team(let id): TVNFLTeamPage(id: id)
        case .player(let id): TVAthletePage(store: nfl, id: id)
        case .week(let id): TVNFLWeekPage(week: id)
        }
    }
}
