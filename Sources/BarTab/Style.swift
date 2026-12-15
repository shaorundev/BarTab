import AppKit
import SwiftUI
import BarTabCore

extension Tool {
    /// Each tool's color, taken from its own icon or brand; brighter in dark mode.
    var nsColor: NSColor {
        let (light, dark): (UInt32, UInt32) = {
            switch self {
            case .antigravity: return (0x3B7BF0, 0x6B9BFF)
            case .codex: return (0x10A37F, 0x2FC59C)
            case .claudeCode: return (0xD97757, 0xE8916F)
            }
        }()
        return NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

/// Official icons, read at run time from the apps installed on this Mac; nothing is bundled.
@MainActor
enum AppIcons {
    private static var cache: [Tool: NSImage] = [:]

    static func icon(for tool: Tool) -> NSImage {
        if let img = cache[tool] { return img }
        var img: NSImage?
        for id in tool.iconBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                img = NSWorkspace.shared.icon(forFile: url.path)
                break
            }
        }
        let result = img.map { resized($0, to: 44) } ?? placeholder(tool)
        cache[tool] = result
        return result
    }

    private static func resized(_ image: NSImage, to px: CGFloat) -> NSImage {
        let out = NSImage(size: NSSize(width: px / 2, height: px / 2))
        out.addRepresentation({
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px), bitsPerSample: 8,
                                       samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                       bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = out.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(in: NSRect(origin: .zero, size: out.size))
            NSGraphicsContext.restoreGraphicsState()
            return rep
        }())
        return out
    }

    /// When the tool's desktop app is not installed: a tile in the tool's color with its initial.
    private static func placeholder(_ tool: Tool) -> NSImage {
        NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
            tool.nsColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            let s = String(tool.displayName.prefix(1)) as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .bold), .foregroundColor: NSColor.white]
            let size = s.size(withAttributes: attrs)
            s.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
            return true
        }
    }
}

enum Format {
    /// 2.49M, 734K, 1.31B, 950
    static func tokens(_ n: Int64) -> String {
        let d = Double(n)
        switch abs(d) {
        case 1e9...: return String(format: "%.2fB", d / 1e9)
        case 1e6...: return String(format: "%.2fM", d / 1e6)
        case 1e4...: return String(format: "%.0fK", d / 1e3)
        case 1e3...: return String(format: "%.1fK", d / 1e3)
        default: return "\(n)"
        }
    }

    /// Decimal units, as Finder and Activity Monitor show them: 18.2 GB, 312 GB, 1.24 TB
    static func bytes(_ n: UInt64) -> String {
        let d = Double(n)
        switch d {
        case 1e12...: return String(format: "%.2f TB", d / 1e12)
        case 1e11...: return String(format: "%.0f GB", d / 1e9)
        case 1e9...: return String(format: "%.1f GB", d / 1e9)
        default: return String(format: "%.0f MB", d / 1e6)
        }
    }

    /// Memory in binary units, matching "32 GB" on the box: 18.2 / 32 GB
    static func memory(_ used: UInt64, _ total: UInt64) -> String {
        let g = 1024.0 * 1024 * 1024
        return String(format: "%.1f/%.0f GB", Double(used) / g, Double(total) / g)
    }

    /// Network rate: 0 KB/s, 84 KB/s, 1.2 MB/s
    static func rate(_ bps: Double?) -> String {
        guard let b = bps else { return "–" }
        switch b {
        case 1e8...: return String(format: "%.0f MB/s", b / 1e6)
        case 1e6...: return String(format: "%.1f MB/s", b / 1e6)
        default: return String(format: "%.0f KB/s", b / 1e3)
        }
    }

    static func fraction(_ f: Double?) -> String {
        guard let f else { return "–" }
        return "\(Int((f * 100).rounded()))%"
    }

    static func count(_ n: Int64) -> String {
        n.formatted(.number.grouping(.automatic))
    }

    static func dollars(micros: Int64) -> String {
        let d = Double(micros) / 1e6
        if d >= 1000 { return "$" + Int(d.rounded()).formatted(.number.grouping(.automatic)) }
        return String(format: "$%.2f", d)
    }

    static func percent(_ p: Double) -> String {
        p < 10 && p != p.rounded() ? String(format: "%.1f%%", p) : "\(Int(p.rounded()))%"
    }

    /// "刚刚活跃", "3 分钟前活跃", "2 小时前活跃", "4 天前活跃"
    static func activity(_ date: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(date))
        switch s {
        case ..<60: return "刚刚活跃"
        case ..<3600: return "\(Int(s / 60)) 分钟前活跃"
        case ..<86400: return "\(Int(s / 3600)) 小时前活跃"
        default: return "\(Int(s / 86400)) 天前活跃"
        }
    }

    /// "4 天 6 小时后重置", "1 小时 52 分后重置", "8 分后重置"
    static func resetsIn(_ date: Date, now: Date) -> String {
        let s = Int(max(0, date.timeIntervalSince(now)))
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) 天 \(h) 小时后重置" }
        if h > 0 { return "\(h) 小时 \(m) 分后重置" }
        return "\(max(1, m)) 分后重置"
    }

    /// Weekly windows read as what is left ("剩余 87%"), shorter ones as what is used ("12%").
    static func quotaShowsRemaining(_ q: QuotaWindow) -> Bool { q.windowMinutes >= 10080 }

    /// The share the bar fills: remaining for weekly windows, used otherwise.
    static func quotaFraction(_ q: QuotaWindow) -> Double {
        let used = min(100, max(0, q.usedPercent))
        return (quotaShowsRemaining(q) ? 100 - used : used) / 100
    }

    /// "剩余 87%" or "12%"; `short` drops the word, for the menu bar.
    static func quotaValue(_ q: QuotaWindow, short: Bool = false) -> String {
        guard quotaShowsRemaining(q) else { return percent(q.usedPercent) }
        let left = percent(max(0, 100 - q.usedPercent))
        return short ? left : "剩余 \(left)"
    }

    static func windowName(_ minutes: Int) -> String {
        switch minutes {
        case 10080: return "周额度"
        case 1440: return "日额度"
        case let m where m % 60 == 0: return "\(m / 60) 小时额度"
        default: return "\(minutes) 分钟额度"
        }
    }

    /// "5 小时", "7 天"
    static func shortWindowName(_ minutes: Int) -> String {
        if minutes % 1440 == 0 { return "\(minutes / 1440) 天" }
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        return "\(minutes) 分钟"
    }

    /// "4天6时后", "1时52分后", "8分后"
    static func shortResetsIn(_ date: Date, now: Date) -> String {
        let s = Int(max(0, date.timeIntervalSince(now)))
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d)天\(h)时后" }
        if h > 0 { return "\(h)时\(m)分后" }
        return "\(max(1, m))分后"
    }

    static func updated(_ date: Date?, now: Date) -> String {
        guard let date else { return "" }
        let s = Int(max(0, now.timeIntervalSince(date)))
        if s < 10 { return "刚刚更新" }
        if s < 60 { return "\(s) 秒前更新" }
        if s < 3600 { return "\(s / 60) 分钟前更新" }
        return "\(s / 3600) 小时前更新"
    }
}

enum AppInfo {
    /// Internal builds read "0.1.0-dev.12+a1b2c3d"; releases read "0.1.0".
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        if Demo.isActive { return (info["CFBundleShortVersionString"] as? String) ?? "0.1.0" }
        return (info["BTDisplayVersion"] as? String) ?? (info["CFBundleShortVersionString"] as? String) ?? "dev"
    }
}
