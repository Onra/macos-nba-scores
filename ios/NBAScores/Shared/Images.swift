import NBAKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Logos and headshots, kept in memory at the sizes they are drawn at. ESPN's files are 500 pixels wide:
/// each is resampled once, properly, to the pixels it fills.
@MainActor
final class ImageCache {
    static let shared = ImageCache()

    private struct Key: Hashable {
        let url: URL
        let pixels: Int
    }

    private enum Download {
        case data(Data)
        /// The server has no such file: not worth asking again.
        case missing
        /// The network failed: ask again next time.
        case failed
    }

    private var missing: Set<URL> = []
    private var images: [Key: UIImage] = [:]
    /// The last size drawn of each file, to show at once while the right size is made.
    private var latest: [URL: UIImage] = [:]
    /// One download per file, which a view going away does not cancel.
    private var downloads: [URL: Task<Download, Never>] = [:]
    private let session = URLSession(configuration: .default)

    /// ESPN has a version of every team logo for dark backgrounds: the navy ones do not vanish on it.
    static func themed(_ url: URL?, dark: Bool) -> URL? {
        guard dark, let url, url.path.contains("/i/teamlogos/"), url.path.contains("/500/") else { return url }
        return URL(string: url.absoluteString.replacingOccurrences(of: "/500/", with: "/500-dark/")) ?? url
    }

    func cached(_ url: URL?) -> UIImage? { url.flatMap { latest[$0] } }

    /// The image at `url`, resampled so that its longer side is `pixels`; `fallback` when it can't be had.
    func load(_ url: URL?, pixels: Int, fallback: URL? = nil) async -> UIImage? {
        guard let url else { return nil }
        if let image = images[Key(url: url, pixels: pixels)] { return image }
        guard let data = await file(url), let image = ImageCache.resample(data, pixels: pixels) else {
            return fallback == url ? nil : await load(fallback, pixels: pixels)
        }
        images[Key(url: url, pixels: pixels)] = image
        latest[url] = image
        return image
    }

    /// The file itself: the session keeps it on disk, so only the drawn sizes stay in memory.
    private func file(_ url: URL) async -> Data? {
        if missing.contains(url) { return nil }
        let task = downloads[url] ?? Task { [session] in
            guard let (data, response) = try? await session.data(from: url) else { return Download.failed }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return (400..<500).contains(http.statusCode) ? .missing : .failed
            }
            return .data(data)
        }
        downloads[url] = task
        let download = await task.value
        downloads[url] = nil
        switch download {
        case .data(let data): return data
        case .missing: missing.insert(url); return nil
        case .failed: return nil
        }
    }

    private static func resample(_ data: Data, pixels: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(pixels, 16),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return UIImage(data: data) }
        return UIImage(cgImage: image)
    }
}

/// A logo or a headshot; shows nothing until it is loaded, then keeps it in memory. It is made at the
/// size it is given, and team logos follow light and dark mode. `dark` forces the dark version, for a
/// logo on a team's colour.
struct RemoteImage: View {
    let url: URL?
    var dark: Bool?
    var fill = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var side: CGFloat = 0

    init(_ url: URL?, dark: Bool? = nil, fill: Bool = false) {
        self.url = url
        self.dark = dark
        self.fill = fill
        _image = State(initialValue: ImageCache.shared.cached(url))
    }

    private struct Request: Equatable {
        let url: URL?
        let pixels: Int
    }

    var body: some View {
        let themed = ImageCache.themed(url, dark: dark ?? (scheme == .dark))
        let pixels = Int((side * scale).rounded(.up))
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().interpolation(.high)
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                }
            }
            .onGeometryChange(for: CGFloat.self) { max($0.size.width, $0.size.height) } action: { side = $0 }
            .task(id: Request(url: themed, pixels: pixels)) {
                guard side > 0 else { return }
                // A request that another one replaced must not land after it: a smaller size would stay.
                if let loaded = await ImageCache.shared.load(themed, pixels: pixels, fallback: url), !Task.isCancelled {
                    image = loaded
                }
            }
    }
}

struct Logo: View {
    let url: URL?
    var size: CGFloat = 28
    var dark: Bool?

    init(_ team: Team, size: CGFloat = 28, dark: Bool? = nil) {
        url = team.logo
        self.size = size
        self.dark = dark
    }

    init(url: URL?, size: CGFloat = 28, dark: Bool? = nil) {
        self.url = url
        self.size = size
        self.dark = dark
    }

    var body: some View {
        RemoteImage(url, dark: dark).frame(width: size, height: size)
    }
}

/// A player's photo in a circle, on a faint disc until it loads.
struct Headshot: View {
    let url: URL?
    var size: CGFloat = 40

    var body: some View {
        RemoteImage(url, fill: true)
            .frame(width: size, height: size)
            .background(.primary.opacity(0.06))
            .clipShape(.circle)
    }
}
