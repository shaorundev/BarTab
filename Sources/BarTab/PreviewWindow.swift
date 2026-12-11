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
            if let i = args.firstIndex(of: "--details"), i + 1 < args.count, let raw = Int(args[i + 1]), let tool = Tool(rawValue: raw) {
                let period = args.firstIndex(of: "--period").flatMap { $0 + 1 < args.count ? DetailPeriod(rawValue: args[$0 + 1]) : nil } ?? .week
                guard let d = await model.details(tool, period: period) else { exit(1) }
                let view = HStack(alignment: .top, spacing: 0) {
                    DetailsSidebar(tools: model.visibleTools, selected: tool) { _ in }.frame(maxHeight: .infinity)
                    Divider()
                    DetailsContent(details: d, period: .constant(period))
                }
                .frame(width: 800)
                .fixedSize(horizontal: false, vertical: true)
                .background(dark ? Color(white: 0.16) : Color(white: 0.97))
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
