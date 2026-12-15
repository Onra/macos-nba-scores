import SwiftUI

/// The choice of the sport, at the top of each tab: a round button with the symbol of the sport on
/// screen, which opens the sports followed. Picking one turns the whole app to it, on the tab it is on.
struct SportMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Picker("Sport", selection: Binding(get: { model.sport }, set: { model.show($0) })) {
                ForEach(model.sports) { sport in
                    Label(sport.name, systemImage: sport.symbol).tag(sport)
                }
            }
            Divider()
            Button { model.pickingSports = true } label: {
                Label(model.sports.count > 1 ? "Edit sports" : "Follow other sports", systemImage: "slider.horizontal.3")
            }
        } label: {
            Image(systemName: model.sport.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 26, height: 26)
                .contentTransition(.symbolEffect(.replace))
        }
        .sensoryFeedback(.selection, trigger: model.sport)
        .accessibilityLabel("Sport: \(model.sport.name)")
    }
}
