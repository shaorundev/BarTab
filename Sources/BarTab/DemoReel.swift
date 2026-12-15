import AppKit
import SwiftUI
import BarTabCore

/// `BarTab --demo --snapshot out.png --reel`: the README animation. A made-up desktop with
/// BarTab in its menu bar; the pointer opens the panel, then the details window, then switches the
/// period. The panel and window are the real views (captured offscreen) showing demo data.
/// Written as an animated PNG: full color, plays in browsers and on GitHub.
@MainActor
enum DemoReel {
    static let canvas = NSSize(width: 1200, height: 780)
    static let scale: CGFloat = 1.5
    static let menuBarHeight: CGFloat = 28

    static func render(model: AppModel, to out: URL, dark: Bool) async {
        guard
            let panel = await Snapshot.capture(AnyView(PanelView(model: model).background(VisualEffect(material: .popover))),
                                               size: NSSize(width: 640, height: 10), borderless: true, fit: true, dark: dark),
            let week = await Snapshot.capture(AnyView(DetailsView(model: model, initialTool: .claudeCode, initialPeriod: .week)),
                                              size: windowSize, borderless: false, fit: false, dark: dark),
            let month = await Snapshot.capture(AnyView(DetailsView(model: model, initialTool: .claudeCode, initialPeriod: .last30)),
                                               size: windowSize, borderless: false, fit: false, dark: dark)
        else { return }
        let item = MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems)
        let scene = Scene(panel: panel, week: week, month: month, item: item, dark: dark)
        var frames: [(CGImage, Double)] = []
        for step in scene.timeline() { frames.append((scene.draw(step), step.seconds)) }
        if let dir = ProcessInfo.processInfo.environment["BARTAB_REEL_FRAMES"] {      // for checking frames
            for (i, f) in frames.enumerated() {
                try? NSBitmapImageRep(cgImage: f.0).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "f%02d.png", i)))
            }
        }
        try? APNG.encode(frames).write(to: out)
    }

    static let windowSize = NSSize(width: 1000, height: 660)

    /// One frame: what is shown and where the pointer is.
    struct Step {
        var cursor: CGPoint
        var clicking = false
        var itemActive = false
        var panel: CGFloat = 0          // opacity
        var window: CGFloat = 0
        var month = false
        var seconds: Double
    }

    @MainActor
    struct Scene {
        let panel: CGImage, week: CGImage, month: CGImage
        let item: NSImage
        let dark: Bool

        var panelSize: NSSize { NSSize(width: CGFloat(panel.width) / 2, height: CGFloat(panel.height) / 2) }
        var itemRect: NSRect {
            let w = item.size.width + 16
            return NSRect(x: canvas.width - 300 - w, y: 3, width: w, height: menuBarHeight - 6)
        }
        var panelOrigin: CGPoint {
            CGPoint(x: min(itemRect.midX - panelSize.width / 2, canvas.width - panelSize.width - 10), y: menuBarHeight + 6)
        }
        var windowOrigin: CGPoint { CGPoint(x: (canvas.width - windowSize.width) / 2, y: menuBarHeight + 52) }
        /// Points inside the captured views, measured from their top-left corner.
        var detailsButton: CGPoint { CGPoint(x: panelOrigin.x + panelSize.width - 150, y: panelOrigin.y + panelSize.height - 23) }
        var monthButton: CGPoint { CGPoint(x: windowOrigin.x + windowSize.width - 118, y: windowOrigin.y + 57) }

        func timeline() -> [Step] {
            var steps: [Step] = []
            var at = CGPoint(x: 640, y: 470)
            func move(to target: CGPoint, _ base: Step, frames: Int = 9) {
                let from = at
                for i in 1...frames {
                    let t = Double(i) / Double(frames)
                    let e = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2      // ease in-out
                    var s = base
                    s.cursor = CGPoint(x: from.x + (target.x - from.x) * e, y: from.y + (target.y - from.y) * e)
                    s.seconds = 0.035
                    steps.append(s)
                }
                at = target
            }
            // The desktop, then the pointer goes to BarTab in the menu bar.
            steps.append(Step(cursor: at, seconds: 1.0))
            move(to: CGPoint(x: itemRect.midX, y: itemRect.midY + 2), Step(cursor: at, seconds: 0))
            steps.append(Step(cursor: at, clicking: true, itemActive: true, seconds: 0.12))
            steps.append(Step(cursor: at, itemActive: true, panel: 1, seconds: 2.2))
            // To 详情.
            move(to: detailsButton, Step(cursor: at, itemActive: true, panel: 1, seconds: 0))
            steps.append(Step(cursor: at, clicking: true, itemActive: true, panel: 1, seconds: 0.12))
            steps.append(Step(cursor: at, window: 1, seconds: 2.2))
            // Switch the period to the last 30 days.
            move(to: monthButton, Step(cursor: at, window: 1, seconds: 0))
            steps.append(Step(cursor: at, clicking: true, window: 1, seconds: 0.12))
            steps.append(Step(cursor: at, window: 1, month: true, seconds: 3.0))
            return steps
        }

        func draw(_ s: Step) -> CGImage {
            let px = NSSize(width: canvas.width * scale, height: canvas.height * scale)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: Int(px.width), height: Int(px.height), bitsPerComponent: 8, bytesPerRow: 0,
                                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.translateBy(x: 0, y: px.height)
            ctx.scaleBy(x: scale, y: -scale)
            ctx.interpolationQuality = .high
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                wallpaper()
                menuBar(active: s.itemActive)
                if s.window > 0 { place(s.month ? month : week, at: windowOrigin, size: windowSize, radius: 16, alpha: s.window) }
                if s.panel > 0 { place(panel, at: panelOrigin, size: panelSize, radius: 12, alpha: s.panel) }
                cursor(at: s.cursor, clicking: s.clicking)
            }
            NSGraphicsContext.restoreGraphicsState()
            return ctx.makeImage()!
        }

        private func wallpaper() {
            let rect = NSRect(origin: .zero, size: canvas)
            NSGradient(colors: dark
                       ? [NSColor(red: 0.08, green: 0.09, blue: 0.2, alpha: 1), NSColor(red: 0.16, green: 0.1, blue: 0.24, alpha: 1)]
                       : [NSColor(red: 0.62, green: 0.72, blue: 0.95, alpha: 1), NSColor(red: 0.93, green: 0.78, blue: 0.86, alpha: 1),
                          NSColor(red: 0.99, green: 0.87, blue: 0.74, alpha: 1)])!.draw(in: rect, angle: -35)
            // Two soft color fields, like a modern abstract wallpaper.
            for (c, r) in [(NSColor(red: 0.35, green: 0.5, blue: 0.98, alpha: 0.35), NSRect(x: -150, y: 380, width: 700, height: 600)),
                           (NSColor(red: 0.98, green: 0.55, blue: 0.45, alpha: 0.3), NSRect(x: 700, y: -120, width: 650, height: 560))] {
                NSGradient(colors: [c, c.withAlphaComponent(0)])!.draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero)
            }
        }

        private func menuBar(active: Bool) {
            NSColor(white: dark ? 0.1 : 1, alpha: dark ? 0.55 : 0.45).setFill()
            NSRect(x: 0, y: 0, width: canvas.width, height: menuBarHeight).fill()
            let ink = NSColor.labelColor
            let font = NSFont.systemFont(ofSize: 13)
            var x: CGFloat = 20
            for (i, t) in ["访达", "文件", "编辑", "显示", "前往", "窗口", "帮助"].enumerated() {
                let a: [NSAttributedString.Key: Any] = [.font: i == 0 ? NSFont.boldSystemFont(ofSize: 13) : font, .foregroundColor: ink]
                (t as NSString).draw(at: NSPoint(x: x, y: 6), withAttributes: a)
                x += (t as NSString).size(withAttributes: a).width + 20
            }
            if active {
                NSColor.labelColor.withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: itemRect, xRadius: 5, yRadius: 5).fill()
            }
            item.draw(in: NSRect(x: itemRect.minX + 8, y: (menuBarHeight - item.size.height) / 2,
                                 width: item.size.width, height: item.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            var right = itemRect.maxX + 14
            for name in ["wifi", "battery.75percent", "magnifyingglass", "switch.2"] {
                guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) else { continue }
                let tinted = NSImage(size: sym.size, flipped: false) { r in
                    sym.draw(in: r); ink.set(); r.fill(using: .sourceAtop); return true
                }
                tinted.draw(in: NSRect(x: right, y: (menuBarHeight - sym.size.height) / 2, width: sym.size.width, height: sym.size.height),
                            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                right += sym.size.width + 16
            }
            ("12月15日 周二 14:05" as NSString).draw(at: NSPoint(x: right, y: 6), withAttributes: [.font: font, .foregroundColor: ink])
        }

        private func place(_ image: CGImage, at origin: CGPoint, size: NSSize, radius: CGFloat, alpha: CGFloat) {
            let rect = NSRect(origin: origin, size: size)
            let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3 * alpha)
            shadow.shadowBlurRadius = 30
            shadow.shadowOffset = NSSize(width: 0, height: -10)
            shadow.set()
            NSColor.windowBackgroundColor.withAlphaComponent(alpha).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSImage(cgImage: image, size: size).draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha,
                                                     respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            NSColor.labelColor.withAlphaComponent(0.12 * alpha).setStroke()
            path.lineWidth = 0.5
            path.stroke()
        }

        private func cursor(at p: CGPoint, clicking: Bool) {
            if clicking {
                NSColor.labelColor.withAlphaComponent(0.25).setFill()
                NSBezierPath(ovalIn: NSRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)).fill()
            }
            // The standard arrow: white with a black outline, tip at `p`.
            let arrow = NSBezierPath()
            let pts: [CGPoint] = [(0, 0), (0, 17), (4, 13.2), (6.8, 19.6), (9.6, 18.4), (6.9, 12.2), (12, 12.2)].map { CGPoint(x: p.x + $0.0, y: p.y + $0.1) }
            arrow.move(to: pts[0]); pts.dropFirst().forEach { arrow.line(to: $0) }; arrow.close()
            arrow.lineJoinStyle = .round
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 2; shadow.shadowOffset = NSSize(width: 0, height: -1); shadow.set()
            NSColor.black.setFill(); arrow.fill()
            NSGraphicsContext.restoreGraphicsState()
            arrow.lineWidth = 1.4
            NSColor.white.setStroke(); arrow.stroke()
            NSColor.black.setFill(); arrow.fill()
        }
    }
}

