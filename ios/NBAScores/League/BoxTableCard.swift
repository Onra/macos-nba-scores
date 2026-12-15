import LeagueKit
import NBAKit
import SwiftUI

/// One table of a team's box score: the names stay on the left, the figures scroll sideways.
struct BoxTableCard: View {
    let title: String
    let table: BoxTable
    /// A player who came in for another stands under him, set in: baseball's batters.
    var inset = false
    /// The player's card, in his league.
    let route: (String) -> Route

    var body: some View {
        StatTable(columns: table.labels, widths: widths, leadWidth: 150, rows: rows) { line in
            HStack(spacing: 5) {
                Text(line.name).font(.subheadline.weight(line.starter ? .medium : .regular))
                    .padding(.leading, inset && !line.starter ? 10 : 0)
                Text(line.pos).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 8)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }

    /// Each column as wide as its longest figure.
    private var widths: [CGFloat] {
        table.labels.indices.map { i in
            let longest = ([table.labels[i]] + table.lines.map { i < $0.values.count ? $0.values[i] : "" }
                + [i < table.totals.count ? table.totals[i] : ""]).map(\.count).max() ?? 0
            return max(34, CGFloat(longest) * 8.5 + 12)
        }
    }

    private var rows: [StatRow<BoxLine>] {
        var rows: [StatRow<BoxLine>] = [.header(title)]
        rows += table.lines.map { line in
            StatRow(id: line.id, item: line, cells: line.values.map { StatCell($0) },
                    route: line.athlete.isEmpty ? nil : route(line.athlete))
        }
        if table.lines.count > 1, table.totals.contains(where: { !$0.isEmpty }) {
            rows.append(StatRow(id: "total", item: BoxLine(name: "Team"), cells: table.totals.map { StatCell($0) }, total: true))
        }
        return rows
    }
}
