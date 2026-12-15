import SwiftUI

/// The sports followed, side by side above the tabs: the one on screen is filled with its colour, a tap
/// on another turns the whole app to it. It is there on every page, under the thumb.
struct SportBar: View {
    @Environment(AppModel.self) private var model
    /// Beside the tabs once the bar is folded away by a scroll, where there is room for less.
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        let inline = placement == .inline
        HStack(spacing: 4) {
            ForEach(model.sports) { sport in
                let on = sport == model.sport
                Button {
                    withAnimation(.snappy(duration: 0.25)) { model.show(sport) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: sport.symbol).font(.system(size: 14, weight: .semibold))
                        Text(sport.name).font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(on ? AnyShapeStyle(sport.tint.gradient) : AnyShapeStyle(.clear), in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sport.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if !inline {
                Button { model.pickingSports = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 40)
                        .frame(maxHeight: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit sports")
            }
        }
        .padding(4)
        .sensoryFeedback(.selection, trigger: model.sport)
    }
}
