import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

/// The page of a basketball route, for the league whose model is in the environment.
struct HoopsRouteView: View {
    let route: HoopsRoute
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        switch route {
        case .game(let id): HoopsGameView(id: id)
        case .team(let id): HoopsTeamView(id: id).environment(hoops as LeagueStore)
        case .player(let id): AthleteView(id: id).environment(hoops as LeagueStore)
        }
    }
}

/// A basketball league's scores: the days of the season, each with its games.
struct HoopsScoresView: View {
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        DayScoresView(store: hoops) { HoopsDayPage(day: $0) }
    }
}

/// One day: the games the league's scores list.
private struct HoopsDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        ScrollView {
            // The news of the league, which give results away: not in no-spoiler mode.
            if day == hoops.currentDay, !hoops.headlines.isEmpty, !model.noSpoilers {
                HeadlineStrip(articles: hoops.headlines).padding(.top, 2).padding(.bottom, 4)
            }
            if let games = hoops.listed(day) {
                if games.isEmpty {
                    ContentUnavailableView("No games", systemImage: "moon.zzz",
                                           description: Text(hoops.games[day]?.isEmpty == false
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
                        ForEach(games) { HoopsGameCard(game: $0) }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: hoops.failedDays.contains(day)) { await hoops.load(day, force: true) }
                    .padding(.top, 40)
            }
        }
        .refreshable { await hoops.load(day, force: true) }
        .task(id: day) { await hoops.load(day) }
    }

    /// "12 games of 89": what is shown of what is played.
    private func subtitle(_ games: [Game]) -> String {
        let all = hoops.games[day]?.count ?? games.count
        let shown = games.count == 1 ? "1 game" : "\(games.count) games"
        return all > games.count && !hoops.whole.isEmpty ? "\(shown) of \(all) in \(hoops.whole)" : shown
    }
}

/// A game of the day: the two teams with their ranks on the left, its status on the right.
struct HoopsGameCard: View {
    let game: Game
    @Environment(AppModel.self) private var model
    @Environment(HoopsModel.self) private var hoops
    @Environment(\.pane) private var pane

    private static let sideWidth: CGFloat = 80

    /// In no-spoiler mode, the result stays hidden until it is asked for on the game's page.
    private var hidden: Bool { model.spoils(game) }

    /// The event the game belongs to, or its round of the tournament or of the playoffs.
    private var note: String { hoops.note(of: game) }
    /// Two ranked teams meet.
    private var ranked: Bool { game.state == .pre && game.away.rank != nil && game.home.rank != nil }
    private var early: Bool { Tonight.decentHour(game) }
    private var hasMarks: Bool { !note.isEmpty || early || ranked }

    var body: some View {
        PaneLink(value: hoops.route(.game(game.id))) {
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
                    side.frame(width: HoopsGameCard.sideWidth)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if pane?.selected == hoops.route(.game(game.id)) {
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

/// A game of basketball outside the NBA: the score by period, the win probability and the box score of
/// each team, as an NBA game's. Before tip-off, what there is to know.
struct HoopsGameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(HoopsModel.self) private var hoops
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    /// The top of the page, as an NBA game's, with the league's names and pages.
    private func matchup(box: BoxScore?, game: Game?) -> Matchup? {
        guard var matchup = Matchup(box: box, game: game) else { return nil }
        matchup.sport = hoops.sport
        // NBA.com has no recap of it.
        matchup.recap = nil
        // A college goes by its name: every other one is the Bulldogs or the Wildcats.
        if game == nil, hoops.sport.college {
            matchup.away.team.name = hoops.teams[matchup.away.team.id]?.shortName ?? matchup.away.team.name
            matchup.home.team.name = hoops.teams[matchup.home.team.id]?.shortName ?? matchup.home.team.name
        }
        matchup.note = hoops.note(matchup.note)
        return matchup
    }

    var body: some View {
        let box = hoops.boxes[id]
        let game = hoops.game(id)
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
                                               live: box.state == .live, periodName: { hoops.period($0) },
                                               when: { "\(hoops.period($0.period - 1)) \($0.clock)" }) { hoops.colors(team: $0) }
                        }
                    }
                    if let articles = hoops.articles[id], !articles.isEmpty {
                        ArticleStrip(articles: articles, teams: box.teams.map(\.side.team)).padding(.horizontal, -Theme.margin)
                    }
                    if box.state == .pre, box.teams.count == 2, let preview = box.preview {
                        PreviewView(id: id, preview: preview, teams: box.teams.map(\.side.team), sport: hoops.sport)
                    }
                    if box.teams.count == 2 {
                        if box.teams.contains(where: \.hasPlayers) {
                            Picker("Team", selection: $shown) {
                                ForEach(0..<2, id: \.self) { Text(box.teams[$0].side.team.name).tag($0) }
                            }
                            .pickerStyle(.segmented)
                .labelsHidden()
                            TeamBoxCard(team: box.teams[shown], live: box.state == .live, columns: hoops.boxColumns) { hoops.route(.player($0)) }
                        } else if box.preview == nil || box.state != .pre {
                            Text(box.state == .pre ? "The box score starts at tip-off" : "No box score yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 28)
                        }
                    }
                } else {
                    LoadingView(failed: hoops.failedBoxes.contains(id)) { await hoops.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(matchup.map { "\($0.away.team.abbr) @ \($0.home.team.abbr)" } ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await hoops.fetchBox(id, force: true)
            await hoops.fetchArticles(game: id)
        }
        .task(id: box?.state) { await hoops.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before tip-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await hoops.fetchBox(id)
                guard let state = hoops.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }
}

/// The players of a league ranked on a figure: the figures side by side on top, the best 25 under them.
struct HoopsLeadersView: View {
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        let stat = hoops.leaderStat
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(HoopsLibrary.leaderStats, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { hoops.leaderStat = option }
                            } label: {
                                Text(option.title)
                                    .font(.footnote.weight(option == stat ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(option == stat ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                                    .foregroundStyle(option == stat ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            }
                            .buttonStyle(.plain)
                            .id(option)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(stat, anchor: .center) }
            }
            Group {
                if let leaders = hoops.leaders[stat] {
                    Rows(leaders) { leader in
                        LeaderRow(leader: leader, unit: stat.unit, route: hoops.route(.player(leader.athlete)))
                    }
                    .modifier(InsetCard())
                } else {
                    LoadingView(failed: hoops.failedLeaders.contains(stat)) { await hoops.fetchLeaders(stat, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: stat) { await hoops.fetchLeaders(stat) }
    }
}
