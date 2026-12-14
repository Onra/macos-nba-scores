import NBAKit
import SwiftUI

@main
struct NBAScoresApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
        }
    }
}

enum AppTab: Hashable {
    case scores, standings, search
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var tab = AppTab.scores
    @State private var scoresPath: [Route] = []

    var body: some View {
        @Bindable var model = model
        TabView(selection: $tab) {
            Tab("Scores", systemImage: "basketball.fill", value: AppTab.scores) {
                NavigationStack(path: $scoresPath) { ScoresView().routes() }
            }
            Tab("Standings", systemImage: "list.number", value: AppTab.standings) {
                NavigationStack { StandingsView().routes() }
            }
            Tab(value: AppTab.search, role: .search) {
                NavigationStack { SearchView().routes() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // The search tab opens with the keyboard up: one tap, then type.
        .onChange(of: tab) { _, tab in
            if tab == .search { model.searchFocus += 1 }
        }
        #if DEBUG
        .task { await launchArguments() }
        #endif
        .sheet(item: $model.web) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
        // While the app is on screen: every 30 s when a game is live, every 5 minutes otherwise.
        .task(id: phase) {
            guard phase == .active else { return }
            await model.fetchTeams()
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(model.liveCount > 0 ? 30 : 300))
            }
        }
    }
}

#if DEBUG
extension RootView {
    /// For screenshots from the command line: `-day 20261213`, `-open game:401810234` (or `player:…`,
    /// `team:…`), `-tab standings` (or `search`), `-query jok`.
    func launchArguments() async {
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "tab") {
            tab = name == "standings" ? .standings : name == "search" ? .search : .scores
        }
        if let query = defaults.string(forKey: "query") {
            await model.fetchPlayerIndex()
            model.query = query
        }
        if let day = defaults.string(forKey: "day") {
            while model.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
            model.go(to: day)
        }
        if let target = defaults.string(forKey: "open") {
            let parts = target.split(separator: ":").map(String.init)
            guard parts.count >= 2 else { return }
            switch parts[0] {
            case "game": scoresPath = [.game(parts[1])]
            case "player": scoresPath = [.player(parts[1])]
            case "team": scoresPath = [.team(parts[1], parts.count > 2 ? Int(parts[2]) ?? 0 : 0)]
            default: break
            }
        }
    }
}
#endif

extension View {
    /// The pages a tab can push.
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .game(let id): GameView(id: id)
            case .player(let id): PlayerView(id: id)
            case .team(let id, let season): TeamView(id: id, season: season)
            }
        }
    }
}
