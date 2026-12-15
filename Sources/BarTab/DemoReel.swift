import AppKit
import SwiftUI
import BarTabCore

/// `BarTab --demo --snapshot <folder> --reel`: frames for the README animation.
///
/// A made-up desktop with BarTab in its menu bar. A camera follows the pointer as it opens the panel
/// and then the details window. The panel and window
/// are the real views (captured offscreen) showing demo data. Writes numbered PNGs and `frames.txt`,
/// the arguments for `img2webp`; `make demo` turns them into docs/assets/demo.webp.
@MainActor
enum DemoReel {
    static let canvas = CGSize(width: 1200, height: 750)
    static let outputScale: CGFloat = 1.1
    static let fps = 24.0
    static let menuBarHeight: CGFloat = 28
    static let windowSize = NSSize(width: 1000, height: 620)

    static func render(model: AppModel, to folder: URL, dark: Bool) async {
        guard
            let panel = await Snapshot.capture(AnyView(PanelView(model: model).background(VisualEffect(material: .popover))),
                                               size: NSSize(width: 640, height: 10), borderless: true, fit: true, dark: dark),
            let week = await Snapshot.capture(AnyView(DetailsView(model: model, initialTool: .claudeCode, initialPeriod: .week)),
                                              size: windowSize, borderless: false, fit: false, dark: dark)
        else { return }
        let scene = Scene(panel: panel, week: week,
                          item: MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems), dark: dark)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        // Consecutive identical frames become one longer frame.
        var args: [String] = []
        var last: Data?
        var held = 0.0
        var index = 0
        func flush() {
            guard let data = last else { return }
            let name = String(format: "f%04d.png", index)
            try? data.write(to: folder.appendingPathComponent(name))
            args += ["-d", String(Int((held * 1000).rounded())), name]
            index += 1
        }
        let frames = Int(scene.duration * fps)
        for i in 0...frames {
            let image = scene.draw(at: Double(i) / fps)
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            if data == last { held += 1 / fps; continue }
            flush()
            last = data
            held = 1 / fps
        }
        held += 1.2         // rest on the last frame before the loop starts again
        flush()
        try? args.joined(separator: " ").write(to: folder.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: Timeline

    /// Smooth start and end.
    static func ease(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
    /// Overshoots a little, like a spring, then settles.
    static func spring(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        let c1 = 1.2, c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }
    /// Progress of an event that runs from `start` for `length` seconds.
    static func progress(_ t: Double, _ start: Double, _ length: Double) -> Double { min(max((t - start) / length, 0), 1) }

    struct Key<V> { let time: Double; let value: V }

    /// The value at `t` between keyframes, eased.
    static func track(_ keys: [Key<CGPoint>], _ t: Double) -> CGPoint {
        guard let next = keys.firstIndex(where: { $0.time > t }) else { return keys.last!.value }
        guard next > 0 else { return keys[0].value }
        let a = keys[next - 1], b = keys[next]
        let e = CGFloat(ease((t - a.time) / (b.time - a.time)))
        return CGPoint(x: a.value.x + (b.value.x - a.value.x) * e, y: a.value.y + (b.value.y - a.value.y) * e)
    }

    struct Camera { var center: CGPoint; var zoom: CGFloat }

    static func track(_ keys: [Key<Camera>], _ t: Double) -> Camera {
        guard let next = keys.firstIndex(where: { $0.time > t }) else { return keys.last!.value }
        guard next > 0 else { return keys[0].value }
        let a = keys[next - 1].value, b = keys[next].value
        let e = CGFloat(ease((t - keys[next - 1].time) / (keys[next].time - keys[next - 1].time)))
        // Zoom moves evenly in log space, so zooming in and out feel the same speed.
        return Camera(center: CGPoint(x: a.center.x + (b.center.x - a.center.x) * e, y: a.center.y + (b.center.y - a.center.y) * e),
                      zoom: exp(log(a.zoom) + (log(b.zoom) - log(a.zoom)) * e))
    }

    // MARK: Scene

    @MainActor
    struct Scene {
        let panel: CGImage, week: CGImage
        let item: NSImage
        let dark: Bool

        // Layout, in canvas points (top-left origin).
        var panelSize: CGSize { CGSize(width: CGFloat(panel.width) / 2, height: CGFloat(panel.height) / 2) }
        var itemRect: CGRect {
            let w = item.size.width + 16
            return CGRect(x: canvas.width - 300 - w, y: 3, width: w, height: menuBarHeight - 6)
        }
        var panelRect: CGRect {
            CGRect(origin: CGPoint(x: min(itemRect.midX - panelSize.width / 2, canvas.width - panelSize.width - 10), y: menuBarHeight + 6),
                   size: panelSize)
        }
        var windowRect: CGRect {
            CGRect(origin: CGPoint(x: (canvas.width - windowSize.width) / 2, y: menuBarHeight + 60), size: windowSize)
        }
        var detailsButton: CGPoint { CGPoint(x: panelRect.maxX - 150, y: panelRect.maxY - 23) }
        var full: Camera { Camera(center: CGPoint(x: canvas.width / 2, y: canvas.height / 2), zoom: 1) }

        // The story: the desktop; zoom to the menu bar; click, and the panel opens while the camera
        // frames it; follow the pointer to 详情; click, and the details window opens while the camera
        // pulls back to the whole desktop. Times in seconds.
        let clickItem = 2.2, clickDetails = 5.0
        var duration: Double { clickDetails + 2.6 }

        var cursorKeys: [Key<CGPoint>] {
            let item = CGPoint(x: itemRect.midX, y: itemRect.midY + 2)
            return [
                Key(time: 0.9, value: CGPoint(x: 520, y: 430)),
                Key(time: clickItem - 0.1, value: item),
                Key(time: 3.4, value: item),
                Key(time: clickDetails - 0.1, value: detailsButton),
                Key(time: clickDetails + 0.6, value: detailsButton),
                Key(time: duration - 0.4, value: CGPoint(x: detailsButton.x - 40, y: detailsButton.y + 12)),
            ]
        }
        var cameraKeys: [Key<Camera>] {
            let bar = Camera(center: CGPoint(x: itemRect.midX - 60, y: itemRect.midY + 60), zoom: 2.4)
            let fit = min(canvas.width / (panelSize.width + 120), canvas.height / (panelSize.height + 24))
            let panelView = Camera(center: CGPoint(x: panelRect.midX, y: panelRect.midY), zoom: fit)
            let footer = Camera(center: CGPoint(x: detailsButton.x - 140, y: detailsButton.y - 120), zoom: 1.9)
            return [
                Key(time: 0.8, value: full),
                Key(time: clickItem - 0.1, value: bar),
                Key(time: clickItem + 0.05, value: bar),
                Key(time: clickItem + 0.85, value: panelView),     // with the panel opening
                Key(time: 3.4, value: panelView),
                Key(time: clickDetails - 0.1, value: footer),       // following the pointer
                Key(time: clickDetails + 0.05, value: footer),
                Key(time: clickDetails + 0.95, value: full),        // with the window opening
            ]
        }

        func draw(at t: Double) -> CGImage {
            let px = CGSize(width: canvas.width * outputScale, height: canvas.height * outputScale)
            let ctx = CGContext(data: nil, width: Int(px.width), height: Int(px.height), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.translateBy(x: 0, y: px.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.interpolationQuality = .high
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

            // Rounded corners for the whole picture.
            NSBezierPath(roundedRect: CGRect(origin: .zero, size: px), xRadius: 22, yRadius: 22).addClip()

            // The camera: which part of the canvas fills the picture.
            let cam = DemoReel.track(cameraKeys, t)
            let view = CGSize(width: canvas.width / cam.zoom, height: canvas.height / cam.zoom)
            let origin = CGPoint(x: min(max(cam.center.x - view.width / 2, 0), canvas.width - view.width),
                                 y: min(max(cam.center.y - view.height / 2, 0), canvas.height - view.height))
            let k = outputScale * cam.zoom
            func toScreen(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - origin.x) * k, y: (p.y - origin.y) * k) }

            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                NSGraphicsContext.saveGraphicsState()
                let world = NSAffineTransform()
                world.scale(by: k)
                world.translateX(by: -origin.x, yBy: -origin.y)
                world.concat()
                wallpaper()

                let windowIn = DemoReel.progress(t, clickDetails + 0.05, 0.45)
                if windowIn > 0 {
                    layer(week, windowRect, anchor: CGPoint(x: windowRect.midX, y: windowRect.midY),
                          scale: 0.94 + 0.06 * DemoReel.spring(windowIn), radius: 14, alpha: DemoReel.ease(windowIn / 0.6))
                }
                menuBar(active: t >= clickItem && t < clickDetails)
                let panelIn = DemoReel.progress(t, clickItem + 0.05, 0.4)
                let panelOut = DemoReel.progress(t, clickDetails + 0.05, 0.18)
                if panelIn > 0 && panelOut < 1 {
                    let s = 0.9 + 0.1 * DemoReel.spring(panelIn)
                    layer(panel, panelRect, anchor: CGPoint(x: itemRect.midX, y: panelRect.minY), scale: s, radius: 12,
                          alpha: DemoReel.ease(panelIn / 0.5) * (1 - panelOut))
                }
                NSGraphicsContext.restoreGraphicsState()

                // The pointer and click ripples keep their size whatever the zoom.
                for click in [clickItem, clickDetails] {
                    let p = DemoReel.progress(t, click, 0.45)
                    if p > 0 && p < 1 { ripple(at: toScreen(DemoReel.track(cursorKeys, click)), p) }
                }
                let pressed = [clickItem, clickDetails].contains { t >= $0 && t < $0 + 0.12 }
                cursor(at: toScreen(DemoReel.track(cursorKeys, t)), scale: pressed ? 1.25 : 1.45)
            }
            NSGraphicsContext.restoreGraphicsState()
            return ctx.makeImage()!
        }

        private func wallpaper() {
            let rect = CGRect(origin: .zero, size: canvas)
            NSGradient(colors: dark
                       ? [NSColor(red: 0.08, green: 0.09, blue: 0.2, alpha: 1), NSColor(red: 0.18, green: 0.11, blue: 0.27, alpha: 1)]
                       : [NSColor(red: 0.55, green: 0.66, blue: 0.97, alpha: 1), NSColor(red: 0.86, green: 0.74, blue: 0.93, alpha: 1),
                          NSColor(red: 0.99, green: 0.84, blue: 0.74, alpha: 1)])!.draw(in: rect, angle: -30)
            for (c, r) in [(NSColor(red: 0.3, green: 0.45, blue: 0.98, alpha: 0.35), CGRect(x: -200, y: 360, width: 760, height: 620)),
                           (NSColor(red: 0.99, green: 0.5, blue: 0.42, alpha: 0.28), CGRect(x: 720, y: -160, width: 700, height: 600))] {
                NSGradient(colors: [c, c.withAlphaComponent(0)])!.draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero)
            }
        }

        private func menuBar(active: Bool) {
            NSColor(white: dark ? 0.1 : 1, alpha: dark ? 0.55 : 0.5).setFill()
            CGRect(x: 0, y: 0, width: canvas.width, height: menuBarHeight).fill()
            let ink = NSColor.labelColor
            let font = NSFont.systemFont(ofSize: 13)
            if let apple = NSImage(systemSymbolName: "apple.logo", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 15, weight: .regular)) {
                symbol(apple, at: CGPoint(x: 18, y: (menuBarHeight - apple.size.height) / 2), ink: ink)
            }
            var x: CGFloat = 50
            for (i, t) in ["访达", "文件", "编辑", "显示", "前往", "窗口", "帮助"].enumerated() {
                let a: [NSAttributedString.Key: Any] = [.font: i == 0 ? NSFont.boldSystemFont(ofSize: 13) : font, .foregroundColor: ink]
                (t as NSString).draw(at: CGPoint(x: x, y: 6), withAttributes: a)
                x += (t as NSString).size(withAttributes: a).width + 20
            }
            if active {
                NSColor.labelColor.withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: itemRect, xRadius: 5, yRadius: 5).fill()
            }
            item.draw(in: CGRect(x: itemRect.minX + 8, y: (menuBarHeight - item.size.height) / 2, width: item.size.width, height: item.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            var right = itemRect.maxX + 14
            for name in ["wifi", "battery.75percent", "magnifyingglass", "switch.2"] {
                guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) else { continue }
                symbol(sym, at: CGPoint(x: right, y: (menuBarHeight - sym.size.height) / 2), ink: ink)
                right += sym.size.width + 16
            }
            ("12月15日 周二 14:05" as NSString).draw(at: CGPoint(x: right, y: 6), withAttributes: [.font: font, .foregroundColor: ink])
        }

