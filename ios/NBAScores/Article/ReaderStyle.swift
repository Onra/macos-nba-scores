import SwiftUI

/// The faces an article can be read in: all of them come with iOS.
enum ReaderFont: String, CaseIterable, Identifiable {
    case charter = "Charter"
    case newYork = "New York"
    case georgia = "Georgia"
    case palatino = "Palatino"
    case baskerville = "Baskerville"
    case sanFrancisco = "San Francisco"
    case avenir = "Avenir Next"

    var id: String { rawValue }

    /// The size is the reader's own setting: it does not follow the system's text size.
    func font(size: CGFloat) -> Font {
        switch self {
        case .newYork: .system(size: size, design: .serif)
        case .sanFrancisco: .system(size: size)
        default: .custom(rawValue, fixedSize: size)
        }
    }
}

/// How an article is set: the face and the size the reader picked, kept from one article to the next.
struct ReaderStyle {
    static let sizes: ClosedRange<Double> = 15...27
    static let defaultSize = 19.0

    var face: ReaderFont
    var size: Double

    var body: Font { face.font(size: size) }
    var title: Font { face.font(size: size * 1.5) }
    var heading: Font { face.font(size: size * 1.2) }
    var caption: Font { face.font(size: size * 0.72) }
    /// The room between the lines grows with the letters.
    var lineSpacing: CGFloat { size * 0.36 }
    var paragraphSpacing: CGFloat { size * 0.95 }
}

/// The reader's settings, under the "Aa" of its toolbar: a face, and a size.
struct ReaderSettings: View {
    @AppStorage("readerFont") private var face = ReaderFont.charter
    @AppStorage("readerSize") private var size = ReaderStyle.defaultSize

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                step("textformat.size.smaller", by: -1, "Smaller text")
                Divider().frame(height: 28)
                step("textformat.size.larger", by: 1, "Larger text")
            }
            .padding(.vertical, 6)
            Divider()
            ForEach(ReaderFont.allCases) { option in
                Button { face = option } label: {
                    HStack {
                        Text(option.rawValue).font(option.font(size: 18))
                        Spacer()
                        if option == face { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.tint) }
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if option != ReaderFont.allCases.last { Divider().padding(.leading, 18) }
            }
        }
        .frame(width: 250)
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: face)
        .sensoryFeedback(.selection, trigger: size)
    }

    private func step(_ symbol: String, by delta: Double, _ label: String) -> some View {
        let next = size + delta
        return Button { size = next } label: {
            Image(systemName: symbol).font(.title3).frame(maxWidth: .infinity, minHeight: 40).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!ReaderStyle.sizes.contains(next))
        .accessibilityLabel(label)
    }
}
