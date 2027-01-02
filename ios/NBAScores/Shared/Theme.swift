import NBAKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// A team colour, as ESPN writes it: "c8102e".
struct RGB: Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init?(hex: String?) {
        guard let hex, hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        red = Double((value >> 16) & 0xff) / 255
        green = Double((value >> 8) & 0xff) / 255
        blue = Double(value & 0xff) / 255
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// How light the eye finds it, 0 to 1.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount)
    }
}

/// The colours of a team, and what they become where they have to be read.
struct TeamColors: Hashable {
    var primary: RGB
    var alternate: RGB?

    static let neutral = TeamColors(primary: RGB(red: 0.33, green: 0.35, blue: 0.4), alternate: nil)

    init(primary: RGB, alternate: RGB?) {
        self.primary = primary
        self.alternate = alternate
    }

    init?(_ team: TeamRef?) {
        guard let primary = RGB(hex: team?.color) else { return nil }
        self.primary = primary
        alternate = RGB(hex: team?.alternateColor)
    }

    /// The band at the top of a team's or a player's page: the team's colour, dark enough for white text.
    /// A team whose first colour is a yellow gets its second one, or the first one darkened.
    var band: Color {
        if primary.luminance <= 0.4 { return primary.color }
        if let alternate, alternate.luminance <= 0.4 { return alternate.color }
        return primary.mixed(with: RGB(red: 0, green: 0, blue: 0), 0.35).color
    }

    /// A line or a bar on the app's background: a navy would vanish in dark mode, a yellow in light mode.
    func accent(dark: Bool) -> Color { accentRGB(dark: dark).color }

    func accentRGB(dark: Bool) -> RGB {
        func readable(_ rgb: RGB) -> Bool { dark ? rgb.luminance > 0.09 : rgb.luminance < 0.6 }
        if readable(primary) { return primary }
        if let alternate, readable(alternate) { return alternate }
        let toward = dark ? RGB(red: 1, green: 1, blue: 1) : RGB(red: 0, green: 0, blue: 0)
        return primary.mixed(with: toward, 0.45)
    }
}

enum Theme {
    #if os(iOS)
    static let page = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)
    #elseif os(tvOS)
    // An Apple TV has no grouped greys of its own: the iPhone's.
    static let page = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.07, alpha: 1) : UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1) })
    static let card = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.15, alpha: 1) : .white })
    #else
    // The iPhone's grouped greys: a Mac's window and its controls are too close for a card to show.
    static let page = Color(nsColor: NSColor { $0.userInterfaceStyle == .dark ? NSColor(white: 0.11, alpha: 1) : NSColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1) })
    static let card = Color(nsColor: NSColor { $0.userInterfaceStyle == .dark ? NSColor(white: 0.17, alpha: 1) : .white })
    #endif
    /// The white of a page that is read: an article.
    #if os(tvOS)
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .black : .white })
    #else
    static let paper = Color(.systemBackground)
    #endif
    static let cardRadius: CGFloat = 20
    static let margin: CGFloat = 16
    static let live = Color.red
}

extension View {
    /// A card of the app: a rounded block on the page's background.
    func card(padding: CGFloat = 14) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
    }
}

extension View {
    /// A sheet on a Mac is as small as what it holds: this gives it the room of a page.
    func sheetRoom() -> some View {
        #if os(macOS)
        frame(minWidth: 400, minHeight: 480)
        #else
        self
        #endif
    }
}

/// A small title in capitals, above a section or a column.
struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .kerning(0.6)
            .foregroundStyle(.secondary)
    }
}

/// The title of a section of a page, above its card.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.title3.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// Loading, or the source out of reach, with a way to ask again.
struct LoadingView: View {
    var failed = false
    var retry: (() async -> Void)?

    var body: some View {
        if failed {
            ContentUnavailableView {
                Label("Couldn't reach ESPN", systemImage: "wifi.slash")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                if let retry {
                    Button("Try again") { Task { await retry() } }.buttonStyle(.pill)
                }
            }
        } else {
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, minHeight: 240)
        }
    }
}
