import SwiftUI

/// Under the tree of a league's playoffs, in small: how a team gets there, and how the rounds are played.
struct PlayoffRules: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Caption("How teams qualify")
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.margin + 4)
        .padding(.top, 6)
    }
}

extension PlayoffRules {
    /// `season`: the year the season ends. The play-in dates from 2020-21.
    static func nba(season: Int) -> PlayoffRules {
        PlayoffRules(lines: season >= 2021 ? [
            "16 teams, 8 from each conference, seeded by record.",
            "The top 6 of each conference qualify directly.",
            "The 7th to the 10th play the play-in for the last two places: the winner of 7 against 8 is the 7th seed; the loser hosts the winner of 9 against 10 for the 8th.",
            "Every series is the best of seven. The better record has home court.",
        ] : [
            "16 teams: the 8 best records of each conference, seeded by record.",
            "Every series is the best of seven. The better record has home court.",
        ])
    }

    /// `season`: the year the season starts. Seven teams a conference since 2020, six before.
    static func nfl(season: Int) -> PlayoffRules {
        PlayoffRules(lines: season >= 2020 ? [
            "14 teams, 7 from each conference.",
            "The 4 division winners are seeded 1 to 4 by record; the 3 best other records are the wild cards, seeded 5 to 7.",
            "The 1st seed skips the wild card round.",
            "Teams are seeded again after each round: the best seed left hosts the worst.",
            "Every round is a single game, at the better seed's; the Super Bowl is played on neutral ground.",
        ] : [
            "12 teams, 6 from each conference.",
            "The 4 division winners are seeded 1 to 4 by record; the 2 best other records are the wild cards, seeded 5 and 6.",
            "The first 2 seeds skip the wild card round.",
            "Teams are seeded again after each round: the best seed left hosts the worst.",
            "Every round is a single game, at the better seed's; the Super Bowl is played on neutral ground.",
        ])
    }

    static let mlb = PlayoffRules(lines: [
        "12 teams, 6 from each league.",
        "The 3 division winners are seeded 1 to 3 by record; the 3 best other records are the wild cards, seeded 4 to 6.",
        "The first 2 seeds skip the wild card series: 3 hosts 6 and 4 hosts 5.",
        "No team is seeded again: 1 meets the winner of 4 and 5, 2 the winner of 3 and 6.",
        "Wild card series: best of three, all at the better seed's. Division series: best of five. Championship series and World Series: best of seven.",
    ])

    static let nhl = PlayoffRules(lines: [
        "16 teams, 8 from each conference.",
        "The top 3 of each division qualify, then the 2 best other records of the conference as wild cards.",
        "Each division winner meets a wild card: the winner with the better record takes the second wild card. The 2nd of a division meets its 3rd.",
        "The first two rounds stay inside each division's half of the tree.",
        "Every series is the best of seven. Ties in points are broken by regulation wins.",
    ])
}
