import NBAKit
import SwiftUI

@main
struct NBAScoresApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

enum AppTab: Hashable {
    case scores, standings, search
}

struct RootView: View {
    @State private var tab = AppTab.scores

    var body: some View {
        TabView(selection: $tab) {
            Tab("Scores", systemImage: "basketball.fill", value: AppTab.scores) {
                NavigationStack { Text("Scores").navigationTitle("Scores") }
            }
            Tab("Standings", systemImage: "list.number", value: AppTab.standings) {
                NavigationStack { Text("Standings").navigationTitle("Standings") }
            }
            Tab(value: AppTab.search, role: .search) {
                NavigationStack { Text("Search").navigationTitle("Search") }
            }
        }
    }
}
