import SoccerKit
import SwiftUI

/// A football player's portrait: ESPN's when it has one, else FotMob's, looked for when the player comes
/// on screen; until one is found, or when there is none, what stands for him.
struct SoccerPortrait<Stand: View>: View {
    let id: String
    let name: String
    let club: String
    let espn: URL?
    var size: CGFloat = 40
    @ViewBuilder var stand: Stand
    @Environment(SoccerModel.self) private var ucl

    var body: some View {
        let url = espn ?? ucl.portraits[id]
        Group {
            if let url { Headshot(url: url, size: size) } else { stand.frame(width: size, height: size) }
        }
        .task(id: id) {
            if espn == nil { await ucl.fetchPortrait(id, name: name, club: club) }
        }
    }
}
