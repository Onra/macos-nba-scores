import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

extension Matchup {
    /// The top of an NHL game's page, from its summary, or from the scores until that is loaded.
    init?(nhl box: NHLBox?, game: NHLGame?) {
        if let box, !box.away.team.id.isEmpty {
            away = box.away
            home = box.home
            state = box.state
            detail = box.detail
            date = box.timeValid ? box.date : nil
            tipoff = box.date ?? game?.game.date
            venue = box.venue
            network = box.network.isEmpty ? game?.game.network ?? "" : box.network
            note = game.map { [$0.round, $0.game.seasonType == 3 ? $0.game.note : ""].filter { !$0.isEmpty }.joined(separator: " · ") } ?? ""
            if note.isEmpty { note = box.note }
            // The summary names the teams in full: the nickname is what fits.
            away.team.name = away.team.nick.isEmpty ? away.team.name : away.team.nick
            home.team.name = home.team.nick.isEmpty ? home.team.name : home.team.nick
        } else if let game {
            away = game.game.away
            home = game.game.home
            state = game.game.state
            detail = game.game.detail
            date = game.game.timeValid ? game.game.date : nil
            tipoff = game.game.date
            venue = game.game.venue
            network = game.game.network
            note = [game.round, game.game.seasonType == 3 ? game.game.note : ""].filter { !$0.isEmpty }.joined(separator: " · ")
        } else {
            return nil
        }
        if let game, game.game.state == .pre { odds = game.game.odds }
        sport = .nhl
        // Hockey's days are the East Coast's, as in the strip of days.
        day = Matchup.nbaDay(tipoff)
    }
}

