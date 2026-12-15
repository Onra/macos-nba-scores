import NBAKit
import NFLKit
import SwiftUI

/// The page of an NFL route.
struct NFLRouteView: View {
    let route: NFLRoute

    var body: some View {
        switch route {
        case .game(let id): ComingPage(title: "Game \(id)")
        case .team(let id): ComingPage(title: "Team \(id)")
        case .player(let id): ComingPage(title: "Player \(id)")
        }
    }
}

struct ComingPage: View {
    let title: String

    var body: some View {
        ContentUnavailableView(title, systemImage: "american.football", description: Text("Coming soon."))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.page)
    }
}

struct NFLStandingsView: View {
    var body: some View { ComingPage(title: "Standings").navigationTitle("Standings") }
}

struct NFLSearchView: View {
    var body: some View { ComingPage(title: "Search").navigationTitle("Search") }
}