/// A minimal animated PNG writer. Every frame after the first stores only the rectangle that
/// changed, so a moving pointer costs a few kilobytes instead of a whole picture.
enum APNG {
    static func encode(_ frames: [(CGImage, Double)]) -> Data {
        let w = frames[0].0.width, h = frames[0].0.height
        let pixels = frames.map { rgba($0.0) }
        var out = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var ihdr = Data()
        ihdr.be32(w); ihdr.be32(h); ihdr.append(contentsOf: [8, 6, 0, 0, 0])
        out.chunk("IHDR", ihdr)
        var actl = Data(); actl.be32(frames.count); actl.be32(0)
        out.chunk("acTL", actl)
        var seq = 0
        for (i, frame) in frames.enumerated() {
            var rect = (x: 0, y: 0, w: w, h: h)
            if i > 0, let r = changed(pixels[i - 1], pixels[i], w, h) { rect = r }
            else if i > 0 { rect = (0, 0, 1, 1) }
            var fctl = Data()
            fctl.be32(seq); seq += 1
            fctl.be32(rect.w); fctl.be32(rect.h); fctl.be32(rect.x); fctl.be32(rect.y)
            fctl.be16(Int((frame.1 * 1000).rounded())); fctl.be16(1000)
            fctl.append(contentsOf: [0, 0])        // dispose: none, blend: source
            out.chunk("fcTL", fctl)
            let sub = frame.0.cropping(to: CGRect(x: rect.x, y: rect.y, width: rect.w, height: rect.h))!
            for idat in idats(sub) {
                if i == 0 { out.chunk("IDAT", idat) } else {
                    var fdat = Data(); fdat.be32(seq); seq += 1; fdat.append(idat)
                    out.chunk("fdAT", fdat)
                }
            }
        }
        out.chunk("IEND", Data())
        return out
    }

