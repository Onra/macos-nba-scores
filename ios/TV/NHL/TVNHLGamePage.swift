import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// A game of hockey: before the puck drops, what to expect; then its score by period, its goals, its
/// goalies, the figures of the two teams and the skaters and goalies of each.
struct TVNHLGamePage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    @Environment(FrenchTVStore.self) private var tv
    @Environment(\.scenePhase) private var phase
    /// The team whose players show: 0 away, 1 home.
    @State private var shown = 0

    var body: some View {
        let box = nhl.boxes[id]
        let game = nhl.game(id)
        let sides = sides(box: box, game: game)
        let state = box?.state ?? game?.game.state ?? .pre
        // In no-spoiler mode the page says who plays and no more, until the result is asked for.
        let hidden = sides.count == 2 ? model.spoils(id, date: box?.date ?? game?.game.date, state: state) : model.noSpoilers
        Group {
            if sides.count == 2 {
                TVPage {
                    hero(box: box, game: game, sides: sides, state: state, hidden: hidden)
                    if hidden {
                        TVSpoilerCover { model.reveal(id) }
                    } else if let box {
                        if box.state == .pre {
                            articles
                            if let preview = box.preview {
                                TVNHLPreview(id: id, preview: preview, teams: sides.map(\.team))
                            }
                            facts(box, columns: 3).tvMargins()
                        } else {
                            TVLineScore(periods: box.periods, sides: sides).tvMargins()
                            goals(box)
                            figures(box)
                            articles
                            players(box, sides: sides)
                        }
                    } else {
                        TVLoading(failed: nhl.failedBoxes.contains(id)) { await nhl.fetchBox(id, force: true) }
                    }
                }
            } else {
                TVLoading(failed: nhl.failedBoxes.contains(id)) { await nhl.fetchBox(id, force: true) }
            }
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

    /// The away team, then the home team: from the summary, or from the scores until it is loaded.
    private func sides(box: NHLBox?, game: NHLGame?) -> [Side] {
        if let box, !box.away.team.id.isEmpty {
            // The summary names the teams in full: the nickname is what fits.
            return [box.away, box.home].map { side in
                var side = side
                if !side.team.nick.isEmpty { side.team.name = side.team.nick }
                return side
            }
        }
        return game.map { [$0.game.away, $0.game.home] } ?? []
    }

    // MARK: The top

    private func hero(box: NHLBox?, game: NHLGame?, sides: [Side], state: Game.State, hidden: Bool) -> some View {
        let date = box?.date ?? game?.game.date
        let timed = box?.timeValid ?? game?.game.timeValid ?? true
        let status: String = if state == .pre, let date {
            timed ? date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                : "\(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · TBD"
        } else {
            box?.detail ?? game?.game.detail ?? ""
        }
        let network = [box?.network ?? "", game?.game.network ?? ""].first { !$0.isEmpty } ?? ""
        var facts = [[box?.venue ?? "", game?.game.venue ?? ""].first { !$0.isEmpty } ?? "", state == .post ? "" : network]
        if let listed = game?.game {
            if let channel = tv.channels(for: listed, sport: .nhl).first { facts.append("🇫🇷 \(channel)") }
            if state == .pre { facts += [listed.odds, listed.overUnder] }
        }
        // The round and the game of a playoff series.
        var note = game.map { [$0.round, $0.game.seasonType == 3 ? $0.game.note : ""].filter { !$0.isEmpty }.joined(separator: " · ") } ?? ""
        if note.isEmpty { note = box?.note ?? "" }
        return TVMatchHero(away: sides[0], home: sides[1], state: state, status: status, facts: facts.filter { !$0.isEmpty },
                           note: note, hidden: hidden,
                           awayRoute: .nhl(.team(sides[0].team.id)), homeRoute: .nhl(.team(sides[1].team.id)),
                           colors: [nhl.colors(team: sides[0].team.id).band, nhl.colors(team: sides[1].team.id).band]) {
            if state == .post, !hidden, date != nil {
                TVAction(title: "Highlights", symbol: "play.fill", busy: nhl.openingRecap == id) {
                    Task { await nhl.openRecap(id) }
                }
            }
        }
        .task(id: id) { if let listed = game?.game { await tv.load(for: listed) } }
    }

    @ViewBuilder private var articles: some View {
        if let articles = nhl.articles[id], !articles.isEmpty {
            TVShelf("Read") { ForEach(articles) { TVArticleCard(article: $0) } }
        }
    }

    // MARK: Goals

    /// The goals, period by period: who scored, who helped, when, and the score then.
    @ViewBuilder private func goals(_ box: NHLBox) -> some View {
        let periods = Set(box.goals.map(\.period)).sorted()
        if !periods.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                TVHeading("Goals")
                ForEach(periods, id: \.self) { period in
                    let name = period >= 1 && period <= box.periods.count ? box.periods[period - 1] : NHLBox.periodName(period)
                    TVTable(title: TVNHLGamePage.title(period: name), lead: "Scorer",
                            columns: ["", "Time", "\(box.away.team.abbr)–\(box.home.team.abbr)"],
                            lines: box.goals.filter { $0.period == period }.map { goal in
                                let side = goal.teamID == box.home.team.id ? box.home : box.away
                                return TVLine(id: goal.id, mark: .logo(side.team.logo), title: goal.scorer,
                                              subtitle: goal.assists.isEmpty ? (name == "SO" ? "" : "Unassisted") : goal.assists.joined(separator: ", "),
                                              values: [TVNHLGamePage.strength(goal.strength), goal.clock, "\(goal.awayScore)–\(goal.homeScore)"],
                                              strong: [2], route: TVNHL.player(goal.athlete))
                            },
                            columnWidth: 230)
                        .tvMargins()
                }
            }
        }
    }

    /// "1st" -> "1st period", "OT" -> "Overtime", "SO" -> "Shootout"
    private static func title(period name: String) -> String {
        switch name {
        case "OT": "Overtime"
        case "SO": "Shootout"
        case "1st", "2nd", "3rd": "\(name) period"
        default: name
        }
    }

    /// "PP" -> "Power play", "SH" -> "Short-handed"
    private static func strength(_ code: String) -> String {
        switch code {
        case "PP": "Power play"
        case "SH": "Short-handed"
        default: code
        }
    }

    // MARK: Figures

    /// The figures of the two teams side by side, and beside them the goalies the game is put down to
    /// and where it was played.
    @ViewBuilder private func figures(_ box: NHLBox) -> some View {
        let decided = box.win != nil || box.loss != nil
        HStack(alignment: .top, spacing: TVLayout.gap) {
            if !box.stats.isEmpty { stats(box) }
            VStack(spacing: TVLayout.gap) {
                if decided { decision(box) }
                facts(box, columns: box.stats.isEmpty ? 3 : 2)
            }
        }
        .tvMargins()
    }

    /// The figures of the two teams, the better one in bold.
    private func stats(_ box: NHLBox) -> some View {
        TVTable(title: "Team stats", lead: "Figure", columns: [box.away.team.abbr, box.home.team.abbr],
                lines: box.stats.map { line in
                    let better = TVNHLGamePage.better(line)
                    return TVLine(id: line.id, title: line.label, values: [line.away, line.home],
                                  strong: better < 0 ? [0] : better > 0 ? [1] : [])
                },
                columnWidth: 170)
    }

    /// Which side a figure favours: -1 the away team, 1 the home team, 0 neither. "1/5" is a power play,
    /// goals out of chances: neither.
    private static func better(_ line: NHLTeamStat) -> Int {
        guard let a = Double(line.away), let h = Double(line.home), a != h else { return 0 }
        return (a > h) != NHLBox.lowerIsBetter.contains(line.label) ? -1 : 1
    }

    /// The goalies the game is put down to. Each opens his page.
    private func decision(_ box: NHLBox) -> some View {
        let rows = [("Win", box.win), ("Loss", box.loss)].compactMap { label, goalie in goalie.map { (label: label, goalie: $0) } }
        return TVTable(title: "Goalies", lead: "Decision", columns: ["Saves"],
                       lines: rows.map { row in
                           TVLine(id: row.label, mark: .headshot(TVNHL.headshot(row.goalie.athlete)), title: row.goalie.name,
                                  subtitle: row.label, values: [row.goalie.line], route: TVNHL.player(row.goalie.athlete))
                       },
                       columnWidth: 260)
    }

    /// Where the game is played, before how many, and who shows it.
    @ViewBuilder private func facts(_ box: NHLBox, columns: Int) -> some View {
        let rows: [(label: String, value: String)] = [
            ("Arena", box.venue),
            ("City", box.city),
            ("Attendance", box.attendance.map { $0.formatted() } ?? ""),
            ("TV", box.state == .post ? "" : box.network),
        ].filter { !$0.1.isEmpty }
        if !rows.isEmpty { TVFacts(items: rows, columns: columns) }
    }

    // MARK: Players

    /// The skaters and the goalies of one team, which is picked above them. Each line opens its player.
    @ViewBuilder private func players(_ box: NHLBox, sides: [Side]) -> some View {
        if box.teams.count == 2, box.teams.contains(where: { !$0.forwards.isEmpty }) {
            let team = box.teams[min(max(shown, 0), 1)]
            VStack(alignment: .leading, spacing: 20) {
                TVHeading(title: "Box score") {
                    Picker("Team", selection: $shown) {
                        ForEach(0..<2, id: \.self) { Text(sides[$0].team.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 700)
                }
                table("Forwards", team.forwards)
                table("Defense", team.defense)
                table("Goalies", team.goalies)
            }
        }
    }

    @ViewBuilder private func table(_ title: String, _ table: BoxTable) -> some View {
        if !table.isEmpty {
            TVTable(title: title, lead: "Player", columns: table.labels,
                    lines: table.lines.map { line in
                        TVLine(id: line.id, mark: .headshot(TVNHL.headshot(line.athlete)), title: line.name, subtitle: line.pos,
                               values: line.values, route: TVNHL.player(line.athlete))
                    },
                    foot: table.totals.isEmpty ? nil : TVLine(id: "totals", title: "Team", values: table.totals, strong: Set(table.totals.indices)),
                    columnWidth: 130)
                .tvMargins()
        }
    }
}
