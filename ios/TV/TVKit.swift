import NBAKit
import SwiftUI

/// The measures of the Apple TV app: a screen 1920 points wide, read from across the room.
enum TVLayout {
    /// What tvOS keeps clear at the sides of the screen.
    static let side: CGFloat = 80
    static let gap: CGFloat = 40
    static let radius: CGFloat = 24
}

// MARK: Pages

/// A page that scrolls: sections one under the other, shelves running to the edges of the screen.
struct TVPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 48) { content }
                .padding(.top, 40)
                .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .ignoresSafeArea(edges: .horizontal)
        // The pages say what they are themselves: no bar above them.
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension View {
    /// What is not a shelf stands inside the screen's margins.
    func tvMargins() -> some View { padding(.horizontal, TVLayout.side) }
}

/// The title of a section, with what stands beside it.
struct TVHeading<Accessory: View>: View {
    let title: String
    var subtitle = ""
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.weight(.bold))
                if !subtitle.isEmpty { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 20)
            accessory
        }
        .tvMargins()
    }
}

extension TVHeading where Accessory == EmptyView {
    init(_ title: String, subtitle: String = "") {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A shelf: a title, and cards in a row that runs past the edge of the screen.
struct TVShelf<Accessory: View, Content: View>: View {
    let title: String
    var subtitle = ""
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TVHeading(title: title, subtitle: subtitle) { accessory }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: TVLayout.gap) { content }
                    .padding(.horizontal, TVLayout.side)
                    .padding(.vertical, 28)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

extension TVShelf where Accessory == EmptyView {
    init(_ title: String, subtitle: String = "", @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() }, content: content)
    }
}

/// The background of a card: a pane a little lighter than the screen.
struct TVPane: ViewModifier {
    func body(content: Content) -> some View {
        content.background(.white.opacity(0.08), in: .rect(cornerRadius: TVLayout.radius))
    }
}

/// A block that is only read (figures, a chart): the remote stops on it so that the page scrolls to
/// it, and it lights up while it does.
struct TVBlock<Content: View>: View {
    @ViewBuilder var content: Content
    @FocusState private var focused: Bool

    var body: some View {
        content
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(focused ? 0.16 : 0.08), in: .rect(cornerRadius: TVLayout.radius))
            .overlay { RoundedRectangle(cornerRadius: TVLayout.radius).strokeBorder(.white.opacity(focused ? 0.7 : 0), lineWidth: 3) }
            .focusable()
            .focused($focused)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Loading, or the source out of reach, with a way to ask again.
struct TVLoading: View {
    var failed = false
    var retry: (() async -> Void)?

    var body: some View {
        Group {
            if failed {
                ContentUnavailableView {
                    Label("Couldn't reach ESPN", systemImage: "wifi.slash")
                } description: {
                    Text("Check the connection and try again.")
                } actions: {
                    if let retry { Button("Try again") { Task { await retry() } } }
                }
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, minHeight: 500)
    }
}

// MARK: Rows and tables

/// A line of a list or of a table: white under the remote, as a line of a tvOS list.
struct TVRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVRowBack(pressed: configuration.isPressed) { configuration.label }
    }
}

struct TVRowBack<Content: View>: View {
    var pressed = false
    /// Whether the remote is on it, when the line is not a button, which knows by itself.
    var lit: Bool?
    @ViewBuilder var content: Content
    @Environment(\.isFocused) private var onButton

    var body: some View {
        let focused = lit ?? onButton
        content
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .foregroundStyle(focused ? AnyShapeStyle(.black) : AnyShapeStyle(.primary))
            .background(focused ? AnyShapeStyle(.white) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 16))
            .scaleEffect(pressed ? 0.99 : focused ? 1.012 : 1)
            .shadow(color: .black.opacity(focused ? 0.35 : 0), radius: 18, y: 10)
            .animation(.easeOut(duration: 0.14), value: focused)
    }
}

/// A line that leads nowhere: the remote stops on it all the same, so that the page scrolls line by line.
struct TVStillRow<Content: View>: View {
    @ViewBuilder var content: Content
    @FocusState private var focused: Bool

    var body: some View {
        TVRowBack(lit: focused) { content }
            .focusable()
            .focused($focused)
    }
}

/// What stands at the head of a line: a team's logo or a player's photo.
enum TVMark: Hashable {
    case logo(URL?)
    case headshot(URL?)
}

