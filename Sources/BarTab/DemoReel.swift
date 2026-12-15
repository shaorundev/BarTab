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
    static let outputScale: CGFloat = 0.7333
    static let fps = 25.0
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
        for (i, m) in scene.motion().enumerated() {
            let image = scene.draw(at: Double(i) / fps, camera: m.camera, cursor: m.cursor)
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            if data == last { held += 1 / fps; continue }
            flush()
            last = data
            held = 1 / fps
        }
        held += 1.4         // rest on the last frame before the loop starts again
        flush()
        try? args.joined(separator: " ").write(to: folder.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: Timeline

    /// Smooth start and end.
    static func ease(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
    /// Fast start, gentle stop.
    static func easeOut(_ t: Double) -> Double { 1 - pow(1 - min(max(t, 0), 1), 3) }
    /// Overshoots a little, like a spring, then settles.
    static func spring(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        let c1 = 0.9, c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }
    /// Progress of an event that runs from `start` for `length` seconds.
    static func progress(_ t: Double, _ start: Double, _ length: Double) -> Double { min(max((t - start) / length, 0), 1) }

    struct Camera { var center: CGPoint; var zoom: CGFloat }

    /// Moves smoothly toward a target that jumps at given times: two critically damped springs in a
    /// row, so every move starts gently, never overshoots and settles without a visible stop. `omega`
    /// sets the speed (a move takes about 8 / omega seconds).
    static func follow(_ target: (Double) -> [Double], omega: Double, frames: Int) -> [[Double]] {
        var a = target(0), b = a
        var va = [Double](repeating: 0, count: a.count), vb = va
        let steps = 8, dt = 1 / (fps * Double(steps))
        var out: [[Double]] = []
        var t = 0.0
        for _ in 0..<frames {
            out.append(b)
            for _ in 0..<steps {
                t += dt
                let goal = target(t)
                for i in a.indices {
                    va[i] += (omega * omega * (goal[i] - a[i]) - 2 * omega * va[i]) * dt
                    a[i] += va[i] * dt
                    vb[i] += (omega * omega * (a[i] - b[i]) - 2 * omega * vb[i]) * dt
                    b[i] += vb[i] * dt
                }
            }
        }
        return out
    }

    /// How far two chained critically damped springs have moved toward a new target, `x` = omega x
    /// seconds since it was set: 0 at the start, about 0.95 at x = 7.75, 1 when settled.
    static func settle(_ x: Double) -> Double { x <= 0 ? 0 : 1 - exp(-x) * (1 + x + x * x / 2 + x * x * x / 6) }

    /// The camera between shots `a` and `b` at progress `u`. Zoom changes at an even rate, and the one
    /// point of the desktop that sits at the same place in both shots stays still, so the move reads as
    /// zooming into (or out of) that point: zooming to the menu bar keeps the menu bar on screen.
    static func between(_ a: Camera, _ b: Camera, _ u: Double) -> Camera {
        func origin(_ c: Camera) -> CGPoint {
            CGPoint(x: c.center.x - canvas.width / 2 / c.zoom, y: c.center.y - canvas.height / 2 / c.zoom)
        }
        let oa = origin(a), ob = origin(b)
        let z = CGFloat(exp(log(Double(a.zoom)) + (log(Double(b.zoom)) - log(Double(a.zoom))) * u))
        let o: CGPoint
        if abs(b.zoom - a.zoom) < 0.001 {
            let k = CGFloat(u)
            o = CGPoint(x: oa.x + (ob.x - oa.x) * k, y: oa.y + (ob.y - oa.y) * k)
        } else {
            let p = CGPoint(x: (ob.x * b.zoom - oa.x * a.zoom) / (b.zoom - a.zoom),
                            y: (ob.y * b.zoom - oa.y * a.zoom) / (b.zoom - a.zoom))
            let screen = CGPoint(x: (p.x - oa.x) * a.zoom, y: (p.y - oa.y) * a.zoom)
            o = CGPoint(x: p.x - screen.x / z, y: p.y - screen.y / z)
        }
        return Camera(center: CGPoint(x: o.x + canvas.width / 2 / z, y: o.y + canvas.height / 2 / z), zoom: z)
    }

    /// The value of the last step that has started by `t`.
    static func step<V>(_ steps: [(Double, V)], _ t: Double) -> V { steps.last { $0.0 <= t }?.1 ?? steps[0].1 }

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

        /// A camera moved inside the desktop, so following it never runs into an edge.
        func inside(_ c: Camera) -> Camera {
            let w = canvas.width / c.zoom / 2, h = canvas.height / c.zoom / 2
            return Camera(center: CGPoint(x: min(max(c.center.x, w), canvas.width - w), y: min(max(c.center.y, h), canvas.height - h)),
                          zoom: c.zoom)
        }

        // The story: the desktop; zoom to the menu bar; click, and the panel opens while the camera
        // frames it; follow the pointer to 详情; click, and the details window opens while the camera
        // pulls back to the whole desktop. Times in seconds.
        let clickItem = 1.75, clickDetails = 4.6
        var clicks: [Double] { [clickItem, clickDetails] }
        var duration: Double { clickDetails + 1.5 }
        var itemPoint: CGPoint { CGPoint(x: itemRect.midX, y: itemRect.midY + 2) }

        var cameraSteps: [(Double, Camera)] {
            let fit = min(canvas.width / (panelSize.width + 120), canvas.height / (panelSize.height + 24))
            return [
                (0, full),
                (0.5, Camera(center: CGPoint(x: itemRect.midX - 60, y: itemRect.midY + 60), zoom: 2.4)),
                (clickItem + 0.05, Camera(center: CGPoint(x: panelRect.midX, y: panelRect.midY), zoom: fit)),   // with the panel
                (3.5, Camera(center: CGPoint(x: detailsButton.x - 140, y: detailsButton.y - 120), zoom: 1.9)),   // after the pointer
                (clickDetails + 0.05, full),                                                                    // with the window
            ].map { ($0.0, inside($0.1)) }
        }
        var cursorSteps: [(Double, CGPoint)] {
            [(0, CGPoint(x: 520, y: 430)), (0.6, itemPoint), (3.4, detailsButton),
             (clickDetails + 0.6, CGPoint(x: detailsButton.x - 30, y: detailsButton.y + 10))]
        }

        /// Camera and pointer for every frame. Each camera move starts from wherever the camera is when
        /// its shot begins and eases in and out like the pointer's springs.
        func motion() -> [(camera: Camera, cursor: CGPoint)] {
            let frames = Int(duration * fps) + 1
            let shots = cameraSteps
            var cams: [Camera] = []
            var from = shots[0].1, shot = 0
            for i in 0..<frames {
                let t = Double(i) / fps
                let k = shots.lastIndex { $0.0 <= t } ?? 0
                if k != shot { from = cams.last ?? from; shot = k }
                // Snap the last, invisible bit of the move, so a still shot is truly still and costs
                // nothing to store or play.
                // The spring's curve, ended after 1.25 s (where it is all but still) instead of creeping on.
                let x = 8 * (t - shots[k].0)
                let u = x >= 10 ? 1 : DemoReel.settle(x) / DemoReel.settle(10)
                cams.append(k == 0 ? shots[0].1 : DemoReel.between(from, shots[k].1, u))
            }
            let cursors = DemoReel.follow({ t in
                let p = DemoReel.step(cursorSteps, t)
                return [Double(p.x), Double(p.y)]
            }, omega: 10, frames: frames)
            return zip(cams, cursors).enumerated().map { i, pair in
                let (c, p) = pair
                let goal = DemoReel.step(cursorSteps, Double(i) / fps)
                let near = hypot(p[0] - goal.x, p[1] - goal.y) < 0.6
                return (c, near ? goal : CGPoint(x: p[0], y: p[1]))
            }
        }

        func draw(at t: Double, camera cam: Camera, cursor pointer: CGPoint) -> CGImage {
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

                let windowIn = DemoReel.progress(t, clickDetails + 0.05, 0.6)
                if windowIn > 0 {
                    layer(week, windowRect, anchor: CGPoint(x: windowRect.midX, y: windowRect.midY),
                          scale: 0.94 + 0.06 * DemoReel.spring(windowIn), radius: 14, alpha: DemoReel.easeOut(windowIn / 0.5))
                }
                menuBar(active: t >= clickItem && t < clickDetails)
                let panelIn = DemoReel.progress(t, clickItem + 0.05, 0.55)
                let panelOut = DemoReel.progress(t, clickDetails + 0.05, 0.22)
                if panelIn > 0 && panelOut < 1 {
                    let s = 0.9 + 0.1 * DemoReel.spring(panelIn)
                    layer(panel, panelRect, anchor: CGPoint(x: itemRect.midX, y: panelRect.minY), scale: s, radius: 12,
                          alpha: DemoReel.easeOut(panelIn / 0.5) * (1 - DemoReel.ease(panelOut)))
                }
                NSGraphicsContext.restoreGraphicsState()

                // The pointer and click ripples keep their size whatever the zoom.
                for click in clicks {
                    let p = DemoReel.progress(t, click, 0.5)
                    if p > 0 && p < 1 { ripple(at: toScreen(pointer), p) }
                }
                // The pointer dips a little on each click.
                let press = clicks.map { sin(.pi * DemoReel.progress(t, $0 - 0.06, 0.22)) }.max() ?? 0
                cursor(at: toScreen(pointer), scale: 1.45 - 0.22 * CGFloat(press))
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
