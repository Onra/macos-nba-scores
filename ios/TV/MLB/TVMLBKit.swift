import LeagueKit
import MLBKit
import NBAKit
import SwiftUI

/// Lines that are read and lead nowhere, in a pane: each one takes the remote, so that a long list
/// scrolls line by line. A scoring play is written in full, on as many lines as it needs.
struct TVMLBList<Item: Identifiable, Row: View>: View {
    var title = ""
    let items: [Item]
    @ViewBuilder var row: (Item) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !title.isEmpty {
                Text(title).font(.headline).padding(.horizontal, 24).padding(.bottom, 10)
            }
            ForEach(items) { item in
                TVStillRow { row(item) }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .modifier(TVPane())
        .focusSection()
    }
}

/// The bases of a diamond, the ones with a runner lit.
struct TVMLBBases: View {
    let diamond: Diamond
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            base(diamond.second).offset(y: -size * 0.75)
            base(diamond.third).offset(x: -size * 0.75)
            base(diamond.first).offset(x: size * 0.75)
        }
        .frame(width: size * 2.9, height: size * 2.4)
        .accessibilityLabel("Runners on: \([diamond.first ? "first" : "", diamond.second ? "second" : "", diamond.third ? "third" : ""].filter { !$0.isEmpty }.joined(separator: ", "))")
    }

    private func base(_ on: Bool) -> some View {
        Rectangle()
            .fill(on ? AnyShapeStyle(.yellow) : AnyShapeStyle(.white.opacity(0.18)))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(45))
    }
}

/// While a game is played: the bases, the balls, the strikes and the outs, and who faces whom.
struct TVMLBSituation: View {
    let diamond: Diamond

    var body: some View {
        TVBlock {
            HStack(alignment: .center, spacing: 60) {
                TVMLBBases(diamond: diamond)
                HStack(spacing: 44) {
                    dots("Balls", diamond.balls, of: 4, color: .green)
                    dots("Strikes", diamond.strikes, of: 3, color: .red)
                    dots("Outs", diamond.outs, of: 3, color: .orange)
                }
                Spacer(minLength: 20)
                VStack(alignment: .trailing, spacing: 14) {
                    if !diamond.batter.isEmpty { duel("At bat", diamond.batter) }
                    if !diamond.pitcher.isEmpty { duel("Pitching", diamond.pitcher) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func dots(_ label: String, _ count: Int, of most: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                ForEach(0..<most, id: \.self) { index in
                    Circle().fill(index < count ? AnyShapeStyle(color) : AnyShapeStyle(.white.opacity(0.18))).frame(width: 26, height: 26)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(label.lowercased())")
    }

    private func duel(_ label: String, _ name: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(name).font(.headline)
        }
    }
}

/// The home team's chance to win, play after play: a line that crosses the middle when the lead changes hands.
struct TVMLBWinChart: View {
    let points: [WinPoint]
    /// Where each inning after the first starts in the points.
    let inningStarts: [Int]
    let away: Team
    let home: Team
    var live = false
    let tints: (left: Color, right: Color)

    var body: some View {
        TVBlock {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("WIN PROBABILITY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if live, let last = points.last {
                        let share = last.home >= 0.5 ? last.home : 1 - last.home
                        Text("\(last.home >= 0.5 ? home.abbr : away.abbr) \(Int((share * 100).rounded()))%")
                            .font(.headline).monospacedDigit()
                    }
                }
                HStack(alignment: .center, spacing: 20) {
                    VStack {
                        Text(home.abbr).foregroundStyle(tints.right)
                        Spacer()
                        Text(away.abbr).foregroundStyle(tints.left)
                    }
                    .font(.callout.weight(.bold))
                    GeometryReader { proxy in
                        let size = proxy.size
                        ZStack {
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: size.height / 2))
                                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                                for start in inningStarts {
                                    let x = position(start, width: size.width)
                                    path.move(to: CGPoint(x: x, y: 0))
                                    path.addLine(to: CGPoint(x: x, y: size.height))
                                }
                            }
                            .stroke(.white.opacity(0.14), lineWidth: 2)
                            line(in: size)
                                .stroke(LinearGradient(stops: [.init(color: tints.right, location: 0.5), .init(color: tints.left, location: 0.5)],
                                                       startPoint: .top, endPoint: .bottom),
                                        style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
                .frame(height: 260)
            }
        }
        .accessibilityLabel("Win probability")
    }

    private func position(_ index: Int, width: CGFloat) -> CGFloat {
        width * CGFloat(index) / CGFloat(max(points.count - 1, 1))
    }

    /// The home team's chance from the first play to the last: the top of the chart is its win.
    private func line(in size: CGSize) -> Path {
        Path { path in
            for (index, point) in points.enumerated() {
                let spot = CGPoint(x: position(index, width: size.width), y: size.height * (1 - min(max(point.home, 0), 1)))
                if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
            }
        }
    }
}

/// The result of a day kept from who has not seen its games, and the way to it.
struct TVMLBCover: View {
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

/// A few lines of words in a block the remote stops on: a label in bold, then what it says.
struct TVMLBWords: View {
    var title = ""
    let lines: [(label: String, text: String)]

    var body: some View {
        TVBlock {
            VStack(alignment: .leading, spacing: 12) {
                if !title.isEmpty { Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 18) {
                        if !line.label.isEmpty {
                            Text(line.label).font(.callout.weight(.bold)).foregroundStyle(.tint).frame(width: 70, alignment: .leading)
                        }
                        Text(line.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
