import Foundation
import LeagueKit
import NBAKit

/// What a player did in a game, as a day's summary lists it.
public struct MLBFeat: Identifiable, Hashable, Sendable {
    /// ESPN's athlete id.
    public var athlete = ""
    public var name = ""
    public var team = Team()
    /// ESPN's id of the game.
    public var game = ""
    /// His team won.
    public var won = false
    /// What he is ranked on.
    public var value = 0.0
    /// "2 HR · 5 RBI · 3-4", "7.0 IP · 2 H · 0 ER · 11 K"
    public var line = ""

    public var id: String { "\(game):\(athlete.isEmpty ? name : athlete)" }
}

/// The games of a day that are over, and what stood out in them.
public struct MLBDayRecap: Sendable {
    /// The games that are over, in the order they were played.
    public var games: [MLBGame] = []
    /// How many of them have their box score: the rest is still to come.
    public var counted = 0
    /// The batters who went deep, the most home runs first.
    public var homers: [MLBFeat] = []
    /// The batters with three hits or more.
    public var hitters: [MLBFeat] = []
    /// The best starts of the day, by game score.
    public var pitchers: [MLBFeat] = []
    /// The games won by one run or in extra innings, the closest first.
    public var close: [MLBGame] = []
    /// The games in which a team did not score.
    public var shutouts: [MLBGame] = []
    /// The widest win of the day, when it is by eight runs or more.
    public var blowout: MLBGame?

    public init() {}

    /// `games`: the games of the day. `boxes`: the summaries had so far, by ESPN's id of the game.
    public init(games all: [MLBGame], boxes: [String: MLBBox], count: Int = 5) {
        games = all.filter { $0.game.state == .post }
        var deep: [MLBFeat] = [], hot: [MLBFeat] = [], starts: [MLBFeat] = []
        for game in games {
            guard let box = boxes[game.id], box.state == .post else { continue }
            counted += 1
            for (index, team) in box.teams.enumerated() {
                let won = (team.side.score ?? 0) > (box.teams[1 - index].side.score ?? 0)
                func feat(_ line: BoxLine, _ value: Double, _ bits: [String]) -> MLBFeat {
                    MLBFeat(athlete: line.athlete, name: line.name, team: team.side.team, game: game.id, won: won,
                            value: value, line: bits.filter { !$0.isEmpty }.joined(separator: " · "))
                }
                for line in team.batting.lines {
                    func number(_ label: String) -> Int {
                        team.batting.labels.firstIndex(of: label).flatMap { $0 < line.values.count ? Int(line.values[$0]) : nil } ?? 0
                    }
                    let (ab, hits, runs, rbi, hr) = (number("AB"), number("H"), number("R"), number("RBI"), number("HR"))
                    let bits = ["\(hits)-\(ab)", runs > 0 ? "\(runs) R" : "", rbi > 0 ? "\(rbi) RBI" : ""]
                    if hr > 0 { deep.append(feat(line, Double(hr * 100 + rbi), [hr == 1 ? "HR" : "\(hr) HR"] + bits)) }
                    if hits >= 3 { hot.append(feat(line, Double(hits * 100 + rbi * 10 + runs), bits + [hr > 0 ? (hr == 1 ? "HR" : "\(hr) HR") : ""])) }
                }
                // The first pitcher listed started the game.
                if let line = team.pitching.lines.first {
                    func text(_ label: String) -> String {
                        team.pitching.labels.firstIndex(of: label).flatMap { $0 < line.values.count ? line.values[$0] : nil } ?? ""
                    }
                    func number(_ label: String) -> Int { Int(text(label)) ?? 0 }
                    let outs = MLBDayRecap.outs(text("IP"))
                    let score = MLBDayRecap.gameScore(outs: outs, hits: number("H"), runs: number("R"), earned: number("ER"),
                                                      walks: number("BB"), strikeouts: number("K"))
                    if outs >= 15 {
                        starts.append(feat(line, Double(score), ["\(text("IP")) IP", "\(text("H")) H", "\(text("ER")) ER", "\(text("K")) K"]))
                    }
                }
            }
        }
        func best(_ list: [MLBFeat]) -> [MLBFeat] {
            list.sorted { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
        }
        homers = Array(best(deep).prefix(count))
        hitters = Array(best(hot).prefix(count))
        pitchers = Array(best(starts).prefix(3))
        close = games.filter { NightRecap.margin($0.game) == 1 || $0.extras }
            .sorted { (NightRecap.margin($0.game) ?? 99, $0.id) < (NightRecap.margin($1.game) ?? 99, $1.id) }
        shutouts = games.filter { min($0.game.away.score ?? 1, $0.game.home.score ?? 1) == 0 }
        blowout = games.max { (NightRecap.margin($0.game) ?? 0) < (NightRecap.margin($1.game) ?? 0) }
            .flatMap { (NightRecap.margin($0.game) ?? 0) >= 8 ? $0 : nil }
    }

    /// "6.2" innings are six innings and two outs: twenty outs.
    static func outs(_ innings: String) -> Int {
        let parts = innings.split(separator: ".").compactMap { Int($0) }
        return (parts.first ?? 0) * 3 + (parts.count > 1 ? parts[1] : 0)
    }

    /// Bill James's game score: 50, a point an out, two an inning finished after the fourth, one a
    /// strikeout; less two a hit, four an earned run, two an unearned one, one a walk.
    static func gameScore(outs: Int, hits: Int, runs: Int, earned: Int, walks: Int, strikeouts: Int) -> Int {
        50 + outs + 2 * max(outs / 3 - 4, 0) + strikeouts - 2 * hits - 4 * earned - 2 * (runs - earned) - walks
    }

    /// The day to tell of: today once a game of it is over, else the last day before it that had games.
    public static func day(today: String, games: [MLBGame]?, gameDays: [String]) -> String? {
        if games?.contains(where: { $0.game.state == .post }) == true { return today }
        return gameDays.last { $0 < today }
    }
}