        private func symbol(_ sym: NSImage, at p: CGPoint, ink: NSColor) {
            let tinted = NSImage(size: sym.size, flipped: false) { r in
                sym.draw(in: r); ink.set(); r.fill(using: .sourceAtop); return true
            }
            tinted.draw(in: CGRect(origin: p, size: sym.size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        /// A captured window drawn with a shadow, scaled around `anchor`.
        private func layer(_ image: CGImage, _ rect: CGRect, anchor: CGPoint, scale: CGFloat, radius: CGFloat, alpha: CGFloat) {
            let r = CGRect(x: anchor.x + (rect.minX - anchor.x) * scale, y: anchor.y + (rect.minY - anchor.y) * scale,
                           width: rect.width * scale, height: rect.height * scale)
            let path = NSBezierPath(roundedRect: r, xRadius: radius * scale, yRadius: radius * scale)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.32 * alpha)
            shadow.shadowBlurRadius = 40
            shadow.shadowOffset = NSSize(width: 0, height: -14)
            shadow.set()
            NSColor.windowBackgroundColor.withAlphaComponent(alpha).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSImage(cgImage: image, size: rect.size).draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            NSColor.labelColor.withAlphaComponent(0.12 * alpha).setStroke()
            path.lineWidth = 0.5
            path.stroke()
        }

        private func ripple(at p: CGPoint, _ progress: Double) {
            let e = CGFloat(DemoReel.ease(progress))
            let r = 10 + 34 * e
            NSColor(red: 0.23, green: 0.48, blue: 0.94, alpha: 0.35 * (1 - e)).setFill()
            NSBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)).fill()
            let ring = NSBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            ring.lineWidth = 2
            NSColor(red: 0.23, green: 0.48, blue: 0.94, alpha: 0.7 * (1 - e)).setStroke()
            ring.stroke()
        }

        /// The standard arrow: black with a white outline, tip at `p`.
        private func cursor(at p: CGPoint, scale s: CGFloat) {
            let pts: [CGPoint] = [(0, 0), (0, 17), (4, 13.2), (6.8, 19.6), (9.6, 18.4), (6.9, 12.2), (12, 12.2)]
                .map { CGPoint(x: p.x + $0.0 * s, y: p.y + $0.1 * s) }
            let arrow = NSBezierPath()
            arrow.move(to: pts[0]); pts.dropFirst().forEach { arrow.line(to: $0) }; arrow.close()
            arrow.lineJoinStyle = .round
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 3; shadow.shadowOffset = NSSize(width: 0, height: -1.5); shadow.set()
            NSColor.black.setFill(); arrow.fill()
            NSGraphicsContext.restoreGraphicsState()
            arrow.lineWidth = 1.5 * s
            NSColor.white.setStroke(); arrow.stroke()
            NSColor.black.setFill(); arrow.fill()
        }
    }
}
