import LeagueKit
import NBAKit
import NHLKit
import SwiftUI

/// Before a game of hockey: each team's chance, who is hurt, who to watch, how the two teams have
/// fared and their meetings of the season.
struct TVNHLPreview: View {
    /// ESPN's id of the game.
    let id: String
    let preview: GamePreview
    /// Away first.
    let teams: [Team]
    @Environment(AppModel.self) private var model
    @Environment(NHLModel.self) private var nhl

    private var sides: [PreviewSide] { [preview.away, preview.home] }

    private func name(_ index: Int) -> String {
        nhl.teams[teams[index].id]?.shortName ?? teams[index].name
    }

    var body: some View {
        if teams.count == 2 {
            prediction
            if sides.contains(where: { !$0.injuries.isEmpty }) {
                pair { index in
                    TVTable(title: "\(name(index)) injuries", lead: "Player", columns: ["Status"],
                            lines: sides[index].injuries.isEmpty
                                ? [TVLine(id: "none", title: "No one reported")]
                                : sides[index].injuries.map { player in
                                    TVLine(id: player.id, mark: .headshot(player.headshot), title: player.name, subtitle: reason(player),
                                           values: [player.injury.status], route: TVNHL.player(player.athlete))
                                },
                            columnWidth: 220)
                }
            }
            if sides.contains(where: { !$0.leaders.isEmpty }) {
                pair { index in
                    TVTable(title: "\(name(index)) to watch", lead: "Player", columns: ["Season"],
                            lines: sides[index].leaders.map { leader in
                                TVLine(id: leader.id, mark: .headshot(leader.headshot), title: leader.name,
                                       subtitle: [leader.category, leader.status == "Active" ? "" : leader.status].filter { !$0.isEmpty }.joined(separator: " · "),
                                       values: [leader.value], strong: [0], route: TVNHL.player(leader.athlete))
                            },
                            columnWidth: 160)
                }
            }
            if sides.contains(where: { !$0.recent.isEmpty }) {
                pair { index in
                    // The latest game first.
                    TVTable(title: "\(name(index)) lately", lead: "Opponent", columns: ["", "Score"],
                            lines: sides[index].recent.reversed().map { game in
                                // No-spoiler mode: a game of the last days keeps its result.
                                let hidden = model.spoils(game.id, date: game.date, state: .post)
                                return TVLine(id: game.id, mark: .logo(game.oppLogo), title: "\(game.atHome ? "vs" : "@") \(game.opp)",
                                              subtitle: game.date.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "",
                                              values: hidden ? ["", "–"] : [game.result, "\(game.us)–\(game.them)"],
                                              strong: game.result == "W" ? [0] : [], route: .nhl(.game(game.id)))
                            },
                            columnWidth: 150)
                }
            }
            meetings
        }
    }

    /// The same table for each team, the away one on the left.
    private func pair(@ViewBuilder _ table: @escaping (Int) -> some View) -> some View {
        HStack(alignment: .top, spacing: TVLayout.gap) {
            ForEach(0..<2, id: \.self) { table($0) }
        }
        .tvMargins()
    }

    /// ESPN's chance of each team, as a bar in the teams' colours, and the money line under it.
    @ViewBuilder private var prediction: some View {
        if let away = preview.away.chance, let home = preview.home.chance, away + home > 0 {
            let tints = CompareView.tints(nhl.colors(team: teams[0].id), nhl.colors(team: teams[1].id), dark: true)
            TVBlock {
                VStack(alignment: .leading, spacing: 16) {
                    Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack {
                        Text("\(teams[0].abbr) \(away.formatted(.number.precision(.fractionLength(0...1))))%")
                        Spacer()
                        Text("\(home.formatted(.number.precision(.fractionLength(0...1))))% \(teams[1].abbr)")
                    }
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    GeometryReader { proxy in
                        HStack(spacing: 6) {
                            Capsule().fill(tints.left)
                                .frame(width: max(10, (proxy.size.width - 6) * away / (away + home)))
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

    /// The games between the two teams this season. The one on screen opens nothing.
    @ViewBuilder private var meetings: some View {
        if !preview.meetings.isEmpty {
            let spoiled = preview.meetings.contains { model.spoils($0.id, date: $0.date, state: $0.state) }
            TVTable(title: preview.series.isEmpty || spoiled ? "Season series" : preview.series, lead: "Game", columns: ["Score"],
                    lines: preview.meetings.map { meeting in
                        let value: String = if meeting.id == id {
                            "This game"
                        } else if meeting.state == .pre {
                            meeting.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? ""
                        } else if model.spoils(meeting.id, date: meeting.date, state: meeting.state) {
                            "–"
                        } else {
                            "\(meeting.awayScore)–\(meeting.homeScore)"
                        }
                        return TVLine(id: meeting.id, title: "\(meeting.away) @ \(meeting.home)",
                                      subtitle: meeting.date.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "",
                                      values: [value], route: meeting.id == id ? nil : .nhl(.game(meeting.id)))
                    },
                    columnWidth: 240)
                .tvMargins()
        }
    }
}
