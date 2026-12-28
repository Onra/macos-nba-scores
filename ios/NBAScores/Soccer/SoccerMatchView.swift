import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A match: the two teams and the score, then what happened in it, the figures of both teams and their
/// line-ups. Before kick-off, where and when it is played.
struct SoccerMatchView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl
    @Environment(\.scenePhase) private var phase
    @State private var showing = Part.summary
    /// The team whose line-up shows: 0 home, 1 away.
    @State private var shown = 0

    enum Part: String, CaseIterable {
        case summary = "Summary"
        case stats = "Stats"
        case lineups = "Line-ups"
    }

    /// The top of the page, as any game's, the home team on the left as football has it.
    private func matchup(_ match: Match) -> Matchup? {
        let game = match.game
        guard var matchup = Matchup(box: nil, game: game) else { return nil }
        matchup.away = game.home
        matchup.home = game.away
        matchup.sport = .ucl
        matchup.recap = nil
        matchup.odds = ""
        matchup.note = match.stage
        return matchup
    }

    var body: some View {
        let detail = ucl.details[id]
        let match = detail?.match ?? ucl.match(id)
        let matchup = match.flatMap(matchup)
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
        let hidden = matchup.map { model.spoils(id, date: $0.tipoff, state: $0.state) } ?? model.noSpoilers
        ScrollView {
            VStack(spacing: 14) {
                if let matchup, let match {
                    MatchupHeader(id: id, matchup: matchup, hidden: hidden)
                    if !hidden, !match.outcome.isEmpty {
                        Text(match.outcome).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    }
                }
                if hidden {
                    if matchup != nil { SpoilerCover { withAnimation(.snappy) { model.reveal(id) } } }
                } else if let detail {
                    if detail.match.state != "pre" {
                        Picker("Part", selection: $showing) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                .labelsHidden()
                    }
                    switch detail.match.state == "pre" ? .summary : showing {
                    case .summary: summary(detail)
                    case .stats: stats(detail)
                    case .lineups: lineups(detail)
                    }
                } else {
                    LoadingView(failed: ucl.failedDetails.contains(id)) { await ucl.fetchDetail(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(match.map { "\($0.home.team.abbr) v \($0.away.team.abbr)" } ?? "Match")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await ucl.fetchDetail(id, force: true)
            await ucl.fetchArticles(match: id)
        }
        .task(id: detail?.match.state) { await ucl.fetchArticles(match: id) }
        // While the match is on screen: every 30 s when it is played, every 5 minutes before kick-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await ucl.fetchDetail(id)
                guard let state = ucl.details[id]?.match.state, state != "post" else { return }
                try? await Task.sleep(for: .seconds(state == "in" ? 30 : 300))
            }
        }
    }

    // MARK: Summary

    @ViewBuilder private func summary(_ detail: MatchDetail) -> some View {
        let told = detail.events
        if !told.isEmpty {
            VStack(spacing: 0) {
                ForEach(told) { event in
                    EventRow(event: event)
                    if event.id != told.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        } else if detail.match.state != "pre" {
            Text("Nothing to tell yet").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 20)
        }
        if let articles = ucl.articles[id], !articles.isEmpty {
            ArticleStrip(articles: articles, teams: [detail.match.game.home.team, detail.match.game.away.team]).padding(.horizontal, -Theme.margin)
        }
        if detail.match.state == "pre", !detail.lineups.isEmpty { lineups(detail) }
        facts(detail)
    }

    @ViewBuilder private func facts(_ detail: MatchDetail) -> some View {
        let match = detail.match
        let lines: [(String, String)] = [
            ("Stadium", [match.venue, match.city].filter { !$0.isEmpty }.joined(separator: ", ")),
            ("Attendance", detail.attendance.map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) } ?? ""),
            ("Referee", detail.referee),
        ].filter { !$0.1.isEmpty }
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ForEach(lines, id: \.0) { line in
                    FactRow(label: line.0, value: line.1)
                    if line.0 != lines.last?.0 { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    // MARK: Stats

    @ViewBuilder private func stats(_ detail: MatchDetail) -> some View {
        if detail.stats.isEmpty {
            Text("No figures yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        } else {
            let home = ucl.colors(team: detail.match.home.team.id).band
            let away = ucl.colors(team: detail.match.away.team.id).band
            VStack(spacing: 14) {
                HStack {
                    Logo(url: detail.match.home.team.logo, size: 24)
                    Spacer()
                    Logo(url: detail.match.away.team.logo, size: 24)
                }
                ForEach(detail.stats) { stat in
                    VStack(spacing: 5) {
                        HStack {
                            Text(stat.home).font(.subheadline.weight(.semibold)).monospacedDigit()
                            Spacer()
                            Text(stat.label).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(stat.away).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        GeometryReader { proxy in
                            HStack(spacing: 3) {
                                Capsule().fill(home).frame(width: max(4, (proxy.size.width - 3) * stat.share))
                                Capsule().fill(away.opacity(0.55))
                            }
                        }
                        .frame(height: 5)
                    }
                }
            }
            .card()
        }
    }

    // MARK: Line-ups

    @ViewBuilder private func lineups(_ detail: MatchDetail) -> some View {
        if detail.lineups.count == 2 {
            Picker("Team", selection: $shown) {
                ForEach(0..<2, id: \.self) { Text(detail.lineups[$0].team.name).tag($0) }
            }
            .pickerStyle(.segmented)
                .labelsHidden()
            let lineup = detail.lineups[shown]
            sheet(lineup.formation.isEmpty ? "Starting eleven" : "Starting eleven · \(lineup.formation)", lineup.starters)
            if !lineup.bench.isEmpty { sheet("Substitutes", lineup.bench) }
        } else {
            Text("The line-ups come out about an hour before kick-off").font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.vertical, 20)
        }
    }

    private func sheet(_ title: String, _ players: [LineupPlayer]) -> some View {
        VStack(spacing: 10) {
            SectionTitle(title)
            VStack(spacing: 0) {
                ForEach(players) { player in
                    PaneLink(value: Route.ucl(.player(player.id))) {
                        HStack(spacing: 10) {
                            Text(player.jersey).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                                .frame(width: 24, alignment: .trailing)
                            Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            if player.goals > 0 {
                                HStack(spacing: 1) {
                                    ForEach(0..<player.goals, id: \.self) { _ in Image(systemName: "soccerball").font(.system(size: 11)) }
                                }
                            }
                            if player.yellow { CardMark(color: .yellow) }
                            if player.red { CardMark(color: .red) }
                            Spacer(minLength: 4)
                            if !player.on.isEmpty {
                                Label(player.on, systemImage: "arrow.up").font(.caption).monospacedDigit().foregroundStyle(.green)
                                    .labelStyle(.titleAndIcon)
                            }
                            if !player.off.isEmpty {
                                Label(player.off, systemImage: "arrow.down").font(.caption).monospacedDigit().foregroundStyle(.red)
                                    .labelStyle(.titleAndIcon)
                            }
                            if !player.pos.isEmpty {
                                Text(player.pos.split(separator: "-").first.map(String.init) ?? player.pos)
                                    .font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                            }
                        }
                        .padding(.vertical, 9)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(player.id.isEmpty)
                    if player.id != players.last?.id { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }
}

/// A card shown to a player, as small as a letter.
struct CardMark: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 13)
    }
}

/// Something that happened in a match: the home team's on the left, the away team's on the right, the
/// minute between them.
private struct EventRow: View {
    let event: MatchEvent

    var body: some View {
        HStack(spacing: 8) {
            side(event.home ? event : nil, alignment: .trailing)
            Text(event.minute).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).frame(width: 46)
            side(event.home ? nil : event, alignment: .leading)
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder private func side(_ event: MatchEvent?, alignment: HorizontalAlignment) -> some View {
        if let event {
            HStack(spacing: 7) {
                if alignment == .leading { mark(event) }
                VStack(alignment: alignment, spacing: 1) {
                    Text(event.player).font(.subheadline.weight(event.isGoal ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
                    let more = detail(event)
                    if !more.isEmpty {
                        Text(more).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                if alignment == .trailing { mark(event) }
            }
            .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
    }

    private func detail(_ event: MatchEvent) -> String {
        switch event.kind {
        case .goal: event.other.isEmpty ? "" : "Assist: \(event.other)"
        case .penalty: "Penalty"
        case .ownGoal: "Own goal"
        case .missedPenalty: "Penalty missed"
        case .substitution: event.other.isEmpty ? "" : "for \(event.other)"
        case .secondYellow: "Second yellow card"
        default: ""
        }
    }

    @ViewBuilder private func mark(_ event: MatchEvent) -> some View {
        switch event.kind {
        case .goal, .penalty: Image(systemName: "soccerball").font(.system(size: 14))
        case .ownGoal: Image(systemName: "soccerball").font(.system(size: 14)).foregroundStyle(.red)
        case .missedPenalty: Image(systemName: "xmark.circle").font(.system(size: 14)).foregroundStyle(.secondary)
        case .yellow: CardMark(color: .yellow)
        case .secondYellow, .red: CardMark(color: .red)
        case .substitution: Image(systemName: "arrow.left.arrow.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.green)
        }
    }
}
