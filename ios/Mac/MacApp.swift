import AppKit
import Observation
import ServiceManagement
import SwiftUI

/// Money Time in the Mac's menu bar: the symbol of the sport on screen, with the number of its games
/// that are live. A click opens a panel under it with the iPhone app's own screens.
///
///     "Money Time" --snapshot out.png [--wait 8] [--width 430] [--height 800] [--dark] [-sport nfl …]
///
/// draws the panel into a file without showing it, with the launch arguments the iPhone app takes.
@main
enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // No Dock icon: the menu bar only.
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let frenchTV = FrenchTVStore()
    private var panel: Panel?
    private var item: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        func value(_ name: String) -> String? {
            args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        }
        if let path = value("--snapshot") {
            let size = NSSize(width: Double(value("--width") ?? "") ?? Panel.width, height: Double(value("--height") ?? "") ?? 800)
            let panel = Panel(root: root, size: size)
            panel.appearance = NSAppearance(named: args.contains("--dark") ? .darkAqua : .aqua)
            // Far from any screen: nothing shows, but the pages draw as they do in a window that is open.
            panel.offscreen = true
            panel.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            panel.orderFrontRegardless()
            self.panel = panel
            Task {
                try? await Task.sleep(for: .seconds(Double(value("--wait") ?? "") ?? 8))
                Snapshot.write(panel, to: path)
                exit(0)
            }
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        self.item = item
        let panel = Panel(root: root, size: NSSize(width: wide ? Panel.wideWidth : Panel.width, height: 800))
        panel.refresh = { [weak self] in self?.refresh() }
        panel.escape = { [model] in
            let pages = model.stacks[model.tab, default: []]
            guard !pages.isEmpty else { return false }
            model.setStack(model.tab, Array(pages.dropLast()))
            return true
        }
        self.panel = panel
        watchIcon()
        LoginItem.registerOnFirstLaunch()
        Hotkey.register { [weak self] in self?.toggle() }
    }

    /// The iPhone app's root, with what its scene gives it there.
    private var root: some View {
        RootView().environment(model).environment(model.nfl).environment(model.mlb).environment(model.nhl)
            .environment(model.cbb).environment(model.wnba).environment(model.ucl)
            .environment(frenchTV)
            // No scene says the app is on screen: it is, as long as it runs, which keeps the scores fresh.
            .environment(\.scenePhase, .active)
    }

    // MARK: The icon

    private var liveCount: Int {
        switch model.sport {
        case .nba: model.liveCount
        case .nfl: model.nfl.liveCount
        case .cfb: model.cfb.liveCount
        case .cbb: model.cbb.liveCount
        case .wnba: model.wnba.liveCount
        case .ucl: model.ucl.liveCount
        case .mlb: model.mlb.liveCount
        case .nhl: model.nhl.liveCount
        }
    }

    /// Draws the icon, and again each time the sport or its live games change.
    private func watchIcon() {
        withObservationTracking {
            item?.button?.image = MenuBarIcon.image(symbol: model.sport.symbol, live: liveCount)
        } onChange: { [weak self] in
            Task { @MainActor in self?.watchIcon() }
        }
    }

    // MARK: The panel

    private var wide: Bool {
        get { UserDefaults.standard.bool(forKey: "widePanel") }
        set { UserDefaults.standard.set(newValue, forKey: "widePanel") }
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu() } else { toggle() }
    }

    func toggle() {
        guard let panel, let button = item?.button, let anchor = button.window?.frame else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.show(under: anchor, width: wide ? Panel.wideWidth : Panel.width)
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(entry("Refresh", #selector(refresh)))
        menu.addItem(.separator())
        let two = entry("Two Panes", #selector(toggleWide))
        two.state = wide ? .on : .off
        menu.addItem(two)
        let login = entry("Launch at Login", #selector(toggleLogin))
        login.state = LoginItem.enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(entry("Settings…", #selector(settings)))
        menu.addItem(.separator())
        menu.addItem(entry("Quit Money Time", #selector(quit)))
        item?.menu = menu
        item?.button?.performClick(nil)
        // The menu is for this click alone: the next left click opens the panel.
        item?.menu = nil
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleWide() {
        wide.toggle()
        if panel?.isVisible == true, let anchor = item?.button?.window?.frame {
            panel?.show(under: anchor, width: wide ? Panel.wideWidth : Panel.width)
        }
    }

    @objc private func toggleLogin() { LoginItem.set(!LoginItem.enabled) }

    /// Asks again for the scores of the sport on screen, as the app does by itself every few minutes.
    @objc func refresh() {
        Task {
            switch model.sport {
            case .nba: await model.refresh()
            case .nfl: await model.nfl.refresh()
            case .cfb: await model.cfb.refresh()
            case .cbb: await model.cbb.refresh()
            case .wnba: await model.wnba.refresh()
            case .ucl: await model.ucl.refresh()
            case .mlb: await model.mlb.refresh()
            case .nhl: await model.nhl.refresh()
            }
        }
    }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func settings() {
        if panel?.isVisible != true { toggle() }
        model.showingSettings = true
    }
}

/// The window under the icon. It has a title bar, where the pages put their title, their back button and
/// their buttons, and goes away when another window is clicked.
final class Panel: NSPanel, NSWindowDelegate {
    /// As wide as a phone; wide enough for two panes.
    static let width: CGFloat = 500
    static let wideWidth: CGFloat = 960

    init(root: some View, size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        let host = NSHostingController(rootView: root)
        // The pages' titles and buttons go to the window's own bar. (With a content view as tall as the
        // window, the pages under a bar came out empty.)
        host.sceneBridgingOptions = [.title, .toolbars]
        contentViewController = host
        setContentSize(size)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        toolbarStyle = .unified
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        delegate = self
    }

    override var canBecomeKey: Bool { true }

    /// Set for a snapshot: the window stays where it is put, off every screen.
    var offscreen = false

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        offscreen ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }

    /// Under the icon, centred on it, kept on its screen; as tall as the screen allows, up to 860 points.
    func show(under anchor: NSRect, width: CGFloat) {
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let height = min(860, visible.height - 12)
        var x = anchor.midX - width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - width - 8)
        setFrame(NSRect(x: x, y: anchor.minY - 6 - height, width: width, height: height), display: true)
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    /// What Esc does when no field takes it: back a page, and from a tab's own page, away.
    var escape: () -> Bool = { false }

    /// ⌘R: a Mac has no pull to refresh.
    var refresh: () -> Void = {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "r" {
            refresh()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if !escape() { orderOut(nil) }
    }

    func windowDidResignKey(_ notification: Notification) {
        // A sheet of its own, the settings, takes the keyboard without the panel going away.
        if attachedSheet == nil, !offscreen { orderOut(nil) }
    }
}

enum MenuBarIcon {
    /// The sport's symbol alone, or with `● 3` in the accent colour while three games are live.
    @MainActor static func image(symbol: String, live: Int) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let ball = (NSImage(systemSymbolName: symbol, accessibilityDescription: "Money Time")
            ?? NSImage(systemSymbolName: "sportscourt.fill", accessibilityDescription: "Money Time")!)
            .withSymbolConfiguration(config)!
        guard live > 0 else {
            ball.isTemplate = true
            return ball
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let count = "\(live)" as NSString
        let countWidth = ceil(count.size(withAttributes: [.font: font]).width)
        let dot: CGFloat = 6
        let size = NSSize(width: ball.size.width + 5 + dot + 3 + countWidth, height: 18)
        // Drawn on demand, so that the label colour follows the menu bar's appearance.
        let image = NSImage(size: size, flipped: false) { rect in
            let tinted = ball.withSymbolConfiguration(config.applying(.init(paletteColors: [.labelColor])))!
            tinted.draw(in: NSRect(x: 0, y: (rect.height - ball.size.height) / 2, width: ball.size.width, height: ball.size.height))
            var x = ball.size.width + 5
            NSColor.controlAccentColor.setFill()
            NSBezierPath(ovalIn: NSRect(x: x, y: (rect.height - dot) / 2, width: dot, height: dot)).fill()
            x += dot + 3
            let textHeight = count.size(withAttributes: [.font: font]).height
            count.draw(at: NSPoint(x: x, y: (rect.height - textHeight) / 2),
                       withAttributes: [.font: font, .foregroundColor: NSColor.labelColor])
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "Money Time, \(live) live"
        return image
    }
}

/// Launch at login, on by default: registered once, then left to the right-click menu.
@MainActor
enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
    }

    static func registerOnFirstLaunch() {
        // Only from the installed app: a build run from its build folder is not the one to open at login.
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"), !UserDefaults.standard.bool(forKey: "loginItemRegistered") else { return }
        UserDefaults.standard.set(true, forKey: "loginItemRegistered")
        set(true)
    }
}

/// The panel as a picture, for checking a screen without showing it.
@MainActor
enum Snapshot {
    static func write(_ panel: NSPanel, to path: String) {
        // The window's layers, drawn one by one: what is cached for display misses the pages that are pushed.
        guard let frame = panel.contentView?.superview ?? panel.contentView, let layer = frame.layer else { return }
        panel.displayIfNeeded()
        let scale: CGFloat = 2
        let size = frame.bounds.size
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        let dark = panel.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        context.cgContext.setFillColor(dark ? CGColor(gray: 0.11, alpha: 1) : CGColor(gray: 1, alpha: 1))
        context.cgContext.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
        context.cgContext.scaleBy(x: scale, y: scale)
        layer.render(in: context.cgContext)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        // What the window says to VoiceOver, beside the picture: the words on screen, whatever was drawn.
        var lines: [String] = []
        func walk(_ element: Any, _ depth: Int) {
            guard depth < 60, let object = element as? NSAccessibilityProtocol else { return }
            let role = (object.accessibilityRole()?.rawValue ?? "").replacingOccurrences(of: "AX", with: "")
            let words = [object.accessibilityLabel(), object.accessibilityTitle(), object.accessibilityValue() as? String]
                .compactMap { $0 }.filter { !$0.isEmpty }
            if !words.isEmpty { lines.append(String(repeating: " ", count: min(depth, 20)) + role + ": " + words.joined(separator: " | ")) }
            for child in object.accessibilityChildren() ?? [] { walk(child, depth + 1) }
        }
        walk(panel, 0)
        try? lines.joined(separator: "\n").write(toFile: path + ".txt", atomically: true, encoding: .utf8)
        print("Wrote \(path)")
    }
}
