import Foundation
import NBAKit

/// What a player did in a game, as a week's summary lists it.
public struct NFLFeat: Identifiable, Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    public var name = ""
    public var team = Team()
    /// ESPN's id of the game.
    public var game = ""
    /// His team won.
    public var won = false
    /// What he is ranked on: yards, tackles, touchdowns.
    public var value = 0.0
    /// "24/38 · 266 YDS · 2 TD · 1 INT"
    public var line = ""

    public var id: String { "\(game):\(athlete.isEmpty ? name : athlete)" }
}

/// The games of a week that are over, and what stood out in them.
public struct WeekRecap: Sendable {
    /// The games that are over, in the order they were played.
    public var games: [NFLGame] = []
    /// How many of them have their box score: the rest is still to come.
    public var counted = 0
    /// The best of the week by yards, the best first.
    public var passers: [NFLFeat] = []
    public var rushers: [NFLFeat] = []
    public var receivers: [NFLFeat] = []
    /// The player who scored the most touchdowns, running or catching, when he scored two at least.
    public var scorer: NFLFeat?
    public var tackler: NFLFeat?
    /// The player with the most sacks, when he has two at least.
    public var sacker: NFLFeat?
    /// The longest field goal of the week, from 50 yards on.
    public var kicker: NFLFeat?
    /// The games won by three points or fewer, or in overtime, the closest first.
    public var close: [NFLGame] = []
    /// The widest win of the week, when it is by 17 points or more: three scores.
    public var blowout: NFLGame?

    public init() {}

    /// `games`: the games of the week. `boxes`: the summaries had so far, by ESPN's id of the game.
    public init(games all: [NFLGame], boxes: [String: NFLBox], count: Int = 3) {
        games = all.filter { $0.game.state == .post }
        var passing: [NFLFeat] = [], rushing: [NFLFeat] = [], receiving: [NFLFeat] = []
        var tackles: [NFLFeat] = [], sacks: [NFLFeat] = [], kicks: [NFLFeat] = []
        var touchdowns: [String: NFLFeat] = [:]
        for game in games {
            guard let box = boxes[game.id], box.state == .post else { continue }
            counted += 1
            let sides = [box.away, box.home]
            for (index, side) in sides.enumerated() {
                let other = sides[1 - index]
                let won = (side.score ?? 0) > (other.score ?? 0)
                for group in box.players[index] {
                    for player in group.players {
                        func text(_ label: String) -> String {
                            group.labels.firstIndex(of: label).flatMap { $0 < player.values.count ? player.values[$0] : nil } ?? ""
                        }
                        func number(_ label: String) -> Double { Double(text(label).replacingOccurrences(of: ",", with: "")) ?? 0 }
                        func feat(_ value: Double, _ bits: [String]) -> NFLFeat {
                            NFLFeat(athlete: player.athlete, name: player.name, team: side.team, game: game.id, won: won,
                                    value: value, line: bits.filter { !$0.isEmpty }.joined(separator: " · "))
                        }
                        func plural(_ label: String, _ unit: String, always: Bool = true) -> String {
                            let value = number(label)
                            return always || value > 0 ? "\(text(label)) \(unit)" : ""
                        }
                        switch group.name {
                        case "passing":
                            passing.append(feat(number("YDS"), [text("C/ATT"), plural("YDS", "YDS"), plural("TD", "TD"), plural("INT", "INT", always: false)]))
                        case "rushing":
                            rushing.append(feat(number("YDS"), [plural("CAR", "CAR"), plural("YDS", "YDS"), plural("TD", "TD", always: false)]))
                        case "receiving":
                            receiving.append(feat(number("YDS"), [plural("REC", "REC"), plural("YDS", "YDS"), plural("TD", "TD", always: false)]))
                        case "defensive":
                            tackles.append(feat(number("TOT"), [plural("TOT", "TKL"), plural("SACKS", "SACKS", always: false), plural("TFL", "TFL", always: false)]))
                            sacks.append(feat(number("SACKS"), [plural("SACKS", "SACKS"), plural("TOT", "TKL")]))
                        case "kicking":
                            kicks.append(feat(number("LONG"), ["\(text("LONG"))-yard field goal", "\(text("FG")) FG"]))
                        default: break
                        }
                        // The touchdowns he scored himself, on the ground and through the air.
                        if group.name == "rushing" || group.name == "receiving", number("TD") > 0 {
                            var total = touchdowns[player.id] ?? feat(0, [])
                            total.value += number("TD")
                            touchdowns[player.id] = total
                        }
                    }
                }
            }
        }
        func best(_ list: [NFLFeat]) -> [NFLFeat] {
            list.sorted { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
        }
        passers = Array(best(passing).prefix(count))
        rushers = Array(best(rushing).prefix(count))
        receivers = Array(best(receiving).prefix(count))
        tackler = best(tackles).first.flatMap { $0.value > 0 ? $0 : nil }
        sacker = best(sacks).first.flatMap { $0.value >= 2 ? $0 : nil }
        kicker = best(kicks).first.flatMap { $0.value >= 50 ? $0 : nil }
        scorer = best(Array(touchdowns.values)).first.flatMap { top -> NFLFeat? in
            guard top.value >= 2 else { return nil }
            var top = top
            top.line = "\(Int(top.value)) touchdowns"
            return top
        }
        close = games.filter { WeekRecap.margin($0).map { $0 <= 3 } == true || NightRecap.overtime($0.game) }
            .sorted { (WeekRecap.margin($0) ?? 99) < (WeekRecap.margin($1) ?? 99) }
        blowout = games.max { (WeekRecap.margin($0) ?? 0) < (WeekRecap.margin($1) ?? 0) }
            .flatMap { (WeekRecap.margin($0) ?? 0) >= 17 ? $0 : nil }
    }

    /// By how many points a game was won.
    public static func margin(_ game: NFLGame) -> Int? { NightRecap.margin(game.game) }

    /// The week to tell of: the one being played once a game of it is over, else the one before.
    /// `weeks`: the weeks of the season in order. `games`: those of the week being played.
    public static func week(current: String, games: [NFLGame]?, weeks: [NFLWeek]) -> String? {
        if games?.contains(where: { $0.game.state == .post }) == true { return current }
        guard let index = weeks.firstIndex(where: { $0.id == current }), index > 0 else { return nil }
        return weeks[index - 1].id
    }
}
