import NBAKit
import NFLKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

#if os(iOS)
@main
struct NBAScoresApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @State private var frenchTV = FrenchTVStore()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).environment(model.nfl).environment(model.mlb).environment(model.nhl)
                .environment(model.cbb).environment(model.wnba).environment(model.ucl)
                .environment(frenchTV)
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
#endif

enum AppTab: Hashable {
    case scores, standings, search
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @Environment(MLBModel.self) private var mlb
    @Environment(NHLModel.self) private var nhl
    @Environment(\.scenePhase) private var phase

    /// Wide enough for two panes as wide as a phone each: the open iPhone Duo held as a book.
    private var twoPanes: Bool { (model.pageWidth >= RootView.twoPaneWidth || RootView.forcedPanes) && !narrowed }

    /// An iPad, whose window is laid out for its width: a rail of the sports at the side, a list as
    /// wide as a phone's, and the rest for the page picked in it.
    static let pad: Bool = {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }()
    /// The whole window, rail included.
    @State private var windowWidth: CGFloat = 0
    /// The rail needs a window wider than a phone's: an iPad's window can be made as narrow as one.
    private var rail: Bool { RootView.pad && windowWidth >= 700 }
    /// What a page needs beside a list to be worth a pane of its own.
    static let pageRoom: CGFloat = 340

    /// How wide the list of a tab is beside its page, on an iPad: a phone's width. Nil where the panes
    /// meet in the middle (the open iPhone Duo).
    private func listWidth(_ tab: AppTab) -> CGFloat? {
        rail ? 400 : nil
    }

    /// Whether a tab has two panes. On an iPad the standings have one: their tables take the whole
    /// width, two side by side where they fit, and a team is a page pushed on them.
    private func panes(_ tab: AppTab) -> Bool {
        guard let list = listWidth(tab) else { return twoPanes }
        return tab != .standings && model.pageWidth >= list + RootView.pageRoom
    }
    static let twoPaneWidth: CGFloat = 800
    /// Wider than any phone: the open iPhone Duo, whichever way it is held.
    static let openWidth: CGFloat = 600
    /// For trying what a turn of the open device does, without one: see `launchArguments`.
    static let forcedPanes = UserDefaults.standard.bool(forKey: "panes")
    @State private var narrowed = false

    /// The page the second pane of a tab shows until one is picked there.
    private func suggestion(_ tab: AppTab) -> Route? {
        if model.sport == .nfl { return nfl.suggestion(tab, favorites: model.favorites) }
        if model.sport == .cfb { return model.cfb.suggestion(tab, favorites: model.favorites) }
        if model.sport == .cbb { return model.cbb.suggestion(tab, favorites: model.favorites) }
        if model.sport == .wnba { return model.wnba.suggestion(tab, favorites: model.favorites) }
        if model.sport == .ucl { return model.ucl.suggestion(tab, favorites: model.favorites) }
        if model.sport == .mlb { return mlb.suggestion(tab, favorites: model.favorites) }
        if model.sport == .nhl { return nhl.suggestion(tab, favorites: model.favorites) }
        return switch tab {
        case .scores: model.suggestedGame.map { .game($0) }
        case .standings: model.suggestedTeam.map { .team($0, 0) }
        // The first thing found as the words are typed.
        case .search: (model.results.first ?? model.favorites.first).map(model.route)
        }
    }

    /// The open device is turned upright: one pane is left, and it keeps the page the second one showed,
    /// which is what was being read. The page that was only a suggestion becomes the one picked.
    private func keepSecondPane() {
        guard model.stacks[model.tab, default: []].isEmpty, let shown = suggestion(model.tab) else { return }
        model.stacks[model.tab] = [shown]
    }

