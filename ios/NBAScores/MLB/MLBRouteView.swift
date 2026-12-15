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

    var body: some View {
        Text("Soon")
    }
}
