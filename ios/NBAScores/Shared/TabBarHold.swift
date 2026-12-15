import SwiftUI
import UIKit

/// A finger held on the tab bar, and where it goes from there: what opens the choice of the sport.
///
/// SwiftUI gives no hold on a tab, so the system's own bar is found in the window and given one more
/// gesture, which lives beside the bar's own (a press that slides from tab to tab).
struct TabBarHold: UIViewRepresentable {
    enum Phase: Equatable {
        /// The hold began, on the tab at this place in the window.
        case began(CGPoint, tab: CGRect)
        case moved(CGPoint)
        case ended(CGPoint)
        case cancelled
    }

    var changed: (Phase) -> Void

    func makeUIView(context: Context) -> Finder {
        let view = Finder()
        view.isUserInteractionEnabled = false
        view.changed = changed
        return view
    }

    func updateUIView(_ view: Finder, context: Context) {
        view.changed = changed
    }

    final class Finder: UIView, UIGestureRecognizerDelegate {
        var changed: (Phase) -> Void = { _ in }
        private weak var bar: UITabBar?
        /// A hold that began on the first tab is being followed.
        private var tracking = false
        private var tries = 0

        override func didMoveToWindow() {
            super.didMoveToWindow()
            tries = 0
            attach()
        }

        /// The bar is built after this view: it is looked for until it is there.
        private func attach() {
            guard bar == nil, let window else { return }
            if let found = Finder.tabBar(in: window) {
                let hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
                hold.minimumPressDuration = 0.35
                hold.delegate = self
                found.addGestureRecognizer(hold)
                bar = found
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "probe") {
                    Probe.write("tab bar found: \(type(of: found)) \(found.frame) gestures \(found.gestureRecognizers?.count ?? 0)")
                    Probe.write(Finder.tree(found, depth: 0))
                }
                #endif
            } else if tries < 20 {
                tries += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.attach() }
            }
        }

        private static func tabBar(in view: UIView) -> UITabBar? {
            if let bar = view as? UITabBar { return bar }
            for child in view.subviews {
                if let bar = tabBar(in: child) { return bar }
            }
            return nil
        }

        /// The frame in the window of the bar's first tab, when the point is on it. The bar draws its
        /// tabs more than once (the selected one over the others, and a small one for when the bar is
        /// folded away): any drawing of the first tab counts, and they are told by their name.
        private static func firstTab(in bar: UITabBar, under point: CGPoint) -> CGRect? {
            var buttons: [UIView] = []
            func collect(_ view: UIView) {
                if String(describing: type(of: view)).contains("TabButton"), view.window != nil { buttons.append(view) }
                view.subviews.forEach(collect)
            }
            collect(bar)
            let frames = buttons.map { (name: $0.accessibilityLabel ?? "", frame: $0.convert($0.bounds, to: nil)) }
            guard let first = frames.min(by: { $0.frame.minX < $1.frame.minX }) else {
                // A bar built otherwise: its leading third stands for the first tab.
                let frame = bar.convert(bar.bounds, to: nil)
                let third = CGRect(x: frame.minX, y: frame.minY, width: frame.width / 3, height: frame.height)
                return third.contains(point) ? third : nil
            }
            return frames.first { $0.name == first.name && $0.frame.insetBy(dx: -6, dy: -10).contains(point) }?.frame
        }

        #if DEBUG
        private static func tree(_ view: UIView, depth: Int) -> String {
            guard depth < 6 else { return "" }
            let line = String(repeating: "  ", count: depth) + "\(type(of: view)) \(view.frame) label \(view.accessibilityLabel ?? "-")\n"
            return line + view.subviews.map { tree($0, depth: depth + 1) }.joined()
        }
        #endif

        @objc private func held(_ hold: UILongPressGestureRecognizer) {
            let point = hold.location(in: nil)
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "probe") { Probe.write("hold state \(hold.state.rawValue) at \(point)") }
            #endif
            switch hold.state {
            case .began:
                // Only the first tab opens the choice: a hold on another one is the bar's own business.
                guard let bar, let tab = Finder.firstTab(in: bar, under: point) else { return }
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
