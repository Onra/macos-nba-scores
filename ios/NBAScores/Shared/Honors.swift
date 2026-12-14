import NBAKit
import SwiftUI

/// A line of a card that opens a page: a label on the left, what it is on the right, and a chevron.
struct LinkRow: View {
    let label: String
    let value: String
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(value).monospacedDigit().multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .padding(.vertical, 9)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A title or an award and the seasons it was won. A season that has something to show (the bracket of a
/// title, the voting of an award) is a button.
struct HonorRow: View {
    let label: String
    let seasons: [String]
    var title = false
    let route: (String) -> Route?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: title ? "trophy.fill" : "medal.fill")
                .font(.footnote)
                .foregroundStyle(title ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.subheadline.weight(.medium))
                Flow(spacing: 6, lineSpacing: 6) {
                    ForEach(seasons, id: \.self) { season in
                        if let route = route(season) {
                            NavigationLink(value: route) {
                                Text(season)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.tint.opacity(0.14), in: .capsule)
                                    .foregroundStyle(.tint)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(season).padding(.vertical, 4).foregroundStyle(.secondary)
                        }
                    }
                }
                .font(.caption.weight(.medium))
                .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }
}

/// Lays its views out in lines, wrapping to a new line when the width runs out.
struct Flow: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(subviews, width: proposal.width ?? .infinity)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: min(width, proposal.width ?? width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func lines(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var lines = [Line()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let empty = lines[lines.count - 1].indices.isEmpty
            if !empty, lines[lines.count - 1].width + spacing + size.width > width { lines.append(Line()) }
            let added = lines[lines.count - 1].indices.isEmpty ? size.width : size.width + spacing
            lines[lines.count - 1].indices.append(index)
            lines[lines.count - 1].width += added
            lines[lines.count - 1].height = max(lines[lines.count - 1].height, size.height)
        }
        return lines
    }
}
