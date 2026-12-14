import AppKit
import NBAKit
import SwiftUI

/// A college: where it is on a map of the United States, and a few facts about the university and its team.
struct CollegeView: View {
    let model: AppModel
    let route: Route

    var body: some View {
        if let college = model.colleges[route] {
            VStack(spacing: 18) {
                USMapView(college: college)
                facts(college)
                if !college.championships.isEmpty {
                    VStack(spacing: 2) {
                        SectionHeader(title: "NCAA titles")
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "trophy.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                            Text("\(college.championships.count)×").font(.system(size: 12.5, weight: .semibold))
                            Text(college.championships.joined(separator: ", "))
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .monospacedDigit()
                        .padding(.horizontal, Layout.rowInset)
                        .padding(.vertical, 4)
                    }
                }
                if !college.alumni.isEmpty {
                    alumni(college)
                }
                if !college.summary.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(college.summary)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                        links(college)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Layout.rowInset)
                }
            }
            .padding(.vertical, 6)
        } else if model.failed.contains(route) {
            Placeholder(text: "Couldn't find this college")
        } else {
            Placeholder(text: "Loading…", loading: true)
        }
    }

    /// The university on the left, its team on the right.
    private func facts(_ college: College) -> some View {
        let university: [(String, String)] = [
            ("Type", college.kind),
            ("Founded", college.founded),
            ("Students", college.students),
            ("City", college.city),
        ]
        let team: [(String, String)] = [
            ("Conference", college.conference),
            ("Arena", college.arena),
            ("Coach", college.coach),
            ("All-time", college.allTime),
            ("Final Fours", college.finalFours > 0 ? "\(college.finalFours)" : ""),
            ("This season", college.season),
        ]
        return HStack(alignment: .top, spacing: 24) {
            grid(university)
            grid(team)
        }
        .padding(.horizontal, Layout.rowInset)
    }

    private func grid(_ facts: [(String, String)]) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(facts.filter { !$0.1.isEmpty }, id: \.0) { fact in
                GridRow {
                    Caption(fact.0)
                    Text(fact.1)
                        .font(.system(size: 12.5))
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static let alumniColumns = ["G", "PTS", "PPG", "RPG", "APG"]
    static let alumniWidths: [CGFloat] = [44, 56, 44, 44, 44]

    /// Its NBA players with the most points; each opens his card.
    private func alumni(_ college: College) -> some View {
        VStack(spacing: 2) {
            SectionHeader(title: "Top NBA players", columns: CollegeView.alumniColumns, widths: CollegeView.alumniWidths)
            ForEach(college.alumni) { player in
                Row(height: 24, action: { model.openPlayer(named: player.name, elsewhere: player.page) }) {
                    HStack(spacing: 6) {
                        Text(player.name).font(.system(size: 12.5, weight: .medium))
                        if player.hallOfFame {
                            Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(.yellow)
                                .help("Hall of Fame")
                        }
                        if player.active {
                            Circle().fill(.green).frame(width: 5, height: 5).help("Still playing")
                        }
                        Text(player.years).font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit()
                        Spacer(minLength: 0)
                        Cells(values: ["\(player.games)", player.points.formatted(), player.ppg, player.rpg, player.apg],
                              widths: CollegeView.alumniWidths, bold: [2])
                            .font(.system(size: 12))
                    }
                }
            }
            HStack(spacing: 5) {
                Text("By career points, of \(college.alumniCount) NBA and ABA players")
                if let url = college.alumniPage {
                    Text("·")
                    OutLink(title: "All on Basketball-Reference", symbol: "list.bullet", url: url)
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, Layout.rowInset)
            .padding(.top, 4)
        }
    }

    private func links(_ college: College) -> some View {
        HStack(spacing: 14) {
            if let url = college.wikipedia {
                OutLink(title: "Wikipedia", symbol: "book.closed", url: url)
            }
            if let place = college.coordinate {
                let query = college.title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                if let url = URL(string: "https://maps.apple.com/?ll=\(place.latitude),\(place.longitude)&q=\(query)") {
                    OutLink(title: "Maps", symbol: "map", url: url)
                }
            }
        }
    }
}

/// A link out of the app, underlined under the pointer.
private struct OutLink: View {
    let title: String
    let symbol: String
    let url: URL
    @State private var hovering = false

    var body: some View {
        Button { NSWorkspace.shared.open(url) } label: {
            Label { Text(title).underline(hovering) } icon: { Image(systemName: symbol) }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hovering ? .primary : .secondary)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A college on a player's or a coach's page, which opens its map.
struct CollegeLink: View {
    let model: AppModel
    let id: String?
    let name: String

    var body: some View {
        Button { model.openCollege(id: id, name: name) } label: {
            HStack(spacing: 4) {
                Text(name)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .font(.system(size: 12.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Where it is")
    }
}

// MARK: Map

/// The United States, states drawn faintly, and the college as a dot in its colour with its logo and city above.
struct USMapView: View {
    let college: College
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let point = college.coordinate.flatMap { AlbersUSA.project(latitude: $0.latitude, longitude: $0.longitude) }
        GeometryReader { geometry in
            let scale = geometry.size.width / AlbersUSA.width
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                USMapShape(lines: USMap.nation)
                    .fill(.primary.opacity(scheme == .dark ? 0.09 : 0.06))
                USMapShape(lines: USMap.borders)
                    .stroke(.primary.opacity(scheme == .dark ? 0.2 : 0.16), style: StrokeStyle(lineWidth: 0.6, lineJoin: .round))
                USMapShape(lines: USMap.nation)
                    .stroke(.primary.opacity(scheme == .dark ? 0.32 : 0.26), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round))
                if let point {
                    let at = CGPoint(x: point.x * scale, y: point.y * scale)
                    Pin(color: tint)
                        .position(at)
                    // Above the dot, or below it near the top; never past the sides.
                    Callout(college: college)
                        .fixedSize()
                        .alignmentGuide(.leading) { -min(max(at.x - $0.width / 2, 0), width - $0.width) }
                        .alignmentGuide(.top) { at.y - $0.height - 14 >= -6 ? $0.height + 14 - at.y : -(at.y + 14) }
                }
            }
        }
        .aspectRatio(AlbersUSA.width / AlbersUSA.height, contentMode: .fit)
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .background(.primary.opacity(0.025), in: .rect(cornerRadius: 12))
        .overlay {
            if point == nil {
                Text(college.coordinate == nil ? "Location unknown" : "Outside the United States")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The college's colour, lightened on a dark background where a navy would vanish.
    private var tint: Color {
        guard let rgb = Int(college.color, radix: 16), college.color.count == 6 else { return .accentColor }
        let color = NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
        guard scheme == .dark, let srgb = color.usingColorSpace(.sRGB),
              0.2126 * srgb.redComponent + 0.7152 * srgb.greenComponent + 0.0722 * srgb.blueComponent < 0.35 else {
            return Color(nsColor: color)
        }
        return Color(nsColor: color.blended(withFraction: 0.45, of: .white) ?? color)
    }
}

/// A dot with a halo.
private struct Pin: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.14)).frame(width: 40, height: 40)
            Circle().fill(color.opacity(0.22)).frame(width: 20, height: 20)
            Circle().fill(color).frame(width: 10, height: 10)
                .overlay(Circle().stroke(.white, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
        }
    }
}

/// The logo and the city, over the dot.
private struct Callout: View {
    let college: College

    var body: some View {
        HStack(spacing: 6) {
            if college.logo != nil {
                RemoteImage(college.logo).frame(width: 18, height: 18)
            }
            Text(college.city.isEmpty ? college.title : college.city.components(separatedBy: ",")[0])
                .font(.system(size: 11, weight: .semibold))
        }
        .padding(.leading, college.logo == nil ? 9 : 5)
        .padding(.trailing, 9)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: .capsule)
        .overlay(Capsule().stroke(.primary.opacity(0.1), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
    }
}

/// Lines of us-atlas's canvas, drawn to the size they are given.
private struct USMapShape: Shape {
    let lines: [[CGPoint]]

    func path(in rect: CGRect) -> Path {
        let scale = rect.width / AlbersUSA.width
        var path = Path()
        for line in lines {
            path.addLines(line.map { CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale) })
        }
        return path
    }
}

/// The shapes of USMapShapes, read once: "x,y x,y …" in half pixels, a line each.
enum USMap {
    static let nation = parse(USMapShapes.nation)
    static let borders = parse(USMapShapes.borders)

    static func parse(_ text: String) -> [[CGPoint]] {
        text.split(separator: "\n").map { line in
            line.split(separator: " ").compactMap { pair in
                let xy = pair.split(separator: ",")
                guard xy.count == 2, let x = Double(xy[0]), let y = Double(xy[1]) else { return nil }
                return CGPoint(x: x / 2, y: y / 2)
            }
        }
    }
}
