import Foundation
import LeagueKit
import NBAKit

/// What a player did in a game, as a day's summary lists it.
public struct NHLFeat: Identifiable, Hashable, Sendable {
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
    /// "2 G · 1 A", "34 SV · .971"
    public var line = ""

    public var id: String { "\(game):\(athlete.isEmpty ? name : athlete)" }
}

/// The games of a day that are over, and what stood out in them.
public struct NHLDayRecap: Sendable {
    /// The games that are over, in the order they were played.
    public var games: [NHLGame] = []
    /// How many of them have their box score: the rest is still to come.
    public var counted = 0
    /// The skaters with two points or more, the most points first, then the most goals.
    public var scorers: [NHLFeat] = []
    /// The goalies who let nothing in.
    public var shutouts: [NHLFeat] = []
    /// The goalies who made the most saves.
    public var goalies: [NHLFeat] = []
    /// The games decided in overtime or in a shootout.
    public var extraTime: [NHLGame] = []
    /// The games won by one goal in sixty minutes.
    public var close: [NHLGame] = []
    /// The widest win of the day, when it is by four goals or more.
    public var blowout: NHLGame?

    public init() {}

    /// `games`: the games of the day. `boxes`: the summaries had so far, by ESPN's id of the game.
    public init(games all: [NHLGame], boxes: [String: NHLBox], count: Int = 6) {
        games = all.filter { $0.game.state == .post }
        var points: [NHLFeat] = [], blanks: [NHLFeat] = [], saves: [NHLFeat] = []
        for game in games {
            guard let box = boxes[game.id], box.state == .post else { continue }
            counted += 1
            for (index, team) in box.teams.enumerated() {
                let won = (team.side.score ?? 0) > (box.teams[1 - index].side.score ?? 0)
                func feat(_ line: BoxLine, _ value: Double, _ bits: [String]) -> NHLFeat {
                    NHLFeat(athlete: line.athlete, name: line.name, team: team.side.team, game: game.id, won: won,
                            value: value, line: bits.filter { !$0.isEmpty }.joined(separator: " · "))
                }
                for table in [team.forwards, team.defense] {
                    for line in table.lines {
                        func number(_ label: String) -> Int {
                            table.labels.firstIndex(of: label).flatMap { $0 < line.values.count ? Int(line.values[$0]) : nil } ?? 0
                        }
                        let (goals, assists) = (number("G"), number("A"))
                        guard goals + assists >= 2 else { continue }
                        let bits = [goals > 0 ? "\(goals) G" : "", assists > 0 ? "\(assists) A" : "", goals >= 3 ? "Hat trick" : ""]
                        points.append(feat(line, Double((goals + assists) * 100 + goals), bits))
                    }
                }
                for line in team.goalies.lines {
                    func text(_ label: String) -> String {
                        team.goalies.labels.firstIndex(of: label).flatMap { $0 < line.values.count ? line.values[$0] : nil } ?? ""
                    }
                    guard let made = Int(text("SV")), let faced = Int(text("SA")), faced > 0 else { continue }
                    let entry = feat(line, Double(made), ["\(made) SV", text("SV%")])
                    saves.append(entry)
                    // A shutout is the goalie's who played the whole game and won it.
                    if text("GA") == "0", won, team.goalies.lines.count == 1 { blanks.append(entry) }
                }
            }
        }
        func best(_ list: [NHLFeat]) -> [NHLFeat] {
            list.sorted { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
        }
        scorers = Array(best(points).prefix(count))
        shutouts = best(blanks)
        goalies = Array(best(saves).filter { entry in !blanks.contains { $0.id == entry.id } }.prefix(3))
        extraTime = games.filter(\.extraTime)
        close = games.filter { !$0.extraTime && NightRecap.margin($0.game) == 1 }
        blowout = games.max { (NightRecap.margin($0.game) ?? 0) < (NightRecap.margin($1.game) ?? 0) }
            .flatMap { (NightRecap.margin($0.game) ?? 0) >= 4 ? $0 : nil }
    }

    /// The day to tell of: today once a game of it is over, else the last day before it that had games.
    public static func day(today: String, games: [NHLGame]?, gameDays: [String]) -> String? {
        if games?.contains(where: { $0.game.state == .post }) == true { return today }
        return gameDays.last { $0 < today }
    }
}
