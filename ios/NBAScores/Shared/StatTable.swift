import NBAKit
import SwiftUI

/// One figure of a table.
struct StatCell: Hashable {
    var text: String
    var bold = false
    /// 1 when the figure beats what it is compared with, -1 when it does not.
    var trend: Int?
    /// Whether the arrow points up: for turnovers, down is the good way.
    var up = true

    init(_ text: String, bold: Bool = false, trend: Int? = nil, up: Bool = true) {
        self.text = text
        self.bold = bold
        self.trend = trend
        self.up = up
    }
}

/// One line of a table: a title over the columns, or what stands on the left and its figures.
struct StatRow<Item>: Identifiable {
    let id: String
    /// A title line, which repeats the names of the columns.
    var header: String?
    var item: Item?
    var cells: [StatCell] = []
    /// Where a tap goes.
    var route: Route?
    /// A total: in bold, under a rule.
    var total = false
    /// A line under the row, such as the play-in cut of the standings.
    var cut: Color?

    static func header(_ title: String) -> StatRow {
        StatRow(id: "header:\(title)", header: title)
    }
}

/// A table too wide for the screen: what names each row stays on the left, the figures scroll sideways.
struct StatTable<Item, Lead: View>: View {
    let columns: [String]
    let widths: [CGFloat]
    var leadWidth: CGFloat = 132
    var rowHeight: CGFloat = 38
    let rows: [StatRow<Item>]
    @ViewBuilder let lead: (Item) -> Lead

    private let headerHeight: CGFloat = 30
    /// The room the table is given.
    @State private var available: CGFloat = 0

    /// Where there is more room than the table needs (an iPad), what each column and the names on the
    /// left gain: the figures spread instead of leaving the right of the card empty.
    private var gain: (lead: CGFloat, column: CGFloat) {
        let natural = leadWidth + widths.reduce(0, +) + 14
        let extra = available - natural
        guard extra > 1, !columns.isEmpty else { return (0, 0) }
        // A quarter for the names, up to a point; the rest shared by the columns.
        let lead = min(extra * 0.25, 200)
        return (lead, (extra - lead) / CGFloat(columns.count))
    }

    var body: some View {
        let gain = gain
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    link(row) { leading(row) }
                }
            }
            .frame(width: leadWidth + gain.lead)
            ScrollView(.horizontal) {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        link(row) { figures(row, gain: gain.column) }
                    }
                }
                .padding(.trailing, 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
    }

    @ViewBuilder private func link(_ row: StatRow<Item>, @ViewBuilder content: () -> some View) -> some View {
        if let route = row.route {
            PaneLink(value: route) { content().contentShape(.rect) }.buttonStyle(.plain)
        } else {
            content()
        }
    }

    private func leading(_ row: StatRow<Item>) -> some View {
        Group {
            if let header = row.header {
                Caption(header)
            } else if let item = row.item {
                lead(item)
            }
        }
        .lineLimit(1)
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(RowFrame(row: row, height: row.header == nil ? rowHeight : headerHeight))
    }

    private func figures(_ row: StatRow<Item>, gain: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(columns.indices, id: \.self) { i in
                Group {
                    if row.header != nil {
                        Caption(columns[i])
                    } else if i < row.cells.count {
                        figure(row.cells[i], total: row.total)
                    }
                }
                .frame(width: widths[i] + gain, alignment: .trailing)
            }
        }
        .modifier(RowFrame(row: row, height: row.header == nil ? rowHeight : headerHeight))
    }

    private func figure(_ cell: StatCell, total: Bool) -> some View {
        HStack(spacing: 2) {
            if let trend = cell.trend {
                // Up or down says where the figure went; the colour says whether that is good.
                Image(systemName: cell.up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.system(size: 6))
                    .foregroundStyle(trend > 0 ? .green : .red)
            }
            Text(cell.text)
                .font(.subheadline.weight(cell.bold || total ? .semibold : .regular))
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

/// The height of a row and the rule under it, the same on both sides of the table.
private struct RowFrame<Item>: ViewModifier {
    let row: StatRow<Item>
    let height: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(height: height)
            .overlay(alignment: .top) {
                if row.total { Rectangle().fill(.separator).frame(height: 1) }
            }
            .overlay(alignment: .bottom) {
                if let cut = row.cut {
                    Rectangle().fill(cut).frame(height: 1.5)
                } else if row.header != nil {
                    Rectangle().fill(.separator.opacity(0.6)).frame(height: 0.5)
                }
            }
    }
}
