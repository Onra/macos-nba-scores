import NBAKit
import SwiftUI

/// The page of a route, over the whole screen.
struct TVRouteView: View {
    let route: Route
    let sport: Sport
    @Environment(AppModel.self) private var model

    var body: some View {
        page
    }

    @ViewBuilder private var page: some View {
        switch route {
        case .game(let id): TVGamePage(id: id)
        case .player(let id): TVPlayerPage(id: id)
        case .team(let id, let season): TVTeamPage(id: id, season: season)
        case .bracket(let key): TVBracketPage(key: key)
        case .series(let series): TVSeriesPage(series: series)
        case .award(let key): TVAwardPage(key: key)
        case .coach(let code): TVCoachPage(code: code)
        case .teamCoach(let team): TVTeamCoachPage(team: team)
        case .playerNamed(let name, _): TVPlayerLookupPage(name: name)
        case .college(let key): TVCollegePage(key: key)
        case .night(let day): TVNightPage(day: day)
        case .article(let article): TVArticlePage(article: article)
        case .compare(let key): TVComparePage(key: key)
        case .nfl(let route): TVNFLRouteView(route: route)
        case .cfb(let route): TVNFLRouteView(route: route).environment(model.cfb as NFLModel)
        case .cbb(let route): TVHoopsRouteView(route: route).environment(model.cbb as HoopsModel)
        case .wnba(let route): TVHoopsRouteView(route: route).environment(model.wnba as HoopsModel)
        case .ucl(let route): TVSoccerRouteView(route: route)
        case .mlb(let route): TVMLBRouteView(route: route)
        case .nhl(let route): TVNHLRouteView(route: route)
        }
    }
}

/// Where a sport's home leads besides the pages.
struct TVPlaceView: View {
    let place: TVPlace
    @Environment(AppModel.self) private var model

    var body: some View {
        switch place {
        case .teams(let sport): TVTeamsPage(sport: sport)
        case .tables(.nba): TVTablesPage()
        case .tables(.nfl): TVNFLTablesPage()
        case .tables(.cfb): TVCollegeFootballTablesPage().environment(model.cfb as NFLModel)
        case .tables(.mlb): TVMLBTablesPage()
        case .tables(.nhl): TVNHLTablesPage()
        case .tables(.wnba): TVWNBATablesPage()
        case .tables(.cbb): TVCollegeHoopsTablesPage()
        case .tables(.ucl): TVSoccerTablesPage()
        }
    }
}

/// A page the Apple TV app does not have yet.
struct TVSoon: View {
    var name = "This page"
    var route: Route?

    var body: some View {
        ContentUnavailableView("\(name) is not on Apple TV yet", systemImage: "hammer",
                               description: Text("It is on the iPhone, the iPad and the Mac."))
    }
}

#if DEBUG
/// For screenshots from the command line: `-sport nba -place tables` opens the sport's tables, and
/// `-sport nba -open game:401810234` (or `team:…`, `player:…`,
/// `night:20261229`, `compare:a:b`) opens a page of the sport on screen.
enum TVDebug {
    @MainActor static func route(_ sport: Sport, model: AppModel) -> Route? {
        guard sport == model.sport, let target = UserDefaults.standard.string(forKey: "open") else { return nil }
        let parts = target.split(separator: ":").map(String.init)
        guard parts.count >= 2 else { return nil }
        if parts[0] == "compare", parts.count == 3 { return .compare(CompareKey(sport: sport, a: parts[1], b: parts[2])) }
        if let store = model.store(for: sport) {
            switch parts[0] {
            case "game", "match": return store.route(game: parts[1])
            case "team": return store.route(team: parts[1])
            case "player": return store.route(player: parts[1])
            case "week": return sport == .cfb ? .cfb(.week(parts[1])) : .nfl(.week(parts[1]))
            case "day": return sport == .mlb ? .mlb(.day(parts[1])) : .nhl(.day(parts[1]))
            default: return nil
            }
        }
        switch parts[0] {
        case "game": return .game(parts[1])
        case "player": return .player(parts[1])
        case "team": return .team(parts[1], parts.count > 2 ? Int(parts[2]) ?? 0 : 0)
        case "night": return .night(parts[1])
        case "coach": return .coach(parts[1])
        case "playoffs": return .bracket(TableKey(table: .playoffs, season: Int(parts[1]) ?? 0))
        case "cup": return .bracket(TableKey(table: .cup, season: Int(parts[1]) ?? 0))
        case "award": return .award(AwardKey(kind: AwardKind(rawValue: parts[1]) ?? .mvp, season: parts.count > 2 ? Int(parts[2]) ?? 0 : 0))
        default: return nil
        }
    }
}
#endif
