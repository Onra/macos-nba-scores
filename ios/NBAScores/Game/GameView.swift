import NBAKit
import SwiftUI

/// A game: the score, the periods, the win probability and the box score of each team.
struct GameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    var body: some View {
        let box = model.boxes[id]
        let game = model.game(id)
        let matchup = Matchup(box: box, game: game)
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
                                               live: box.state == .live) { model.colors(team: $0) }
                        }
                    }
                    if let articles = model.articles[id], !articles.isEmpty {
                        ArticleStrip(articles: articles, teams: box.teams.map(\.side.team)).padding(.horizontal, -Theme.margin)
                    }
                    if box.state == .pre, box.teams.count == 2, let preview = box.preview {
                        PreviewView(id: id, preview: preview, teams: box.teams.map(\.side.team))
                    }
                    if box.teams.count == 2 {
                        if box.teams.contains(where: \.hasPlayers) {
                            Picker("Team", selection: $shown) {
                                ForEach(0..<2, id: \.self) { Text(box.teams[$0].side.team.name).tag($0) }
                            }
                            .pickerStyle(.segmented)
                .labelsHidden()
                            TeamBoxCard(team: box.teams[shown], live: box.state == .live)
                        } else if box.preview == nil || box.state != .pre {
                            Text(box.state == .pre ? "The box score starts at tip-off" : "No box score yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 28)
                        }
                    }
                } else {
                    LoadingView(failed: model.failedBoxes.contains(id)) { await model.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(title(box: box, game: game))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.fetchBox(id, force: true)
            await model.fetchArticles(game: id)
        }
        // Once the game is known, and again when it starts or ends: the preview gives way to the recap.
        .task(id: box?.state) { await model.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before tip-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await model.fetchBox(id)
                guard let state = model.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }

    private func title(box: BoxScore?, game: Game?) -> String {
        if let box, box.teams.count == 2 { return "\(box.teams[0].side.team.abbr) @ \(box.teams[1].side.team.abbr)" }
        if let game { return "\(game.away.team.abbr) @ \(game.home.team.abbr)" }
        return "Game"
    }
}

/// What the top of a game's page says, from its box score, or from the scores until that is loaded.
struct Matchup {
    var away: Side
    var home: Side
    var state: Game.State
    var detail: String
    var date: Date?
    /// The tip-off, known or not to the hour: the day of the game.
    var tipoff: Date?
    var venue: String
    var network: String
    var note: String
    var odds = ""
    var recap: URL?
    /// The sport of the game: where a tap on a team leads.
    var sport = Sport.nba
    /// The day of the game as the scores file it, "Mon 14 Dec", with the year when it is not this one.
    var day = ""
    /// The week of an NFL game: "Week 14".
    var week = ""

    /// The NBA's days are the East Coast's, as in the strip of days: a game that tips off at 1:30 in
    /// Paris on a Tuesday is Monday's.
    static func nbaDay(_ date: Date?) -> String {
        guard let date else { return "" }
        let key = GameDay.eastern(date)
        let thisYear = GameDay.eastern(Date()).prefix(4)
        return key.prefix(4) == thisYear ? GameDay.label(key) : "\(GameDay.label(key)) \(key.prefix(4))"
    }

    func route(team id: String) -> Route {
        switch sport {
        case .nfl: .nfl(.team(id))
        case .cfb: .cfb(.team(id))
        case .cbb: .cbb(.team(id))
        case .wnba: .wnba(.team(id))
        case .ucl: .ucl(.team(id))
        case .mlb: .mlb(.team(id))
        case .nhl: .nhl(.team(id))
        default: .team(id, 0)
        }
    }

    init?(box: BoxScore?, game: Game?) {
        if let box, box.teams.count == 2 {
            away = box.teams[0].side
            home = box.teams[1].side
            state = box.state
            detail = box.detail
            date = box.timeValid ? box.date : nil
            tipoff = box.date ?? game?.date
            venue = box.venue
            network = box.network.isEmpty ? game?.network ?? "" : box.network
            note = box.note
            recap = box.recapURL
            // The summary names the teams in full: the scores have the short names.
            if let game {
                away.team.name = game.away.team.name
                home.team.name = game.home.team.name
            } else {
                away.team.name = away.team.nick.isEmpty ? away.team.name : away.team.nick
                home.team.name = home.team.nick.isEmpty ? home.team.name : home.team.nick
            }
        } else if let game {
            away = game.away
            home = game.home
            state = game.state
            detail = game.detail
            date = game.timeValid ? game.date : nil
            tipoff = game.date
            venue = game.venue
            network = game.network
            note = game.cup != nil ? "" : game.note
            recap = game.recapURL
        } else {
            return nil
        }
        if let game, game.state == .pre { odds = [game.odds, game.overUnder].filter { !$0.isEmpty }.joined(separator: " · ") }
        day = Matchup.nbaDay(tipoff)
    }

