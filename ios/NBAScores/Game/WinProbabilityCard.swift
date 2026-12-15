import Charts
import NBAKit
import SwiftUI

/// Each team's chance to win, play after play: the away team's half above the middle line, the home
/// team's below, each in its colour. A finger on the chart shows the clock, the score and the chances
/// at that moment.
struct WinProbabilityCard: View {
    let points: [WinPoint]
    /// Where each period after the first starts in `points`.
    let periodStarts: [Int]
    let away: Team
    let home: Team
    var live = false
    /// What a period is called under the chart, from 0: "Q1" for a quarter, "1" for an inning.
    var periodName: (Int) -> String = { $0 < 4 ? "Q\($0 + 1)" : $0 == 4 ? "OT" : "\($0 - 3)OT" }
    /// When a point is, in words: "Q3 7:42", "Top 5th".
    var when: (WinPoint) -> String = { $0.when }
    /// The colours of a team, by ESPN's id: each sport has its own teams.
    let colors: (String) -> TeamColors
    @Environment(\.colorScheme) private var scheme
    @State private var selected: Int?

    var body: some View {
        let awayColor = colors(away.id).accent(dark: scheme == .dark)
        let homeColor = colors(home.id).accent(dark: scheme == .dark)
        let index = selected.map { min(max($0, 0), points.count - 1) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Caption("Win probability")
                Spacer(minLength: 0)
                if let index {
                    let point = points[index]
                    Text(when(point)).foregroundStyle(.secondary)
                    Text("\(away.abbr) \(point.awayScore)–\(point.homeScore) \(home.abbr)")
                    chance(point.home, away: away.abbr, home: home.abbr)
                } else if live, let last = points.last {
                    chance(last.home, away: away.abbr, home: home.abbr)
                } else {
                    Text("Drag to explore").foregroundStyle(.tertiary)
                }
            }
            .font(.caption)
            .monospacedDigit()
            .lineLimit(1)
            .frame(height: 16)

            Chart {
                // The away team's chance, upwards: above the middle it leads, below the home team does.
                ForEach(points.indices, id: \.self) { i in
                    let value = 1 - points[i].home
                    AreaMark(x: .value("Play", i), yStart: .value("Even", 0.5), yEnd: .value("Chance", max(value, 0.5)),
                             series: .value("Team", "away"))
                        .foregroundStyle(awayColor.opacity(0.3))
                    AreaMark(x: .value("Play", i), yStart: .value("Even", 0.5), yEnd: .value("Chance", min(value, 0.5)),
                             series: .value("Team", "home"))
                        .foregroundStyle(homeColor.opacity(0.3))
                    LineMark(x: .value("Play", i), y: .value("Chance", value))
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
                RuleMark(y: .value("Even", 0.5)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 1))
                if let index {
                    RuleMark(x: .value("Play", index)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(x: .value("Play", index), y: .value("Chance", 1 - points[index].home))
                        .symbolSize(60)
                        .foregroundStyle(points[index].home >= 0.5 ? homeColor : awayColor)
                }
            }
            .chartYScale(domain: 0...1)
            .chartXScale(domain: 0...max(points.count - 1, 1))
            .chartYAxis {
                AxisMarks(position: .leading, values: [0.0, 1.0]) { value in
                    AxisValueLabel(anchor: value.index == 0 ? .bottomTrailing : .topTrailing) {
                        Text(value.index == 0 ? home.abbr : away.abbr).font(.caption2.weight(.semibold))
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: [0] + periodStarts) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    AxisValueLabel(anchor: .topLeading) {
                        Text(periodName(value.index)).font(.caption2)
                    }
                }
            }
            .chartXSelection(value: $selected)
            .chartLegend(.hidden)
            .frame(height: 120)
        }
        .card()
        // A tick each time the finger crosses into another period.
        .sensoryFeedback(.selection, trigger: index.map { points[$0].period })
    }

    /// The leading team and its chance, `DEN 64%`.
    private func chance(_ home: Double, away: String, home host: String) -> some View {
        Text("\(home >= 0.5 ? host : away) \(Int((max(home, 1 - home) * 100).rounded()))%").fontWeight(.bold)
    }

}
