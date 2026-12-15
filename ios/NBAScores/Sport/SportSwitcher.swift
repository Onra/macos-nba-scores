import SwiftUI

/// The choice of the sport: held on the Scores tab, the sports rise above it; the finger slides to one
/// and lets go. Let go on the tab, they stay there to be tapped.
struct SportSwitcher: ViewModifier {
    @Environment(AppModel.self) private var model
    /// The Scores tab the sports rise from, in the window; nil while they are not shown.
    @State private var anchor: CGRect?
    /// The row under the finger.
    @State private var aimed: Row?
    /// The finger left the tab bar: letting go picks, or closes.
    @State private var sliding = false

    enum Row: Hashable {
        case sport(Sport)
        case edit
    }

    static let rowHeight: CGFloat = 54
    static let gap: CGFloat = 8
    static let width: CGFloat = 196

    /// From the tab upwards: the sports followed, then the way to follow others.
    private var rows: [Row] { model.sports.map(Row.sport) + [.edit] }

    func body(content: Content) -> some View {
        content
            .background { TabBarHold(changed: held) }
            .overlay {
                if let anchor {
                    GeometryReader { proxy in
                        let origin = proxy.frame(in: .global).origin
                        ZStack(alignment: .topLeading) {
                            Color.black.opacity(0.18)
                                .contentShape(.rect)
                                .onTapGesture { close() }
                            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                                let frame = frame(index, anchor: anchor, in: proxy.size.width)
                                SportBubble(row: row, current: row == .sport(model.sport), aimed: aimed == row) { pick(row) }
                                    .frame(width: frame.width, height: frame.height)
                                    .offset(x: frame.minX - origin.x, y: frame.minY - origin.y)
                                    .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                            }
                        }
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: anchor != nil) { _, shown in shown }
            .sensoryFeedback(.selection, trigger: aimed)
    }

    /// Where a row stands in the window: above the tab, the first one nearest to it.
    private func frame(_ index: Int, anchor: CGRect, in width: CGFloat) -> CGRect {
        let x = min(max(anchor.minX, 12), max(12, width - SportSwitcher.width - 12))
        let bottom = anchor.minY - 14 - CGFloat(index) * (SportSwitcher.rowHeight + SportSwitcher.gap)
        return CGRect(x: x, y: bottom - SportSwitcher.rowHeight, width: SportSwitcher.width, height: SportSwitcher.rowHeight)
    }

    /// The row a finger is on: the rows are told apart by their height alone, so that a thumb that drifts
    /// sideways still aims.
    private func row(at point: CGPoint, anchor: CGRect) -> Row? {
        for (index, row) in rows.enumerated() {
            let frame = frame(index, anchor: anchor, in: .infinity).insetBy(dx: 0, dy: -SportSwitcher.gap / 2)
            if point.y >= frame.minY, point.y < frame.maxY { return row }
        }
        return nil
    }

    private func held(_ phase: TabBarHold.Phase) {
        switch phase {
        case .began(_, let tab):
            sliding = false
            aimed = nil
            withAnimation(.spring(duration: 0.28, bounce: 0.3)) { anchor = tab }
        case .moved(let point):
            guard let anchor else { return }
            let row = row(at: point, anchor: anchor)
            if row != nil { sliding = true }
            if row != aimed { withAnimation(.snappy(duration: 0.15)) { aimed = row } }
        case .ended(let point):
            guard let anchor else { return }
            if let row = row(at: point, anchor: anchor) {
                pick(row)
            } else if sliding {
                // The finger went to the sports and came away: nothing is picked.
                close()
            }
            // Let go on the tab: the sports stay, to be tapped.
            aimed = nil
        case .cancelled:
            close()
        }
    }

    private func pick(_ row: Row) {
        switch row {
        case .sport(let sport): withAnimation(.snappy) { model.show(sport) }
        case .edit: model.pickingSports = true
        }
        close()
    }

    private func close() {
        withAnimation(.snappy(duration: 0.2)) {
            anchor = nil
            aimed = nil
        }
    }
}

/// A sport among those that rise from the Scores tab.
private struct SportBubble: View {
    let row: SportSwitcher.Row
    let current: Bool
    let aimed: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 10) {
                switch row {
                case .sport(let sport):
                    Image(systemName: sport.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(sport.tint.gradient, in: .circle)
                    Text(sport.name).font(.headline)
                    Spacer(minLength: 0)
                    if current { Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(.secondary) }
                case .edit:
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(.primary.opacity(0.08), in: .circle)
                    Text("Edit sports").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(aimed ? .regular.tint(tint.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)
        .scaleEffect(aimed ? 1.07 : 1, anchor: .leading)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private var tint: Color {
        if case .sport(let sport) = row { sport.tint } else { .gray }
    }
}

extension View {
    /// Lets the sport be changed from the Scores tab.
    func sportSwitcher() -> some View { modifier(SportSwitcher()) }
}
