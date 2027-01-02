import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// The page of a route of the Champions League on Apple TV.
struct TVSoccerRouteView: View {
    let route: SoccerRoute
    @Environment(SoccerModel.self) private var ucl

    var body: some View {
        switch route {
        case .match(let id): TVSoccerMatchPage(id: id)
        case .team(let id): TVSoccerTeamPage(id: id)
        case .player(let id): TVSoccerPlayerPage(id: id)
        }
    }
}

/// What the pages of the Champions League write the same way.
enum TVSoccer {
    /// A club as a line or a card names it: "Man City".
    static func name(_ team: TeamRef) -> String { team.shortName ?? team.name }

    /// "20 Dec"
    static func day(_ date: Date?) -> String { date.map { NFLDates.short.string(from: $0) } ?? "" }

    /// "3rd"
    static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }

    /// The colours of a club: its own when the page has them, else those the league lists.
    @MainActor static func colors(_ team: TeamRef, _ ucl: SoccerModel) -> TeamColors {
        TeamColors(team) ?? ucl.colors(team: team.id)
    }
}

/// A note that stands where a part of a page has nothing to show yet: the remote stops on it.
struct TVSoccerNote: View {
    let text: String
    var symbol = "clock"

    var body: some View {
        TVBlock {
            Label(text, systemImage: symbol).font(.headline).foregroundStyle(.secondary)
        }
        .tvMargins()
    }
}
