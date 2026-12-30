import NBAKit
import SwiftUI

/// A player's card: who he is, his season against his career, where he stands for the awards, his salary
/// and what his contracts add up to, his titles and awards,
/// and his career season by season.
struct PlayerView: View {
    let id: String
    @Environment(AppModel.self) private var model

    static let widths: [CGFloat] = [36, 52, 52, 50, 50, 48, 48, 46, 56, 56, 56]

    var body: some View {
        let card = model.players[id]
        ScrollView {
            if let card {
                VStack(spacing: 18) {
                    header(card)
                    if !card.injury.isEmpty { injury(card) }
                    highlights(card)
                    facts(card)
                    season(card)
                    salary(card)
                    honors(card)
                    career(card)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            } else {
                LoadingView(failed: model.failedPlayers.contains(id)) { await model.fetchPlayer(id, force: true) }
            }
        }
        .background(Theme.page)
        // The band names him.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let card {
                ToolbarItem(placement: .topBarTrailing) { CompareButton(sport: .nba, id: id, name: card.name) }
                ToolbarItem(placement: .topBarTrailing) {
                    FavoriteButton(item: SearchResult(kind: .player, target: id, name: card.name,
                                                      subtitle: card.teamText, image: card.headshot))
                }
            }
        }
        .refreshable { await model.fetchPlayer(id, force: true) }
        .task(id: id) { await model.fetchPlayer(id) }
    }

    // MARK: Header

    private func header(_ card: PlayerCard) -> some View {
        Band(colors: model.colors(team: card.teamID)) {
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.name)
                        .font(.title2.weight(.bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text([card.jersey, card.position].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline.weight(.medium))
                        .opacity(0.85)
                    team(card)
                }
                .padding(.leading, 18)
                .padding(.vertical, 18)
                Spacer(minLength: 4)
                RemoteImage(card.headshot)
                    .frame(width: 150, height: 110)
                    .padding(.top, 12)
            }
        }
    }

    /// The team opens its page; a retired player or a free agent has none to open.
    @ViewBuilder private func team(_ card: PlayerCard) -> some View {
        let active = !card.retired && card.status != "Free Agent" && !card.teamID.isEmpty
        let label = HStack(spacing: 6) {
            if active { Logo(url: model.teams[card.teamID]?.logo, size: 20, dark: true) }
            Text(active ? model.teams[card.teamID]?.shortName ?? card.teamText : card.teamText)
                .font(.subheadline.weight(.semibold)).lineLimit(1)
            if active { Image(systemName: "chevron.right").font(.caption2.weight(.bold)).opacity(0.7) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.18), in: .capsule)
        .padding(.top, 4)
        if active {
            PaneLink(value: Route.team(card.teamID, 0)) { label }.buttonStyle(.plain)
        } else if !card.teamText.isEmpty {
            label
        }
    }

    /// ESPN's estimate of his return, beside the injury.
    private func injury(_ card: PlayerCard) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "cross.case.fill").foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.injury).font(.subheadline.weight(.semibold))
                if let back = card.injuryReturn {
                    Text(back.hasPrefix("Out") ? back : "Expected back \(back) (estimate)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.red.opacity(0.1), in: .rect(cornerRadius: Theme.cardRadius))
    }

    // MARK: Sections

    /// The four figures that say the most, large: this season's, or the career's for a retired player.
    @ViewBuilder private func highlights(_ card: PlayerCard) -> some View {
        let season = card.seasonLines.first
        let stats = season?.stats ?? card.careerTotal
        let trends = season == nil ? [:] : card.seasonTrends
        if let stats, !(stats["PTS"] ?? "").isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Caption(season == nil ? "Career averages" : "\(card.seasonTitle) · \(season?.label ?? "")")
                HStack(spacing: 0) {
                    ForEach(["PTS", "REB", "AST", "FG%"], id: \.self) { key in
                        VStack(spacing: 3) {
                            HStack(spacing: 3) {
                                Text(stats[key] ?? "–").font(.title2.weight(.bold)).monospacedDigit()
                                if let trend = trends[key] { TrendArrow(trend: trend, up: trend > 0, size: 8) }
                            }
                            Text(key).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .card()
        }
    }

    private func facts(_ card: PlayerCard) -> some View {
        let age = [card.age.map(String.init) ?? "", card.dob.isEmpty ? "" : "(\(card.dob))"].filter { !$0.isEmpty }.joined(separator: " ")
        let facts: [(String, String)] = [
            ("Age", age), ("Height", Format.height(card.height)), ("Weight", Format.weight(card.weight)),
            ("Born", card.birthplace), ("Draft", card.draft), ("College", card.college), ("NBA", card.experience),
        ].filter { !$0.1.isEmpty }
        return VStack(spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                // The college opens its page: where it is, and its NBA players.
                if fact.0 == "College" {
                    LinkRow(label: fact.0, value: fact.1, route: .college(CollegeKey(id: card.collegeID ?? "", name: card.college)))
                } else {
                    FactRow(label: fact.0, value: fact.1)
                }
                if index < facts.count - 1 { Divider() }
            }
        }
        .modifier(InsetCard())
    }

    @ViewBuilder private func season(_ card: PlayerCard) -> some View {
        let lines = card.seasonLines
        if !lines.isEmpty {
            let trends = card.seasonTrends
            let rows: [StatRow<StatLine>] = [.header(card.seasonTitle)] + lines.enumerated().map { index, line in
                StatRow(id: "\(index)", item: line, cells: cells(line.stats, trends: index == 0 ? trends : [:], bold: index == 0))
            }
            table(rows) { line in Text(line.label).font(.subheadline) }
        }
    }

    @ViewBuilder private func salary(_ card: PlayerCard) -> some View {
        let rows = card.salaryRows
        if !rows.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Salary")
                if let earnings = card.earnings() { EarningsCard(earnings: earnings) }
                Rows(rows) { salary in
                    HStack(spacing: 8) {
                        Text(salary.season).monospacedDigit()
                        Text(salary.team).font(.caption).foregroundStyle(.secondary)
                        Text(salary.note).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(salary.amount).monospacedDigit()
                    }
                    .font(.subheadline.weight(salary.current ? .bold : .regular))
                    .padding(.vertical, 9)
                }
                .modifier(InsetCard())
            }
        }
    }

    /// Where he stands for this season's awards, then what he has won: a title opens the bracket of its
    /// season, an award its voting, when there is one.
    @ViewBuilder private func honors(_ card: PlayerCard) -> some View {
        if !card.titles.isEmpty || !card.awards.isEmpty || card.eligibility != nil {
            let honors = card.titles.map { Honor(award: $0, title: true) } + card.awards.map { Honor(award: $0, title: false) }
            VStack(spacing: 10) {
                SectionTitle(card.titles.isEmpty ? "Awards" : "Titles and awards")
                if let eligibility = card.eligibility { EligibilityCard(eligibility: eligibility) }
                if !honors.isEmpty {
                    Rows(honors) { honor in
                        HonorRow(label: honor.award.label, seasons: honor.award.seasons, title: honor.title) { season in
                            route(honor, season: season)
                        }
                    }
                    .modifier(InsetCard())
                }
            }
        }
    }

    private func route(_ honor: Honor, season: String) -> Route? {
        let year = Season.endYear(season)
        if honor.title {
            let table: Table = honor.award.name.contains("Cup") ? .cup : .playoffs
            return year >= table.firstSeason ? .bracket(TableKey(table: table, season: year)) : nil
        }
        guard let kind = AwardKind(awardName: honor.award.name), year >= kind.firstSeason else { return nil }
        return .award(AwardKey(kind: kind, season: year, me: id))
    }

    @ViewBuilder private func career(_ card: PlayerCard) -> some View {
        if !card.career.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("Career by season")
                table(careerRows(card)) { line in
                    HStack(spacing: 6) {
                        Text(line.label).font(.subheadline).monospacedDigit()
                        Text(line.team).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// Each season opens the team's page for that season; the career closes the table.
    private func careerRows(_ card: PlayerCard) -> [StatRow<StatLine>] {
        var rows: [StatRow<StatLine>] = [.header("Season")] + card.career.enumerated().map { index, line in
            StatRow(id: "\(index):\(line.id)", item: line, cells: cells(line.stats),
                    route: line.teamID.isEmpty ? nil : .team(line.teamID, Season.endYear(line.label)))
        }
        if let total = card.careerTotal {
            rows.append(StatRow(id: "total", item: StatLine(label: "Career", stats: total), cells: cells(total), total: true))
        }
        return rows
    }

    private func table(_ rows: [StatRow<StatLine>], @ViewBuilder lead: @escaping (StatLine) -> some View) -> some View {
        StatTable(columns: PlayerCard.columns, widths: PlayerView.widths, leadWidth: 136, rows: rows, lead: lead)
            .padding(.vertical, 6)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }

    private func cells(_ stats: [String: String], trends: [String: Int] = [:], bold: Bool = false) -> [StatCell] {
        PlayerCard.columns.map { key in
            // Up or down says where the figure went: for turnovers, down is the good way.
            StatCell(stats[key] ?? "", bold: bold || key == "PTS", trend: trends[key],
                     up: trends[key].map { ($0 > 0) == (key != "TO") } ?? true)
        }
    }
}

private struct Honor: Identifiable {
    let award: Award
    let title: Bool
    var id: String { "\(title):\(award.name)" }
}

/// Green when the figure beats what it is compared with, red when it does not.
struct TrendArrow: View {
    let trend: Int
    let up: Bool
    var size: CGFloat = 6

    var body: some View {
        Image(systemName: up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
            .font(.system(size: size))
            .foregroundStyle(trend > 0 ? .green : .red)
    }
}

/// A card whose rows run edge to edge but for their side margins.
struct InsetCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }
}
