import NBAKit
import SwiftUI

/// The players of the league ranked on a figure: the figures side by side on top, the best 25 under them.
struct LeadersView: View {
    /// The season, by the year it ends.
    let season: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        let stat = model.leaderStat
        let key = LeaderKey(stat: stat, season: season)
        VStack(spacing: 14) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(LeaderStat.allCases, id: \.self) { option in
                            Button {
                                withAnimation(.snappy) { model.leaderStat = option }
                            } label: {
                                Text(option.title)
                                    .font(.footnote.weight(option == stat ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(option == stat ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.card), in: .capsule)
                                    .foregroundStyle(option == stat ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            }
                            .buttonStyle(.plain)
                            .id(option)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(stat, anchor: .center) }
            }
            Group {
                if let leaders = model.leaders[key] {
                    VStack(spacing: 8) {
                        Rows(leaders) { LeaderRow(leader: $0, unit: stat.unit, route: .player($0.athlete)) }
                            .modifier(InsetCard())
                        Text("Players who have played enough to be ranked, by ESPN's count.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                } else {
                    LoadingView(failed: model.failedLeaders.contains(key)) {
                        await model.fetchLeaders(stat, season: season, force: true)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .sensoryFeedback(.selection, trigger: stat)
        .task(id: key) { await model.fetchLeaders(stat, season: season) }
    }
}

/// One player of a ranking: his rank, who he is, and the figure. He opens his card.
struct LeaderRow: View {
    let leader: Leader
    /// What stands under the figure: "PPG", "YDS".
    let unit: String
    /// The player's card, in his sport.
    let route: Route
    @Environment(\.pane) private var pane

    var body: some View {
        PaneLink(value: route) {
            HStack(spacing: 10) {
                Text("\(leader.rank)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(leader.rank <= 3 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 20, alignment: .trailing)
                Headshot(url: leader.headshot, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(leader.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    HStack(spacing: 4) {
                        Logo(url: leader.logo, size: 14)
                        Text([leader.team, leader.pos, leader.games.isEmpty ? "" : "\(leader.games) GP"].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(leader.value).font(.title3.weight(.bold)).monospacedDigit()
                    Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 7)
            .contentShape(.rect)
            // In the first of two panes, the player the second one shows is marked.
            .listRowMark(pane?.selected == route)
        }
        .buttonStyle(.plain)
    }
}
