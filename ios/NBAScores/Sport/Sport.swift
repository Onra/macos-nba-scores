import SwiftUI

/// A league the app follows. Each one is an app of its own inside this one: its scores, its standings,
/// its search, and the pages they lead to.
enum Sport: String, CaseIterable, Identifiable, Codable {
    case nba, nfl, mlb, nhl

    var id: String { rawValue }

    /// "NBA"
    var name: String { rawValue.uppercased() }

    /// What is played there.
    var game: String {
        switch self {
        case .nba: "Basketball"
        case .nfl: "Football"
        case .nhl: "Hockey"
        case .mlb: "Baseball"
        }
    }

    /// The symbol of the sport: on the Scores tab, and wherever a sport is picked.
    var symbol: String {
        switch self {
        case .nba: "basketball.fill"
        case .nfl: "american.football.fill"
        case .nhl: "hockey.puck.fill"
        case .mlb: "baseball.fill"
        }
    }

    /// Whether the app has the sport yet. The others are announced where the sports are picked.
    var ready: Bool { true }

    /// The colour of what can be tapped while the sport is on screen: the orange of a basketball, the
    /// blue of the NFL's shield, lighter in dark mode where a navy would not be read.
    var tint: Color {
        switch self {
        case .nba: Color("AccentColor")
        case .nfl: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.36, green: 0.62, blue: 1, alpha: 1) : UIColor(red: 0.05, green: 0.32, blue: 0.75, alpha: 1) })
        // A violet, apart from the three others: hockey's own colours are black and silver.
        case .nhl: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.66, green: 0.58, blue: 1, alpha: 1) : UIColor(red: 0.38, green: 0.30, blue: 0.84, alpha: 1) })
        // The green of the grass: baseball's red and navy are the NFL's blue and the red of what is live.
        case .mlb: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.30, green: 0.78, blue: 0.48, alpha: 1) : UIColor(red: 0.10, green: 0.50, blue: 0.28, alpha: 1) })
        }
    }

    /// The sports that can be followed today, in the order they are offered.
    static let offered = allCases.filter(\.ready)
}
