import LeagueKit
import NBAKit
import SoccerKit
import SwiftUI

/// A football player: who he is, and his season in the Champions League, in figures then match by match.
struct TVSoccerPlayerPage: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(SoccerModel.self) private var ucl

    /// What ESPN's short names of the figures stand for.
    static let names = ["G": "Goals", "A": "Assists", "SHOT": "Shots", "SOG": "On target", "FC": "Fouls", "FA": "Fouled",
                        "OFF": "Offsides", "YC": "Yellow cards", "RC": "Red cards", "SV": "Saves", "GA": "Goals against"]

    var body: some View {
        Group {
            if let card = ucl.cards[id] {
                TVPage {
                    header(card)
                    season(card)
                    facts(card)
                }
            } else {
                TVLoading(failed: ucl.failedCards.contains(id)) { await ucl.fetchCard(id, force: true) }
            }
        }
        .task(id: id) { await ucl.fetchCard(id) }
    }

    private func header(_ card: SoccerPlayer) -> some View {
        let portrait = card.headshot ?? ucl.portraits[id]
        let item = SearchResult(kind: .player, target: id, name: card.name, subtitle: card.team.name, image: portrait)
        return TVHero(colors: [TVSoccer.colors(card.team, ucl).band]) {
            HStack(alignment: .bottom, spacing: 50) {
                picture(card)
                VStack(alignment: .leading, spacing: 14) {
                    Text(card.name).font(.title.weight(.bold)).lineLimit(2).minimumScaleFactor(0.7)
                    Text([card.position, card.jersey.isEmpty ? "" : "#\(card.jersey)", card.country].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.headline).foregroundStyle(.secondary)
                    HStack(spacing: 20) {
                        if !card.team.id.isEmpty {
                            NavigationLink(value: Route.ucl(.team(card.team.id))) {
                                HStack(spacing: 12) {
                                    Logo(url: card.team.logo, size: 40, dark: true)
                                    Text(card.team.name)
                                }
                            }
                        }
                        if model.sport == .ucl { TVFavoriteButton(item: item) }
                        TVCompareButton(sport: .ucl, id: id, name: card.name)
                    }
                    .padding(.top, 10)
                }
                Spacer(minLength: 0)
            }
        }
        .focusSection()
        // ESPN has a portrait of few footballers: FotMob's is looked for when it has none.
        .task(id: id) {
            if card.headshot == nil { await ucl.fetchPortrait(id, name: card.name, club: card.team.name) }
        }
    }

    /// ESPN's portrait, else FotMob's; until one is found, the number on his shirt stands for him.
    @ViewBuilder private func picture(_ card: SoccerPlayer) -> some View {
        if let espn = card.headshot {
            RemoteImage(espn).frame(width: 380, height: 280)
        } else if let found = ucl.portraits[id] {
            Headshot(url: found, size: 260)
        } else {
            Text(card.jersey.isEmpty ? "–" : card.jersey)
                .font(.largeTitle.weight(.heavy))
                .fontDesign(.rounded)
                .monospacedDigit()
                .frame(width: 260, height: 260)
                .background(.white.opacity(0.16), in: .circle)
        }
    }

    /// The season in a few figures, then every match, the latest first: a line opens its match.
    @ViewBuilder private func season(_ card: SoccerPlayer) -> some View {
        let title = "Champions League \(SoccerModel.label(card.season))"
        if card.matches.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                TVHeading(title)
                TVSoccerNote(text: "No match in the Champions League this season", symbol: "calendar")
            }
        } else {
            let shown = Array(zip(card.labels, card.totals).prefix(6))
            VStack(alignment: .leading, spacing: 16) {
                TVHeading(title)
                TVFigures(items: [("Matches", "\(card.matches.count)", 0)] + shown.map { (TVSoccerPlayerPage.names[$0.0] ?? $0.0, $0.1, 0) })
                    .tvMargins()
            }
            TVTable(title: "Matches", lead: "Match", columns: ["", "Score"] + card.labels,
                    lines: card.matches.map { match in
                        let hidden = model.spoils(match.id, date: match.date, state: .post)
                        return TVLine(id: match.id, mark: .logo(match.oppLogo), title: "\(match.atHome ? "vs" : "@") \(match.opp)",
                                      subtitle: TVSoccer.day(match.date),
                                      values: [hidden ? "" : match.result, hidden ? "–" : match.score] + match.values.map { $0 == "0" ? "–" : $0 },
                                      strong: [0], route: .ucl(.match(match.id)))
                    },
                    foot: card.matches.count > 1
                        ? TVLine(id: "total", title: "Season", values: ["", ""] + card.totals, strong: Set(0..<card.totals.count + 2)) : nil,
                    columnWidth: TVTable.fit(card.labels.count + 2))
                .tvMargins()
        }
    }

    @ViewBuilder private func facts(_ card: SoccerPlayer) -> some View {
        let lines: [(label: String, value: String)] = [
            ("Nationality", card.country), ("Age", card.age.map(String.init) ?? ""),
            ("Height", card.height), ("Weight", card.weight), ("Born in", card.birthplace),
        ].filter { !$0.1.isEmpty }
        if !lines.isEmpty {
            TVFacts(items: lines, columns: min(lines.count, 5)).tvMargins()
        }
    }
}