    private static func rgba(_ image: CGImage) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ctx = CGContext(data: &buf, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return buf
    }

    /// The bounding box of the pixels that differ, in top-left coordinates.
    private static func changed(_ a: [UInt8], _ b: [UInt8], _ w: Int, _ h: Int) -> (x: Int, y: Int, w: Int, h: Int)? {
        var minX = w, minY = h, maxX = -1, maxY = -1
        a.withUnsafeBufferPointer { pa in
            b.withUnsafeBufferPointer { pb in
                pa.baseAddress!.withMemoryRebound(to: UInt32.self, capacity: w * h) { ua in
                    pb.baseAddress!.withMemoryRebound(to: UInt32.self, capacity: w * h) { ub in
                        for y in 0..<h {
                            let row = y * w
                            for x in 0..<w where ua[row + x] != ub[row + x] {
                                if x < minX { minX = x }; if x > maxX { maxX = x }
                                if y < minY { minY = y }; if y > maxY { maxY = y }
                            }
                        }
                    }
                }
            }
        }
        return maxX < 0 ? nil : (minX, minY, maxX - minX + 1, maxY - minY + 1)
    }

    /// The compressed image data of a PNG written by ImageIO, which always uses RGBA here.
    private static func idats(_ image: CGImage) -> [Data] {
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        let d = data as Data
        var chunks: [Data] = []
        var i = 8
        while i + 8 <= d.count {
            let n = Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3])
            let type = String(decoding: d[(i + 4)..<(i + 8)], as: UTF8.self)
            if type == "IHDR" { precondition(d[i + 8 + 9] == 6, "frame is not RGBA") }
            if type == "IDAT" { chunks.append(d[(i + 8)..<(i + 8 + n)]) }
            i += 12 + n
        }
        return chunks
    }
}

private extension Data {
    mutating func be32(_ v: Int) { append(contentsOf: [UInt8(v >> 24 & 255), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)]) }
    mutating func be16(_ v: Int) { append(contentsOf: [UInt8(v >> 8 & 255), UInt8(v & 255)]) }
    mutating func chunk(_ type: String, _ body: Data) {
        be32(body.count)
        let t = Data(type.utf8)
        append(t); append(body)
        be32(Int(crc32(t + body)))
    }
}

private func crc32(_ data: Data) -> UInt32 {
    var c: UInt32 = 0xFFFF_FFFF
    for b in data {
        c ^= UInt32(b)
        for _ in 0..<8 { c = (c >> 1) ^ (0xEDB8_8320 & (0 &- (c & 1))) }
    }
    return ~c
}
