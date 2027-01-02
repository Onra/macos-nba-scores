import HoopsKit
import LeagueKit
import NBAKit
import SwiftUI

/// A game of basketball outside the NBA: before it, what to expect; then its score by period, each
/// team's chance play after play and the box score of each team.
struct TVHoopsGamePage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(HoopsModel.self) private var hoops
    @Environment(FrenchTVStore.self) private var tv
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    var body: some View {
        let box = hoops.boxes[id]
        let game = hoops.game(id)
        let sides = sides(box: box, game: game)
        let state = box?.state ?? game?.state ?? .pre
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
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
                            if box.winProbability.count > 1 {
                                TVHoopsWinProbability(points: box.winProbability, periodStarts: box.periodStarts,
                                                      teams: sides.map(\.team), live: box.state == .live)
                                    .tvMargins()
                            }
                        }
                        if let articles = hoops.articles[id], !articles.isEmpty {
                            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
                        }
                        if box.state == .pre, let preview = box.preview {
                            TVHoopsPreview(preview: preview, teams: sides.map(\.team))
                        }
                        if box.teams.contains(where: \.hasPlayers) {
                            boxScore(box, sides: sides)
                        } else if box.preview == nil || box.state != .pre {
                            TVBlock {
                                Text(box.state == .pre ? "The box score starts at tip-off" : "No box score yet")
                                    .font(.headline).foregroundStyle(.secondary)
                            }
                            .tvMargins()
                        }
                    } else {
                        TVLoading(failed: hoops.failedBoxes.contains(id)) { await hoops.fetchBox(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: hoops.failedBoxes.contains(id)) { await hoops.fetchBox(id, force: true) }
            }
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

    /// The two teams, away first; none until the game is known in full.
    private func sides(box: BoxScore?, game: Game?) -> [Side] {
        var sides: [Side] = box.map { $0.teams.map(\.side) } ?? game.map { [$0.away, $0.home] } ?? []
        guard sides.count == 2 else { return [] }
        // A college goes by its name: every other one is the Bulldogs or the Wildcats.
        if game == nil, hoops.sport.college {
            for index in sides.indices {
                sides[index].team.name = hoops.teams[sides[index].team.id]?.shortName ?? sides[index].team.name
            }
        }
        return sides
    }

    private func hero(box: BoxScore?, game: Game?, sides: [Side], state: Game.State, hidden: Bool) -> some View {
        let date = box?.date ?? game?.date
        let status: String = if state == .pre, let date {
            box?.timeValid == false
                ? date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                : date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
        } else {
            box?.detail ?? game?.detail ?? ""
        }
        var facts = [box?.venue ?? game?.venue ?? "", box?.network ?? game?.network ?? ""]
        if let game {
            if let channel = tv.channels(for: game, sport: hoops.sport).first { facts.append("🇫🇷 \(channel)") }
            if state == .pre { facts += [game.odds, game.overUnder] }
        }
        return TVMatchHero(away: sides[0], home: sides[1], state: state, status: status, facts: facts.filter { !$0.isEmpty },
                           note: hoops.note(box?.note ?? game?.note ?? ""), hidden: hidden,
                           awayRoute: hoops.route(.team(sides[0].team.id)), homeRoute: hoops.route(.team(sides[1].team.id)),
                           colors: [hoops.colors(team: sides[0].team.id).band, hoops.colors(team: sides[1].team.id).band]) {
            // The highlights of a game that is over, which YouTube has.
            if state == .post, !hidden {
                TVAction(title: "Highlights", symbol: "play.fill", busy: hoops.openingRecap == id) {
                    Task { await hoops.openRecap(id) }
                }
            }
        }
        .task(id: id) { if let game { await tv.load(for: game) } }
    }

    /// The players of one team, picked above them: the five who started, the bench with the team's
    /// totals, and those who did not play.
    private func boxScore(_ box: BoxScore, sides: [Side]) -> some View {
        let team = box.teams[min(shown, box.teams.count - 1)]
        let columns = hoops.boxColumns
        let league = hoops.sport == .wnba ? "wnba" : "mens-college-basketball"
        func line(_ player: PlayerLine, dim: Bool = false) -> TVLine {
            let court = box.state == .live && player.onCourt ? "On the court" : ""
            return TVLine(id: player.id,
                          mark: .headshot(player.athlete.isEmpty ? nil : URL(string: "https://a.espncdn.com/i/headshots/\(league)/players/full/\(player.athlete).png")),
                          title: player.name,
                          subtitle: dim ? player.reason : [player.pos, court].filter { !$0.isEmpty }.joined(separator: " · "),
                          values: dim ? [] : columns.map { player.stats[$0] ?? "" }, strong: [1], dim: dim,
                          route: player.athlete.isEmpty ? nil : hoops.route(.player(player.athlete)))
        }
        return VStack(alignment: .leading, spacing: 20) {
            TVHeading(title: "Box score") {
                Picker("Team", selection: $shown) {
                    ForEach(0..<2, id: \.self) { Text(sides[$0].team.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 700)
            }
            .focusSection()
            TVTable(title: "Starters", lead: "Player", columns: columns, lines: team.starters.map { line($0) })
                .tvMargins()
            TVTable(title: "Bench", lead: "Player", columns: columns, lines: team.bench.map { line($0) },
                    foot: TVLine(id: "totals", title: "Team", subtitle: team.summary, values: columns.map { team.totals[$0] ?? "" },
                                 strong: Set(0..<columns.count)))
                .tvMargins()
            if !team.dnp.isEmpty {
                TVTable(title: "Did not play", lead: "Player", lines: team.dnp.map { line($0, dim: true) }).tvMargins()
            }
        }
    }
}

/// Each team's chance to win, play after play: the away team's half above the middle line, the home
/// team's below, each in its colour, and who leads now.
struct TVHoopsWinProbability: View {
    let points: [WinPoint]
    /// Where each period after the first starts in `points`.
    let periodStarts: [Int]
    /// Away first.
    let teams: [Team]
    var live = false
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        let tints = CompareView.tints(hoops.colors(team: teams[0].id), hoops.colors(team: teams[1].id), dark: true)
        // The away team's chance, upwards.
        let values = points.map { 1 - $0.home }
        let last = points.last
        TVBlock {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if let last {
                        if live { Text("\(hoops.period(last.period - 1)) \(last.clock)").font(.callout).foregroundStyle(.secondary) }
                        Text("\(last.home >= 0.5 ? teams[1].abbr : teams[0].abbr) \(Int((max(last.home, 1 - last.home) * 100).rounded()))%")
                            .font(.headline)
                    }
                }
                .monospacedDigit()
                HStack(spacing: 16) {
                    VStack {
                        Text(teams[0].abbr).foregroundStyle(tints.left)
                        Spacer()
                        Text(teams[1].abbr).foregroundStyle(tints.right)
                    }
                    .font(.caption.weight(.bold))
                    .frame(width: 80, alignment: .trailing)
                    GeometryReader { proxy in
                        let size = proxy.size
                        ZStack(alignment: .topLeading) {
                            TVHoopsChanceLine(values: values, closed: true).fill(tints.left.opacity(0.45))
                                .mask(alignment: .top) { Rectangle().frame(height: size.height / 2) }
                            TVHoopsChanceLine(values: values, closed: true).fill(tints.right.opacity(0.45))
                                .mask(alignment: .bottom) { Rectangle().frame(height: size.height / 2) }
                            Rectangle().fill(.white.opacity(0.3)).frame(height: 2).offset(y: size.height / 2 - 1)
                            // Where each period starts.
                            ForEach(Array(([0] + periodStarts).enumerated()), id: \.offset) { index, start in
                                let x = size.width * CGFloat(start) / CGFloat(max(points.count - 1, 1))
                                Rectangle().fill(.white.opacity(index == 0 ? 0 : 0.2)).frame(width: 2).offset(x: x)
                                Text(hoops.period(index)).font(.caption2).foregroundStyle(.secondary)
                                    .offset(x: x + 8, y: size.height + 6)
                            }
                            TVHoopsChanceLine(values: values, closed: false)
                                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                        }
                    }
                    .frame(height: 220)
                    .padding(.bottom, 36)
                }
            }
        }
    }
}

