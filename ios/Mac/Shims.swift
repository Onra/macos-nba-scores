import AppKit
import SwiftUI

// The screens are the iPhone app's, written for UIKit's names. What follows gives the Mac those names,
// so that the screens need not say which of the two they run on.

typealias UIImage = NSImage
typealias UIColor = NSColor

extension NSImage {
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: .zero)
    }
}

extension Image {
    init(uiImage: NSImage) {
        self.init(nsImage: uiImage)
    }
}

/// What a dynamic colour is asked for: light or dark.
struct ColorTraits {
    enum Style { case light, dark }
    var userInterfaceStyle: Style
}

extension NSColor {
    /// A colour that follows light and dark mode, as UIKit makes one.
    convenience init(_ provider: @escaping @Sendable (ColorTraits) -> NSColor) {
        self.init(name: nil) { appearance in
            provider(ColorTraits(userInterfaceStyle: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light))
        }
    }
}

/// Opens a link in the browser, or in the app that takes it.
@MainActor
final class UIApplication {
    static let shared = UIApplication()

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    @discardableResult
    func open(_ url: URL) async -> Bool {
        NSWorkspace.shared.open(url)
    }
}

/// How a page's title is shown: a Mac's window has one way.
enum TitleDisplayMode {
    case automatic, inline, large
}

extension View {
    func navigationBarTitleDisplayMode(_ mode: TitleDisplayMode) -> some View { self }
}

extension ToolbarItemPlacement {
    static var topBarTrailing: ToolbarItemPlacement { .primaryAction }
    static var topBarLeading: ToolbarItemPlacement { .navigation }
}

extension ToolbarPlacement {
    static var navigationBar: ToolbarPlacement { .windowToolbar }
}

/// Where a search field stands under an iPhone's title.
enum SearchDrawerMode {
    case automatic, always
}

extension SearchFieldPlacement {
    static func navigationBarDrawer(displayMode: SearchDrawerMode) -> SearchFieldPlacement { .toolbar }
}

extension NSColor {
    static var systemBackground: NSColor { .textBackgroundColor }
}
