import AppKit
import SwiftUI
import BarTabCore

/// Development aid: `BarTab.app/Contents/MacOS/BarTab --preview` also shows the panel in an
/// ordinary window, so it can be inspected and screenshotted without clicking the menu bar.
@MainActor
enum PreviewWindow {
    private static var window: NSWindow?

    static func show(model: AppModel) {
        DispatchQueue.main.async {
            let host = NSHostingView(rootView: PanelView(model: model))
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 520),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "BarTab 预览"
            w.contentView = host
            w.setContentSize(host.fittingSize)
            w.center()
            w.isReleasedWhenClosed = false
            w.makeKeyAndOrderFront(nil)
            window = w
        }
    }
}

/// Development aid: `BarTab --snapshot out.png [--dark]` waits for the first index, renders
/// the panel to a PNG and quits. Used for README screenshots and visual checks.
@MainActor
enum Snapshot {
    static let isActive = CommandLine.arguments.contains("--snapshot")

    /// Shows `root` in a real window offscreen and returns the window server's picture of it, so
    /// AppKit controls draw as they do on screen. `fit` sizes the window to its content.
    static func capture(_ root: AnyView, size: NSSize, borderless: Bool, fit: Bool, dark: Bool) async -> CGImage? {
        let host = NSHostingView(rootView: root.environment(\.colorScheme, dark ? .dark : .light))
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -6000, y: -6000), size: size),
                           styleMask: borderless ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.contentView = host
        if fit { win.setContentSize(host.fittingSize) }
        win.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(2))
        defer { win.orderOut(nil) }
        return ownWindowImage(win)
    }
    static func runIfRequested(model: AppModel) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let out = URL(fileURLWithPath: args[i + 1])
        let dark = args.contains("--dark")
        Task {
            try? await Task.sleep(for: .seconds(1))
            while model.isIndexing || model.summaries.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            await model.refreshAll()
            model.system.start()
            try? await Task.sleep(for: .seconds(2.5))
            if args.contains("--menubar-raw") {
                // The bare menu bar image at 4x, transparent, for measuring.
                let img = MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems)
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(img.size.width * 4), pixelsHigh: Int(img.size.height * 4),
                                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                rep.size = img.size
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                img.draw(in: NSRect(origin: .zero, size: img.size))
                NSGraphicsContext.restoreGraphicsState()
                try? rep.representation(using: .png, properties: [:])?.write(to: out)
                exit(0)
            }
            if args.contains("--menubar") {
                let items = model.menuBarItems
                let sheet = MenuBarImage.previewSheet(items: items)
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(sheet.size.width * 2),
                                           pixelsHigh: Int(sheet.size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                rep.size = sheet.size
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                sheet.draw(in: NSRect(origin: .zero, size: sheet.size))
                NSGraphicsContext.restoreGraphicsState()
                try? rep.representation(using: .png, properties: [:])?.write(to: out)
                exit(0)
            }
            if let i = args.firstIndex(of: "--reel") {
                _ = i
                await DemoReel.render(model: model, to: out, dark: dark)
                exit(0)
            }
            if let i = args.firstIndex(of: "--window"), i + 1 < args.count {
                // A real window, offscreen, so AppKit controls (switches, forms) draw as they do.
                let tab = args.firstIndex(of: "--tab").flatMap { $0 + 1 < args.count ? Int(args[$0 + 1]) : nil } ?? 0
                let root: AnyView
                var size = NSSize(width: 1060, height: 800)
                if args[i + 1] == "panel" {
                    root = AnyView(PanelView(model: model).background(VisualEffect(material: .popover)))
                    size = NSSize(width: 640, height: 10)
                } else if args[i + 1] == "settings" {
                    root = AnyView(SettingsView(model: model, initialTab: SettingsTab.allCases[tab]))
                    size = NSSize(width: 520, height: 10)
                } else {
                    root = AnyView(DetailsView(model: model, initialTool: Tool(rawValue: tab)))
                }
                let image = await Snapshot.capture(root, size: size, borderless: args[i + 1] == "panel",
                                                   fit: args[i + 1] != "details", dark: dark)
                if let image { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: out) }
                exit(0)
            }
            if let i = args.firstIndex(of: "--details"), i + 1 < args.count, let raw = Int(args[i + 1]), let tool = Tool(rawValue: raw) {
                let period = args.firstIndex(of: "--period").flatMap { $0 + 1 < args.count ? DetailPeriod(rawValue: args[$0 + 1]) : nil } ?? .week
                guard let d = await model.details(tool, period: period) else { exit(1) }
                let view = DetailsPage(model: model, selected: tool, details: d, period: .constant(period), scrolls: false) { _ in }
                    .frame(width: 1060)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.colorScheme, dark ? .dark : .light)
                let r = ImageRenderer(content: view)
                r.scale = 2
                if let cg = r.cgImage {
                    try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: out)
                }
                exit(0)
            }
            let view = PanelView(model: model)
                .background(dark ? Color(white: 0.16) : Color(white: 0.97))
                .environment(\.colorScheme, dark ? .dark : .light)
            let r = ImageRenderer(content: view)
            r.scale = 2
            if let cg = r.cgImage {
                let rep = NSBitmapImageRep(cgImage: cg)
                try? rep.representation(using: .png, properties: [:])?.write(to: out)
            }
            exit(0)
        }
    }
}

/// Development aid only. Deprecated in favor of ScreenCaptureKit, which would need the screen
/// recording permission; an app may still read its own windows this way without it. (The
/// compiler warns here; it is the one deprecation warning in the build, and it is expected.)
func ownWindowImage(_ win: NSWindow) -> CGImage? {
    CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(win.windowNumber), [.boundsIgnoreFraming, .bestResolution])
}
