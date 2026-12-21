import NBAKit
import NFLKit
import SwiftUI

/// A game before tip-off: ESPN's prediction, who is hurt, who to watch, how the two teams compare,
/// their last games and their meetings this season.
struct PreviewView: View {
    /// ESPN's id of the game.
    let id: String
    let preview: GamePreview
    /// Away first.
    let teams: [Team]
    /// The sport of the game: whose teams and players these are, and what two teams are compared on.
    var sport = Sport.nba
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    private var store: LeagueStore? { model.store(for: sport) }
    private func playerRoute(_ id: String) -> Route { store?.route(player: id) ?? .player(id) }
    private func gameRoute(_ id: String) -> Route { store?.route(game: id) ?? .game(id) }
    private func name(_ team: Team) -> String {
        (store.map { $0.teams[team.id] } ?? model.teams[team.id])?.shortName ?? team.name
    }
    private var comparisons: [(title: String, label: String, lowerIsBetter: Bool)] {
        switch sport {
        case .nfl, .cfb: NFLBox.comparisons
        // Baseball's figures of a season are not sent with a game to come.
        case .mlb, .nhl: []
        default: GamePreview.comparisons
        }
    }

    private var away: Team { teams[0] }
    private var home: Team { teams[1] }

    var body: some View {
        VStack(spacing: 18) {
            prediction
            injuries
            leaders
            comparison
            recent
            meetings
        }
    }

    private func color(_ team: Team) -> Color {
        (store?.colors(team: team.id) ?? model.colors(team: team.id)).accent(dark: scheme == .dark)
    }

    // MARK: Prediction

    /// ESPN's chance of each team, as a bar in the teams' colours, and the money line under it.
    @ViewBuilder private var prediction: some View {
        if let a = preview.away.chance, let h = preview.home.chance, a + h > 0 {
            VStack(spacing: 10) {
                HStack {
                    Caption("Win probability")
                    Spacer()
                    Text("ESPN's prediction").font(.caption2).foregroundStyle(.tertiary)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("\(away.abbr) \(PreviewView.percent(a))").fontWeight(a > h ? .bold : .regular)
                    Spacer()
                    Text("\(PreviewView.percent(h)) \(home.abbr)").fontWeight(h > a ? .bold : .regular)
                }
                .font(.title3)
                .monospacedDigit()
                GeometryReader { geometry in
                    HStack(spacing: 3) {
                        Capsule().fill(color(away)).frame(width: max((geometry.size.width - 3) * a / (a + h), 6))
                        Capsule().fill(color(home))
                    }
                }
                .frame(height: 8)
                if !preview.away.moneyLine.isEmpty, !preview.home.moneyLine.isEmpty {
                    HStack {
                        Text(preview.away.moneyLine)
                        Spacer()
                        Text("Money line").foregroundStyle(.tertiary)
                        Spacer()
                        Text(preview.home.moneyLine)
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
            }
            .card()
        }
    }

    static func percent(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))%" : String(format: "%.1f%%", value)
    }

    // MARK: Injuries

    private var injuries: some View {
        VStack(spacing: 10) {
            SectionTitle("Injuries")
            VStack(spacing: 0) {
                injured(away, preview.away.injuries)
                Divider().padding(.vertical, 6)
                injured(home, preview.home.injuries)
            }
            .padding(.vertical, 8)
            .modifier(InsetCard())
        }
    }

