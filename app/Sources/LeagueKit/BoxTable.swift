import Foundation

/// A player's line in the box score.
public struct BoxLine: Identifiable, Hashable, Sendable {
    public var athlete = ""
    public var name = ""
    public var pos = ""
    /// In the line-up from the first pitch; the others came in for one of them.
    public var starter = true
    public var values: [String] = []
    public var id: String { athlete.isEmpty ? name : athlete }

    public init(athlete: String = "", name: String = "", pos: String = "", starter: Bool = true, values: [String] = []) {
        self.athlete = athlete
        self.name = name
        self.pos = pos
        self.starter = starter
        self.values = values
    }
}

/// One table of a team's box score: baseball's batters or pitchers, hockey's skaters or goalies.
public struct BoxTable: Hashable, Sendable {
    public var labels: [String] = []
    public var lines: [BoxLine] = []
    public var totals: [String] = []
    public var isEmpty: Bool { lines.isEmpty }

    public init(labels: [String] = [], lines: [BoxLine] = [], totals: [String] = []) {
        self.labels = labels
        self.lines = lines
        self.totals = totals
    }
}
