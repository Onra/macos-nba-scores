import Foundation

/// A game that a French channel shows live.
public struct Airing: Codable, Hashable, Sendable {
    /// "beIN 1"
    public var channel = ""
    /// When the programme starts: at the start of the game, or a little before or after it.
    public var start = Date.distantPast
    /// "NBA"
    public var league = ""
    /// The two teams, as the guide names them: "Charlotte Hornets / Portland Trail Blazers".
    public var event = ""

    public init(channel: String = "", start: Date = .distantPast, league: String = "", event: String = "") {
        self.channel = channel
        self.start = start
        self.league = league
        self.event = event
    }
}

/// Which French channel shows a game live. ESPN only knows the American networks, so this comes from
/// the programme guide of SFR's boxes: one file a day for every channel, which names the two teams of
/// a game and says whether it is shown live. The guide reaches about five days ahead, and has the
/// channels of television only: what a streaming service alone shows (Prime Video, the leagues' own
/// passes) is not in it.
public enum FrenchTV {
    public enum League: String, CaseIterable, Sendable {
        case nba = "NBA", nfl = "NFL", mlb = "MLB", nhl = "NHL"
    }

    /// The French channels that show sport, by their number in the guide, under the name the app gives
    /// them. The guide also has foreign channels (RTL shows the NFL in German), which are left out.
    static let channels: [String: String] = [
        "1290": "beIN 1", "1304": "beIN 2", "1335": "beIN 3",
        "1336": "beIN MAX 4", "1337": "beIN MAX 5", "1338": "beIN MAX 6", "1339": "beIN MAX 7",
        "1340": "beIN MAX 8", "1341": "beIN MAX 9", "1342": "beIN MAX 10",
        "1401": "L'Équipe", "192": "TF1", "4": "France 2", "80": "France 3", "78": "France 4",
        "118": "M6", "119": "W9", "195": "TMC", "34": "Canal+", "35": "Canal+ Sport",
        "3504": "Canal+ Sport 360", "2665": "RMC Sport 1", "2666": "RMC Sport 2", "2837": "Sport en France",
    ]

    /// How long before the start of a game its programme can start, and how long after it.
    static let early: TimeInterval = 90 * 60
    static let late: TimeInterval = 45 * 60

    /// The guide of a day: "20261220".
    public static func guideURL(day: String) -> URL {
        URL(string: "https://static-cdn.tv.sfr.net/data/epg/gen8/guide_web_\(day).json")!
    }

    /// The days of the guide where the programme of a game that starts at `date` can be. A file has the
    /// programmes that start on its day by the clock of Greenwich; Paris's day is asked for too, should
    /// the guide ever cut its days there.
    public static func days(for date: Date) -> [String] {
        let utc = TimeZone(identifier: "UTC")!
        let paris = TimeZone(identifier: "Europe/Paris") ?? utc
        var days: [String] = []
        for day in [key(date.addingTimeInterval(-late), in: utc), key(date, in: utc), key(date, in: paris)]
        where !days.contains(day) {
            days.append(day)
        }
        return days
    }

    static func key(_ date: Date, in zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Whether the guide can have a game: one that is not over, and no more than a week away.
    public static func covers(_ game: Game, now: Date = Date()) -> Bool {
        game.state != .post && game.timeValid
            && game.date > now.addingTimeInterval(-12 * 3600) && game.date < now.addingTimeInterval(7 * 86400)
    }

    /// The games of the four leagues that a day of the guide shows live on a French channel, in the
    /// order they start. Reruns are left out, and so is what names no two teams (the NFL's RedZone).
    public static func airings(_ guide: JSON) -> [Airing] {
        var found: [Airing] = []
        for (id, channel) in channels {
            for programme in guide["epg"][id].array {
                let event = programme["eventName"].text
                guard programme["isLive"].bool != false, event.contains(" / "),
                      let start = programme["startDate"].double else { continue }
                let named = words(programme["championShipName"].text + " " + programme["title"].text)
                guard let league = League.allCases.first(where: { named.contains(" \($0.rawValue.lowercased()) ") }) else { continue }
                found.append(Airing(channel: channel, start: Date(timeIntervalSince1970: start / 1000),
                                    league: league.rawValue, event: event))
            }
        }
        return found.sorted { ($0.start, $0.channel) < ($1.start, $1.channel) }
    }

    /// The channels that show a game live, the first to start first; none when no channel does.
    public static func channels(for game: Game, league: League, in airings: [Airing]) -> [String] {
        var channels: [String] = []
        for airing in airings where airing.league == league.rawValue {
            let gap = airing.start.timeIntervalSince(game.date)
            guard gap >= -early, gap <= late, names(airing.event, game), !channels.contains(airing.channel) else { continue }
            channels.append(airing.channel)
        }
        return channels
    }

    /// Whether what the guide calls a game names the two teams of this one. The guide writes a team as
    /// it pleases ("LA Lakers", "Montréal Canadiens", "Minnesota Viking"): a team is known by its
    /// nickname, or else by its city when the other one is known by its nickname.
    static func names(_ event: String, _ game: Game) -> Bool {
        let event = words(event)
        let nicknames = [game.away.team, game.home.team].map { has(event, $0.nick) || has(event, $0.name) }
        let cities = [game.away.team, game.home.team].map { team in
            team.fullName.hasSuffix(team.nick) && has(event, String(team.fullName.dropLast(team.nick.count)))
        }
        return (nicknames[0] || cities[0]) && (nicknames[1] || cities[1]) && (nicknames[0] || nicknames[1])
    }

    private static func has(_ text: String, _ name: String) -> Bool {
        let name = words(name)
        return name.count > 2 && text.contains(name)
    }

    /// A text in lowercase and without accents, each word between two spaces: " montreal canadiens ".
    static func words(_ text: String) -> String {
        let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = plain.lowercased().split { !$0.isLetter && !$0.isNumber }
        return " " + words.joined(separator: " ") + " "
    }
}

/// The guide, a day at a time. A day weighs 1.5 MB on the way and 10 MB once open, so what the app
/// keeps of it is the few games it shows live.
public struct FrenchGuide: Sendable {
    let web: Web
    let cache: DiskCache

    public init(web: Web = Web(), cache: DiskCache = DiskCache()) {
        self.web = web
        self.cache = cache
    }

    /// The games a day of the guide shows live; nil when the guide could not be had, as for a day it
    /// does not reach yet. The channels move their games around: a day is asked for again after three hours.
    public func airings(day: String) async -> [Airing]? {
        let key = "french-tv/\(day)"
        let cached = cache.load([Airing].self, key)
        if let cached, cached.age < 3 * 3600 { return cached.value }
        guard let data = try? await web.data(FrenchTV.guideURL(day: day), timeout: 30),
              let guide = try? JSON(data: data), guide["epg"].exists else { return cached?.value }
        let found = FrenchTV.airings(guide)
        cache.save(found, key)
        return found
    }
}
