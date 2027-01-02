import NBAKit
import NFLKit
import SwiftUI

/// What stood out in the games of a week: the favourite teams' results, the best passers, runners and
/// receivers, the feats, the close games, the widest win, and every result.
struct TVNFLWeekPage: View {
    let week: String
    @Environment(AppModel.self) private var model
    @Environment(NFLModel.self) private var nfl
    /// In no-spoiler mode, the week was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = nfl.recap(week)
        let covered = model.noSpoilers && !revealed
        TVPage {
            title(recap, covered: covered)
            if covered {
                TVNFLCover(title: "The week's results are hidden", button: "Show the week") { revealed = true }
            } else if let recap {
                if recap.games.isEmpty {
                    TVNFLNote(text: "No game is over yet", symbol: "moon.zzz").tvMargins()
                } else {
                    favourites(recap)
                    best("Top passers", recap.passers)
                    best("Top rushers", recap.rushers)
                    best("Top receivers", recap.receivers)
                    feats(recap)
                    games(recap)
                }
            } else {
                TVLoading(failed: nfl.failedWeeks.contains(week)) { await load() }
            }
        }
        .task(id: week) { await load() }
    }

    /// The weeks first, for a page opened before the scores were: a week is asked for by its place in them.
    private func load() async {
        if nfl.weeks.isEmpty { await nfl.fetchCurrent() }
        await nfl.fetchRecap(week)
    }

    private func title(_ recap: WeekRecap?, covered: Bool) -> some View {
        TVHero(colors: [.indigo]) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(nfl.week(week)?.label ?? "The week") in brief").font(.title.weight(.bold))
                HStack(spacing: 14) {
                    Text(NFLDates.span(nfl.games[week] ?? []))
                    // The summaries come one by one: the lists fill as they do.
                    if let recap, recap.counted < recap.games.count, !covered {
                        Text("· \(recap.counted) of \(recap.games.count) games read")
                        ProgressView()
                    }
                }
                .font(.headline)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Sections

    @ViewBuilder private func favourites(_ recap: WeekRecap) -> some View {
        let games = recap.games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) }
        if !games.isEmpty { results("Your teams", games) }
    }

    /// The best of the week on a figure, the best first. Each opens his page.
    @ViewBuilder private func best(_ title: String, _ feats: [NFLFeat]) -> some View {
        if !feats.isEmpty {
            TVTable(title: title, lead: "Player", columns: ["Line"],
                    lines: feats.enumerated().map { index, feat in line(feat, rank: index + 1) },
                    columnWidth: 760)
                .tvMargins()
        }
    }

    @ViewBuilder private func feats(_ recap: WeekRecap) -> some View {
        let others = [("Most touchdowns", recap.scorer), ("Most tackles", recap.tackler), ("Most sacks", recap.sacker),
                      ("Longest field goal", recap.kicker)].compactMap { title, feat in
            feat.map { line($0, caption: title) }
        }
        if !others.isEmpty {
            TVTable(title: "Also", lead: "Player", columns: ["Line"], lines: others, columnWidth: 760).tvMargins()
        }
    }

    @ViewBuilder private func games(_ recap: WeekRecap) -> some View {
        if !recap.close.isEmpty { results("Down to the wire", recap.close, margin: true) }
        if let blowout = recap.blowout { results("Widest win", [blowout], margin: true) }
        results("Every result", recap.games)
    }

    /// Games that are over: who played, the final score, and by how much where that is the point.
    private func results(_ title: String, _ games: [NFLGame], margin: Bool = false) -> some View {
        TVTable(title: title, lead: "Game", columns: margin ? ["Score", "Margin"] : ["Score"],
                lines: games.map { item in
                    let game = item.game
                    let winner = game.away.winner ? game.away : game.home
                    let by = WeekRecap.margin(item).map { "by \($0)" } ?? ""
                    return TVLine(id: "\(title):\(item.id)", mark: .logo(winner.team.logo),
                                  title: "\(name(game.away)) @ \(name(game.home))",
                                  subtitle: [game.detail == "Final" ? "" : game.detail, item.headline].filter { !$0.isEmpty }.joined(separator: " · "),
                                  values: margin ? [TVNFL.score(game), by] : [TVNFL.score(game)], strong: [0],
                                  route: nfl.route(.game(item.id)))
                },
                columnWidth: 200)
            .tvMargins()
    }

    /// "#4 Georgia", for a college that is ranked.
    private func name(_ side: Side) -> String {
        side.rank.map { "#\($0) \(side.team.name)" } ?? side.team.name
    }

    /// A player's line of the week: his team and whether it won under his name, what he did beside it.
    private func line(_ feat: NFLFeat, rank: Int? = nil, caption: String = "") -> TVLine {
        TVLine(id: "\(caption):\(feat.id)", rank: rank.map(String.init) ?? "", mark: .headshot(TVNFL.headshot(feat.athlete, sport: nfl.sport)),
               title: feat.name,
               subtitle: [caption, feat.team.name, feat.won ? "Won" : "Lost"].filter { !$0.isEmpty }.joined(separator: " · "),
               values: [feat.line], route: feat.athlete.isEmpty ? nil : nfl.route(.player(feat.athlete)))
    }
}
