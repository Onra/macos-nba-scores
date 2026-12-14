import NBAKit
import SwiftUI

/// A college: where it is on a map of the United States, a few facts about the university and its team,
/// and its NBA players.
struct CollegeView: View {
    let key: CollegeKey
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    static let columns = ["G", "PTS", "PPG", "RPG", "APG"]
    static let widths: [CGFloat] = [48, 62, 48, 48, 48]

    var body: some View {
        let college = model.colleges[key]
        ScrollView {
            if let college {
                VStack(spacing: 18) {
                    USMapView(college: college)
                    facts(college)
                    titles(college)
                    alumni(college)
                    about(college)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 24)
            } else if model.failedColleges.contains(key) {
                ContentUnavailableView {
                    Label("Couldn't find this college", systemImage: "building.columns")
                } actions: {
                    Button("Try again") { Task { await model.fetchCollege(key, force: true) } }.buttonStyle(.glass)
                }
                .padding(.top, 40)
            } else {
                LoadingView()
            }
        }
        .background(Theme.page)
        .navigationTitle(college?.title ?? key.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.fetchCollege(key, force: true) }
        .task(id: key) { await model.fetchCollege(key) }
    }

    /// The university, then its team.
    private func facts(_ college: College) -> some View {
        let facts: [(String, String)] = [
            ("Type", college.kind), ("Founded", college.founded), ("Students", college.students), ("City", college.city),
            ("Team", college.team), ("Conference", college.conference), ("Arena", college.arena), ("Coach", college.coach),
            ("All-time", college.allTime), ("Final Fours", college.finalFours > 0 ? "\(college.finalFours)" : ""),
            ("This season", college.season),
        ].filter { !$0.1.isEmpty }
        return VStack(spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                FactRow(label: fact.0, value: fact.1)
                if index < facts.count - 1 { Divider() }
            }
        }
        .modifier(InsetCard())
    }

    @ViewBuilder private func titles(_ college: College) -> some View {
        if !college.championships.isEmpty {
            VStack(spacing: 10) {
                SectionTitle("NCAA titles")
                HonorRow(label: college.championships.count > 1 ? "\(college.championships.count)× NCAA champion" : "NCAA champion",
                         seasons: college.championships, title: true) { _ in nil }
                    .modifier(InsetCard())
            }
        }
    }

    /// Its NBA players with the most points; each opens his card.
    @ViewBuilder private func alumni(_ college: College) -> some View {
        if !college.alumni.isEmpty {
            let rows: [StatRow<Alumnus>] = [.header("Player")] + college.alumni.map { player in
                StatRow(id: player.id, item: player,
                        cells: [StatCell("\(player.games)"), StatCell(player.points.formatted()), StatCell(player.ppg, bold: true),
                                StatCell(player.rpg), StatCell(player.apg)],
                        route: .playerNamed(player.name, player.page))
            }
            VStack(spacing: 10) {
                SectionTitle("Top NBA players")
                StatTable(columns: CollegeView.columns, widths: CollegeView.widths, leadWidth: 168, rowHeight: 44, rows: rows) { player in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(player.name).font(.subheadline.weight(.medium))
                            if player.hallOfFame {
                                Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(.yellow)
                                    .accessibilityLabel("Hall of Fame")
                            }
                            if player.active {
                                Circle().fill(.green).frame(width: 6, height: 6).accessibilityLabel("Still playing")
                            }
                        }
                        Text(player.years).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
                .clipShape(.rect(cornerRadius: Theme.cardRadius))
                HStack(spacing: 10) {
                    Label("Hall of Fame", systemImage: "star.fill").labelStyle(Mark(color: .yellow))
                    Label("Still playing", systemImage: "circle.fill").labelStyle(Mark(color: .green))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                Text("By career points, of \(college.alumniCount) NBA and ABA players.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// The opening of its Wikipedia article, and the ways out.
    @ViewBuilder private func about(_ college: College) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !college.summary.isEmpty {
                Text(college.summary).font(.subheadline).foregroundStyle(.secondary).lineSpacing(2)
            }
            HStack(spacing: 10) {
                if let url = college.wikipedia {
                    Button { model.web = WebPage(url: url) } label: { Label("Wikipedia", systemImage: "book.closed") }
                }
                if let place = college.coordinate {
                    let query = college.title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    if let url = URL(string: "https://maps.apple.com/?ll=\(place.latitude),\(place.longitude)&q=\(query)") {
                        Button { openURL(url) } label: { Label("Maps", systemImage: "map") }
                    }
                }
                if let url = college.alumniPage {
                    Button { model.web = WebPage(url: url) } label: { Label("All players", systemImage: "list.bullet") }
                }
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

/// A small mark and what it means, under a table.
private struct Mark: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 7)).foregroundStyle(color)
            configuration.title.font(.caption).foregroundStyle(.secondary)
        }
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
                    .fill(.primary.opacity(scheme == .dark ? 0.1 : 0.06))
                USMapShape(lines: USMap.borders)
                    .stroke(.primary.opacity(scheme == .dark ? 0.22 : 0.16), style: StrokeStyle(lineWidth: 0.5, lineJoin: .round))
                USMapShape(lines: USMap.nation)
                    .stroke(.primary.opacity(scheme == .dark ? 0.34 : 0.26), style: StrokeStyle(lineWidth: 0.7, lineJoin: .round))
                if let point {
                    let at = CGPoint(x: point.x * scale, y: point.y * scale)
                    Pin(color: tint).position(at)
                    // Above the dot, or below it near the top; never past the sides.
                    Callout(college: college)
                        .fixedSize()
                        .alignmentGuide(.leading) { -min(max(at.x - $0.width / 2, 0), width - $0.width) }
                        .alignmentGuide(.top) { at.y - $0.height - 14 >= -6 ? $0.height + 14 - at.y : -(at.y + 14) }
                }
            }
        }
        .aspectRatio(AlbersUSA.width / AlbersUSA.height, contentMode: .fit)
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if point == nil {
                Text(college.coordinate == nil ? "Location unknown" : "Outside the United States")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// The college's colour, lightened on a dark background where a navy would vanish.
    private var tint: Color {
        guard let rgb = RGB(hex: college.color) else { return .accentColor }
        return TeamColors(primary: rgb, alternate: nil).accent(dark: scheme == .dark)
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
                RemoteImage(college.logo).frame(width: 20, height: 20)
            }
            Text(college.city.isEmpty ? college.title : college.city.components(separatedBy: ",")[0])
                .font(.caption.weight(.semibold))
        }
        .padding(.leading, college.logo == nil ? 10 : 6)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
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