/// A game of hockey: the goals period by period, who scored them, the figures of the two teams, and
/// their skaters and their goalies. Before the puck drops, what there is to know.
struct NHLGameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @Environment(\.scenePhase) private var phase
    @State private var part = Part.recap
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    enum Part: String, CaseIterable {
        case recap = "Recap"
        case box = "Box score"
    }

    var body: some View {
        let box = nhl.boxes[id]
        let game = nhl.game(id)
        let matchup = Matchup(nhl: box, game: game)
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
                    if box.state == .pre {
                        articles(box)
                        if let preview = box.preview {
                            PreviewView(id: id, preview: preview, teams: [box.away.team, box.home.team], sport: .nhl)
                        }
                        facts(box)
                    } else {
                        Picker("Part", selection: $part) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                .labelsHidden()
                        switch part {
                        case .recap: recap(box)
                        case .box: players(box)
                        }
                    }
                } else {
                    LoadingView(failed: nhl.failedBoxes.contains(id)) { await nhl.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(matchup.map { "\($0.away.team.abbr) @ \($0.home.team.abbr)" } ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await nhl.fetchBox(id, force: true)
            await nhl.fetchArticles(game: id)
        }
        .task(id: box?.state) { await nhl.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before the puck drops.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await nhl.fetchBox(id)
                guard let state = nhl.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }

    @ViewBuilder private func articles(_ box: NHLBox) -> some View {
        if let articles = nhl.articles[id], !articles.isEmpty {
            ArticleStrip(articles: articles, teams: [box.away.team, box.home.team]).padding(.horizontal, -Theme.margin)
        }
    }

    @ViewBuilder private func recap(_ box: NHLBox) -> some View {
        LineScore(periods: box.periods.map { $0.replacingOccurrences(of: "st", with: "").replacingOccurrences(of: "nd", with: "").replacingOccurrences(of: "rd", with: "") },
                  sides: [box.away, box.home])
        if !box.goals.isEmpty { goals(box) }
        if box.win != nil || box.loss != nil { decision(box) }
        if !box.stats.isEmpty { stats(box) }
        articles(box)
        facts(box)
    }

    /// The goals, period by period: who scored, who helped, and the score then.
    private func goals(_ box: NHLBox) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption("Goals").padding(.bottom, 4)
            ForEach(box.goals) { goal in
                let side = goal.teamID == box.home.team.id ? box.home : box.away
                HStack(alignment: .top, spacing: 10) {
                    Logo(side.team, size: 24).padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(goal.when).font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(.secondary)
                            if !goal.strength.isEmpty {
                                Text(goal.strength)
                                    .font(.caption2.weight(.heavy))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
                            }
                        }
                        Text(goal.scorer).font(.subheadline.weight(.medium))
                        if !goal.assists.isEmpty {
                            Text(goal.assists.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 6)
                    Text("\(goal.awayScore)–\(goal.homeScore)").font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .padding(.vertical, 8)
                if goal.id != box.goals.last?.id { Divider().padding(.leading, 34) }
            }
        }
        .card()
    }

    /// The goalies the game is put down to.
    private func decision(_ box: NHLBox) -> some View {
        let rows = [("Win", box.win), ("Loss", box.loss)].compactMap { label, goalie in goalie.map { (label, $0) } }
        return VStack(spacing: 0) {
            ForEach(rows, id: \.0) { label, goalie in
                PaneLink(value: Route.nhl(.player(goalie.athlete))) {
                    HStack(spacing: 10) {
                        Text(label).font(.subheadline).foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
                        Text(goalie.name).font(.subheadline.weight(.medium))
                        Spacer(minLength: 4)
                        Text(goalie.line).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 9)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if label != rows.last?.0 { Divider() }
            }
        }
        .modifier(InsetCard())
    }

    /// The figures of the two teams side by side, the better one in bold.
    private func stats(_ box: NHLBox) -> some View {
        VStack(spacing: 0) {
            HStack {
                Logo(box.away.team, size: 24)
                Spacer()
                Caption("Team stats")
                Spacer()
                Logo(box.home.team, size: 24)
            }
            .padding(.bottom, 6)
            ForEach(box.stats) { line in
                let better = NHLGameView.better(line)
                HStack {
                    Text(line.away).fontWeight(better < 0 ? .bold : .regular).frame(width: 76, alignment: .leading)
                    Spacer(minLength: 4)
                    Text(line.label).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text(line.home).fontWeight(better > 0 ? .bold : .regular).frame(width: 76, alignment: .trailing)
                }
                .font(.subheadline)
                .monospacedDigit()
                .padding(.vertical, 8)
                if line.id != box.stats.last?.id { Divider() }
            }
        }
        .card()
    }

    /// Which side a figure favours: -1 the away team, 1 the home team, 0 neither. "1/5" is a power play,
    /// goals out of chances: neither.
    static func better(_ line: NHLTeamStat) -> Int {
        guard let a = Double(line.away), let h = Double(line.home), a != h else { return 0 }
        return (a > h) != NHLBox.lowerIsBetter.contains(line.label) ? -1 : 1
    }

    @ViewBuilder private func players(_ box: NHLBox) -> some View {
        if box.teams.contains(where: { !$0.forwards.isEmpty }) {
            Picker("Team", selection: $shown) {
                Text(box.away.team.nick.isEmpty ? box.away.team.abbr : box.away.team.nick).tag(0)
                Text(box.home.team.nick.isEmpty ? box.home.team.abbr : box.home.team.nick).tag(1)
            }
            .pickerStyle(.segmented)
                .labelsHidden()
            let team = box.teams[shown]
            BoxTableCard(title: "Forwards", table: team.forwards) { .nhl(.player($0)) }
            BoxTableCard(title: "Defense", table: team.defense) { .nhl(.player($0)) }
            BoxTableCard(title: "Goalies", table: team.goalies) { .nhl(.player($0)) }
        } else {
            Text("No box score yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }

    @ViewBuilder private func facts(_ box: NHLBox) -> some View {
        let rows: [(String, String)] = [
            ("Arena", [box.venue, box.city].filter { !$0.isEmpty }.joined(separator: "\n")),
            ("Attendance", box.attendance.map { $0.formatted() } ?? ""),
            ("TV", box.state == .post ? "" : box.network),
        ].filter { !$0.1.isEmpty }
        if !rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(rows, id: \.0) { row in
                    FactRow(label: row.0, value: row.1)
                    if row.0 != rows.last?.0 { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }
}
