import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The choice of the sport, at the top of each tab: a round button with the symbol of the sport on
/// screen. A tap opens the sports followed and the settings, and picking a sport turns the whole app to
/// it, on the tab it is on. Two taps go straight to the next sport followed.
struct SportMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sportRail) private var rail

    #if os(macOS)
    /// On a Mac, a menu as any other: the sports followed, then the settings.
    var body: some View {
        Menu {
            Picker("Sport", selection: Binding(get: { model.sport }, set: { model.show($0) })) {
                ForEach(model.sports, id: \.self) { Label($0.name, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Settings…", systemImage: "gearshape") { model.showingSettings = true }
        } label: {
            Image(systemName: model.sport.symbol).foregroundStyle(.tint)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help("Sport: \(model.sport.name)")
        .accessibilityIdentifier("sport-menu")
    }
    #elseif os(tvOS)
    /// An Apple TV has its side bar for the sports, in screens of its own (TV/).
    var body: some View { EmptyView() }
    #else
    @ViewBuilder var body: some View {
        // Beside a rail of the sports, the button has nothing left to say.
        if !rail { button }
    }

    private var button: some View {
        // The button draws; the taps are read above it, where one can be told from two.
        Button {} label: {
            Image(systemName: model.sport.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 26, height: 26)
                .contentTransition(.symbolEffect(.replace))
                .overlay {
                    SportTaps(sports: model.sports, sport: model.sport,
                              show: { model.show($0) }, settings: { model.showingSettings = true })
                        .frame(width: 44, height: 44)
                }
        }
        .sensoryFeedback(.selection, trigger: model.sport)
    }
    #endif
}

#if os(iOS)
/// What reads the taps on the sport's button. SwiftUI's menu opens as soon as it is touched, before a
/// second tap can come: this one waits to know whether the tap is alone, then opens the system's menu itself.
private struct SportTaps: UIViewRepresentable {
    let sports: [Sport]
    let sport: Sport
    let show: (Sport) -> Void
    let settings: () -> Void

    func makeUIView(context: Context) -> TapView { TapView() }

    func updateUIView(_ view: TapView, context: Context) {
        view.onward = { [sports, sport, show] in
            guard sports.count > 1, let index = sports.firstIndex(of: sport) else { return }
            show(sports[(index + 1) % sports.count])
        }
        let picks = sports.map { other in
            UIAction(title: other.name, image: UIImage(systemName: other.symbol), state: other == sport ? .on : .off) { [show] _ in show(other) }
        }
        let settings = UIAction(title: "Settings", image: UIImage(systemName: "gearshape")) { [settings] _ in settings() }
        view.button.menu = UIMenu(children: [UIMenu(options: .displayInline, children: picks), settings])
        view.accessibilityLabel = "Sport: \(sport.name)"
    }

    final class TapView: UIView {
        /// Invisible: it is there for its menu, which rises from where it is.
        let button = UIButton(type: .custom)
        var onward: () -> Void = {}

        override init(frame: CGRect) {
            super.init(frame: frame)
            button.showsMenuAsPrimaryAction = true
            button.frame = bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(button)
            let one = UITapGestureRecognizer(target: self, action: #selector(open))
            let two = UITapGestureRecognizer(target: self, action: #selector(turn))
            two.numberOfTapsRequired = 2
            one.require(toFail: two)
            addGestureRecognizer(one)
            addGestureRecognizer(two)
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityIdentifier = "sport-menu"
            accessibilityHint = "Opens the sports. Double tap twice for the next sport."
            accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Next sport") { [weak self] _ in self?.onward(); return true }]
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        /// The taps are this view's: the button under it would open its menu at the first touch.
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            self.point(inside: point, with: event) ? self : nil
        }

        override func accessibilityActivate() -> Bool { open(); return true }

        @objc private func open() { button.performPrimaryAction() }
        @objc private func turn() { onward() }
    }
}
#endif