/// A line of a table: who it is about, its figures, and the page it leads to.
struct TVLine: Identifiable {
    var id: String
    /// A rank or a seed, before the name.
    var rank = ""
    var mark: TVMark?
    var title: String
    var subtitle = ""
    var values: [String] = []
    /// The columns set in bold.
    var strong: Set<Int> = []
    /// Dimmed: a team that lost, a player who did not play.
    var dim = false
    var route: Route?
}

/// A table of figures: a line a team or a player, a column a figure. Each line takes the remote.
struct TVTable: View {
    var title = ""
    /// The name of the first column.
    var lead = ""
    var columns: [String] = []
    let lines: [TVLine]
    /// The totals, under the lines.
    var foot: TVLine?
    var columnWidth: CGFloat = 110

    /// Each column as wide as asked, and wider when its longest figure needs it ("13-10-0").
    private var widths: [CGFloat] {
        let count = max(columns.count, lines.map(\.values.count).max() ?? 0)
        return (0..<count).map { index in
            let texts = [index < columns.count ? columns[index] : ""] + (lines + (foot.map { [$0] } ?? [])).map { index < $0.values.count ? $0.values[index] : "" }
            let longest = texts.map(\.count).max() ?? 0
            return max(columnWidth, CGFloat(longest) * 16 + 28)
        }
    }

    var body: some View {
        let widths = widths
        VStack(alignment: .leading, spacing: 2) {
            if !title.isEmpty {
                Text(title).font(.headline).padding(.horizontal, 24).padding(.bottom, 10)
            }
            if !columns.isEmpty {
                HStack(spacing: 0) {
                    Text(lead.uppercased()).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                        Text(column).frame(width: widths[index], alignment: .trailing)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
                .padding(.bottom, 6)
            }
            ForEach(lines) { line in
                if let route = line.route {
                    NavigationLink(value: route) { row(line, widths) }.buttonStyle(TVRowStyle())
                } else {
                    TVStillRow { row(line, widths) }
                }
            }
            if let foot {
                Divider().padding(.horizontal, 24)
                TVStillRow { row(foot, widths) }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
        .modifier(TVPane())
        .focusSection()
    }

    private func row(_ line: TVLine, _ widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 16) {
                if !line.rank.isEmpty {
                    Text(line.rank).font(.callout).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                }
                switch line.mark {
                case .logo(let url): Logo(url: url, size: 46)
                case .headshot(let url): Headshot(url: url, size: 50)
                case nil: EmptyView()
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.title).font(.body.weight(.medium)).lineLimit(1)
                    if !line.subtitle.isEmpty {
                        Text(line.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(line.values.enumerated()), id: \.offset) { index, value in
                Text(value)
                    .font(.body.weight(line.strong.contains(index) ? .bold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: index < widths.count ? widths[index] : columnWidth, alignment: .trailing)
            }
        }
        .opacity(line.dim ? 0.55 : 1)
    }
}

extension TVTable {
    /// The width of a column for a table of that many: as wide as it can be, and no wider than a figure needs.
    static func fit(_ count: Int) -> CGFloat {
        max(64, min(120, 1200 / CGFloat(max(count, 1))))
    }
}

/// Facts in a grid: a label over each.
struct TVFacts: View {
    let items: [(label: String, value: String)]
    var columns = 4

    var body: some View {
        TVBlock {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 30, alignment: .topLeading), count: columns),
                      alignment: .leading, spacing: 26) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(item.value).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Large figures in a row: a season's averages.
struct TVFigures: View {
    let items: [(label: String, value: String, trend: Int)]

    var body: some View {
        TVBlock {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.value).font(.title2.weight(.bold)).monospacedDigit()
                            if item.trend != 0 {
                                Image(systemName: item.trend > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                    .font(.caption2)
                                    .foregroundStyle(item.trend > 0 ? .green : .red)
                            }
                        }
                        Text(item.label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: The top of a page

/// The top of a team's or a player's page: its colours over the width of the screen.
struct TVHero<Content: View>: View {
    var colors: [Color]
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, TVLayout.side)
            .padding(.top, 60)
            .padding(.bottom, 50)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // Up to the top of the screen, over the page's own margin.
                LinearGradient(colors: colors.map { $0.opacity(0.85) } + [.clear], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -400)
            }
    }
}

/// A button of a page's top: a favourite's star, a recap.
struct TVAction: View {
    let title: String
    let symbol: String
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).opacity(busy ? 0.4 : 1)
        }
        .disabled(busy)
    }
}
