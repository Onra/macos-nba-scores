import SwiftUI

/// On a screen wide enough for two panes (the open iPhone Duo), what the first pane says to the second:
/// which page it shows, and how to show another.
struct PaneSelection {
    var selected: Route?
    var open: (Route) -> Void
}

extension EnvironmentValues {
    /// Set in the first of two panes; nil on a phone, and in the pane that shows the page.
    @Entry var pane: PaneSelection? = nil
}

/// A link to a page. On a phone it pushes the page; in the first of two panes it shows it in the second.
struct PaneLink<Label: View>: View {
    let value: Route
    @ViewBuilder var label: Label
    @Environment(\.pane) private var pane

    var body: some View {
        if let pane {
            Button { pane.open(value) } label: { label }
        } else {
            NavigationLink(value: value) { label }
        }
    }
}

/// A tab: one stack of pages on a phone. On a screen wide enough, two panes side by side, each as wide
/// as a phone: the tab's own page in the first, and in the second the page picked there with what it
/// leads to. The panes meet in the middle, where the iPhone Duo folds.
///
/// Both layouts read the same stack of pages, so that folding or opening the device keeps the place.
struct TabPanes<Root: View>: View {
    @Binding var stack: [Route]
    let twoPanes: Bool
    /// The page the second pane shows until one is picked.
    var suggestion: Route?
    /// What the second pane says when it has nothing to show.
    var prompt = ("Nothing picked", "hand.tap")
    @ViewBuilder var root: Root

    var body: some View {
        if twoPanes {
            let shown = stack.first ?? suggestion
            GeometryReader { proxy in
                // The panes meet where the device folds: in the middle of the screen, not of what is left
                // of it beside the rail where the open iPhone Duo keeps its clock and its tab bar.
                let insets = proxy.safeAreaInsets
                let fold = (proxy.size.width + insets.leading + insets.trailing) / 2 - insets.leading
                HStack(spacing: 0) {
                    NavigationStack {
                        root.environment(\.pane, PaneSelection(selected: shown) { stack = [$0] })
                            // The rail is at the far side of the other pane: this one is whole.
                            .ignoresSafeArea(.container, edges: .trailing)
                    }
                    .frame(width: max(fold, 320))
                    Rectangle().fill(.separator).frame(width: 1).ignoresSafeArea()
                    NavigationStack(path: detail(shown)) {
                        Group {
                            if let shown {
                                RouteView(route: shown).id(shown)
                            } else {
                                ContentUnavailableView(prompt.0, systemImage: prompt.1)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Theme.page)
                            }
                        }
                        .routes()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            NavigationStack(path: $stack) { root.routes() }
        }
    }

    /// The pages pushed in the second pane: the stack without its first page, which is the pane's own.
    /// Pushing from a page that was only suggested picks it.
    private func detail(_ shown: Route?) -> Binding<[Route]> {
        Binding {
            Array(stack.dropFirst())
        } set: { pushed in
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "probe") { Probe.write("second pane sets \(pushed.count) pushed pages") }
            #endif
            guard let first = stack.first ?? shown else { return }
            stack = [first] + pushed
        }
    }
}

extension View {
    /// Marks a row of a card as the one the second pane shows.
    func listRowMark(_ marked: Bool) -> some View {
        background {
            if marked {
                RoundedRectangle(cornerRadius: 12).fill(.tint.opacity(0.12)).padding(.horizontal, -8).padding(.vertical, 2)
            }
        }
    }
}
