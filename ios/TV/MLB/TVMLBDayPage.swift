import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// What stood out in the games of a day: the favourite teams' results, the home runs, the batters with
/// three hits or more, the best starts, the close games, the shutouts, and every result.
struct TVMLBDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(MLBModel.self) private var mlb
    /// In no-spoiler mode, the day was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = mlb.recap(day)
        let hidden = model.noSpoilers && !revealed
        TVPage {
            title(recap, hidden: hidden)
            if hidden {
                TVMLBCover(title: "The day's results are hidden", button: "Show the day") { revealed = true }
            } else if let recap {
                if recap.games.isEmpty {
                    ContentUnavailableView("No game is over yet", systemImage: "moon.zzz").frame(maxWidth: .infinity, minHeight: 400)
                } else {
                    results("Your teams", recap.games.filter { model.isFavorite(team: $0.game.away.team.id) || model.isFavorite(team: $0.game.home.team.id) })
                    feats("Home runs", recap.homers)
                    feats("Hot bats", recap.hitters)
                    feats("Best starts", recap.pitchers)
                    results("Down to the wire", recap.close)
                    results(recap.shutouts.count == 1 ? "Shutout" : "Shutouts", recap.shutouts)
                    results("Widest win", recap.blowout.map { [$0] } ?? [])
                    results("Every result", recap.games)
                }
            } else {
                TVLoading(failed: mlb.failedDays.contains(day)) { await mlb.fetchRecap(day) }
            }
        }
        .task(id: day) { await mlb.fetchRecap(day) }
    }

    private func title(_ recap: MLBDayRecap?, hidden: Bool) -> some View {
        TVHero(colors: [.green.opacity(0.5), .teal.opacity(0.35)]) {
            VStack(alignment: .leading, spacing: 10) {
                Label("The day in brief", systemImage: "sparkles").font(.title.weight(.bold))
                HStack(spacing: 14) {
                    Text(GameDay.label(day))
                    // The summaries come one by one: the lists fill as they do.
                    if let recap, recap.counted < recap.games.count, !hidden {
                        Text("· \(recap.counted) of \(recap.games.count) games read")
                        ProgressView()
                    } else if let recap, !recap.games.isEmpty, !hidden {
                        Text("· \(recap.games.count == 1 ? "1 game" : "\(recap.games.count) games")")
                    }
                }
                .font(.headline)
                .foregroundStyle(.secondary)
            }
        }
    }

    /// Players' lines of the day, in a shelf: each one opens his page.
    @ViewBuilder private func feats(_ title: String, _ list: [MLBFeat]) -> some View {
        if !list.isEmpty {
            TVShelf(title) {
                ForEach(list) { feat in
                    if let route = TVMLB.player(feat.athlete) {
                        NavigationLink(value: route) { card(feat) }.buttonStyle(.card)
                    } else {
                        card(feat).modifier(TVPane()).focusable()
                    }
                }
            }
        }
    }

    private func card(_ feat: MLBFeat) -> some View {
        VStack(spacing: 12) {
            Headshot(url: TVMLB.headshot(feat.athlete), size: 150)
            Text(feat.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 10) {
                Logo(feat.team, size: 34)
                Text(feat.team.abbr).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(feat.won ? "W" : "L").font(.caption.weight(.bold)).foregroundStyle(feat.won ? .green : .secondary)
            }
            Text(feat.line).font(.callout.weight(.medium)).monospacedDigit().multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 380, height: 370)
    }

    /// Games that are over, a line each: who won on top of who lost, and the score.
    @ViewBuilder private func results(_ title: String, _ games: [MLBGame]) -> some View {
        if !games.isEmpty {
            TVTable(title: title, lead: "Game", columns: ["", "Score"],
                    lines: games.map { listed in
                        let game = listed.game
                        let homeWon = (game.home.score ?? 0) > (game.away.score ?? 0)
                        let (winner, loser) = homeWon ? (game.home, game.away) : (game.away, game.home)
                        return TVLine(id: listed.id, mark: .logo(winner.team.logo),
                                      title: "\(game.away.team.name) @ \(game.home.team.name)",
                                      subtitle: [listed.round, listed.headline].filter { !$0.isEmpty }.joined(separator: " · "),
                                      values: [listed.extras ? game.detail : "", "\(winner.team.abbr) \(winner.score ?? 0)–\(loser.score ?? 0)"],
                                      strong: [1], route: .mlb(.game(listed.id)))
                    },
                    columnWidth: 260)
                .tvMargins()
        }
    }
}
