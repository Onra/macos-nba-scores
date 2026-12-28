import NBAKit
import NFLKit
import SwiftUI

extension Matchup {
    /// The top of an NFL game's page, from its summary, or from the scores until that is loaded.
    /// `sport`: the NFL, or college football. `names`: the short names of the colleges, by ESPN's id,
    /// for a game the scores do not have.
    init?(nfl box: NFLBox?, game: NFLGame?, sport: Sport = .nfl, names: [String: String] = [:]) {
        if let box, !box.away.team.id.isEmpty {
            away = box.away
            home = box.home
            state = box.state
            detail = box.detail
            date = box.timeValid ? box.date : nil
            tipoff = box.date ?? game?.game.date
            venue = box.venue
            network = box.network.isEmpty ? game?.game.network ?? "" : box.network
            note = game?.primeTime ?? (box.note.isEmpty ? game?.game.note ?? "" : box.note)
            // The summary names the teams in full: the nickname is what fits. A college goes by its
            // name, which the scores have: every other one is the Bulldogs or the Wildcats.
            if sport.college {
                away.team.name = game?.game.away.team.name ?? names[away.team.id] ?? away.team.name
                home.team.name = game?.game.home.team.name ?? names[home.team.id] ?? home.team.name
            } else {
                away.team.name = away.team.nick.isEmpty ? away.team.name : away.team.nick
                home.team.name = home.team.nick.isEmpty ? home.team.name : home.team.nick
            }
        } else if let game {
            away = game.game.away
            home = game.game.home
            state = game.game.state
            detail = game.game.detail
            date = game.game.timeValid ? game.game.date : nil
            tipoff = game.game.date
            venue = game.game.venue
            network = game.game.network
            note = game.primeTime ?? game.game.note
        } else {
            return nil
        }
        if let game, game.game.state == .pre {
            odds = [game.game.odds, game.game.overUnder].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        self.sport = sport
        // The NFL's days are the phone's, as in the list of a week's games.
        if let tipoff {
            let sameYear = Calendar.current.component(.year, from: tipoff) == Calendar.current.component(.year, from: Date())
            day = sameYear ? NFLDates.brief.string(from: tipoff) : NFLDates.full.string(from: tipoff)
        }
        // A playoff game is named by its round, which its note says.
        let number = box?.week ?? game?.week ?? 0
        switch box?.seasonType ?? game?.game.seasonType ?? 0 {
        case 2 where number > 0: week = "Week \(number)"
        case 1: week = "Preseason"
        default: break
        }
    }
}

/// A game of the NFL: the score, how the points came, the figures of the teams and of their players,
/// and the drives one after the other. Before kick-off, what there is to know.
struct NFLGameView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @Environment(\.scenePhase) private var phase
    @State private var part = Part.recap
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    enum Part: String, CaseIterable {
        case recap = "Recap"
        case stats = "Stats"
        case drives = "Drives"
    }

