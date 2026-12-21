import NBAKit
import Observation
import SwiftUI

/// The French channels that show the games live, for every sport: one guide a day has the four leagues.
/// A day of the guide is asked for when a game of that day comes on screen.
@MainActor @Observable
final class FrenchTVStore {
    /// The games shown live, by day of the guide.
    private var airings: [String: [Airing]] = [:]
    /// When each day was last asked for: a day the guide does not have yet is not asked for at every card.
    @ObservationIgnored private var asked: [String: Date] = [:]
    @ObservationIgnored private let guide = FrenchGuide()

    /// The channels that show a game live, as far as the guide loaded so far knows.
    func channels(for game: Game, sport: Sport) -> [String] {
        guard FrenchTV.covers(game), let league = FrenchTV.League(rawValue: sport.name) else { return [] }
        let known = FrenchTV.days(for: game.date).flatMap { airings[$0] ?? [] }
        return FrenchTV.channels(for: game, league: league, in: known)
    }

    func load(for game: Game) async {
        guard FrenchTV.covers(game) else { return }
        for day in FrenchTV.days(for: game.date) {
            if let last = asked[day], Date().timeIntervalSince(last) < 1800 { continue }
            asked[day] = Date()
            if let found = await guide.airings(day: day), airings[day] != found { airings[day] = found }
        }
    }
}

/// On a game's card, the French channel that shows it live: a small screen and "beIN 1". Nothing when
/// no channel does.
struct FrenchChannel: View {
    let game: Game
    let sport: Sport
    @Environment(FrenchTVStore.self) private var tv

    var body: some View {
        let channels = tv.channels(for: game, sport: sport)
        if let first = channels.first {
            HStack(spacing: 3) {
                Image(systemName: "tv").font(.system(size: 9, weight: .semibold))
                Text(first).font(.caption2.weight(.medium)).lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Live in France on \(channels.formatted(.list(type: .and)))")
        }
    }
}

extension View {
    /// Asks for the French guide of a game's day while the game is on screen.
    func frenchGuide(for game: Game) -> some View {
        modifier(FrenchGuideLoader(game: game))
    }
}

private struct FrenchGuideLoader: ViewModifier {
    let game: Game
    @Environment(FrenchTVStore.self) private var tv

    func body(content: Content) -> some View {
        content.task(id: "\(game.id) \(game.date.timeIntervalSince1970)") { await tv.load(for: game) }
    }
}
