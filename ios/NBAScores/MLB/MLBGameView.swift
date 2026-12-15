import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

extension Matchup {
    /// The top of an MLB game's page, from its summary, or from the scores until that is loaded.
    init?(mlb box: MLBBox?, game: MLBGame?) {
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
        sport = .mlb
        // Baseball's days are the East Coast's, as in the strip of days.
        day = Matchup.nbaDay(tipoff)
    }
}

/// A game of baseball: the runs inning by inning, how they came, and the batters and the pitchers of
/// both teams. Before the first pitch, the starters and what there is to know.
struct MLBGameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    @Environment(\.scenePhase) private var phase
    @State private var part = Part.recap
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    enum Part: String, CaseIterable {
        case recap = "Recap"
        case box = "Box score"
    }

    var body: some View {
        let box = mlb.boxes[id]
        let game = mlb.game(id)
        let matchup = Matchup(mlb: box, game: game)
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
                        before(box)
                    } else {
                        if let diamond = box.diamond { DiamondCard(diamond: diamond) }
                        Picker("Part", selection: $part) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        switch part {
                        case .recap: recap(box)
                        case .box: players(box)
                        }
                    }
                } else {
                    LoadingView(failed: mlb.failedBoxes.contains(id)) { await mlb.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(matchup.map { "\($0.away.team.abbr) @ \($0.home.team.abbr)" } ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await mlb.fetchBox(id, force: true)
            await mlb.fetchArticles(game: id)
        }
        .task(id: box?.state) { await mlb.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before the first pitch.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await mlb.fetchBox(id)
                guard let state = mlb.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }

    private func teams(_ box: MLBBox) -> [Team] { [box.away.team, box.home.team] }

    @ViewBuilder private func articles(_ box: MLBBox) -> some View {
        if let articles = mlb.articles[id], !articles.isEmpty {
            ArticleStrip(articles: articles, teams: teams(box)).padding(.horizontal, -Theme.margin)
        }
    }

    @ViewBuilder private func before(_ box: MLBBox) -> some View {
        if box.teams.contains(where: { $0.starter != nil }) { starters(box) }
        articles(box)
        if let preview = box.preview {
            PreviewView(id: id, preview: preview, teams: teams(box), sport: .mlb)
        }
        facts(box)
    }

    /// The pitchers expected to start, face to face, each with his season.
    private func starters(_ box: MLBBox) -> some View {
        VStack(spacing: 10) {
            Caption("Probable starters")
            HStack(alignment: .top, spacing: 8) {
                ForEach(0..<2, id: \.self) { index in
                    let pitcher = box.teams[index].starter
                    PaneLink(value: Route.mlb(.player(pitcher?.athlete ?? ""))) {
                        VStack(spacing: 5) {
                            Headshot(url: pitcher.flatMap { URL(string: "https://a.espncdn.com/i/headshots/mlb/players/full/\($0.athlete).png") }, size: 56)
                            Text(pitcher?.name ?? "TBD").font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(pitcher?.line ?? "").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(pitcher == nil)
                }
            }
        }
        .card()
    }

    @ViewBuilder private func recap(_ box: MLBBox) -> some View {
        InningsCard(box: box)
        if box.win != nil || box.loss != nil { decision(box) }
        if box.winProbability.count > 1 {
            WinProbabilityCard(points: box.winProbability, periodStarts: box.inningStarts, away: box.away.team,
                               home: box.home.team, live: box.state == .live, periodName: { "\($0 + 1)" },
                               when: { "\($0.clock) \(MLBBox.ordinal($0.period))" }) { mlb.colors(team: $0) }
        }
        if !box.scoring.isEmpty { scoring(box) }
        articles(box)
        facts(box)
    }

    /// The pitchers the game is put down to: the win, the loss, the save.
    private func decision(_ box: MLBBox) -> some View {
        let rows = [("Win", box.win), ("Loss", box.loss), ("Save", box.save)].compactMap { label, pitcher in
            pitcher.map { (label, $0) }
        }
        return VStack(spacing: 0) {
            ForEach(rows, id: \.0) { label, pitcher in
                PaneLink(value: Route.mlb(.player(pitcher.athlete))) {
                    HStack(spacing: 10) {
                        Text(label).font(.subheadline).foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
                        Logo(url: mlb.teams[pitcher.teamID]?.logo, size: 20)
                        Text(pitcher.name).font(.subheadline.weight(.medium))
                        Spacer(minLength: 4)
                        Text(pitcher.line).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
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

    /// How the runs came, inning by inning.
    private func scoring(_ box: MLBBox) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption("Scoring").padding(.bottom, 4)
            ForEach(box.scoring) { play in
                let side = play.top ? box.away : box.home
                HStack(alignment: .top, spacing: 10) {
                    Logo(side.team, size: 24).padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(play.when).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        Text(play.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Text("\(play.awayScore)–\(play.homeScore)").font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .padding(.vertical, 8)
                if play.id != box.scoring.last?.id { Divider().padding(.leading, 34) }
            }
        }
        .card()
    }

    @ViewBuilder private func players(_ box: MLBBox) -> some View {
        if box.teams.contains(where: { !$0.batting.isEmpty }) {
            Picker("Team", selection: $shown) {
                Text(box.away.team.nick.isEmpty ? box.away.team.abbr : box.away.team.nick).tag(0)
                Text(box.home.team.nick.isEmpty ? box.home.team.abbr : box.home.team.nick).tag(1)
            }
            .pickerStyle(.segmented)
            let team = box.teams[shown]
            BoxTableCard(title: "Batting", table: team.batting, batters: true)
            if !team.notes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(team.notes) { note in
                        (Text("\(note.label)  ").fontWeight(.bold) + Text(note.text))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .card()
            }
            BoxTableCard(title: "Pitching", table: team.pitching, batters: false)
        } else {
            Text("No box score yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }

    @ViewBuilder private func facts(_ box: MLBBox) -> some View {
        let rows: [(String, String)] = [
            ("Ballpark", [box.venue, box.city].filter { !$0.isEmpty }.joined(separator: "\n")),
            ("Attendance", box.attendance.map { $0.formatted() } ?? ""),
            ("Time of game", box.duration),
            ("Home plate umpire", box.umpire),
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

/// The runs inning by inning, then each team's runs, hits and errors. A long game scrolls sideways.
private struct InningsCard: View {
    let box: MLBBox

    private static let column: CGFloat = 21

    var body: some View {
        ScrollView(.horizontal) {
            VStack(spacing: 9) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: 70, height: 1)
                    ForEach(box.innings, id: \.self) { Caption($0).frame(width: InningsCard.column, alignment: .trailing) }
                    ForEach(["R", "H", "E"], id: \.self) { Caption($0).frame(width: InningsCard.column + 5, alignment: .trailing) }
                }
                ForEach(0..<2, id: \.self) { index in
                    let team = box.teams[index]
                    HStack(spacing: 0) {
                        HStack(spacing: 6) {
                            Logo(team.side.team, size: 20)
                            Text(team.side.team.abbr).font(.footnote.weight(.semibold))
                        }
                        .frame(width: 70, alignment: .leading)
                        ForEach(box.innings.indices, id: \.self) { i in
                            // The home team does not bat in the bottom of the ninth when it leads.
                            Text(i < team.side.lines.count ? team.side.lines[i] : (box.state == .post ? "x" : ""))
                                .foregroundStyle(.secondary)
                                .frame(width: InningsCard.column, alignment: .trailing)
                        }
                        Text(team.side.score.map(String.init) ?? "").fontWeight(.bold).frame(width: InningsCard.column + 5, alignment: .trailing)
                        Text(team.hits.map(String.init) ?? "").frame(width: InningsCard.column + 5, alignment: .trailing)
                        Text(team.errors.map(String.init) ?? "").frame(width: InningsCard.column + 5, alignment: .trailing)
                    }
                    .font(.footnote)
                    .monospacedDigit()
                }
            }
            .padding(14)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }
}

/// While a game is played: the bases, the count, and who faces whom.
private struct DiamondCard: View {
    let diamond: Diamond

    var body: some View {
        HStack(spacing: 14) {
            Bases(diamond: diamond, size: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(diamond.count).font(.subheadline.weight(.semibold)).monospacedDigit()
                if !diamond.batter.isEmpty || !diamond.pitcher.isEmpty {
                    Text([diamond.batter.isEmpty ? "" : "\(diamond.batter) at bat", diamond.pitcher.isEmpty ? "" : "\(diamond.pitcher) pitching"]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

/// The batters or the pitchers of a team: the names stay on the left, the figures scroll sideways.
/// A player who came in for another stands under him, set in.
private struct BoxTableCard: View {
    let title: String
    let table: BoxTable
    let batters: Bool

    var body: some View {
        StatTable(columns: table.labels, widths: widths, leadWidth: 150, rows: rows) { line in
            HStack(spacing: 5) {
                Text(line.name).font(.subheadline.weight(line.starter ? .medium : .regular))
                    .padding(.leading, batters && !line.starter ? 10 : 0)
                Text(line.pos).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 8)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }

    /// Each column as wide as its longest figure.
    private var widths: [CGFloat] {
        table.labels.indices.map { i in
            let longest = ([table.labels[i]] + table.lines.map { i < $0.values.count ? $0.values[i] : "" }
                + [i < table.totals.count ? table.totals[i] : ""]).map(\.count).max() ?? 0
            return max(34, CGFloat(longest) * 8.5 + 12)
        }
    }

    private var rows: [StatRow<BoxLine>] {
        var rows: [StatRow<BoxLine>] = [.header(title)]
        rows += table.lines.map { line in
            StatRow(id: line.id, item: line, cells: line.values.map { StatCell($0) },
                    route: line.athlete.isEmpty ? nil : .mlb(.player(line.athlete)))
        }
        if table.lines.count > 1, table.totals.contains(where: { !$0.isEmpty }) {
            rows.append(StatRow(id: "total", item: BoxLine(name: "Team"), cells: table.totals.map { StatCell($0) }, total: true))
        }
        return rows
    }
}
