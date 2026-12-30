import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A football player: who he is, and his season in the Champions League match by match.
struct SoccerPlayerView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl

    /// What ESPN's short names of the figures stand for.
    static let names = ["G": "Goals", "A": "Assists", "SHOT": "Shots", "SOG": "On target", "FC": "Fouls", "FA": "Fouled",
                        "OFF": "Offsides", "YC": "Yellow cards", "RC": "Red cards", "SV": "Saves", "GA": "Goals against"]

    var body: some View {
        let card = ucl.cards[id]
        ScrollView {
            LazyVStack(spacing: 14) {
                if let card {
                    header(card)
                    facts(card)
                    season(card)
                } else {
                    LoadingView(failed: ucl.failedCards.contains(id)) { await ucl.fetchCard(id, force: true) }
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 24)
        }
        .background(Theme.page)
        .navigationTitle(card?.name ?? "Player")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let card { CompareButton(sport: .ucl, id: id, name: card.name) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let card {
                    FavoriteButton(item: SearchResult(kind: .player, target: id, name: card.name, subtitle: card.team.name, image: card.headshot ?? ucl.portraits[id]))
                }
            }
        }
        .refreshable { await ucl.fetchCard(id, force: true) }
        .task(id: id) { await ucl.fetchCard(id) }
    }

    private func header(_ card: SoccerPlayer) -> some View {
        Band(colors: TeamColors(card.team) ?? ucl.colors(team: card.team.id)) {
            HStack(spacing: 16) {
                SoccerPortrait(id: id, name: card.name, club: card.team.name, espn: card.headshot, size: 76) {
                    // Until a portrait is found, the number on his shirt stands for him.
                    Text(card.jersey.isEmpty ? "–" : card.jersey)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .frame(width: 76, height: 76)
                        .background(.white.opacity(0.16), in: .circle)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.name).font(.title2.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    Text([card.position, card.jersey.isEmpty || (card.headshot ?? ucl.portraits[id]) == nil ? "" : "#\(card.jersey)"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.footnote.weight(.medium)).opacity(0.88)
                    if !card.team.id.isEmpty {
                        PaneLink(value: Route.ucl(.team(card.team.id))) {
                            HStack(spacing: 6) {
                                RemoteImage(card.team.logo, dark: true).frame(width: 18, height: 18)
                                Text(card.team.name).font(.footnote.weight(.semibold))
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).opacity(0.7)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
    }

    @ViewBuilder private func facts(_ card: SoccerPlayer) -> some View {
        let lines: [(String, String)] = [
            ("Nationality", card.country), ("Age", card.age.map(String.init) ?? ""),
            ("Height", card.height), ("Weight", card.weight),
        ].filter { !$0.1.isEmpty }
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ForEach(lines, id: \.0) { line in
                    FactRow(label: line.0, value: line.1)
                    if line.0 != lines.last?.0 { Divider() }
                }
            }
            .modifier(InsetCard())
        }
    }

    @ViewBuilder private func season(_ card: SoccerPlayer) -> some View {
        SectionTitle("Champions League \(SoccerModel.label(card.season))")
        if card.matches.isEmpty {
            Text("No match in the Champions League this season").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 20)
        } else {
            // The season in a few figures, then every match.
            let shown = Array(zip(card.labels, card.totals).prefix(4))
            HStack(spacing: 0) {
                tile("\(card.matches.count)", "Matches")
                ForEach(shown, id: \.0) { label, total in
                    tile(total, SoccerPlayerView.names[label] ?? label)
                }
            }
            .card(padding: 12)
            let widths = card.labels.map { _ in CGFloat(42) }
            let rows: [StatRow<PlayerMatch>] = card.matches.map { match in
                StatRow(id: match.id, item: match, cells: match.values.map { StatCell($0 == "0" ? "–" : $0, bold: $0 != "0") },
                        route: .ucl(.match(match.id)))
            } + [StatRow(id: "total", cells: card.totals.map { StatCell($0) }, total: true)]
            StatTable(columns: card.labels, widths: widths, leadWidth: 186, rowHeight: 40, rows: [.header("Match")] + rows) { match in
                HStack(spacing: 6) {
                    Text(match.date.map { NFLDates.short.string(from: $0) } ?? "").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 46, alignment: .leading)
                    Text(match.atHome ? "vs" : "@").font(.caption).foregroundStyle(.tertiary)
                    Text(match.opp).font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 2)
                    if !model.spoils(match.id, date: match.date, state: .post) {
                        Text(match.score).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, 12)
            }
            .padding(.vertical, 6)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .clipShape(.rect(cornerRadius: Theme.cardRadius))
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.bold)).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
