import NBAKit
import SwiftUI

@main
struct MoneyTimeTVApp: App {
    @State private var model = AppModel()
    @State private var frenchTV = FrenchTVStore()

    var body: some Scene {
        WindowGroup {
            TVRoot()
                .environment(model).environment(model.nfl).environment(model.mlb).environment(model.nhl)
                .environment(model.cbb).environment(model.wnba).environment(model.ucl)
                .environment(frenchTV)
        }
    }
}

/// What the side bar leads to.
enum TVTab: Hashable {
    case search
    case sport(Sport)
    case settings
}

/// The Apple TV app: the side bar of tvOS, with the search, a tab a sport followed, and the settings.
struct TVRoot: View {
    @Environment(AppModel.self) private var model
    @State private var tab: TVTab?

    var body: some View {
        Group {
            if model.sports.isEmpty {
                TVWelcome()
            } else {
                TabView(selection: selection) {
                    Tab("Search", systemImage: "magnifyingglass", value: TVTab.search, role: .search) {
                        TVSearch()
                    }
                    TabSection("Sports") {
                        ForEach(model.sports) { sport in
                            Tab(sport.name, systemImage: sport.symbol, value: TVTab.sport(sport)) {
                                TVSportTab(sport: sport)
                            }
                        }
                    }
                    Tab("Settings", systemImage: "gearshape", value: TVTab.settings) {
                        TVSettings()
                    }
                }
                .tabViewStyle(.sidebarAdaptable)
            }
        }
        .tint(model.sport.tint)
        .alert("Can't open this on Apple TV", isPresented: Bindable(Links.shared).failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("No app installed here takes this link.")
        }
        #if DEBUG
        .task { launchArguments() }
        #endif
    }

    /// The tab on screen: the sport the app was last on until another is picked. Going to a sport turns
    /// the whole app to it: its favourites, its search.
    private var selection: Binding<TVTab> {
        Binding {
            tab ?? .sport(model.sport)
        } set: { new in
            tab = new
            if case .sport(let sport) = new, sport != model.sport { model.show(sport) }
        }
    }

    #if DEBUG
    /// For screenshots from the command line: `-tab search` (or `settings`); `-sport` and `-open` are
    /// read by the sport's tab.
    private func launchArguments() {
        switch UserDefaults.standard.string(forKey: "tab") {
        case "search": tab = .search
        case "settings": tab = .settings
        default: break
        }
    }
    #endif
}

/// A sport's tab: its home, and the pages it leads to, each over the whole screen.
struct TVSportTab: View {
    let sport: Sport
    @Environment(AppModel.self) private var model
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            TVHome(sport: sport)
                .navigationDestination(for: Route.self) { TVRouteView(route: $0, sport: sport) }
                .navigationDestination(for: TVPlace.self) { TVPlaceView(place: $0) }
        }
        .tint(sport.tint)
        #if DEBUG
        .task {
            guard sport == model.sport else { return }
            if UserDefaults.standard.string(forKey: "place") == "tables" { path.append(TVPlace.tables(sport)) }
            if let route = TVDebug.route(sport, model: model) { path.append(route) }
        }
        #endif
    }
}
