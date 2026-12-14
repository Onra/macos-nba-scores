import NBAKit
import SwiftUI

/// The voting of an award in a season, with the line of whoever's page opened it marked.
struct AwardView: View {
    let key: AwardKey
    @Environment(AppModel.self) private var model
    /// The season picked in the menu, once one is.
    @State private var picked: Int?

    private var season: Int { picked ?? key.season }

    var body: some View {
        let shown = AwardKey(kind: key.kind, season: season)
        ScrollView {
            if let page = model.awards[shown] {
                if page.rows.isEmpty {
                    ContentUnavailableView("No voting this season", systemImage: "medal").padding(.top, 40)
                } else {
                    VStack(spacing: 18) {
                        let groups = page.rows.reduce(into: [String]()) { if $0.last != $1.group { $0.append($1.group) } }
                        ForEach(groups, id: \.self) { group in
                            VStack(spacing: 10) {
                                if key.kind.grouped { SectionTitle(group.isEmpty ? "Votes" : group) }
                                table(page.rows.filter { $0.group == group })
                            }
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 24)
                }
            } else {
                LoadingView(failed: model.failedAwards.contains(shown)) { await model.fetchAward(shown) }
            }
        }
        .background(Theme.page)
        .navigationTitle(key.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { seasonMenu }
        }
        .task(id: shown) { await model.fetchAward(shown) }
    }

    /// Every season the award has been voted.
    private var seasonMenu: some View {
        Menu {
            Picker("Season", selection: Binding(get: { season }, set: { picked = $0 })) {
                ForEach(Array(stride(from: max(Awards.lastSeason(), key.season), through: key.kind.firstSeason, by: -1)), id: \.self) { year in
                    Text(Season.label(year)).tag(year)
                }
            }
        } label: {
            Text(Season.label(season)).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }

    private func table(_ votes: [Vote]) -> some View {
        let grouped = key.kind.grouped
        let columns = grouped ? ["PTS", "SHARE"] : ["1ST", "PTS", "SHARE"]
        let widths: [CGFloat] = grouped ? [50, 64] : [42, 50, 64]
        let rows: [StatRow<Vote>] = [.header(grouped ? "Player" : "Voting")] + votes.map { vote in
            let me = isMe(vote)
            return StatRow(id: vote.id, item: vote,
                           cells: (grouped ? [vote.points, vote.shareText] : [vote.first, vote.points, vote.shareText])
                               .map { StatCell($0, bold: me) },
                           route: !vote.coach.isEmpty ? .coach(vote.coach) : !vote.athlete.isEmpty ? .player(vote.athlete) : nil)
        }
        return GeometryReader { geometry in
            StatTable(columns: columns, widths: widths, leadWidth: max(geometry.size.width - widths.reduce(0, +) - 14, 150),
                      rowHeight: 46, rows: rows) { vote in
                let me = isMe(vote)
                HStack(spacing: 8) {
                    Text(grouped ? vote.pos : vote.rank)
                        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 22, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(vote.name).font(.subheadline.weight(me ? .bold : .medium))
                            .foregroundStyle(me ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                            .minimumScaleFactor(0.85)
                        Text(vote.team).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(height: 30 + CGFloat(votes.count) * 46)
        .padding(.vertical, 6)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }

    private func isMe(_ vote: Vote) -> Bool {
        !key.me.isEmpty && (vote.athlete == key.me || vote.coach == key.me)
    }
}