    func lost(_ side: Side) -> Bool {
        guard state == .post, let a = away.score, let h = home.score, a != h else { return false }
        return (side == away ? a : h) < max(a, h)
    }

    /// What the French guide needs of the game: its two teams, when it starts, and whether it is over.
    var game: Game {
        var game = Game()
        game.away = away
        game.home = home
        game.state = state
        game.date = date ?? .distantPast
        game.timeValid = date != nil
        return game
    }
}

/// The two teams face to face, the score between them. A team opens its page.
struct MatchupHeader: View {
    /// ESPN's id of the game.
    let id: String
    let matchup: Matchup
    /// The result is kept from the reader.
    var hidden = false
    @Environment(AppModel.self) private var model
    @Environment(FrenchTVStore.self) private var tv

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 3) {
                // When the game is: its day once it has started (before, the day stands with the hour
                // between the teams), and for the NFL its week.
                let when = [matchup.state == .pre ? "" : matchup.day, matchup.week].filter { !$0.isEmpty }
                if !when.isEmpty {
                    Text(when.joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                if !matchup.note.isEmpty {
                    HStack(spacing: 4) {
                        if CupRound(headline: matchup.note) != nil { Image(systemName: "trophy.fill").font(.system(size: 9)) }
                        Text(matchup.note.replacingOccurrences(of: " - ", with: " · "))
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .center, spacing: 4) {
                team(matchup.away)
                if !hidden { score(matchup.away) }
                Group {
                    if hidden {
                        Text(matchup.state == .live ? "Live" : "Final")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(matchup.state == .live ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.secondary))
                    } else {
                        status
                    }
                }
                .frame(minWidth: 64)
                if !hidden { score(matchup.home) }
                team(matchup.home)
            }
            // The American network, then the French channels that show the game live.
            let french = tv.channels(for: matchup.game, sport: matchup.sport)
            let facts = [matchup.venue, matchup.state == .post ? "" : matchup.network,
                         french.isEmpty ? "" : "\(french.joined(separator: ", ")) in France", matchup.odds].filter { !$0.isEmpty }
            if !facts.isEmpty {
                Text(facts.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let store = model.store(for: matchup.sport) {
                if matchup.state == .post {
                    let busy = store.openingRecap == id
                    Button {
                        Task { await store.openRecap(id) }
                    } label: {
                        Label("Watch the recap", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .opacity(busy ? 0 : 1)
                            .overlay { if busy { ProgressView().controlSize(.small) } }
                    }
                    .buttonStyle(.glass)
                    .disabled(busy)
                    .accessibilityHint(NFLGameCard.recapHint)
                }
            } else if let recap = matchup.recap {
                let busy = model.openingRecap == id
                Button {
                    Task {
                        await model.openRecap(game: id, date: matchup.tipoff, away: matchup.away.team.nick,
                                              home: matchup.home.team.nick, video: recap)
                    }
                } label: {
                    Label("Watch the recap", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .opacity(busy ? 0 : 1)
                        .overlay { if busy { ProgressView().controlSize(.small) } }
                }
                .buttonStyle(.glass)
                .disabled(busy)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .frenchGuide(for: matchup.game)
    }

    private func team(_ side: Side) -> some View {
        PaneLink(value: matchup.route(team: side.team.id)) {
            VStack(spacing: 5) {
                Logo(side.team, size: 52)
                // A college team's rank in the poll stands before its name.
                Text((side.rank.map { "#\($0) " } ?? "") + side.team.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                // The record would say who won.
                Text(hidden ? " " : side.record).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(side.team.id.isEmpty)
    }

    @ViewBuilder private func score(_ side: Side) -> some View {
        if matchup.state != .pre, let score = side.score {
            Text("\(score)")
                .font(.system(size: 34, weight: matchup.lost(side) ? .regular : .bold))
                .monospacedDigit()
                .foregroundStyle(matchup.lost(side) ? .secondary : .primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(minWidth: 58)
        }
    }

    @ViewBuilder private var status: some View {
        switch matchup.state {
        case .pre:
            if let date = matchup.date {
                VStack(spacing: 2) {
                    Text(date.formatted(date: .omitted, time: .shortened)).font(.title2.weight(.bold)).monospacedDigit()
                    Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(matchup.detail.isEmpty ? "TBD" : matchup.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        case .live:
            VStack(spacing: 4) {
                Text("LIVE").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Theme.live, in: .capsule)
                Text(matchup.detail.replacingOccurrences(of: " - ", with: "\n"))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.live)
            }
        case .post:
            Text(matchup.detail).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
        }
    }
}

/// The score by period.
struct LineScore: View {
    /// "1", "2", "3", "4", "OT"
    let periods: [String]
    let sides: [Side]

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 84, height: 1)
                ForEach(periods, id: \.self) { Caption($0).frame(maxWidth: .infinity, alignment: .trailing) }
                Caption("T").frame(maxWidth: .infinity, alignment: .trailing)
            }
            ForEach(sides, id: \.team.id) { side in
                HStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Logo(side.team, size: 22)
                        Text(side.team.abbr).font(.subheadline.weight(.semibold))
                    }
                    .frame(width: 84, alignment: .leading)
                    ForEach(periods.indices, id: \.self) { i in
                        Text(i < side.lines.count ? side.lines[i] : "")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    Text(side.score.map(String.init) ?? "")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.subheadline)
                .monospacedDigit()
            }
        }
        .card()
    }
}

/// The players of a team: the names stay on the left, the figures scroll sideways.
struct TeamBoxCard: View {
    let team: TeamBox
    var live = false
    /// The columns, as ESPN labels them: the NBA's unless others are given.
    var columns = BoxScore.columns
    /// A player's card, in his league.
    var route: (String) -> Route = { .player($0) }

    static let widths: [CGFloat] = [40, 36, 36, 36, 34, 34, 32, 52, 50, 50, 42]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatTable(columns: columns, widths: TeamBoxCard.widths, rows: rows) { player in
                HStack(spacing: 5) {
                    // While the game is live, a red dot marks the five on the court.
                    if live {
                        Circle().fill(player.onCourt ? Theme.live : .clear).frame(width: 6, height: 6)
                            .accessibilityLabel(player.onCourt ? "On the court" : "")
                    }
                    Text(player.name).font(.subheadline.weight(player.top ? .semibold : .regular))
                    Text(player.pos).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            if !team.dnp.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Caption("Did not play").padding(.top, 14).padding(.bottom, 6)
                    ForEach(team.dnp) { player in
                        PaneLink(value: route(player.athlete)) {
                            HStack(spacing: 8) {
                                Text(player.name).font(.subheadline)
                                Text(player.reason).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(height: 32)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(player.athlete.isEmpty)
                    }
                }
                .padding(.horizontal, 14)
            }
            if !team.summary.isEmpty {
                Text(team.summary)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }

    private var rows: [StatRow<PlayerLine>] {
        func row(_ player: PlayerLine) -> StatRow<PlayerLine> {
            StatRow(id: player.id, item: player,
                    cells: columns.map { StatCell(player.stats[$0] ?? "", bold: $0 == "PTS" && player.top) },
                    route: player.athlete.isEmpty ? nil : route(player.athlete))
        }
        var rows: [StatRow<PlayerLine>] = [.header("Starters")] + team.starters.map(row)
        if !team.bench.isEmpty { rows += [.header("Bench")] + team.bench.map(row) }
        var total = PlayerLine()
        total.name = "Total"
        rows.append(StatRow(id: "total", item: total, cells: columns.map { StatCell(team.totals[$0] ?? "") }, total: true))
        return rows
    }
}

/// In no-spoiler mode, what stands in place of a game's result: a way to ask for it.
struct SpoilerCover: View {
    var title = "The result is hidden"
    var button = "Show the result"
    let reveal: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "eye.slash.fill").font(.system(size: 34)).foregroundStyle(.tertiary)
            VStack(spacing: 4) {
                Text(title).font(.headline)
                Text("No-spoiler mode is on.").font(.subheadline).foregroundStyle(.secondary)
            }
            Button(action: reveal) {
                Label(button, systemImage: "eye").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glassProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }
}