    private func stack(_ tab: AppTab) -> Binding<[Route]> {
        Binding { model.stacks[tab, default: []] } set: { new in
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "probe") {
                Probe.write("\(tab) stack set to \(new.count) pages (had \(model.stacks[tab, default: []].count)), two panes \(twoPanes)")
            }
            #endif
            model.setStack(tab, new)
        }
    }

    var body: some View {
        @Bindable var model = model
        Group {
            // The app's first question: which sports. Until it is answered there is nothing to show.
            if model.sports.isEmpty {
                SportsPicker(first: true)
            } else {
                HStack(spacing: 0) {
                    if rail {
                        SportRail()
                        Rectangle().fill(.separator).frame(width: 1).ignoresSafeArea()
                    }
                    tabs
                }
                .environment(\.sportRail, rail)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        .tint(model.sport.tint)
        .panel(isPresented: $model.showingSettings) { SettingsView().tint(model.sport.tint).sheetRoom() }
        #if os(iOS)
        .sheet(item: $model.web) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
        #elseif os(tvOS)
        // The Apple TV app has its own screens (TV/): these are not shown there.
        #else
        // On a Mac a web page opens in the browser.
        .onChange(of: model.web?.url) { _, url in
            guard let url else { return }
            NSWorkspace.shared.open(url)
            model.web = nil
        }
        #endif
    }

    /// The three tabs, which are the sport's on screen: its scores, its standings, its search.
    private var tabs: some View {
        @Bindable var model = model
        let sport = model.sport
        return Group {
            TabView(selection: $model.tab) {
                Tab("Scores", systemImage: sport.symbol, value: AppTab.scores) { scoresTab(sport) }
                Tab("Standings", systemImage: "list.number", value: AppTab.standings) { standingsTab(sport) }
                Tab(value: AppTab.search, role: .search) { searchTab(sport) }
            }
            #if os(iOS)
            .tabBarMinimizeBehavior(.onScrollDown)
            #endif
        }
        .onGeometryChange(for: [CGFloat].self) { proxy in
            // The room for the pages, and the whole window with what stands at its sides.
            [proxy.size.width, proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing]
        } action: { new in
            // From two panes to one in a window still as wide as the open device: it was turned, not folded.
            // (An iPad's tabs keep their own stacks when it is turned: nothing was only a suggestion to keep.)
            if !RootView.pad, model.pageWidth >= RootView.twoPaneWidth, new[0] < RootView.twoPaneWidth, new[1] >= RootView.openWidth {
                keepSecondPane()
            }
            model.pageWidth = new[0]
            model.windowChanged()
        }
        // The search tab opens with the keyboard up: one tap, then type.
        .onChange(of: model.tab) { _, tab in
            if tab == .search { model.searchFocus += 1 }
        }
        #if DEBUG
        .task { await launchArguments() }
        .modifier(Probe())
        .onChange(of: model.stacks[.scores]) { old, new in
            if UserDefaults.standard.bool(forKey: "probe") {
                Probe.write("scores stack \(old?.count ?? 0) -> \(new?.count ?? 0) pages, two panes \(twoPanes)")
            }
        }
        .onAppear {
            if UserDefaults.standard.bool(forKey: "probe") { Probe.write("root view appears") }
        }
        #endif
        // While the app is on screen, the sport on it is kept fresh: every 30 s when a game is live,
        // every 5 minutes otherwise.
        .task(id: Watch(phase: phase, sport: sport)) {
            guard phase == .active else { return }
            switch sport {
            case .nfl:
                while !Task.isCancelled {
                    await nfl.refresh()
                    try? await Task.sleep(for: .seconds(nfl.liveCount > 0 ? 30 : 300))
                }
            case .cfb:
                while !Task.isCancelled {
                    await model.cfb.refresh()
                    try? await Task.sleep(for: .seconds(model.cfb.liveCount > 0 ? 30 : 300))
                }
            case .cbb:
                // A day of Division I is a hundred games in one answer: once a minute is enough.
                while !Task.isCancelled {
                    await model.cbb.refresh()
                    try? await Task.sleep(for: .seconds(model.cbb.liveCount > 0 ? 60 : 300))
                }
            case .wnba:
                while !Task.isCancelled {
                    await model.wnba.refresh()
                    try? await Task.sleep(for: .seconds(model.wnba.liveCount > 0 ? 30 : 300))
                }
            case .ucl:
                while !Task.isCancelled {
                    await model.ucl.refresh()
                    try? await Task.sleep(for: .seconds(model.ucl.liveCount > 0 ? 30 : 300))
                }
            case .mlb:
                while !Task.isCancelled {
                    await mlb.refresh()
                    try? await Task.sleep(for: .seconds(mlb.liveCount > 0 ? 30 : 300))
                }
            case .nhl:
                while !Task.isCancelled {
                    await nhl.refresh()
                    try? await Task.sleep(for: .seconds(nhl.liveCount > 0 ? 30 : 300))
                }
            default:
                await model.fetchTeams()
                while !Task.isCancelled {
                    await model.refresh()
                    try? await Task.sleep(for: .seconds(model.liveCount > 0 ? 30 : 300))
                }
            }
        }
    }

    private func scoresTab(_ sport: Sport) -> some View {
        TabPanes(stack: stack(.scores), twoPanes: panes(.scores), listWidth: listWidth(.scores), suggestion: suggestion(.scores),
                 prompt: ("Pick a game", sport.symbol)) {
            switch sport {
            case .nfl: NFLScoresView()
            // College football has the NFL's scores, on its own model.
            case .cfb: NFLScoresView().environment(model.cfb as NFLModel)
            case .cbb: HoopsScoresView().environment(model.cbb as HoopsModel)
            case .wnba: HoopsScoresView().environment(model.wnba as HoopsModel)
            case .ucl: SoccerScoresView()
            case .mlb: MLBScoresView()
            case .nhl: NHLScoresView()
            default: ScoresView()
            }
        }
        .id(sport)
    }

    private func standingsTab(_ sport: Sport) -> some View {
        TabPanes(stack: stack(.standings), twoPanes: panes(.standings), listWidth: listWidth(.standings), suggestion: suggestion(.standings),
                 prompt: ("Pick a team", "list.number")) {
            switch sport {
            case .nfl: NFLStandingsView()
            case .cfb: CollegeFootballStandingsView().environment(model.cfb as NFLModel)
            case .cbb: CollegeHoopsStandingsView()
            case .wnba: WNBAStandingsView()
            case .ucl: SoccerStandingsView()
            case .mlb: MLBStandingsView()
            case .nhl: NHLStandingsView()
            default: StandingsView()
            }
        }
        .id(sport)
    }

    private func searchTab(_ sport: Sport) -> some View {
        TabPanes(stack: stack(.search), twoPanes: panes(.search), listWidth: listWidth(.search), suggestion: suggestion(.search),
                 prompt: (sport == .nba ? "Search a player, a team or a coach" : "Search a player or a team", "magnifyingglass")) {
            SearchView()
        }
        .id(sport)
    }

    /// What the refreshing follows: the app on screen or not, and the sport.
    private struct Watch: Hashable {
        let phase: ScenePhase
        let sport: Sport
    }
}

#if DEBUG
extension RootView {
    /// For screenshots from the command line: `-day 20261213`, `-open game:401810234` (or `player:…`,
    /// `team:…`, `coach:…`, `college:id:name`, `playoffs:2025`, `cup:2026`, `award:mvp:2025`,
    /// `article:50685952`),
    /// `-tab standings` (or `search`), `-query jok`, `-settings menu` (or `sports`, `cache`; with
    /// `-clearCache YES` the cache's page clears it first).
    func launchArguments() async {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "settings") != nil { model.showingSettings = true }
        if let name = defaults.string(forKey: "tab") {
            model.tab = name == "standings" ? .standings : name == "search" ? .search : .scores
        }
        // Two players of the sport on screen side by side: `-open compare:3112335:3032977`.
        if let target = defaults.string(forKey: "open"), target.hasPrefix("compare:") {
            let parts = target.split(separator: ":").map(String.init)
            if parts.count == 3 { model.stacks[.scores] = [.compare(CompareKey(sport: model.sport, a: parts[1], b: parts[2]))] }
            return
        }
        // The NFL has its own: `-week 2026-2-14`, `-open game:401873109` (or `team:…`, `player:…`).
        // College football too, and `-table playoff` (or `rankings`, `conference`, `players`).
        if model.sport == .nfl || model.sport == .cfb {
            let nfl: NFLModel = model.sport == .cfb ? model.cfb : nfl
            if let name = defaults.string(forKey: "table") {
                model.cfb.table = CollegeFootballTable.allCases.first { $0.rawValue.lowercased() == name }
            }
            if let week = defaults.string(forKey: "week") {
                while nfl.weeks.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                nfl.go(to: week)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "game": model.stacks[.scores] = [nfl.route(.game(parts[1]))]
                case "team": model.stacks[.scores] = [nfl.route(.team(parts[1]))]
                case "player": model.stacks[.scores] = [nfl.route(.player(parts[1]))]
                case "week": model.stacks[.scores] = [nfl.route(.week(parts[1]))]
                default: break
                }
            }
            return
        }
        // College basketball: `-day 20261219`, `-open game:…` (or `team:…`, `player:…`), `-table bracket`.
        if model.sport == .cbb {
            let cbb = model.cbb
            if let name = defaults.string(forKey: "table") {
                cbb.table = CollegeHoopsTable.allCases.first { $0.rawValue.lowercased() == name }
            }
            if let region = defaults.string(forKey: "region") { cbb.region = region }
            if let day = defaults.string(forKey: "day") {
                while cbb.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                cbb.go(to: day)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "game": model.stacks[.scores] = [.cbb(.game(parts[1]))]
                case "team": model.stacks[.scores] = [.cbb(.team(parts[1]))]
                case "player": model.stacks[.scores] = [.cbb(.player(parts[1]))]
                default: break
                }
            }
            return
        }
        // The Champions League: `-day 20261209`, `-open match:…` (or `team:…`, `player:…`),
        // `-table knockout` (or `scorers`), `-season 2025`.
        if model.sport == .ucl {
            let ucl = model.ucl
            if let name = defaults.string(forKey: "table") {
                ucl.table = SoccerTable.allCases.first { $0.rawValue.lowercased().hasPrefix(name) } ?? .league
            }
            if defaults.integer(forKey: "season") > 0 { ucl.tableSeason = defaults.integer(forKey: "season") }
            if let day = defaults.string(forKey: "day") {
                while ucl.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                ucl.go(to: day)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "match", "game": model.stacks[.scores] = [.ucl(.match(parts[1]))]
                case "team": model.stacks[.scores] = [.ucl(.team(parts[1]))]
                case "player": model.stacks[.scores] = [.ucl(.player(parts[1]))]
                default: break
                }
            }
            return
        }
        // The WNBA: `-day 20261017`, `-open game:…` (or `team:…`, `player:…`), `-table playoffs`.
        if model.sport == .wnba {
            let wnba = model.wnba
            if let name = defaults.string(forKey: "table") {
                wnba.table = WNBATable.allCases.first { $0.rawValue.lowercased() == name } ?? .league
            }
            if let day = defaults.string(forKey: "day") {
                while wnba.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                wnba.go(to: day)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "game": model.stacks[.scores] = [.wnba(.game(parts[1]))]
                case "team": model.stacks[.scores] = [.wnba(.team(parts[1]))]
                case "player": model.stacks[.scores] = [.wnba(.player(parts[1]))]
                default: break
                }
            }
            return
        }
        // Baseball too: `-day 20260915`, `-open game:401816943` (or `team:…`, `player:…`, `day:…`).
        if model.sport == .mlb {
            if let day = defaults.string(forKey: "day") {
                while mlb.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                mlb.go(to: day)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "game": model.stacks[.scores] = [.mlb(.game(parts[1]))]
                case "team": model.stacks[.scores] = [.mlb(.team(parts[1]))]
                case "player": model.stacks[.scores] = [.mlb(.player(parts[1]))]
                case "day": model.stacks[.scores] = [.mlb(.day(parts[1]))]
                default: break
                }
            }
            return
        }
        // Hockey the same way.
        if model.sport == .nhl {
            if let day = defaults.string(forKey: "day") {
                while nhl.days.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                nhl.go(to: day)
            }
            if let target = defaults.string(forKey: "open") {
                let parts = target.split(separator: ":").map(String.init)
                guard parts.count >= 2 else { return }
                switch parts[0] {
                case "game": model.stacks[.scores] = [.nhl(.game(parts[1]))]
                case "team": model.stacks[.scores] = [.nhl(.team(parts[1]))]
                case "player": model.stacks[.scores] = [.nhl(.player(parts[1]))]
                case "day": model.stacks[.scores] = [.nhl(.day(parts[1]))]
                default: break
                }
            }
            return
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
            case "game": model.stacks[.scores] = [.game(parts[1])]
            case "player": model.stacks[.scores] = [.player(parts[1])]
            case "team": model.stacks[.scores] = [.team(parts[1], parts.count > 2 ? Int(parts[2]) ?? 0 : 0)]
            case "coach": model.stacks[.scores] = [.coach(parts[1])]
            case "college": model.stacks[.scores] = [.college(CollegeKey(id: parts[1], name: parts.count > 2 ? parts[2] : ""))]
            case "playoffs": model.stacks[.scores] = [.bracket(TableKey(table: .playoffs, season: Int(parts[1]) ?? 0))]
            case "cup": model.stacks[.scores] = [.bracket(TableKey(table: .cup, season: Int(parts[1]) ?? 0))]
            case "award": model.stacks[.scores] = [.award(AwardKey(kind: AwardKind(rawValue: parts[1]) ?? .mvp, season: parts.count > 2 ? Int(parts[2]) ?? 0 : 0))]
            case "article":
                // One of ESPN's articles, by its id: `-open article:50685952`.
                var article = Article()
                article.id = "espn:\(parts[1])"
                article.source = "ESPN"
                article.title = "Article \(parts[1])"
                article.content = URL(string: "https://content.core.api.espn.com/v1/sports/news/\(parts[1])")
                model.stacks[.scores] = [.article(article)]
            default: break
            }
        }
        // `-push player:…` adds a page on the one opened; `-narrow 6` goes from two panes to one after
        // 6 seconds, as when the open iPhone Duo is turned upright; `-panes YES` starts with two panes
        // whatever the width.
        if let target = defaults.string(forKey: "push"), target.hasPrefix("player:") {
            try? await Task.sleep(for: .seconds(2))
            model.stacks[.scores, default: []].append(.player(String(target.dropFirst(7))))
        }
        // `-drop 6` empties the stack after 6 seconds as the system does while the window changes size.
        let drop = defaults.double(forKey: "drop")
        if drop > 0 {
            try? await Task.sleep(for: .seconds(drop))
            model.windowChanged()
            stack(.scores).wrappedValue = []
        }
        let delay = defaults.double(forKey: "narrow")
        if delay > 0 {
            try? await Task.sleep(for: .seconds(delay))
            keepSecondPane()
            narrowed = true
        }
    }
}
#endif

