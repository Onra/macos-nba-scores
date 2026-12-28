#if DEBUG
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Says what the app is given to draw in, for a device that is not yet known: launched with `-probe YES`,
/// it writes the window, the safe area, the size classes and the hinge each time one of them changes, in
/// tmp/probe.txt of the app's container.
struct Probe: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.verticalSizeClass) private var vertical

    func body(content: Content) -> some View {
        if UserDefaults.standard.bool(forKey: "probe") {
            content
                #if os(iOS)
                .background { HingeProbe().allowsHitTesting(false) }
                #endif
                .onGeometryChange(for: String.self) { proxy in
                    let insets = proxy.safeAreaInsets
                    return "size \(Int(proxy.size.width))x\(Int(proxy.size.height)) safe top \(Int(insets.top)) leading \(Int(insets.leading)) bottom \(Int(insets.bottom)) trailing \(Int(insets.trailing))"
                } action: { line in
                    Probe.write("\(line) classes h=\(String(describing: horizontal)) v=\(String(describing: vertical))")
                }
        } else {
            content
        }
    }
}

extension Probe {
    @MainActor static func write(_ line: String) {
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("probe.txt")
        let text = ((try? String(contentsOf: file, encoding: .utf8)) ?? "") + line + "\n"
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }
}

#if os(iOS)
private struct HingeProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { _, update in
                if let hinge = update.hinge {
                    Probe.write("hinge status \(hinge.status.rawValue) angle \(hinge.angle)")
                } else {
                    Probe.write("hinge none")
                }
            })
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
#endif
#endif
