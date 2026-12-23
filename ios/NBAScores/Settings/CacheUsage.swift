import NBAKit
import SwiftUI

/// A part of what the app keeps on disk: what a sport has fetched, or the images.
struct CacheShare: Identifiable {
    /// The sport it is of; none for the images, which all the sports share.
    let sport: Sport?
    let bytes: Int
    /// What it is in the cache's folder.
    var entries: [String] = []

    var id: String { sport?.rawValue ?? "images" }
    var name: String { sport?.name ?? "Images" }
    var symbol: String { sport?.symbol ?? "photo.fill" }
    var color: Color { sport?.tint ?? .gray }
}

/// What the app keeps on disk, and how to get rid of it. All of it is fetched again when it is needed.
enum CacheUsage {
    /// The folder of each league in the cache. The NBA, which was there first, has all the rest.
    private static let folders: [String: Sport] = [
        "nfl": .nfl, "mlb": .mlb, "nhl": .nhl, "wnba": .wnba, "uefa.champions": .ucl,
        "college-football": .cfb, "mens-college-basketball": .cbb,
    ]

    /// The parts that weigh something, in the order of the sports, the images last.
    static func measure() async -> [CacheShare] {
        await Task.detached {
            var entries: [Sport: [String]] = [:]
            var bytes: [Sport: Int] = [:]
            for (entry, size) in DiskCache().sizes() {
                let sport = folders[entry] ?? .nba
                entries[sport, default: []].append(entry)
                bytes[sport, default: 0] += size
            }
            var shares = Sport.allCases.map { CacheShare(sport: $0, bytes: bytes[$0] ?? 0, entries: entries[$0] ?? []) }
            // Logos and headshots, as the system's cache of what was downloaded keeps them.
            shares.append(CacheShare(sport: nil, bytes: URLCache.shared.currentDiskUsage))
            return shares.filter { $0.bytes > 0 }
        }.value
    }

    /// Clears one part, or all of them.
    static func clear(_ share: CacheShare? = nil) async {
        await Task.detached {
            if share?.sport == nil { URLCache.shared.removeAllCachedResponses() }
            if let share {
                if !share.entries.isEmpty { DiskCache().remove(share.entries) }
            } else {
                DiskCache().remove()
            }
        }.value
    }

    /// "1.2 MB"
    static func text(_ bytes: Int) -> String {
        bytes == 0 ? "Empty" : Int64(bytes).formatted(.byteCount(style: .file))
    }
}
