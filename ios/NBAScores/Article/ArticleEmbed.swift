import SwiftUI
#if !os(tvOS)
import WebKit
#endif

/// A graphic of the web's own set in an article, a chart or a table: shown as a browser would, as tall as
/// it turns out to be, and without a scroll of its own up and down.
struct ArticleEmbed: View {
    let html: String
    /// The height its source gives it, 0 when it gives none: the room kept for it until it is measured.
    let declared: Int
    /// What a link in it does.
    let open: (URL) -> Void
    @State private var height: CGFloat?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        #if os(tvOS)
        // An Apple TV draws no web page: the graphic is left out, and said to be.
        Label("A graphic of the web, not shown on Apple TV", systemImage: "chart.bar.doc.horizontal")
            .font(.footnote).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.bleed)
        #else
        EmbedWeb(page: Self.page(html, dark: scheme == .dark), height: $height, open: open)
            .frame(height: height ?? (declared > 0 ? min(CGFloat(declared), 420) : 120))
            .clipShape(.rect(cornerRadius: 12))
        #endif
    }

    /// How far a graphic goes into the margins of the text: it is drawn for a page's width. A table of
    /// the app's own making stays in line with the text.
    static let bleed: CGFloat = 14

    /// The page around the graphic: no margins, the app's own type for a table, and a script that tells
    /// how tall it all is, each time that changes.
    static func page(_ html: String, dark: Bool) -> String {
        let ink = dark ? "#f2f2f7" : "#1c1c1e"
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>
        :root { color-scheme: \(dark ? "dark" : "light"); }
        html, body { margin: 0; padding: 0; background: transparent; -webkit-text-size-adjust: 100%; }
        body { font: 13px -apple-system, system-ui, sans-serif; color: \(ink); }
        #content { display: flow-root; }
        h4 { margin: 0 \(Int(bleed))px 8px; font-size: 15px; }
        .scroll { overflow-x: auto; -webkit-overflow-scrolling: touch; margin: 0 \(Int(bleed))px; }
        table { border-collapse: collapse; min-width: 100%; font-variant-numeric: tabular-nums; }
        th, td { padding: 7px 8px; border-bottom: 1px solid rgba(128, 128, 128, 0.25); white-space: nowrap; text-align: left; }
        th { font-size: 11px; font-weight: 600; text-transform: uppercase; color: #8e8e93; }
        table a { color: inherit; text-decoration: none; font-weight: 600; }
        iframe, img { max-width: 100%; }
        </style></head><body><div id="content">\(html)</div>
        <script>
        (function () {
            var content = document.getElementById('content');
            var report = function () { window.webkit.messageHandlers.height.postMessage(content.getBoundingClientRect().height); };
            new ResizeObserver(report).observe(content);
            report();
        })();
        </script></body></html>
        """
    }
}

#if !os(tvOS)
private struct EmbedWeb {
    let page: String
    @Binding var height: CGFloat?
    let open: (URL) -> Void

    @MainActor func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor func make(_ coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        #if os(iOS)
        configuration.allowsInlineMediaPlayback = true
        #endif
        configuration.userContentController.add(coordinator, name: "height")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = coordinator
        view.uiDelegate = coordinator
        #if os(iOS)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        // The article scrolls, not the graphic; a wide table still slides sideways inside its own box.
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        #else
        view.setValue(false, forKey: "drawsBackground")
        #endif
        return view
    }

    @MainActor func update(_ view: WKWebView, _ coordinator: Coordinator) {
        coordinator.parent = self
        guard coordinator.loaded != page else { return }
        coordinator.loaded = page
        // ESPN's graphics fetch their numbers from ESPN, which only answers its own pages.
        view.loadHTMLString(page, baseURL: URL(string: "https://www.espn.com/"))
    }

    @MainActor static func dismantle(_ view: WKWebView) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "height")
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: EmbedWeb
        var loaded: String?

        init(_ parent: EmbedWeb) { self.parent = parent }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let value = message.body as? Double, value > 1 else { return }
            let height = CGFloat(value.rounded(.up))
            if abs((parent.height ?? 0) - height) > 0.5 { parent.height = height }
        }

        /// A link that is touched opens as the article's own links do, not inside the graphic.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard action.navigationType == .linkActivated, let url = action.request.url else { return .allow }
            parent.open(url)
            return .cancel
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url { parent.open(url) }
            return nil
        }
    }
}

#if os(iOS)
extension EmbedWeb: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { make(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) { update(view, context.coordinator) }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) { dismantle(view) }
}
#else
extension EmbedWeb: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { make(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) { update(view, context.coordinator) }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) { dismantle(view) }
}
#endif
#endif

/// A video that plays elsewhere: its still under a play mark, and a touch away.
struct ArticleVideo: View {
    let poster: URL
    let link: URL

    var body: some View {
        Button { Task { await Links.open(link) } } label: {
            Color.primary.opacity(0.06)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    AsyncImage(url: poster) { phase in
                        if let picture = phase.image { picture.resizable().scaledToFill() }
                    }
                }
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 58)
                        .background(.black.opacity(0.55), in: .circle)
                }
                .clipShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.flat)
        .accessibilityLabel("Play the video")
    }
}
