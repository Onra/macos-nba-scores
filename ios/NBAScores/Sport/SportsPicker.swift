import SwiftUI

/// Which sports the app follows: the first thing it asks, then a page of the settings, where a sport is
/// followed or not as soon as it is tapped.
struct SportsPicker: View {
    /// The app's first screen: nothing is followed yet, and it can't be left without a sport.
    var first = false
    @Environment(AppModel.self) private var model
    @State private var picked: Set<Sport> = []

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 8) {
                        if first {
                            Text("Welcome").font(.largeTitle.weight(.bold))
                        }
                        Text("Which sports do you follow? Pick one or more: each has its own scores, standings and search.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    VStack(spacing: 12) {
                        ForEach(Sport.allCases) { sport in
                            SportCard(sport: sport, on: picked.contains(sport)) {
                                withAnimation(.snappy(duration: 0.2)) {
                                    if !picked.contains(sport) {
                                        picked.insert(sport)
                                    } else if first || picked.count > 1 {
                                        // In the settings one sport at least stays followed.
                                        picked.remove(sport)
                                    }
                                }
                                if !first { model.follow(picked) }
                            }
                        }
                    }
                    if picked.count > 1 {
                        Label("The round button at the top of each tab takes you from one sport to another.", systemImage: "hand.tap")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, first ? 56 : 12)
                .padding(.bottom, 24)
            }
            if first {
                Button {
                    model.follow(picked)
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(picked.isEmpty)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            }
        }
        .navigationTitle(first ? "" : "Sports")
        .navigationBarTitleDisplayMode(.inline)
        .background(Theme.page)
        .sensoryFeedback(.selection, trigger: picked)
        .onAppear { picked = Set(model.sports) }
        .interactiveDismissDisabled(first)
    }
}

/// A sport to follow or not: its symbol in its colour, its name, and a mark when it is picked.
private struct SportCard: View {
    let sport: Sport
    let on: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 14) {
                Image(systemName: sport.symbol)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(sport.ready ? AnyShapeStyle(sport.tint.gradient) : AnyShapeStyle(Color.gray.opacity(0.5)),
                                in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(sport.name).font(.title3.weight(.bold))
                    Text(sport.game).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if sport.ready {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(on ? AnyShapeStyle(sport.tint) : AnyShapeStyle(.tertiary))
                        .contentTransition(.symbolEffect(.replace))
                } else {
                    Text("Soon")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.primary.opacity(0.07), in: .capsule)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .strokeBorder(sport.tint, lineWidth: on ? 2 : 0)
            }
            .opacity(sport.ready ? 1 : 0.6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!sport.ready)
        .accessibilityLabel("\(sport.name), \(sport.game)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
