import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// What stood out in the games of a day: the favourite teams' results, the skaters with two points or
/// more, the shutouts, the busiest goalies, the games that went past sixty minutes, and every result.
struct TVNHLDayPage: View {
    let day: String
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl
    /// In no-spoiler mode, the day was asked for.
    @State private var revealed = false

    var body: some View {
        let recap = nhl.recap(day)
        let covered = model.noSpoilers && !revealed
        TVPage {
            title(recap, covered: covered)
            if covered {
                TVSpoilerCover { revealed = true }
            } else if let recap {
                if recap.games.isEmpty {
                    ContentUnavailableView("No game is over yet", systemImage: "moon.zzz")
                        .frame(maxWidth: .infinity, minHeight: 500)
                } else {
                    games("Your teams", recap.games.filter { model.isFavorite($0.game) })
                    feats("Top scorers", recap.scorers)
                    feats(recap.shutouts.count == 1 ? "Shutout" : "Shutouts", recap.shutouts)
                    feats("Most saves", recap.goalies)
                    games("Overtime and shootouts", recap.extraTime)
                    games("One-goal games", recap.close)
                    games("Widest win", recap.blowout.map { [$0] } ?? [])
                    games("Every result", recap.games)
                }
            } else {
                TVLoading(failed: nhl.failedDays.contains(day)) { await nhl.fetchRecap(day) }
            }
        }
        .task(id: day) { await nhl.fetchRecap(day) }
    }

    private func title(_ recap: NHLDayRecap?, covered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("The day in brief").font(.title.weight(.bold))
            HStack(spacing: 14) {
                Text(GameDay.label(day))
                // The summaries come one by one: the shelves fill as they do.
                if let recap, recap.counted < recap.games.count, !covered {
                    Text("· \(recap.counted) of \(recap.games.count) games read")
                    ProgressView()
                }
            }
            .font(.headline)
            .foregroundStyle(.secondary)
        }
        .tvMargins()
        .padding(.top, 40)
    }

    @ViewBuilder private func feats(_ title: String, _ list: [NHLFeat]) -> some View {
        if !list.isEmpty {
            TVShelf(title) { ForEach(list) { TVNHLFeatCard(feat: $0) } }
        }
    }

    @ViewBuilder private func games(_ title: String, _ list: [NHLGame]) -> some View {
        if !list.isEmpty {
            TVShelf(title) { ForEach(list) { TVNHLResultCard(game: $0) } }
        }
    }
}

/// A player's line of the day: his photo, his team, whether it won, and what he did. It opens his page.
struct TVNHLFeatCard: View {
    let feat: NHLFeat

    var body: some View {
        NavigationLink(value: Route.nhl(.player(feat.athlete))) {
            VStack(spacing: 12) {
                Headshot(url: TVNHL.headshot(feat.athlete), size: 150)
                Text(feat.name).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 10) {
                    Logo(feat.team, size: 36)
                    Text(feat.team.abbr).font(.caption).foregroundStyle(.secondary)
                    Text(feat.won ? "W" : "L").font(.caption.weight(.bold)).foregroundStyle(feat.won ? .green : .secondary)
                }
                Text(feat.line).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(24)
            .frame(width: 340, height: 360)
        }
        .buttonStyle(.card)
        .disabled(feat.athlete.isEmpty)
    }
}

/// A game that is over, on a page that tells the results: the two teams, the score, how it ended and
/// the title of its recap. It opens the game.
struct TVNHLResultCard: View {
    let game: NHLGame
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: Route.nhl(.game(game.id))) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(game.game.detail).font(.callout.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 8)
                    if !game.round.isEmpty {
                        Text(game.round).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                side(game.game.away)
                side(game.game.home)
                Spacer(minLength: 0)
                Text(game.headline).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(26)
            .frame(width: TVScoreCard.size.width, height: TVScoreCard.size.height, alignment: .topLeading)
        }
        .buttonStyle(.card)
    }

    private func side(_ side: Side) -> some View {
        let lost = game.game.lost(side)
        return HStack(spacing: 16) {
            Logo(side.team, size: 56)
            Text(side.team.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            if model.isFavorite(team: side.team.id) {
                Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
            }
            Spacer(minLength: 8)
            if let goals = side.score {
                Text("\(goals)").font(.title3.weight(lost ? .regular : .bold)).monospacedDigit()
            }
        }
        .opacity(lost ? 0.6 : 1)
    }
}
