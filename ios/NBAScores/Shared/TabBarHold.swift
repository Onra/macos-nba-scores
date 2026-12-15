import SwiftUI
import UIKit

/// A finger held on the tab bar, and where it goes from there: what opens the choice of the sport.
///
/// SwiftUI gives no hold on a tab, so the window is given one more gesture, which follows the touches
/// that land on the system's own bar and lives beside the bar's own (a press that slides from tab to tab).
struct TabBarHold: UIViewRepresentable {
    enum Phase: Equatable {
        /// The hold began, on the tab at this place in the window.
        case began(CGPoint, tab: CGRect)
        case moved(CGPoint)
        case ended(CGPoint)
        case cancelled
    }

    /// The name of the tab the hold is for, as the bar reads it out.
    var tab = "Scores"
    var changed: (Phase) -> Void

    func makeUIView(context: Context) -> Finder {
        let view = Finder()
        view.isUserInteractionEnabled = false
        view.tab = tab
        view.changed = changed
        return view
    }

    func updateUIView(_ view: Finder, context: Context) {
        view.tab = tab
        view.changed = changed
    }

    final class Finder: UIView, UIGestureRecognizerDelegate {
        var changed: (Phase) -> Void = { _ in }
        var tab = ""
        /// The gesture lives on the window: the system builds its bar again when the window changes
        /// (the iPhone Duo opened, folded, turned), and a gesture on a bar would be lost with it.
        private weak var held: UILongPressGestureRecognizer?
        /// A hold that began on the tab is being followed.
        private var tracking = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let held { held.view?.removeGestureRecognizer(held) }
            guard let window else { return }
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(holding))
            hold.minimumPressDuration = 0.35
            hold.cancelsTouchesInView = false
            hold.delegate = self
            window.addGestureRecognizer(hold)
            held = hold
        }

        private static func tabBar(in view: UIView) -> UITabBar? {
            if let bar = view as? UITabBar { return bar }
            for child in view.subviews {
                if let bar = tabBar(in: child) { return bar }
            }
            return nil
        }

        /// The frame in the window of the tab named `name`, when the point is on it. The system draws its
        /// tabs more than once (the selected one over the others, and a small one for when the bar is
        /// folded away), in a row at the bottom of a phone and in a column at the side of the folded
        /// iPhone Duo, where they are not even inside the bar: any drawing of the tab counts, and they
        /// are told by their name.
        private static func tab(named name: String, in window: UIView, under point: CGPoint) -> CGRect? {
            var frames: [CGRect] = []
            func collect(_ view: UIView) {
                if view.accessibilityLabel == name, view.window != nil, view is UIControl || String(describing: type(of: view)).contains("TabButton") {
                    frames.append(view.convert(view.bounds, to: nil))
                }
                view.subviews.forEach(collect)
            }
            collect(window)
            return frames.first { $0.insetBy(dx: -6, dy: -6).contains(point) }
        }

        /// Only a touch on the bar is worth following: the rest of the screen is none of this gesture's.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let window, let bar = Finder.tabBar(in: window) else { return false }
            return bar.convert(bar.bounds, to: nil).contains(touch.location(in: nil))
        }

        @objc private func holding(_ hold: UILongPressGestureRecognizer) {
            let point = hold.location(in: nil)
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "probe") { Probe.write("hold state \(hold.state.rawValue) at \(point)") }
            #endif
            switch hold.state {
            case .began:
                // Only this tab opens the choice: a hold on another one is the bar's own business.
                guard let window, let tab = Finder.tab(named: tab, in: window, under: point) else { return }
                tracking = true
                changed(.began(point, tab: tab))
            case .changed: if tracking { changed(.moved(point)) }
            case .ended:
                if tracking { changed(.ended(point)) }
                tracking = false
            default:
                if tracking { changed(.cancelled) }
                tracking = false
            }
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
