import SwiftUI

/// Tables one under another on a phone, and in two columns where the window is wide enough for two of
/// them side by side (an iPad): the first half of the tables down the left, the second half down the
/// right, so that two conferences stand face to face. What is marked `fullRow()` (a legend, a message)
/// takes the whole width, and a column alone is not stretched past what a table needs.
struct Columns: Layout {
    /// What a table needs to be read without sliding it.
    var minWidth: CGFloat
    var spacing: CGFloat = 18
    /// The most a column alone takes.
    var maxWidth: CGFloat = 920

    private struct FullRow: LayoutValueKey {
        static let defaultValue = false
    }

    fileprivate static func mark<V: View>(_ view: V) -> some View { view.layoutValue(key: FullRow.self, value: true) }

    private struct Placement {
        var index: Int
        var origin: CGPoint
        var width: CGFloat
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (placements: [Placement], height: CGFloat) {
        var placements: [Placement] = []
        var y: CGFloat = 0
        var block: [Int] = []
        let single = min(width, maxWidth)
        let inset = (width - single) / 2

        func height(_ index: Int, _ width: CGFloat) -> CGFloat {
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        func flush() {
            guard !block.isEmpty else { return }
            let two = block.count > 1 && width >= 2 * minWidth + spacing
            if two {
                let column = (width - spacing) / 2
                let half = (block.count + 1) / 2
                var bottoms: [CGFloat] = [y, y]
                for (position, index) in block.enumerated() {
                    let side = position < half ? 0 : 1
                    placements.append(Placement(index: index, origin: CGPoint(x: CGFloat(side) * (column + spacing), y: bottoms[side]), width: column))
                    bottoms[side] += height(index, column) + spacing
                }
                y = max(bottoms[0], bottoms[1])
            } else {
                for index in block {
                    placements.append(Placement(index: index, origin: CGPoint(x: inset, y: y), width: single))
                    y += height(index, single) + spacing
                }
            }
            block = []
        }
        for index in subviews.indices {
            if subviews[index][FullRow.self] {
                flush()
                placements.append(Placement(index: index, origin: CGPoint(x: inset, y: y), width: single))
                y += height(index, single) + spacing
            } else {
                block.append(index)
            }
        }
        flush()
        return (placements, max(y - spacing, 0))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minWidth
        return CGSize(width: width, height: arrange(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for placement in arrange(subviews, width: bounds.width).placements {
            subviews[placement.index].place(at: CGPoint(x: bounds.minX + placement.origin.x, y: bounds.minY + placement.origin.y),
                                            anchor: .topLeading, proposal: ProposedViewSize(width: placement.width, height: nil))
        }
    }
}

extension View {
    /// In `Columns`, what takes the whole width: a legend, a message.
    func fullRow() -> some View { Columns.mark(self) }
}
