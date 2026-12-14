import NBAKit
import SwiftUI
import UIKit

@main
struct NBAScoresApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
        }
    }
}

/// A phone stays upright; a window as large as the open iPhone Duo's turns with the device.
/// The window is what tells them apart: the Duo's screen is its cover screen's, open or folded.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "probe") {
            Probe.write("orientations asked: window \(String(describing: window?.bounds.size)) scene \(String(describing: window?.windowScene?.effectiveGeometry.coordinateSpace.bounds.size))")
        }
        #endif
        guard let size = window?.bounds.size else { return .portrait }
        return min(size.width, size.height) >= RootView.openWidth ? .all : .portrait
    }
}

enum AppTab: Hashable {
    case scores, standings, search
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var tab = AppTab.scores
    /// The pages of each tab, in the order they were opened.
    @State private var scores: [Route] = []
    @State private var standings: [Route] = []
    @State private var search: [Route] = []
    @State private var width: CGFloat = 0

    /// Wide enough for two panes as wide as a phone each: the open iPhone Duo held as a book.
    private var twoPanes: Bool { width >= RootView.twoPaneWidth }
    static let twoPaneWidth: CGFloat = 800
    /// Wider than any phone: the open iPhone Duo, whichever way it is held.
    static let openWidth: CGFloat = 600

    /// The page the second pane of a tab shows until one is picked there.
    private func suggestion(_ tab: AppTab) -> Route? {
        switch tab {
        case .scores: model.suggestedGame.map { .game($0) }
        case .standings: model.suggestedTeam.map { .team($0, 0) }
        // The first thing found as the words are typed.
        case .search: (model.results.first ?? model.favorites.first).map(model.route)
        }
    }

    /// The open device is turned upright: one pane is left, and it keeps the page the second one showed,
    /// which is what was being read. The page that was only a suggestion becomes the one picked.
    private func keepSecondPane() {
        guard let shown = suggestion(tab) else { return }
        switch tab {
        case .scores: if scores.isEmpty { scores = [shown] }
        case .standings: if standings.isEmpty { standings = [shown] }
        case .search: if search.isEmpty { search = [shown] }
        }
    }

    var body: some View {
        @Bindable var model = model
        TabView(selection: $tab) {
            Tab("Scores", systemImage: "basketball.fill", value: AppTab.scores) {
                TabPanes(stack: $scores, twoPanes: twoPanes, suggestion: suggestion(.scores),
                         prompt: ("Pick a game", "basketball")) { ScoresView() }
            }
            Tab("Standings", systemImage: "list.number", value: AppTab.standings) {
                TabPanes(stack: $standings, twoPanes: twoPanes, suggestion: suggestion(.standings),
                         prompt: ("Pick a team", "list.number")) { StandingsView() }
            }
            Tab(value: AppTab.search, role: .search) {
                TabPanes(stack: $search, twoPanes: twoPanes, suggestion: suggestion(.search),
                         prompt: ("Search a player, a team or a coach", "magnifyingglass")) { SearchView() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onGeometryChange(for: [CGFloat].self) { proxy in
            // The room for the pages, and the whole window with what stands at its sides.
            [proxy.size.width, proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing]
        } action: { new in
            // From two panes to one in a window still as wide as the open device: it was turned, not folded.
            if width >= RootView.twoPaneWidth, new[0] < RootView.twoPaneWidth, new[1] >= RootView.openWidth { keepSecondPane() }
            width = new[0]
        }
        // The search tab opens with the keyboard up: one tap, then type.
        .onChange(of: tab) { _, tab in
            if tab == .search { model.searchFocus += 1 }
        }
        #if DEBUG
        .task { await launchArguments() }
        .modifier(Probe())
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
    /// `team:…`, `coach:…`, `college:id:name`, `playoffs:2025`, `cup:2026`, `award:mvp:2025`),
    /// `-tab standings` (or `search`), `-query jok`.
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
            case "game": scores = [.game(parts[1])]
            case "player": scores = [.player(parts[1])]
            case "team": scores = [.team(parts[1], parts.count > 2 ? Int(parts[2]) ?? 0 : 0)]
            case "coach": scores = [.coach(parts[1])]
            case "college": scores = [.college(CollegeKey(id: parts[1], name: parts.count > 2 ? parts[2] : ""))]
            case "playoffs": scores = [.bracket(TableKey(table: .playoffs, season: Int(parts[1]) ?? 0))]
            case "cup": scores = [.bracket(TableKey(table: .cup, season: Int(parts[1]) ?? 0))]
            case "award": scores = [.award(AwardKey(kind: AwardKind(rawValue: parts[1]) ?? .mvp, season: parts.count > 2 ? Int(parts[2]) ?? 0 : 0))]
            default: break
            }
        }
    }
}
#endif

extension View {
    /// The pages a tab can push.
    func routes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

/// The page of a route.
struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .game(let id): GameView(id: id)
        case .article(let article): ArticleView(article: article)
        case .player(let id): PlayerView(id: id)
        case .playerNamed(let name, let elsewhere): PlayerLookupView(name: name, elsewhere: elsewhere)
        case .team(let id, let season): TeamView(id: id, season: season)
        case .series(let series): SeriesView(series: series)
        case .bracket(let key): BracketPage(key: key)
        case .award(let key): AwardView(key: key)
        case .coach(let code): CoachView(code: code)
        case .teamCoach(let team): TeamCoachView(team: team)
        case .college(let key): CollegeView(key: key)
        }
    }
}