    var body: some View {
        let box = nfl.boxes[id]
        let game = nfl.game(id)
        let matchup = Matchup(nfl: box, game: game, sport: nfl.sport, names: nfl.college == nil ? [:] : nfl.teams.compactMapValues(\.shortName))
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
                        if let situation = box.situation { SituationCard(box: box, situation: situation) }
                        Picker("Part", selection: $part) {
                            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                .labelsHidden()
                        switch part {
                        case .recap: recap(box)
                        case .stats: stats(box)
                        case .drives: DrivesList(box: box)
                        }
                    }
                } else {
                    LoadingView(failed: nfl.failedBoxes.contains(id)) { await nfl.fetchBox(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(matchup.map { "\($0.away.team.abbr) @ \($0.home.team.abbr)" } ?? "Game")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await nfl.fetchBox(id, force: true)
            await nfl.fetchArticles(game: id)
        }
        .task(id: box?.state) { await nfl.fetchArticles(game: id) }
        // While the game is on screen: every 30 s when it is live, every 5 minutes before kick-off.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                await nfl.fetchBox(id)
                guard let state = nfl.boxes[id]?.state, state != .post else { return }
                try? await Task.sleep(for: .seconds(state == .live ? 30 : 300))
            }
        }
    }

    private func teams(_ box: NFLBox) -> [Team] { [box.away.team, box.home.team] }

    @ViewBuilder private func articles(_ box: NFLBox) -> some View {
        if let articles = nfl.articles[id], !articles.isEmpty {
            ArticleStrip(articles: articles, teams: teams(box)).padding(.horizontal, -Theme.margin)
        }
    }

    @ViewBuilder private func before(_ box: NFLBox) -> some View {
        articles(box)
        if let preview = box.preview {
            PreviewView(id: id, preview: preview, teams: teams(box), sport: nfl.sport)
        }
        GameFacts(box: box)
    }

    @ViewBuilder private func recap(_ box: NFLBox) -> some View {
        LineScore(periods: box.periods, sides: [box.away, box.home])
        if box.winProbability.count > 1 {
            WinProbabilityCard(points: box.winProbability, periodStarts: box.periodStarts, away: box.away.team,
                               home: box.home.team, live: box.state == .live) { nfl.colors(team: $0) }
        }
        if !box.scoring.isEmpty { ScoringCard(box: box) }
        articles(box)
        GameFacts(box: box)
    }

    @ViewBuilder private func stats(_ box: NFLBox) -> some View {
        if !box.teamStats.isEmpty { TeamStatsCard(box: box) }
        if box.players.contains(where: { !$0.isEmpty }) {
            Picker("Team", selection: $shown) {
                Text(box.away.team.nick.isEmpty ? box.away.team.abbr : box.away.team.nick).tag(0)
                Text(box.home.team.nick.isEmpty ? box.home.team.abbr : box.home.team.nick).tag(1)
            }
            .pickerStyle(.segmented)
                .labelsHidden()
            .padding(.top, 6)
            ForEach(box.players[shown]) { PlayerGroupCard(group: $0) }
        } else {
            Text("No player figures yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        }
    }
}

/// While a game is played: who has the ball, what it has to do with it, and the last play.
private struct SituationCard: View {
    let box: NFLBox
    let situation: Situation

    var body: some View {
        let side = [box.away, box.home].first { $0.team.id == situation.possession }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let side {
                    Logo(side.team, size: 22)
                    Image(systemName: "american.football.fill").font(.caption).foregroundStyle(.secondary)
                }
                Text(situation.downDistance.isEmpty ? "Between drives" : situation.downDistance)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Spacer(minLength: 0)
                if situation.redZone {
                    Text("RED ZONE").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Theme.live, in: .capsule)
                }
            }
            if !situation.lastPlay.isEmpty {
                Text(situation.lastPlay).font(.footnote).foregroundStyle(.secondary)
            }
            if let away = situation.awayTimeouts, let home = situation.homeTimeouts {
                Text("Timeouts · \(box.away.team.abbr) \(away) · \(box.home.team.abbr) \(home)")
                    .font(.caption).monospacedDigit().foregroundStyle(.tertiary)
            }
        }
        .card()
    }
}

/// How the points came, quarter by quarter.
private struct ScoringCard: View {
    let box: NFLBox

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption("Scoring")
            let periods = Array(Set(box.scoring.map(\.period))).sorted()
            ForEach(periods, id: \.self) { period in
                Text(NFLBox.periodName(period))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 12)
                    .padding(.bottom, 2)
                ForEach(box.scoring.filter { $0.period == period }) { play in
                    HStack(alignment: .top, spacing: 10) {
                        Logo(url: play.logo, size: 24).padding(.top, 1)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(play.kind)
                                    .font(.caption2.weight(.heavy))
                                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
                                Text(play.clock).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Text(play.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 6)
                        Text("\(play.awayScore)–\(play.homeScore)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 8)
                    if play.id != box.scoring.last(where: { $0.period == period })?.id { Divider().padding(.leading, 34) }
                }
            }
        }
        .card()
    }
}

/// The figures of the two teams side by side, the better one in bold.
private struct TeamStatsCard: View {
    let box: NFLBox

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Logo(box.away.team, size: 24)
                Spacer()
                Caption("Team stats")
                Spacer()
                Logo(box.home.team, size: 24)
            }
            .padding(.bottom, 6)
            ForEach(box.teamStats) { line in
                let better = TeamStatsCard.better(line)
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
                if line.id != box.teamStats.last?.id { Divider() }
            }
        }
        .card()
    }

    /// Which side a figure favours: -1 the away team, 1 the home team, 0 neither. "32:52" is a time,
    /// "8-60" penalties and their yards: the first number is what counts.
    static func better(_ line: TeamStatLine) -> Int {
        func value(_ text: String) -> Double? {
            if text.contains(":") {
                let parts = text.split(separator: ":").compactMap { Double($0) }
                return parts.count == 2 ? parts[0] * 60 + parts[1] : nil
            }
            if line.name == "thirdDownEff" || line.name == "fourthDownEff" || line.name == "redZoneAttempts" { return nil }
            return Double(text) ?? text.split(separator: "-").first.flatMap { Double($0) }
        }
        guard let a = value(line.away), let h = value(line.home), a != h else { return 0 }
        return (a > h) != NFLBox.lowerIsBetter.contains(line.name) ? -1 : 1
    }
}

