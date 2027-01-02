import NBAKit
import NFLKit
import SwiftUI

/// What the football pages of the Apple TV app write the same way.
enum TVNFL {
    /// ESPN's photo of a player of the NFL or of a college.
    static func headshot(_ athlete: String, sport: Sport) -> URL? {
        guard !athlete.isEmpty else { return nil }
        let league = sport == .cfb ? "college-football" : "nfl"
        return URL(string: "https://a.espncdn.com/i/headshots/\(league)/players/full/\(athlete).png")
    }

    /// "1st", "2nd", "11th"
    static func ordinal(_ number: Int) -> String {
        let suffix = (11...13).contains(number % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th"
        return "\(number)\(suffix)"
    }

    /// "+45", "-12"
    static func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }

    /// A temperature ESPN gives in Fahrenheit, in the unit of the user.
    static func temperature(_ degrees: Int) -> String {
        Measurement(value: Double(degrees), unit: UnitTemperature.fahrenheit)
            .formatted(.measurement(width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    /// "27–24"
    static func score(_ game: Game) -> String {
        guard let away = game.away.score, let home = game.home.score else { return "" }
        return "\(away)–\(home)"
    }
}

/// A few words where a table would stand: "No drives yet". The remote stops on it as on any block.
struct TVNFLNote: View {
    let text: String
    var symbol = ""

    var body: some View {
        TVBlock {
            HStack(spacing: 16) {
                if !symbol.isEmpty { Image(systemName: symbol).foregroundStyle(.secondary) }
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Lines to read under a title: how teams qualify, what a mark means.
struct TVNFLRules: View {
    let title: String
    let lines: [String]

    var body: some View {
        TVBlock {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(lines, id: \.self) { line in
                    Text(line).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Results kept from who has not seen them, in the page's own words, and the way to them.
struct TVNFLCover: View {
    let title: String
    let button: String
    let reveal: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "eye.slash").font(.title2).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Button(button, action: reveal)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .focusSection()
    }
}

/// The players of the league ranked on a figure, which is picked above them.
struct TVNFLLeaders: View {
    /// The season, by the year it starts.
    let season: Int
    @Environment(NFLModel.self) private var nfl

    var body: some View {
        let stat = nfl.leaderStat
        let key = NFLLeaderKey(stat: stat, season: season)
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(NFLLeaderStat.allCases, id: \.self) { option in
                        Button(option.title) { nfl.leaderStat = option }
                            .tint(option == stat ? Color.accentColor : nil)
                            .fontWeight(option == stat ? .bold : .regular)
                    }
                }
                .padding(.horizontal, TVLayout.side)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
            .focusSection()
            if let leaders = nfl.leaders[key] {
                if leaders.isEmpty {
                    TVNFLNote(text: "No one is ranked yet").tvMargins()
                } else {
                    TVTable(title: stat.title, lead: "Player", columns: ["GP", stat.unit], lines: leaders.map(line), columnWidth: 160)
                        .tvMargins()
                }
            } else {
                TVLoading(failed: nfl.failedLeaders.contains(key)) { await nfl.fetchLeaders(stat, season: season, force: true) }
            }
        }
        .task(id: key) { await nfl.fetchLeaders(stat, season: season) }
    }

    private func line(_ leader: Leader) -> TVLine {
        TVLine(id: leader.id, rank: "\(leader.rank)", mark: .headshot(leader.headshot), title: leader.name,
               subtitle: [leader.team, leader.pos].filter { !$0.isEmpty }.joined(separator: " · "),
               values: [leader.games, leader.value], strong: [1],
               route: leader.athlete.isEmpty ? nil : nfl.route(.player(leader.athlete)))
    }
}