extension View {
    /// The pages a tab can push.
    func routes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0).modifier(PageWidth()) }
    }
}

/// The page of a route.
struct RouteView: View {
    let route: Route
    @Environment(AppModel.self) private var model

    var body: some View {
        switch route {
        case .game(let id): GameView(id: id)
        case .article(let article): ArticleView(article: article)
        case .night(let day): NightView(day: day)
        case .player(let id): PlayerView(id: id)
        case .playerNamed(let name, let elsewhere): PlayerLookupView(name: name, elsewhere: elsewhere)
        case .team(let id, let season): TeamView(id: id, season: season)
        case .series(let series): SeriesView(series: series)
        case .bracket(let key): BracketPage(key: key)
        case .award(let key): AwardView(key: key)
        case .coach(let code): CoachView(code: code)
        case .teamCoach(let team): TeamCoachView(team: team)
        case .college(let key): CollegeView(key: key)
        case .compare(let key): CompareView(key: key)
        case .nfl(let route): NFLRouteView(route: route)
        case .cfb(let route): NFLRouteView(route: route).environment(model.cfb as NFLModel)
        case .cbb(let route): HoopsRouteView(route: route).environment(model.cbb as HoopsModel)
        case .wnba(let route): HoopsRouteView(route: route).environment(model.wnba as HoopsModel)
        case .ucl(let route): SoccerRouteView(route: route)
        case .mlb(let route): MLBRouteView(route: route)
        case .nhl(let route): NHLRouteView(route: route)
        }
    }
}
