import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// The links that lead out of the app: a video on YouTube, a game in the NBA's app.
@MainActor @Observable
final class Links {
    static let shared = Links()
    /// A link no app took. Only an Apple TV says so: elsewhere the browser takes what no app does.
    var failed = false

    /// Opens a link in the app that takes it, or in the browser.
    @discardableResult
    static func open(_ url: URL) async -> Bool {
        #if os(tvOS)
        // An Apple TV has no browser: a link opens in an app or not at all. The page's own address
        // first, which an app may have claimed, then the app's own scheme.
        for candidate in [url] + schemes(url) {
            if await UIApplication.shared.open(candidate) { return true }
        }
        shared.failed = true
        return false
        #else
        return await UIApplication.shared.open(url)
        #endif
    }

    /// A page of YouTube as YouTube's app may take it: "youtube://www.youtube.com/watch?v=…", then
    /// "youtube://watch/…" for a video.
    static func schemes(_ url: URL) -> [URL] {
        guard let host = url.host(), host.hasSuffix("youtube.com"), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [] }
        parts.scheme = "youtube"
        var out = [parts.url].compactMap { $0 }
        if url.path() == "/watch", let id = parts.queryItems?.first(where: { $0.name == "v" })?.value,
           let short = URL(string: "youtube://watch/\(id)") {
            out.append(short)
        }
        return out
    }
}
