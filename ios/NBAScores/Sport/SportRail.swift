import SwiftUI

/// The sports followed, down the side of an iPad's window: one tap goes from a sport to another, on the
/// tab the app is on. Under each symbol, the number of its games that are live, when the app knows it.
/// The settings are at the foot.
struct SportRail: View {
    @Environment(AppModel.self) private var model

    static let width: CGFloat = 84

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(model.sports.enumerated()), id: \.element) { index, sport in
                        entry(sport, index: index)
                    }
                }
                .padding(.top, 14)
            }
            .scrollIndicators(.hidden)
            Button { model.showingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 56, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.flat)
            .accessibilityLabel("Settings")
            .padding(.bottom, 10)
        }
        .frame(width: SportRail.width)
        .background(Theme.card.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: model.sport)
    }

    private func entry(_ sport: Sport, index: Int) -> some View {
        let selected = sport == model.sport
        let live = model.liveCount(sport)
        return Button { model.show(sport) } label: {
            VStack(spacing: 4) {
                Image(systemName: sport.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? AnyShapeStyle(sport.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 56, height: 40)
                    .background(selected ? AnyShapeStyle(sport.tint.opacity(0.16)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 13))
                    .overlay(alignment: .topTrailing) {
                        if live > 0 {
                            Text("\(live)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 17, minHeight: 17)
                                .background(Theme.live, in: .capsule)
                                .offset(x: 3, y: -4)
                        }
                    }
                Text(sport.short)
                    .font(.caption2.weight(selected ? .bold : .medium))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: SportRail.width - 8)
            .contentShape(.rect)
        }
        .buttonStyle(.flat)
        #if !os(tvOS)
        // ⌘1 to ⌘9, with a keyboard.
        .keyboardShortcut(KeyEquivalent(Character("\(min(index + 1, 9))")), modifiers: .command)
        #endif
        .accessibilityLabel(live > 0 ? "\(sport.name), \(live) live" : sport.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension AppModel {
    /// The games of a sport that are live, as far as its scores were asked for.
    func liveCount(_ sport: Sport) -> Int {
        switch sport {
        case .nba: liveCount
        case .nfl: nfl.liveCount
        case .cfb: cfb.liveCount
        case .cbb: cbb.liveCount
        case .wnba: wnba.liveCount
        case .ucl: ucl.liveCount
        case .mlb: mlb.liveCount
        case .nhl: nhl.liveCount
        }
    }
}