/// One table of a team's players: the names stay on the left, the figures scroll sideways.
private struct PlayerGroupCard: View {
    let group: StatGroup
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatTable(columns: group.labels, widths: widths, leadWidth: 172, rows: rows) { player in
                HStack(spacing: 5) {
                    Text(player.name).font(.subheadline)
                    if !player.jersey.isEmpty { Text("#\(player.jersey)").font(.caption2).foregroundStyle(.tertiary) }
                }
            }
        }
        .padding(.vertical, 8)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }

    /// Each column as wide as its longest figure.
    private var widths: [CGFloat] {
        group.labels.indices.map { i in
            let longest = ([group.labels[i]] + group.players.map { i < $0.values.count ? $0.values[i] : "" }
                + [i < group.totals.count ? group.totals[i] : ""]).map(\.count).max() ?? 0
            return max(40, CGFloat(longest) * 8.5 + 14)
        }
    }

    private var rows: [StatRow<PlayerStatLine>] {
        var rows: [StatRow<PlayerStatLine>] = [.header(group.title)]
        rows += group.players.map { player in
            StatRow(id: player.id, item: player, cells: player.values.map { StatCell($0) },
                    route: player.athlete.isEmpty ? nil : nfl.route(.player(player.athlete)))
        }
        if group.players.count > 1, !group.totals.isEmpty {
            rows.append(StatRow(id: "total", item: PlayerStatLine(name: "Team"), cells: group.totals.map { StatCell($0) }, total: true))
        }
        return rows
    }
}

/// The drives one after the other, quarter by quarter; a drive opens on its plays.
private struct DrivesList: View {
    let box: NFLBox
    @State private var open: Set<String> = []

    var body: some View {
        if box.drives.isEmpty, box.current == nil {
            Text("No drives yet").font(.subheadline).foregroundStyle(.secondary).padding(.top, 28)
        } else {
            if let current = box.current {
                VStack(alignment: .leading, spacing: 0) {
                    Caption("Current drive").padding(.bottom, 4)
                    row(current)
                }
                .card()
            }
            ForEach(box.drivesByPeriod, id: \.period) { group in
                VStack(alignment: .leading, spacing: 0) {
                    Caption(NFLBox.periodName(group.period)).padding(.bottom, 4)
                    ForEach(group.drives) { drive in
                        row(drive)
                        if drive.id != group.drives.last?.id { Divider().padding(.leading, 34) }
                    }
                }
                .card()
            }
        }
    }

    private func row(_ drive: Drive) -> some View {
        let shown = open.contains(drive.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    if shown { open.remove(drive.id) } else { open.insert(drive.id) }
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Logo(url: drive.logo, size: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(drive.result.isEmpty ? "In progress" : drive.result)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(drive.scored ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        Text([drive.summary, drive.start.isEmpty ? "" : "from \(drive.start)"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    Text(drive.clock).font(.caption).monospacedDigit().foregroundStyle(.tertiary)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(shown ? 90 : 0))
                }
                .padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if shown {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(drive.plays) { play in
                        VStack(alignment: .leading, spacing: 2) {
                            if !play.start.isEmpty {
                                Text(play.start).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Text(play.text)
                                .font(.footnote.weight(play.scoring ? .semibold : .regular))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.leading, 34)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
    }
}

/// Where and in what weather the game is played, and who sees to it.
private struct GameFacts: View {
    let box: NFLBox

    var body: some View {
        let facts = rows
        if !facts.isEmpty {
            VStack(spacing: 0) {
                ForEach(facts, id: \.0) { fact in
                    FactRow(label: fact.0, value: fact.1)
                    if fact.0 != facts.last?.0 { Divider() }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        }
    }

    private var rows: [(String, String)] {
        var rows: [(String, String)] = []
        if !box.venue.isEmpty { rows.append(("Stadium", [box.venue, box.city].filter { !$0.isEmpty }.joined(separator: "\n"))) }
        if box.indoor {
            rows.append(("Weather", "Indoors"))
        } else if let degrees = box.temperature {
            let measured = Measurement(value: Double(degrees), unit: UnitTemperature.fahrenheit)
            rows.append(("Weather", measured.formatted(.measurement(width: .abbreviated, usage: .weather,
                                                                     numberFormatStyle: .number.precision(.fractionLength(0))))))
        }
        if let attendance = box.attendance { rows.append(("Attendance", attendance.formatted())) }
        if !box.referee.isEmpty { rows.append(("Referee", box.referee)) }
        if !box.network.isEmpty, box.state != .post { rows.append(("TV", box.network)) }
        return rows
    }
}
