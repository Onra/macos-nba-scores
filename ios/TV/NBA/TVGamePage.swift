import NBAKit
import SwiftUI

/// A game of the NBA: before it, what to expect; then its score by quarter and the box score of each team.
struct TVGamePage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(FrenchTVStore.self) private var tv
    @Environment(\.scenePhase) private var phase
    @State private var shown = 0

    var body: some View {
        let box = model.boxes[id]
        let game = model.game(id)
        let sides: [Side] = box.map { $0.teams.map(\.side) } ?? game.map { [$0.away, $0.home] } ?? []
        let state = box?.state ?? game?.state ?? .pre
        let hidden = sides.count == 2 ? model.spoils(id, date: box?.date ?? game?.date, state: state) : model.noSpoilers
        Group {
            if sides.count == 2 {
                TVPage {
                    hero(box: box, game: game, sides: sides, state: state, hidden: hidden)
                    if hidden {
                        TVSpoilerCover { model.reveal(id) }
                    } else if let box {
                        if box.state != .pre {
                            TVLineScore(periods: box.periods, sides: sides).tvMargins()
                        }
                        if let articles = model.articles[id], !articles.isEmpty {
                            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
                        }
                        if box.state == .pre, box.teams.count == 2, let preview = box.preview {
                            TVPreview(preview: preview, teams: box.teams.map(\.side.team))
                        }
                        if box.teams.count == 2, box.teams.contains(where: \.hasPlayers) {
                            boxScore(box)
                        }
                    } else {
                        TVLoading(failed: model.failedBoxes.contains(id)) { await model.fetchBox(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: model.failedBoxes.contains(id)) { await model.fetchBox(id, force: true) }
            }
        }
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

    private func hero(box: BoxScore?, game: Game?, sides: [Side], state: Game.State, hidden: Bool) -> some View {
        let date = box?.date ?? game?.date
        let status: String = if state == .pre, let date {
            date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
        } else {
            box?.detail ?? game?.detail ?? ""
        }
        var facts = [box?.venue ?? game?.venue ?? "", box?.network ?? game?.network ?? ""]
        if let game {
            if let channel = tv.channels(for: game, sport: .nba).first { facts.append("🇫🇷 \(channel)") }
            if state == .pre { facts += [game.odds, game.overUnder] }
        }
        let recap = box?.recapURL ?? game?.recapURL
        return TVMatchHero(away: sides[0], home: sides[1], state: state, status: status, facts: facts.filter { !$0.isEmpty },
                           note: box?.note ?? game?.note ?? "", hidden: hidden,
                           awayRoute: .team(sides[0].team.id, 0), homeRoute: .team(sides[1].team.id, 0),
                           colors: [model.colors(team: sides[0].team.id).band, model.colors(team: sides[1].team.id).band]) {
            if let recap, !hidden {
                TVAction(title: "Recap", symbol: "play.fill", busy: model.openingRecap == id) {
                    Task {
                        await model.openRecap(game: id, date: date, away: sides[0].team.nick, home: sides[1].team.nick, video: recap)
                    }
                }
            }
        }
        .task(id: id) { if let game { await tv.load(for: game) } }
    }

    private func boxScore(_ box: BoxScore) -> some View {
        let team = box.teams[shown]
        func line(_ player: PlayerLine, dim: Bool = false) -> TVLine {
            TVLine(id: player.id, mark: .headshot(URL(string: "https://a.espncdn.com/i/headshots/nba/players/full/\(player.athlete).png")),
                   title: player.name, subtitle: dim ? player.reason : player.pos,
                   values: dim ? [] : BoxScore.columns.map { player.stats[$0] ?? "" }, strong: [1], dim: dim,
                   route: player.athlete.isEmpty ? nil : .player(player.athlete))
        }
        return VStack(alignment: .leading, spacing: 20) {
            TVHeading(title: "Box score") {
                Picker("Team", selection: $shown) {
                    ForEach(0..<2, id: \.self) { Text(box.teams[$0].side.team.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 700)
            }
            TVTable(title: "Starters", lead: "Player", columns: BoxScore.columns, lines: team.starters.map { line($0) })
                .tvMargins()
            TVTable(title: "Bench", lead: "Player", columns: BoxScore.columns, lines: team.bench.map { line($0) },
                    foot: TVLine(id: "totals", title: "Team", subtitle: team.summary, values: BoxScore.columns.map { team.totals[$0] ?? "" },
                                 strong: Set(0..<BoxScore.columns.count)))
                .tvMargins()
            if !team.dnp.isEmpty {
                TVTable(title: "Did not play", lead: "Player", lines: team.dnp.map { line($0, dim: true) }).tvMargins()
            }
        }
    }
}

/// Before a game: each team's chance, who is out, who to watch, how they have fared and their meetings.
struct TVPreview: View {
    let preview: GamePreview
    let teams: [Team]
    @Environment(AppModel.self) private var model

    var body: some View {
        let sides = [preview.away, preview.home]
        let tints = CompareView.tints(model.colors(team: teams[0].id), model.colors(team: teams[1].id), dark: true)
        if let away = preview.away.chance, let home = preview.home.chance {
            TVBlock {
                VStack(alignment: .leading, spacing: 16) {
                    Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack {
                        Text("\(teams[0].abbr) \(away.formatted(.number.precision(.fractionLength(1))))%")
                        Spacer()
                        Text("\(home.formatted(.number.precision(.fractionLength(1))))% \(teams[1].abbr)")
                    }
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    GeometryReader { proxy in
                        HStack(spacing: 6) {
                            Capsule().fill(tints.left)
                                .frame(width: max(10, (proxy.size.width - 6) * away / max(away + home, 1)))
                            Capsule().fill(tints.right)
                        }
                    }
                    .frame(height: 14)
                    if !preview.away.moneyLine.isEmpty || !preview.home.moneyLine.isEmpty {
                        HStack {
                            Text(preview.away.moneyLine)
                            Spacer()
                            Text("Money line")
                            Spacer()
                            Text(preview.home.moneyLine)
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                }
            }
            .tvMargins()
        }
        let compared = GamePreview.comparisons.filter { !(preview.away.stats[$0.label] ?? "").isEmpty }
        if !compared.isEmpty {
            TVTable(title: "Team comparison", lead: "Per game", columns: teams.map(\.abbr),
                    lines: compared.map { item in
                        let a = preview.away.stats[item.label] ?? "", h = preview.home.stats[item.label] ?? ""
                        let better = GamePreview.better(away: a, home: h, lowerIsBetter: item.lowerIsBetter)
                        return TVLine(id: item.label, title: item.title, values: [a, h], strong: better < 0 ? [0] : better > 0 ? [1] : [])
                    },
                    columnWidth: 200)
                .tvMargins()
        }
        if sides.contains(where: { !$0.injuries.isEmpty }) {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                ForEach(0..<2, id: \.self) { index in
                    TVTable(title: "\(teams[index].name) injuries", lead: "Player", columns: ["Status"],
                            lines: sides[index].injuries.isEmpty
                                ? [TVLine(id: "none", title: "No one reported")]
                                : sides[index].injuries.map { player in
                                    TVLine(id: player.id, mark: .headshot(player.headshot), title: player.name,
                                           subtitle: [player.what, player.injury.returnText.map { "back \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                           values: [player.injury.status], route: player.athlete.isEmpty ? nil : .player(player.athlete))
                                },
                            columnWidth: 200)
                }
            }
            .tvMargins()
        }
        if sides.contains(where: { !$0.leaders.isEmpty }) {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                ForEach(0..<2, id: \.self) { index in
                    TVTable(title: "\(teams[index].name) to watch", lead: "Player", columns: ["Per game"],
                            lines: sides[index].leaders.map { leader in
                                TVLine(id: leader.id, mark: .headshot(leader.headshot), title: leader.name, subtitle: leader.category,
                                       values: [leader.value], strong: [0], route: leader.athlete.isEmpty ? nil : .player(leader.athlete))
                            },
                            columnWidth: 160)
                }
            }
            .tvMargins()
        }
        if sides.contains(where: { !$0.recent.isEmpty }) {
            HStack(alignment: .top, spacing: TVLayout.gap) {
                ForEach(0..<2, id: \.self) { index in
                    TVTable(title: "\(teams[index].name) lately", lead: "Opponent", columns: ["", "Score"],
                            lines: sides[index].recent.map { game in
                                TVLine(id: game.id, mark: .logo(game.oppLogo), title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                                       subtitle: game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                       values: [game.result, "\(game.us)-\(game.them)"], strong: [0], route: .game(game.id))
                            },
                            columnWidth: 150)
                }
            }
            .tvMargins()
        }
        if !preview.meetings.isEmpty {
            TVTable(title: preview.series.isEmpty ? "This season's meetings" : preview.series, lead: "Game", columns: ["Score"],
                    lines: preview.meetings.map { meeting in
                        TVLine(id: meeting.id, title: "\(meeting.away) @ \(meeting.home)",
                               subtitle: meeting.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "",
                               values: [meeting.state == .pre ? "" : "\(meeting.awayScore)-\(meeting.homeScore)"], route: .game(meeting.id))
                    },
                    columnWidth: 220)
                .tvMargins()
        }
    }
}
