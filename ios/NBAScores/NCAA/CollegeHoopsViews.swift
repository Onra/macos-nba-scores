import CollegeKit
import LeagueKit
import NBAKit
import SwiftUI

/// The page of a college basketball route.
struct CollegeHoopsRouteView: View {
    let route: CollegeHoopsRoute
    @Environment(CollegeHoopsModel.self) private var cbb

    var body: some View {
        switch route {
        case .game(let id): CollegeHoopsGameView(id: id)
        case .team(let id): CollegeTeamView(id: id).environment(cbb as LeagueStore)
        case .player(let id): AthleteView(id: id).environment(cbb as LeagueStore)
        }
    }
}

/// College basketball's scores: the days of the season, each with the games picked.
struct CollegeHoopsScoresView: View {
    @Environment(CollegeHoopsModel.self) private var cbb

    var body: some View {
        DayScoresView(store: cbb) { CollegeHoopsDayPage(day: $0) }
    }
}

/// One day: the games of the ranked teams, of a conference or of everyone, the favourite teams' first.
private struct CollegeHoopsDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(CollegeHoopsModel.self) private var cbb

    var body: some View {
        ScrollView {
            // The news of the league, which give results away: not in no-spoiler mode.
            if day == cbb.currentDay, !cbb.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: cbb.headlines).padding(.top, 2).padding(.bottom, 4)
            }
            if let games = cbb.listed(day) {
                if games.isEmpty {
                    ContentUnavailableView("No games", systemImage: "moon.zzz",
                                           description: Text(cbb.games[day]?.isEmpty == false
                                               ? "No game on \(GameDay.label(day)) among the ones shown. Pick other games above."
                                               : "Nothing is scheduled on \(GameDay.label(day))."))
                        .padding(.top, 60)
                } else {
                    LazyVStack(spacing: 10) {
                        Text(subtitle(games))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        ForEach(games) { CollegeHoopsGameCard(game: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: cbb.failedDays.contains(day)) { await cbb.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await cbb.load(day, force: true) }
        .task(id: day) { await cbb.load(day) }
    }

    /// "12 games of 89": what is shown of what is played.
    private func subtitle(_ games: [Game]) -> String {
        let all = cbb.games[day]?.count ?? games.count
        let shown = games.count == 1 ? "1 game" : "\(games.count) games"
        return all > games.count ? "\(shown) of \(all) in Division I" : shown
    }
}

/// A game of the day: the two teams with their ranks on the left, its status on the right.
struct CollegeHoopsGameCard: View {
    let game: Game
    @Environment(AppModel.self) private var model
    @Environment(CollegeHoopsModel.self) private var cbb
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game) }

    /// The event the game belongs to, or its round of the tournament.
    private var note: String { MarchMadness.isGame(game) ? MarchMadness.round(of: game) : game.note }
    /// Two ranked teams meet.
    private var ranked: Bool { game.state == .pre && game.away.rank != nil && game.home.rank != nil }
    private var early: Bool { Tonight.decentHour(game) }
    private var hasMarks: Bool { !note.isEmpty || early || ranked }

    var body: some View {
        PaneLink(value: Route.cbb(.game(game.id))) {
            VStack(alignment: .leading, spacing: 8) {
                if hasMarks {
                    HStack(spacing: 6) {
                        if !note.isEmpty {
                            Text(note).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if early { GameMark(text: "Early tip-off", symbol: "clock", color: .green) }
                        if ranked { GameMark(text: "Top 25 game", symbol: nil, color: model.sport.tint) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: 14)
                }
                HStack(spacing: 12) {
                    VStack(spacing: 8) {
                        TeamRow(game: game, side: game.away, hidden: hidden)
                        TeamRow(game: game, side: game.home, hidden: hidden)
                    }
                    Rectangle().fill(.separator).frame(width: 1).padding(.vertical, 2)
                    side.frame(width: CollegeHoopsGameCard.sideWidth)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == .cbb(.game(game.id)) {
                RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(.tint, lineWidth: 2)
            }
        }
    }

    private var side: some View {
        VStack(spacing: 4) {
            GameStatus(game: game, hidden: hidden)
            if !game.network.isEmpty, game.state != .post {
                Text(game.network).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            if game.state == .pre, !game.odds.isEmpty {
                Text(game.odds).font(.caption2).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .minimumScaleFactor(0.8)
    }
}

/// A game of college basketball: the score by half, the win probability and the box score of each team,
/// as an NBA game's. Before tip-off, what there is to know.
struct CollegeHoopsGameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(CollegeHoopsModel.self) private var cbb
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    /// The top of the page, as an NBA game's, with the colleges' names and pages.
    private func matchup(box: BoxScore?, game: Game?) -> Matchup? {
        guard var matchup = Matchup(box: box, game: game) else { return nil }
        matchup.sport = .cbb
        // NBA.com has no recap of it.
        matchup.recap = nil
        // A college goes by its name: every other one is the Bulldogs or the Wildcats.
        if game == nil {
            matchup.away.team.name = cbb.teams[matchup.away.team.id]?.shortName ?? matchup.away.team.name
            matchup.home.team.name = cbb.teams[matchup.home.team.id]?.shortName ?? matchup.home.team.name
        }
        if MarchMadness.isGame(matchup.note) { matchup.note = MarchMadness.round(note: matchup.note) }
        return matchup
    }

    var body: some View {
        let box = cbb.boxes[id]
        let game = cbb.game(id)
        let matchup = matchup(box: box, game: game)
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
        let hidden = matchup.map { model.spoils(id, date: $0.tipoff, state: $0.state) } ?? model.noSpoilers
        ScrollView {
            VStack(spacing: 14) {
                if let matchup {
                    MatchupHeader(id: id, matchup: matchup, hidden: hidden)
                }
                if hidden {
                    if matchup != nil { SpoilerCover { withAnimation(.snappy) { model.reveal(id) } } }
                } else if let box {
                    if box.state != .pre {
                        LineScore(periods: box.periods, sides: box.teams.map(\.side))
                        if box.winProbability.count > 1, box.teams.count == 2 {
                            WinProbabilityCard(points: box.winProbability, periodStarts: box.periodStarts,
                                               away: box.teams[0].side.team, home: box.teams[1].side.team,
                                               live: box.state == .live, periodName: CollegeHoopsGameView.period,
                                               when: { "\(CollegeHoopsGameView.period($0.period - 1)) \($0.clock)" }) { cbb.colors(team: $0) }
                        }
                    }
                    if let articles = cbb.articles[id], !articles.isEmpty {
                        ArticleStrip(articles: articles, teams: box.teams.map(\.side.team)).padding(.horizontal, -Theme.margin)
                    }
                    if box.state == .pre, box.teams.count == 2, let preview = box.preview {
                        PreviewView(id: id, preview: preview, teams: box.teams.map(\.side.team), sport: .cbb)
                    }
                    if box.teams.count == 2 {
                        if box.teams.contains(where: \.hasPlayers) {
                            Picker("Team", selection: $shown) {
                                ForEach(0..<2, id: \.self) { Text(box.teams[$0].side.team.name).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            TeamBoxCard(team: box.teams[shown], live: box.state == .live, columns: HoopsLibrary.columns) { .cbb(.player($0)) }
                        } else if box.preview == nil || box.state != .pre {
                            Text(box.state == .pre ? "The box score starts at tip-off" : "No box score yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 28)
                        }
                    }
                } else {
                    LoadingView(failed: cbb.failedBoxes.contains(id)) { await cbb.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(matchup.map { "\($0.away.team.abbr) @ \($0.home.team.abbr)" } ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await cbb.fetchBox(id, force: true)
            await cbb.fetchArticles(game: id)
        }
        .task(id: box?.state) { await cbb.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before tip-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await cbb.fetchBox(id)
                guard let state = cbb.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }

    /// What a period is called, from 0: the two halves, then the overtimes.
    static func period(_ index: Int) -> String {
        index < 2 ? "H\(index + 1)" : index == 2 ? "OT" : "\(index - 1)OT"
    }
}
