import NBAKit
import NFLKit
import SwiftUI

/// A game of the NFL or of college football: before kick-off, what there is to know; then the score by
/// quarter, how the points came, the figures of the teams and of their players, and the drives.
struct TVNFLGamePage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    @Environment(FrenchTVStore.self) private var tv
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
        let names: [String: String] = nfl.college == nil ? [:] : nfl.teams.compactMapValues(\.shortName)
        let matchup = Matchup(nfl: box, game: game, sport: nfl.sport, names: names)
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
        let hidden = matchup.map { model.spoils(id, date: $0.tipoff, state: $0.state) } ?? model.noSpoilers
        Group {
            if let matchup {
                TVPage {
                    hero(matchup, box: box, game: game, hidden: hidden)
                    if hidden {
                        TVSpoilerCover { model.reveal(id) }
                    } else if let box {
                        if box.state == .pre { before(box) } else { played(box) }
                    } else {
                        TVLoading(failed: nfl.failedBoxes.contains(id)) { await nfl.fetchBox(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: nfl.failedBoxes.contains(id)) { await nfl.fetchBox(id, force: true) }
            }
        }
        .task(id: box?.state) { await nfl.fetchArticles(game: id) }
        .task(id: game?.id) { if let game { await tv.load(for: game.game) } }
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

    // MARK: The top

    private func hero(_ matchup: Matchup, box: NFLBox?, game: NFLGame?, hidden: Bool) -> some View {
        let status: String = if matchup.state != .pre {
            matchup.detail
        } else if let date = matchup.date {
            date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
        } else {
            [matchup.day, "TBD"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        let note = [matchup.week, matchup.note].filter { !$0.isEmpty }.joined(separator: " · ")
        return TVMatchHero(away: matchup.away, home: matchup.home, state: matchup.state, status: status,
                           facts: facts(matchup, box: box, game: game), note: note, hidden: hidden,
                           awayRoute: nfl.route(.team(matchup.away.team.id)), homeRoute: nfl.route(.team(matchup.home.team.id)),
                           colors: [nfl.colors(team: matchup.away.team.id).band, nfl.colors(team: matchup.home.team.id).band]) {
            if matchup.state == .post, !hidden {
                TVAction(title: "Highlights", symbol: "play.fill", busy: nfl.openingRecap == id) {
                    Task { await nfl.openRecap(id) }
                }
            }
        }
    }

    /// Under the two teams: the stadium, the network, the weather, the French channel and the line.
    private func facts(_ matchup: Matchup, box: NFLBox?, game: NFLGame?) -> [String] {
        var facts = [[matchup.venue, box?.city ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")]
        if matchup.state != .post { facts.append(matchup.network) }
        if matchup.state != .post { facts.append(weather(box: box, game: game)) }
        if let game, let channel = tv.channels(for: game.game, sport: nfl.sport).first { facts.append("🇫🇷 \(channel)") }
        facts.append(matchup.odds)
        return facts.filter { !$0.isEmpty }
    }

    /// "Indoors", or the sky and the temperature at the stadium.
    private func weather(box: NFLBox?, game: NFLGame?) -> String {
        if box?.indoor == true || game?.indoor == true { return "Indoors" }
        let degrees = (box?.temperature ?? game?.temperature).map(TVNFL.temperature) ?? ""
        return [game?.weather ?? "", degrees].filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: Before kick-off

    @ViewBuilder private func before(_ box: NFLBox) -> some View {
        articles
        if let preview = box.preview {
            TVNFLPreview(preview: preview, teams: [box.away.team, box.home.team])
        }
        gameFacts(box)
    }

    @ViewBuilder private var articles: some View {
        if let articles = nfl.articles[id], !articles.isEmpty {
            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
        }
    }

    /// Where and in what weather the game is played, and who sees to it.
    @ViewBuilder private func gameFacts(_ box: NFLBox) -> some View {
        let rows = factRows(box)
        if !rows.isEmpty {
            TVFacts(items: rows, columns: min(rows.count, 4)).tvMargins()
        }
    }

    private func factRows(_ box: NFLBox) -> [(label: String, value: String)] {
        var rows: [(label: String, value: String)] = []
        if !box.venue.isEmpty { rows.append(("Stadium", [box.venue, box.city].filter { !$0.isEmpty }.joined(separator: ", "))) }
        if box.indoor {
            rows.append(("Weather", "Indoors"))
        } else if let degrees = box.temperature {
            rows.append(("Weather", TVNFL.temperature(degrees)))
        }
        if let attendance = box.attendance { rows.append(("Attendance", attendance.formatted())) }
        if !box.referee.isEmpty { rows.append(("Referee", box.referee)) }
        if !box.network.isEmpty, box.state != .post { rows.append(("TV", box.network)) }
        return rows
    }

    // MARK: Once it is played

    @ViewBuilder private func played(_ box: NFLBox) -> some View {
        if let situation = box.situation { TVNFLSituation(box: box, situation: situation).tvMargins() }
        Picker("Part", selection: $part) {
            ForEach(Part.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(width: 800)
        .frame(maxWidth: .infinity)
        switch part {
        case .recap: recap(box)
        case .stats: stats(box)
        case .drives: TVNFLDrives(box: box)
        }
    }

    @ViewBuilder private func recap(_ box: NFLBox) -> some View {
        TVLineScore(periods: box.periods, sides: [box.away, box.home]).tvMargins()
        if box.winProbability.count > 1 {
            let tints = CompareView.tints(nfl.colors(team: box.away.team.id), nfl.colors(team: box.home.team.id), dark: true)
            TVNFLWinChart(box: box, awayTint: tints.left, homeTint: tints.right).tvMargins()
        }
        if !box.scoring.isEmpty { scoring(box) }
        articles
        gameFacts(box)
    }

    /// How the points came, quarter by quarter: the team that scored in bold.
    private func scoring(_ box: NFLBox) -> some View {
        let periods = Array(Set(box.scoring.map(\.period))).sorted()
        return VStack(alignment: .leading, spacing: 20) {
            TVHeading("Scoring")
            ForEach(periods, id: \.self) { period in
                TVTable(title: NFLBox.periodName(period), lead: "Play", columns: [box.away.team.abbr, box.home.team.abbr],
                        lines: box.scoring.filter { $0.period == period }.map { play in
                            TVLine(id: play.id, mark: .logo(play.logo), title: play.text,
                                   subtitle: [play.kind, play.clock].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: ["\(play.awayScore)", "\(play.homeScore)"],
                                   strong: [play.teamID == box.home.team.id ? 1 : 0])
                        },
                        columnWidth: 120)
                    .tvMargins()
            }
        }
    }

    @ViewBuilder private func stats(_ box: NFLBox) -> some View {
        if !box.teamStats.isEmpty {
            TVTable(title: "Team stats", lead: "Figure", columns: [box.away.team.abbr, box.home.team.abbr],
                    lines: box.teamStats.map { line in
                        let better = TVNFLGamePage.better(line)
                        return TVLine(id: line.id, title: line.label, values: [line.away, line.home],
                                      strong: better < 0 ? [0] : better > 0 ? [1] : [])
                    },
                    columnWidth: 220)
                .tvMargins()
        }
        if box.players.count == 2, box.players.contains(where: { !$0.isEmpty }) {
            let side = min(shown, 1)
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: "Players") {
                    Picker("Team", selection: $shown) {
                        Text(name(box.away.team)).tag(0)
                        Text(name(box.home.team)).tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 700)
                }
                ForEach(box.players[side]) { group in
                    TVTable(title: group.title, lead: "Player", columns: group.labels,
                            lines: group.players.map { player in
                                TVLine(id: player.id, rank: player.jersey, mark: .headshot(TVNFL.headshot(player.athlete, sport: nfl.sport)),
                                       title: player.name, values: player.values,
                                       route: player.athlete.isEmpty ? nil : nfl.route(.player(player.athlete)))
                            },
                            foot: group.players.count > 1 && !group.totals.isEmpty
                                ? TVLine(id: "total", title: "Team", values: group.totals, strong: Set(0..<group.totals.count)) : nil,
                            columnWidth: TVTable.fit(group.labels.count))
                        .tvMargins()
                }
            }
        } else {
            TVNFLNote(text: "No player figures yet").tvMargins()
        }
    }

    private func name(_ team: Team) -> String {
        team.nick.isEmpty || nfl.sport.college ? team.abbr : team.nick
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

/// While a game is played: who has the ball, what it has to do with it, and the last play.
private struct TVNFLSituation: View {
    let box: NFLBox
    let situation: Situation

    var body: some View {
        let side = [box.away, box.home].first { $0.team.id == situation.possession }
        TVBlock {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 18) {
                    if let side {
                        Logo(side.team, size: 56)
                        Image(systemName: "american.football.fill").foregroundStyle(.secondary)
                    }
                    Text(situation.downDistance.isEmpty ? "Between drives" : situation.downDistance)
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                    Spacer(minLength: 0)
                    if situation.redZone {
                        Text("RED ZONE").font(.caption.weight(.heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 16).padding(.vertical, 6)
                            .background(.red, in: .capsule)
                    }
                }
                if !situation.lastPlay.isEmpty {
                    Text(situation.lastPlay).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if let away = situation.awayTimeouts, let home = situation.homeTimeouts {
                    Text("Timeouts · \(box.away.team.abbr) \(away) · \(box.home.team.abbr) \(home)")
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Each team's chance to win, play after play: the away team's half above the middle line, the home
/// team's below, and who is ahead at the end of the line.
private struct TVNFLWinChart: View {
    let box: NFLBox
    let awayTint: Color
    let homeTint: Color

    var body: some View {
        let points = box.winProbability
        TVBlock {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if let last = points.last {
                        let home = last.home >= 0.5
                        Text("\(home ? box.home.team.abbr : box.away.team.abbr) \(Int(((home ? last.home : 1 - last.home) * 100).rounded()))%")
                            .font(.headline).monospacedDigit()
                    }
                }
                HStack(spacing: 20) {
                    VStack {
                        Logo(box.away.team, size: 44)
                        Spacer()
                        Logo(box.home.team, size: 44)
                    }
                    GeometryReader { proxy in
                        let size = proxy.size
                        ZStack {
                            area(points, in: size).fill(LinearGradient(stops: [.init(color: awayTint.opacity(0.55), location: 0),
                                                                              .init(color: awayTint.opacity(0.1), location: 0.5),
                                                                              .init(color: homeTint.opacity(0.1), location: 0.5),
                                                                              .init(color: homeTint.opacity(0.55), location: 1)],
                                                                      startPoint: .top, endPoint: .bottom))
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: size.height / 2))
                                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                            }
                            .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [8, 8]))
                            ForEach(box.periodStarts, id: \.self) { start in
                                let x = size.width * CGFloat(start) / CGFloat(max(points.count - 1, 1))
                                Path { path in
                                    path.move(to: CGPoint(x: x, y: 0))
                                    path.addLine(to: CGPoint(x: x, y: size.height))
                                }
                                .stroke(.white.opacity(0.12), lineWidth: 2)
                            }
                            line(points, in: size).stroke(.white, style: StrokeStyle(lineWidth: 4, lineJoin: .round))
                        }
                    }
                }
                .frame(height: 240)
            }
        }
    }

    /// The line of the home team's chance: the higher it is, the lower the line, in the home team's half.
    private func line(_ points: [WinPoint], in size: CGSize) -> Path {
        Path { path in
            for (index, point) in points.enumerated() {
                let spot = CGPoint(x: size.width * CGFloat(index) / CGFloat(max(points.count - 1, 1)),
                                   y: size.height * CGFloat(min(max(point.home, 0), 1)))
                if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
            }
        }
    }

    /// What lies between the line and the middle.
    private func area(_ points: [WinPoint], in size: CGSize) -> Path {
        var path = line(points, in: size)
        path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
        path.addLine(to: CGPoint(x: 0, y: size.height / 2))
        path.closeSubpath()
        return path
    }
}

/// The drives one after the other, quarter by quarter. A press on a drive opens its plays under it.
private struct TVNFLDrives: View {
    let box: NFLBox
    @State private var open: Set<String> = []

    var body: some View {
        if box.drives.isEmpty, box.current == nil {
            TVNFLNote(text: "No drives yet").tvMargins()
        } else {
            if let current = box.current { panel("Current drive", [current]) }
            ForEach(box.drivesByPeriod, id: \.period) { group in
                panel(NFLBox.periodName(group.period), group.drives)
            }
        }
    }

    private func panel(_ title: String, _ drives: [Drive]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline).padding(.horizontal, 24).padding(.bottom, 10)
            ForEach(drives) { drive in
                let shown = open.contains(drive.id)
                Button {
                    if shown { open.remove(drive.id) } else { open.insert(drive.id) }
                } label: {
                    row(drive, shown: shown)
                }
                .buttonStyle(TVRowStyle())
                if shown {
                    ForEach(drive.plays) { play in
                        TVStillRow { row(play) }
                    }
                }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .modifier(TVPane())
        .focusSection()
        .tvMargins()
    }

    private func row(_ drive: Drive, shown: Bool) -> some View {
        HStack(spacing: 16) {
            Logo(url: drive.logo, size: 46)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(drive.result.isEmpty ? "In progress" : drive.result).font(.body.weight(drive.scored ? .bold : .medium))
                    if drive.scored { Image(systemName: "checkmark.circle.fill").font(.caption) }
                }
                Text([drive.summary, drive.start.isEmpty ? "" : "from \(drive.start)"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 10)
            Text(drive.clock).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                .rotationEffect(.degrees(shown ? 90 : 0))
        }
    }

    private func row(_ play: NFLPlay) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !play.start.isEmpty {
                Text(play.start).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(play.text).font(.callout.weight(play.scoring ? .bold : .regular)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 62)
    }
}

/// Before a game: each team's chance, how they compare, who is out, who to watch, how they have fared
/// and their meetings.
private struct TVNFLPreview: View {
    let preview: GamePreview
    /// Away first.
    let teams: [Team]
    @Environment(NFLModel.self) private var nfl

    private var sides: [PreviewSide] { [preview.away, preview.home] }

    private func name(_ index: Int) -> String {
        nfl.teams[teams[index].id]?.shortName ?? teams[index].name
    }

    var body: some View {
        chances
        comparison
        if sides.contains(where: { !$0.injuries.isEmpty }) { pair { injuries($0) } }
        if sides.contains(where: { !$0.leaders.isEmpty }) { pair { leaders($0) } }
        if sides.contains(where: { !$0.recent.isEmpty }) { pair { recent($0) } }
        meetings
    }

    /// A table for each team, side by side.
    private func pair(@ViewBuilder _ table: @escaping (Int) -> some View) -> some View {
        HStack(alignment: .top, spacing: TVLayout.gap) {
            ForEach(0..<2, id: \.self) { table($0) }
        }
        .tvMargins()
    }

    /// ESPN's chance of each team, as a bar in the teams' colours, and the money line under it.
    @ViewBuilder private var chances: some View {
        if let away = preview.away.chance, let home = preview.home.chance, away + home > 0 {
            let tints = CompareView.tints(nfl.colors(team: teams[0].id), nfl.colors(team: teams[1].id), dark: true)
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
                            Capsule().fill(tints.left).frame(width: max(10, (proxy.size.width - 6) * away / (away + home)))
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
    }

    @ViewBuilder private var comparison: some View {
        let compared = NFLBox.comparisons.filter { !(preview.away.stats[$0.label] ?? "").isEmpty }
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
    }

    private func injuries(_ index: Int) -> some View {
        let list = sides[index].injuries
        return TVTable(title: "\(name(index)) injuries", lead: "Player", columns: ["Status"],
                       lines: list.isEmpty
                           ? [TVLine(id: "none", title: "No one reported")]
                           : list.map { player in
                               TVLine(id: player.id, mark: .headshot(player.headshot), title: player.name,
                                      subtitle: [player.pos, player.what].filter { !$0.isEmpty }.joined(separator: " · "),
                                      values: [player.injury.status],
                                      route: player.athlete.isEmpty ? nil : nfl.route(.player(player.athlete)))
                           },
                       columnWidth: 220)
    }

    private func leaders(_ index: Int) -> some View {
        TVTable(title: "\(name(index)) to watch", lead: "Player", columns: ["Season"],
                lines: sides[index].leaders.map { leader in
                    TVLine(id: leader.id, mark: .headshot(leader.headshot), title: leader.name, subtitle: leader.category,
                           values: [leader.value], strong: [0],
                           route: leader.athlete.isEmpty ? nil : nfl.route(.player(leader.athlete)))
                },
                columnWidth: 340)
    }

    private func recent(_ index: Int) -> some View {
        TVTable(title: "\(name(index)) lately", lead: "Opponent", columns: ["", "Score"],
                lines: sides[index].recent.map { game in
                    TVLine(id: game.id, mark: .logo(game.oppLogo), title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                           subtitle: game.date.map { NFLDates.short.string(from: $0) } ?? "",
                           values: [game.result, "\(game.us)-\(game.them)"], strong: [0], route: nfl.route(.game(game.id)))
                },
                columnWidth: 150)
    }

    @ViewBuilder private var meetings: some View {
        if !preview.meetings.isEmpty {
            TVTable(title: preview.series.isEmpty ? "This season's meetings" : preview.series, lead: "Game", columns: ["Score"],
                    lines: preview.meetings.map { meeting in
                        TVLine(id: meeting.id, title: "\(meeting.away) @ \(meeting.home)",
                               subtitle: meeting.date.map { NFLDates.brief.string(from: $0) } ?? "",
                               values: [meeting.state == .pre ? "" : "\(meeting.awayScore)-\(meeting.homeScore)"],
                               route: nfl.route(.game(meeting.id)))
                    },
                    columnWidth: 220)
                .tvMargins()
        }
    }
}
