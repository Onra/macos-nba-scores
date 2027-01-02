import NBAKit
import SwiftUI

/// A game on the home of a sport: what every sport's game has, and the page it leads to.
struct TVScore: Identifiable {
    var game: Game
    var route: Route
    var id: String { game.id }
}

/// The scores a sport's home shows: a day's or a week's games, and the ways to another day.
struct TVBoard {
    /// "Tue 30 Dec", "Week 17"
    var title = ""
    /// Whether it is today's, or this week's.
    var current = true
    /// "Today", "This week", "Latest": the way back to the current one.
    var latestName = "Today"
    var games: [TVScore]?
    var failed = false
    /// The stops around the one on screen, for jumping: the days of a fortnight, the weeks of a season.
    var stops: [(id: String, label: String)] = []
    var stop = ""
    /// What stood out the night or the week before, when the app has it.
    var brief: (title: String, subtitle: String, route: Route)?
    var go: (String) -> Void = { _ in }
    var latest: () -> Void = {}
    var load: () async -> Void = {}

    var previous: String? {
        guard let index = stops.firstIndex(where: { $0.id == stop }), index > 0 else { return nil }
        return stops[index - 1].id
    }

    var next: String? {
        guard let index = stops.firstIndex(where: { $0.id == stop }), index + 1 < stops.count else { return nil }
        return stops[index + 1].id
    }
}

extension AppModel {
    /// The scores of a sport, as its home shows them.
    func board(_ sport: Sport) -> TVBoard {
        switch sport {
        case .nba:
            var board = TVBoard()
            let day = viewDay
            board.stop = day
            board.title = day.isEmpty ? "Scores" : GameDay.label(day)
            board.current = viewingCurrent
            board.stops = days.map { ($0, GameDay.label($0)) }
            board.games = day.isEmpty ? nil : ordered(day)?.map { TVScore(game: $0, route: .game($0.id)) }
            board.failed = failedDays.contains(day) || (days.isEmpty && !failedDays.isEmpty)
            if viewingCurrent, let night = nightDay {
                board.brief = ("The night in brief", GameDay.label(night), .night(night))
            }
            board.go = { [weak self] in self?.go(to: $0) }
            board.latest = { [weak self] in if let self { self.go(to: self.currentDay) } }
            board.load = { [weak self] in
                guard let self else { return }
                if self.days.isEmpty { await self.fetchCurrent() } else { await self.load(day, force: true) }
            }
            return board
        case .nfl, .cfb:
            let nfl: NFLModel = sport == .cfb ? cfb : nfl
            var board = TVBoard()
            let week = nfl.viewWeek
            board.stop = week
            board.title = nfl.week(week)?.title ?? sport.name
            board.current = nfl.viewingCurrent
            board.latestName = "This week"
            board.stops = nfl.weeks.map { ($0.id, $0.title) }
            board.games = week.isEmpty ? nil : nfl.listed(week)?.map { TVScore(game: $0.game, route: nfl.route(.game($0.id))) }
            board.failed = nfl.failedWeeks.contains(week) || (nfl.weeks.isEmpty && !nfl.failedWeeks.isEmpty)
            if nfl.viewingCurrent, let recap = nfl.recapWeek {
                board.brief = ("The week in brief", nfl.week(recap)?.title ?? "", nfl.route(.week(recap)))
            }
            board.go = { nfl.go(to: $0) }
            board.latest = { nfl.go(to: nfl.currentWeek) }
            board.load = { if nfl.weeks.isEmpty { await nfl.fetchCurrent() } else { await nfl.load(week, force: true) } }
            return board
        case .mlb, .nhl, .wnba, .cbb, .ucl:
            guard let store = store(for: sport) as? DailyStore else { return TVBoard() }
            var board = TVBoard()
            let day = store.viewDay
            board.stop = day
            board.title = day.isEmpty ? sport.name : GameDay.label(day)
            board.current = store.viewingCurrent
            board.latestName = store.currentDay == DailyStore.today ? "Today" : "Latest"
            board.stops = store.days.map { ($0, GameDay.label($0)) }
            board.failed = store.failedDays.contains(day) || (store.days.isEmpty && !store.failedDays.isEmpty)
            let games: [Game]? = switch sport {
            case .mlb: mlb.games[day]?.map(\.game)
            case .nhl: nhl.games[day]?.map(\.game)
            case .wnba: wnba.listed(day)
            case .cbb: cbb.listed(day)
            default: ucl.matches[day]?.map(\.game)
            }
            board.games = day.isEmpty ? nil : games?.map { TVScore(game: $0, route: store.route(game: $0.id)) }
            if store.viewingCurrent {
                if sport == .mlb, let recap = mlb.recapDay { board.brief = ("The day in brief", GameDay.label(recap), .mlb(.day(recap))) }
                if sport == .nhl, let recap = nhl.recapDay { board.brief = ("The night in brief", GameDay.label(recap), .nhl(.day(recap))) }
            }
            board.go = { store.go(to: $0) }
            board.latest = { store.go(to: store.currentDay) }
            board.load = { if store.days.isEmpty { await store.fetchCurrent() } else { await store.load(day, force: true) } }
            return board
        }
    }

    /// Keeps a sport fresh while it is on screen: every 30 s when a game is live, every 5 minutes otherwise.
    func watch(_ sport: Sport) async {
        func loop(_ refresh: () async -> Void, live: () -> Int, fast: Int = 30) async {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(live() > 0 ? fast : 300))
            }
        }
        switch sport {
        case .nba:
            await fetchTeams()
            await loop({ await self.refresh() }, live: { self.liveCount })
        case .nfl: await loop({ await self.nfl.refresh() }, live: { self.nfl.liveCount })
        case .cfb: await loop({ await self.cfb.refresh() }, live: { self.cfb.liveCount })
        case .cbb: await loop({ await self.cbb.refresh() }, live: { self.cbb.liveCount }, fast: 60)
        case .wnba: await loop({ await self.wnba.refresh() }, live: { self.wnba.liveCount })
        case .ucl: await loop({ await self.ucl.refresh() }, live: { self.ucl.liveCount })
        case .mlb: await loop({ await self.mlb.refresh() }, live: { self.mlb.liveCount })
        case .nhl: await loop({ await self.nhl.refresh() }, live: { self.nhl.liveCount })
        }
    }

    /// The news of a sport.
    func news(_ sport: Sport) -> [Article] {
        sport == .nba ? headlines : store(for: sport)?.headlines ?? []
    }

    /// The teams of a league, by name. None for the colleges, which are too many for a shelf.
    func clubs(_ sport: Sport) -> [(team: TeamRef, route: Route)] {
        if sport.college { return [] }
        if sport == .nba { return teams.values.sorted { $0.name < $1.name }.map { ($0, .team($0.id, 0)) } }
        guard let store = store(for: sport) else { return [] }
        return store.teamList.sorted { $0.name < $1.name }.map { ($0, store.route(team: $0.id)) }
    }
}
