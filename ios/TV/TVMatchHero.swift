import NBAKit
import SwiftUI

/// The top of a game's page, for any sport: the two teams face to face, the score or the start time
/// between them, and under it where it is played and where it is shown.
struct TVMatchHero<Actions: View>: View {
    let away: Side
    let home: Side
    let state: Game.State
    /// The clock, "Final", or the start time.
    let status: String
    /// The venue, the network, the line.
    var facts: [String] = []
    var note = ""
    var hidden = false
    /// The pages of the two teams.
    var awayRoute: Route?
    var homeRoute: Route?
    var colors: [Color] = []
    @ViewBuilder var actions: Actions

    var body: some View {
        TVHero(colors: colors.isEmpty ? [.gray.opacity(0.3)] : colors) {
            VStack(spacing: 26) {
                if !note.isEmpty { Text(note).font(.callout.weight(.semibold)).foregroundStyle(.secondary) }
                HStack(alignment: .center, spacing: 30) {
                    team(away, route: awayRoute)
                    VStack(spacing: 10) {
                        if state != .pre, !hidden, let a = away.score, let h = home.score {
                            HStack(spacing: 30) {
                                Text("\(a)").opacity(away.winner || state == .live || !home.winner ? 1 : 0.55)
                                Text("–").foregroundStyle(.secondary)
                                Text("\(h)").opacity(home.winner || state == .live || !away.winner ? 1 : 0.55)
                            }
                            .font(.system(size: 110, weight: .bold))
                            .monospacedDigit()
                        }
                        HStack(spacing: 10) {
                            if state == .live { Circle().fill(.red).frame(width: 16, height: 16) }
                            Text(hidden ? (state == .live ? "Live" : "Final") : status)
                                .font(state == .pre ? .title2.weight(.bold) : .headline)
                                .foregroundStyle(state == .live ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                                .monospacedDigit()
                        }
                    }
                    .frame(minWidth: 520)
                    team(home, route: homeRoute)
                }
                if !facts.isEmpty {
                    Text(facts.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                HStack(spacing: 20) { actions }
            }
            .frame(maxWidth: .infinity)
        }
        .focusSection()
    }

    @ViewBuilder private func team(_ side: Side, route: Route?) -> some View {
        let label = VStack(spacing: 10) {
            Logo(side.team, size: 170)
            HStack(spacing: 8) {
                if let rank = side.rank { Text("\(rank)").foregroundStyle(.secondary) }
                Text(side.team.name)
            }
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text(hidden ? " " : side.record).font(.callout).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 400, height: 330)
        if let route {
            NavigationLink(value: route) { label }.buttonStyle(.card)
        } else {
            label
        }
    }
}

/// The score by period, the total last.
struct TVLineScore: View {
    let periods: [String]
    let sides: [Side]

    var body: some View {
        TVTable(lead: "Team", columns: periods + ["T"],
                lines: sides.map { side in
                    TVLine(id: side.team.id, mark: .logo(side.team.logo), title: side.team.name,
                           values: periods.indices.map { $0 < side.lines.count ? side.lines[$0] : "" } + [side.score.map(String.init) ?? ""],
                           strong: [periods.count])
                },
                columnWidth: 90)
    }
}

/// The result kept from who has not seen the game, and the way to it.
struct TVSpoilerCover: View {
    let reveal: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "eye.slash").font(.title2).foregroundStyle(.secondary)
            Text("The result is hidden").font(.headline)
            Button("Show the result", action: reveal)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .focusSection()
    }
}