/// The line of a chance from 0 to 1 over a game; closed, the area between it and the middle.
private struct TVHoopsChanceLine: Shape {
    let values: [Double]
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        for (index, value) in values.enumerated() {
            let point = CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1),
                                y: rect.minY + rect.height * CGFloat(1 - min(max(value, 0), 1)))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        if closed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.closeSubpath()
        }
        return path
    }
}

/// Before a game: each team's chance, who is out, who to watch, how they have fared and their meetings.
struct TVHoopsPreview: View {
    let preview: GamePreview
    /// Away first.
    let teams: [Team]
    @Environment(HoopsModel.self) private var hoops

    var body: some View {
        let sides = [preview.away, preview.home]
        let tints = CompareView.tints(hoops.colors(team: teams[0].id), hoops.colors(team: teams[1].id), dark: true)
        if let away = preview.away.chance, let home = preview.home.chance, away + home > 0 {
            TVBlock {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text("ESPN's prediction").font(.caption).foregroundStyle(.secondary)
                    }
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
        if sides.contains(where: { !$0.injuries.isEmpty }) {
            pair { index in
                TVTable(title: "\(teams[index].name) injuries", lead: "Player", columns: ["Status"],
                        lines: sides[index].injuries.isEmpty
                            ? [TVLine(id: "none", title: "No one reported")]
                            : sides[index].injuries.map { player in
                                TVLine(id: player.id, mark: .headshot(player.headshot), title: player.name,
                                       subtitle: [player.what, player.injury.returnText.map { "back \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                       values: [player.injury.status], route: player.athlete.isEmpty ? nil : hoops.route(.player(player.athlete)))
                            },
                        columnWidth: 200)
            }
        }
        if sides.contains(where: { !$0.leaders.isEmpty }) {
            pair { index in
                TVTable(title: "\(teams[index].name) to watch", lead: "Player", columns: ["Per game"],
                        lines: sides[index].leaders.map { leader in
                            TVLine(id: leader.id, mark: .headshot(leader.headshot), title: leader.name,
                                   subtitle: [leader.category, leader.status].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.value], strong: [0], route: leader.athlete.isEmpty ? nil : hoops.route(.player(leader.athlete)))
                        },
                        columnWidth: 160)
            }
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
        if sides.contains(where: { !$0.recent.isEmpty }) {
            pair { index in
                TVTable(title: "\(teams[index].name) lately", lead: "Opponent", columns: ["", "Score"],
                        lines: sides[index].recent.reversed().map { game in
                            TVLine(id: game.id, mark: .logo(game.oppLogo), title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                                   subtitle: game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                   values: [game.result, "\(game.us)-\(game.them)"], strong: [0], route: hoops.route(.game(game.id)))
                        },
                        columnWidth: 150)
            }
        }
        if !preview.meetings.isEmpty {
            TVTable(title: preview.series.isEmpty ? "This season's meetings" : preview.series, lead: "Game", columns: ["Score"],
                    lines: preview.meetings.map { meeting in
                        TVLine(id: meeting.id, title: "\(meeting.away) @ \(meeting.home)",
                               subtitle: meeting.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "",
                               values: [meeting.state == .pre ? "" : "\(meeting.awayScore)-\(meeting.homeScore)"], route: hoops.route(.game(meeting.id)))
                    },
                    columnWidth: 220)
                .tvMargins()
        }
    }

    /// The same table for each team, side by side, the away team's on the left.
    private func pair(@ViewBuilder _ table: @escaping (Int) -> some View) -> some View {
        HStack(alignment: .top, spacing: TVLayout.gap) {
            ForEach(0..<2, id: \.self) { table($0) }
        }
        .tvMargins()
    }
}
