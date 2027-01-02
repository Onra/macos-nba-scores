import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// A game of baseball: before the first pitch, the starters and what to expect; then the bases while it
/// is played, the runs inning by inning, how they came, and the batters and the pitchers of each team.
struct TVMLBGamePage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    @Environment(FrenchTVStore.self) private var tv
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    var body: some View {
        let box = mlb.boxes[id]
        let game = mlb.game(id)
        let matchup = Matchup(mlb: box, game: game)
        let hidden = matchup.map { model.spoils(id, date: $0.tipoff, state: $0.state) } ?? model.noSpoilers
        Group {
            if let matchup {
                TVPage {
                    hero(matchup, game: game, hidden: hidden)
                    if hidden {
                        TVSpoilerCover { model.reveal(id) }
                    } else if let box {
                        if box.state == .pre { before(box) } else { played(box) }
                    } else {
                        TVLoading(failed: mlb.failedBoxes.contains(id)) { await mlb.fetchBox(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: mlb.failedBoxes.contains(id)) { await mlb.fetchBox(id, force: true) }
            }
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

    // MARK: The top

    private func hero(_ matchup: Matchup, game: MLBGame?, hidden: Bool) -> some View {
        let status: String = if matchup.state != .pre {
            matchup.detail
        } else if let date = matchup.date {
            date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
        } else {
            // The day is known and the hour is not.
            [matchup.day, "TBD"].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        var facts = [matchup.venue, matchup.state == .post ? "" : matchup.network]
        if let listed = game?.game, let channel = tv.channels(for: listed, sport: .mlb).first { facts.append("🇫🇷 \(channel)") }
        if matchup.state == .pre { facts.append(matchup.odds) }
        if matchup.state != .pre { facts.insert(matchup.day, at: 0) }
        return TVMatchHero(away: matchup.away, home: matchup.home, state: matchup.state, status: status,
                           facts: facts.filter { !$0.isEmpty }, note: matchup.note, hidden: hidden,
                           awayRoute: team(matchup.away), homeRoute: team(matchup.home),
                           colors: [mlb.colors(team: matchup.away.team.id).band, mlb.colors(team: matchup.home.team.id).band]) {
            if matchup.state == .post, !hidden {
                TVAction(title: "Highlights", symbol: "play.fill", busy: mlb.openingRecap == id) {
                    Task { await mlb.openRecap(id) }
                }
            }
        }
        .task(id: game?.id) { if let listed = game?.game { await tv.load(for: listed) } }
    }

    private func team(_ side: Side) -> Route? {
        side.team.id.isEmpty ? nil : .mlb(.team(side.team.id))
    }

    private func sides(_ box: MLBBox) -> [Team] { [box.away.team, box.home.team] }

    /// A team's name where there is room for it: "Yankees".
    private func name(_ team: Team) -> String {
        mlb.teams[team.id]?.shortName ?? (team.nick.isEmpty ? team.name : team.nick)
    }

    @ViewBuilder private func articles() -> some View {
        if let articles = mlb.articles[id], !articles.isEmpty {
            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
        }
    }

    // MARK: Before the game

    @ViewBuilder private func before(_ box: MLBBox) -> some View {
        if box.teams.contains(where: { $0.starter != nil }) { starters(box) }
        articles()
        if let preview = box.preview {
            TVMLBPreview(preview: preview, teams: sides(box))
        }
        facts(box)
    }

    /// The pitchers expected to start, face to face, each with his season.
    private func starters(_ box: MLBBox) -> some View {
        TVShelf("Probable starters") {
            ForEach(0..<2, id: \.self) { index in
                let team = box.teams[index]
                if let pitcher = team.starter {
                    NavigationLink(value: Route.mlb(.player(pitcher.athlete))) { starter(pitcher, team: team.side.team) }
                        .buttonStyle(.card)
                } else {
                    starter(nil, team: team.side.team).modifier(TVPane()).focusable()
                }
            }
        }
    }

    private func starter(_ pitcher: Pitcher?, team: Team) -> some View {
        HStack(spacing: 30) {
            Headshot(url: TVMLB.headshot(pitcher?.athlete ?? ""), size: 170)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Logo(team, size: 40)
                    Text(name(team)).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text(pitcher?.name ?? "To be announced").font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(pitcher?.line.isEmpty == false ? pitcher?.line ?? "" : " ").font(.headline).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(30)
        .frame(width: 860, height: 250, alignment: .leading)
    }

    // MARK: The game

    @ViewBuilder private func played(_ box: MLBBox) -> some View {
        if let diamond = box.diamond { TVMLBSituation(diamond: diamond).tvMargins() }
        innings(box)
        if box.win != nil || box.loss != nil { decision(box) }
        if box.winProbability.count > 1 {
            TVMLBWinChart(points: box.winProbability, inningStarts: box.inningStarts, away: box.away.team, home: box.home.team,
                          live: box.state == .live,
                          tints: CompareView.tints(mlb.colors(team: box.away.team.id), mlb.colors(team: box.home.team.id), dark: true))
                .tvMargins()
        }
        if !box.scoring.isEmpty { scoring(box) }
        articles()
        players(box)
        facts(box)
    }

    /// The runs inning by inning, then each team's runs, hits and errors.
    private func innings(_ box: MLBBox) -> some View {
        let count = box.innings.count
        return TVTable(lead: "Team", columns: box.innings + ["R", "H", "E"],
                       lines: box.teams.map { club in
                           // The home team does not bat in the bottom of the ninth when it leads.
                           let runs = box.innings.indices.map { $0 < club.side.lines.count ? club.side.lines[$0] : (box.state == .post ? "x" : "") }
                           return TVLine(id: club.side.team.id, mark: .logo(club.side.team.logo), title: name(club.side.team),
                                         values: runs + [club.side.score.map(String.init) ?? "", club.hits.map(String.init) ?? "",
                                                         club.errors.map(String.init) ?? ""],
                                         strong: [count], route: team(club.side))
                       },
                       columnWidth: max(54, min(96, 1250 / CGFloat(count + 3))))
            .tvMargins()
    }

    /// The pitchers the game is put down to: the win, the loss, the save.
    private func decision(_ box: MLBBox) -> some View {
        let rows = [("Win", box.win), ("Loss", box.loss), ("Save", box.save)].compactMap { label, pitcher in
            pitcher.map { (label: label, pitcher: $0) }
        }
        return TVTable(title: "Decision", lead: "Pitcher", columns: ["", "Season"],
                       lines: rows.map { row in
                           TVLine(id: row.label, mark: .headshot(TVMLB.headshot(row.pitcher.athlete)), title: row.pitcher.name,
                                  subtitle: mlb.teams[row.pitcher.teamID]?.name ?? "", values: [row.label, row.pitcher.line], strong: [0],
                                  route: TVMLB.player(row.pitcher.athlete))
                       },
                       columnWidth: 240)
            .tvMargins()
    }

    /// How the runs came, inning by inning.
    private func scoring(_ box: MLBBox) -> some View {
        TVMLBList(title: "Scoring", items: box.scoring) { play in
            HStack(alignment: .center, spacing: 20) {
                Logo((play.top ? box.away : box.home).team, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(play.when.uppercased()).font(.caption.weight(.bold)).opacity(0.6)
                    Text(play.text).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 20)
                Text("\(play.awayScore)–\(play.homeScore)").font(.body.weight(.bold)).monospacedDigit()
            }
        }
        .tvMargins()
    }

    // MARK: The players

    @ViewBuilder private func players(_ box: MLBBox) -> some View {
        if box.teams.contains(where: { !$0.batting.isEmpty }) {
            let team = box.teams[min(shown, 1)]
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: "Box score") {
                    Picker("Team", selection: $shown) {
                        ForEach(0..<2, id: \.self) { Text(name(box.teams[$0].side.team)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 700)
                }
                .focusSection()
                table("Batting", lead: "Batter", team.batting, inset: true).tvMargins()
                if !team.notes.isEmpty {
                    TVMLBWords(lines: team.notes.map { ($0.label, $0.text) }).tvMargins()
                }
                table("Pitching", lead: "Pitcher", team.pitching).tvMargins()
            }
        } else {
            TVBlock { Text("No box score yet").font(.headline).foregroundStyle(.secondary) }.tvMargins()
        }
    }

    /// One table of a team's box score. A batter who came in for another stands under him, set in.
    private func table(_ title: String, lead: String, _ table: BoxTable, inset: Bool = false) -> some View {
        let count = table.labels.count
        let totals = table.lines.count > 1 && table.totals.contains { !$0.isEmpty }
        return TVTable(title: title, lead: lead, columns: table.labels,
                       lines: table.lines.map { line in
                           TVLine(id: line.id, mark: .headshot(TVMLB.headshot(line.athlete)),
                                  title: inset && !line.starter ? "↳ \(line.name)" : line.name, subtitle: line.pos,
                                  values: line.values, route: TVMLB.player(line.athlete))
                       },
                       foot: totals ? TVLine(id: "total", title: "Team", values: table.totals, strong: Set(0..<count)) : nil,
                       columnWidth: TVTable.fit(count))
    }

    @ViewBuilder private func facts(_ box: MLBBox) -> some View {
        let rows: [(label: String, value: String)] = [
            ("Ballpark", [box.venue, box.city].filter { !$0.isEmpty }.joined(separator: ", ")),
            ("Attendance", box.attendance.map { $0.formatted() } ?? ""),
            ("Time of game", box.duration),
            ("Home plate umpire", box.umpire),
            ("TV", box.state == .post ? "" : box.network),
        ].filter { !$0.value.isEmpty }
        if !rows.isEmpty {
            TVFacts(items: rows, columns: min(rows.count, 4)).tvMargins()
        }
    }
}

/// Before a game of baseball: each team's chance, who is out, who to watch, how they have fared and
/// their meetings of the season.
struct TVMLBPreview: View {
    let preview: GamePreview
    /// Away first.
    let teams: [Team]
    @Environment(MLBModel.self) private var mlb

    private func name(_ team: Team) -> String {
        mlb.teams[team.id]?.shortName ?? (team.nick.isEmpty ? team.name : team.nick)
    }

    var body: some View {
        let sides = [preview.away, preview.home]
        if let away = preview.away.chance, let home = preview.home.chance, away + home > 0 {
            chance(away: away, home: home)
        }
        if sides.contains(where: { !$0.injuries.isEmpty }) {
            pair { index in
                TVTable(title: "\(name(teams[index])) injuries", lead: "Player", columns: ["Status"],
                        lines: sides[index].injuries.isEmpty
                            ? [TVLine(id: "none", title: "No one reported")]
                            : sides[index].injuries.map { player in
                                TVLine(id: player.id, mark: .headshot(player.headshot), title: player.name,
                                       subtitle: [player.pos, player.what, player.injury.returnText.map { "back \($0)" } ?? ""]
                                           .filter { !$0.isEmpty }.joined(separator: " · "),
                                       values: [player.injury.status], route: TVMLB.player(player.athlete))
                            },
                        columnWidth: 200)
            }
        }
        if sides.contains(where: { !$0.leaders.isEmpty }) {
            pair { index in
                TVTable(title: "\(name(teams[index])) to watch", lead: "Player", columns: ["Season"],
                        lines: sides[index].leaders.map { leader in
                            TVLine(id: leader.id, mark: .headshot(leader.headshot), title: leader.name,
                                   subtitle: [leader.category, leader.status].filter { !$0.isEmpty }.joined(separator: " · "),
                                   values: [leader.value], strong: [0], route: TVMLB.player(leader.athlete))
                        },
                        columnWidth: 160)
            }
        }
        if sides.contains(where: { !$0.recent.isEmpty }) {
            pair { index in
                TVTable(title: "\(name(teams[index])) lately", lead: "Opponent", columns: ["", "Score"],
                        lines: sides[index].recent.reversed().map { game in
                            TVLine(id: game.id, mark: .logo(game.oppLogo), title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                                   subtitle: game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                   values: [game.result, "\(game.us)-\(game.them)"], strong: [0], route: .mlb(.game(game.id)))
                        },
                        columnWidth: 150)
            }
        }
        if !preview.meetings.isEmpty {
            TVTable(title: preview.series.isEmpty ? "This season's meetings" : preview.series, lead: "Game", columns: ["Score"],
                    lines: preview.meetings.map { meeting in
                        TVLine(id: meeting.id, title: "\(meeting.away) @ \(meeting.home)",
                               subtitle: meeting.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "",
                               values: [meeting.state == .pre ? "" : "\(meeting.awayScore)-\(meeting.homeScore)"], route: .mlb(.game(meeting.id)))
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

    /// ESPN's chance of each team, as a bar in the teams' colours, and the money line under it.
    private func chance(away: Double, home: Double) -> some View {
        let tints = CompareView.tints(mlb.colors(team: teams[0].id), mlb.colors(team: teams[1].id), dark: true)
        return TVBlock {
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