    private func injured(_ team: Team, _ list: [PreviewInjury]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Logo(team, size: 22)
                Text(name(team)).font(.subheadline.weight(.semibold))
                Spacer()
                if list.isEmpty {
                    Text("No one reported").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            ForEach(list) { player in
                PaneLink(value: playerRoute(player.athlete)) {
                    HStack(spacing: 10) {
                        Headshot(url: player.headshot, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(player.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(player.pos).font(.caption2).foregroundStyle(.tertiary)
                            }
                            Text(reason(player)).font(.caption).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        StatusPill(status: player.injury.status)
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(player.athlete.isEmpty)
            }
        }
    }

    /// "Left wrist (bruise) · back 16 Dec": ESPN's estimate of his return, when it has one.
    private func reason(_ player: PreviewInjury) -> String {
        var bits = [player.what]
        if player.injury.seasonEnding {
            bits.append("out for the season")
        } else if !player.injury.returnDay.isEmpty {
            bits.append("back \(GameDay.shortLabel(player.injury.returnDay))")
        }
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Leaders

    /// Each team's best in points, rebounds and assists, face to face.
    @ViewBuilder private var leaders: some View {
        let categories = preview.away.leaders.map(\.category).filter { name in preview.home.leaders.contains { $0.category == name } }
        if !categories.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Players to watch")
                VStack(spacing: 0) {
                    ForEach(categories, id: \.self) { category in
                        HStack(spacing: 6) {
                            leader(preview.away.leaders.first { $0.category == category }, trailing: false)
                            Caption(category).frame(width: 70)
                            leader(preview.home.leaders.first { $0.category == category }, trailing: true)
                        }
                        .padding(.vertical, 8)
                        if category != categories.last { Divider() }
                    }
                }
                .modifier(InsetCard())
            }
        }
    }

    @ViewBuilder private func leader(_ leader: PreviewLeader?, trailing: Bool) -> some View {
        if let leader {
            PaneLink(value: playerRoute(leader.athlete)) {
                HStack(spacing: 8) {
                    if !trailing { Headshot(url: leader.headshot, size: 38) }
                    VStack(alignment: trailing ? .trailing : .leading, spacing: 1) {
                        Text(leader.value).font(.headline).monospacedDigit()
                        Text(leader.name).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                        if !leader.status.isEmpty, leader.status != "Active" {
                            Text(leader.status).font(.caption2.weight(.semibold)).foregroundStyle(StatusPill.color(leader.status))
                        }
                    }
                    if trailing { Headshot(url: leader.headshot, size: 38) }
                }
                .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            Color.clear.frame(maxWidth: .infinity)
        }
    }

    // MARK: Comparison

    /// The season of each team, figure by figure: the better one in bold.
    @ViewBuilder private var comparison: some View {
        let rows = comparisons.filter { preview.away.stats[$0.label] != nil && preview.home.stats[$0.label] != nil }
        if !rows.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Season so far")
                VStack(spacing: 0) {
                    HStack {
                        Logo(away, size: 22)
                        Text(away.abbr).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(home.abbr).font(.subheadline.weight(.semibold))
                        Logo(home, size: 22)
                    }
                    .padding(.vertical, 8)
                    ForEach(["Streak", "Last Ten Games"], id: \.self) { label in
                        if let a = preview.away.stats[label], let h = preview.home.stats[label] {
                            Divider()
                            line(a, label == "Streak" ? "Streak" : "Last 10", h, better: 0)
                        }
                    }
                    ForEach(rows, id: \.label) { row in
                        let a = preview.away.stats[row.label] ?? "", h = preview.home.stats[row.label] ?? ""
                        Divider()
                        line(a, row.title, h, better: GamePreview.better(away: a, home: h, lowerIsBetter: row.lowerIsBetter))
                    }
                }
                .modifier(InsetCard())
            }
        }
    }

    private func line(_ a: String, _ title: String, _ h: String, better: Int) -> some View {
        HStack {
            Text(a).fontWeight(better < 0 ? .bold : .regular).foregroundStyle(better > 0 ? .secondary : .primary)
                .frame(width: 70, alignment: .leading)
            Spacer(minLength: 0)
            Text(title).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(h).fontWeight(better > 0 ? .bold : .regular).foregroundStyle(better < 0 ? .secondary : .primary)
                .frame(width: 70, alignment: .trailing)
        }
        .font(.subheadline)
        .monospacedDigit()
        .padding(.vertical, 8)
    }

    // MARK: Last games

    @ViewBuilder private var recent: some View {
        if !preview.away.recent.isEmpty || !preview.home.recent.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Last 5 games")
                VStack(spacing: 0) {
                    form(away, preview.away.recent)
                    Divider().padding(.vertical, 8)
                    form(home, preview.home.recent)
                }
                .padding(.vertical, 10)
                .modifier(InsetCard())
            }
        }
    }

    /// A team's last games, the latest on the right: the result, the opponent, the score. Each opens its game.
    private func form(_ team: Team, _ games: [RecentGame]) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Logo(team, size: 22)
                Text(name(team)).font(.subheadline.weight(.semibold))
                Spacer()
                if !games.contains(where: { model.spoils($0.id, date: $0.date, state: .post) }) {
                    Text("\(games.count { $0.result == "W" })-\(games.count { $0.result == "L" })")
                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                ForEach(games) { game in
                    PaneLink(value: gameRoute(game.id)) {
                        let hidden = model.spoils(game.id, date: game.date, state: .post)
                        VStack(spacing: 3) {
                            // No-spoiler mode: a game of the last days keeps its result.
                            Text(hidden ? "?" : game.result)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(hidden ? Color.gray.opacity(0.5) : game.result == "W" ? Color.green : Color.red.opacity(0.75),
                                            in: .rect(cornerRadius: 6))
                            Text("\(game.atHome ? "vs" : "@") \(game.opp)").font(.caption2.weight(.medium))
                            Text(hidden ? "–" : "\(game.us)–\(game.them)").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Season series

    @ViewBuilder private var meetings: some View {
        if !preview.meetings.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Season series")
                VStack(spacing: 0) {
                    if !preview.series.isEmpty, !preview.meetings.contains(where: { model.spoils($0.id, date: $0.date, state: $0.state) }) {
                        Text(preview.series)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 9)
                        Divider()
                    }
                    Rows(preview.meetings) { meeting in
                        PaneLink(value: gameRoute(meeting.id)) {
                            HStack(spacing: 8) {
                                Text(meeting.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "")
                                    .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                if meeting.state == .pre {
                                    Text("\(meeting.away) @ \(meeting.home)").font(.subheadline)
                                    Spacer(minLength: 4)
                                    Text(meeting.id == id ? "This game" : meeting.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? "")
                                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                } else if model.spoils(meeting.id, date: meeting.date, state: meeting.state) {
                                    Text("\(meeting.away) @ \(meeting.home)").font(.subheadline)
                                    Spacer(minLength: 4)
                                    Image(systemName: "eye.slash").font(.footnote).foregroundStyle(.tertiary)
                                } else {
                                    Text("\(meeting.away) \(meeting.awayScore)").fontWeight(meeting.awayWon ? .bold : .regular)
                                        .foregroundStyle(meeting.homeWon ? .secondary : .primary)
                                    Text("–").foregroundStyle(.tertiary)
                                    Text("\(meeting.homeScore) \(meeting.home)").fontWeight(meeting.homeWon ? .bold : .regular)
                                        .foregroundStyle(meeting.awayWon ? .secondary : .primary)
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                                }
                            }
                            .font(.subheadline)
                            .monospacedDigit()
                            .padding(.vertical, 9)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        // The game on screen opens nothing.
                        .disabled(meeting.id == id)
                    }
                }
                .modifier(InsetCard())
            }
        }
    }
}

/// "Out" in red, "Day-To-Day" in orange.
struct StatusPill: View {
    let status: String

    var body: some View {
        Text(status)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(StatusPill.color(status).opacity(0.15), in: .capsule)
            .foregroundStyle(StatusPill.color(status))
            .lineLimit(1)
            .fixedSize()
    }

    static func color(_ status: String) -> Color {
        status.lowercased().hasPrefix("out") || status == "Suspension" ? .red : .orange
    }
}
