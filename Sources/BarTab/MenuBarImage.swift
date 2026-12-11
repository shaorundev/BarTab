import AppKit
import BarTabCore

/// What the menu bar item shows: one number per tool, each in that tool's color.
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case todayCost, todayOutput, quota
    var id: String { rawValue }

    var title: String {
        switch self {
        case .todayCost: return "今日 API 等价"
        case .todayOutput: return "今日输出"
        case .quota: return "额度"
        }
    }
}

/// One tool, as the menu bar needs it.
struct MenuBarItem: Equatable {
    var tool: Tool
    var todayOutput: Int64
    var todayCostMicros: Int64
    var quota: QuotaWindow?       // exact and current only
}

/// The menu bar item is a single image (a menu bar label can show only one), drawn by hand:
/// plain numbers, told apart by color alone, in the panel's order.
@MainActor
enum MenuBarImage {
    static let height: CGFloat = 18

    static func texts(_ style: MenuBarStyle, items: [MenuBarItem]) -> [(Tool, String)] {
        switch style {
        case .todayCost:
            return items.map { i in
                let d = Double(i.todayCostMicros) / 1e6
                return (i.tool, d >= 10 ? "$\(Int(d.rounded()))" : String(format: "$%.2f", d))
            }
        case .todayOutput:
            return items.map { ($0.tool, Format.tokens($0.todayOutput)) }
        case .quota:
            return items.compactMap { i in i.quota.map { (i.tool, Format.percent($0.usedPercent)) } }
        }
    }

    static func render(_ style: MenuBarStyle, items: [MenuBarItem]) -> NSImage {
        let parts = texts(style, items: items)
        guard !parts.isEmpty else {
            let img = NSImage(systemSymbolName: "chart.line.uptrend.xyaxis", accessibilityDescription: "用量")!
            img.isTemplate = true
            return img
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        let between: CGFloat = 9
        let strings = parts.map { $0.1 as NSString }
        let widths = strings.map { ceil($0.size(withAttributes: [.font: font]).width) }
        let width = widths.reduce(0, +) + between * CGFloat(parts.count - 1)

        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            var x: CGFloat = 0
            // draw(at:) puts the point at the bottom of the line, |descender| below the baseline.
            // Center the digits themselves (baseline to cap height), not the whole line box.
            let y = (height - font.capHeight) / 2 + font.descender
            for (i, p) in parts.enumerated() {
                strings[i].draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: p.0.nsColor])
                x += widths[i] + between
            }
            return true
        }
        img.accessibilityDescription = parts.map { "\($0.0.displayName) \($0.1)" }.joined(separator: "，")
        return img
    }

    /// Development aid: every style, on a light and a dark menu bar, one PNG.
    static func previewSheet(items: [MenuBarItem]) -> NSImage {
        let styles = MenuBarStyle.allCases
        let rowH: CGFloat = 30, labelW: CGFloat = 96, colW: CGFloat = 200
        let size = NSSize(width: labelW + colW * 2, height: rowH * CGFloat(styles.count) + 24)
        return NSImage(size: size, flipped: true) { _ in
            NSColor.windowBackgroundColor.setFill(); NSRect(origin: .zero, size: size).fill()
            for (c, name) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
                let x = labelW + CGFloat(c) * colW
                NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
                    (name == .aqua ? NSColor(white: 0.93, alpha: 1) : NSColor(white: 0.17, alpha: 1)).setFill()
                    NSRect(x: x, y: 24, width: colW - 8, height: rowH * CGFloat(styles.count)).fill()
                    for (r, style) in styles.enumerated() {
                        let img = render(style, items: items)
                        let y = 24 + CGFloat(r) * rowH + (rowH - img.size.height) / 2
                        img.draw(in: NSRect(x: x + colW - 20 - img.size.width, y: y, width: img.size.width, height: img.size.height),
                                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    }
                }
                (["浅色菜单栏", "深色菜单栏"][c] as NSString).draw(at: NSPoint(x: x, y: 4),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
            }
            for (r, style) in styles.enumerated() {
                (style.title as NSString).draw(at: NSPoint(x: 8, y: 24 + CGFloat(r) * rowH + 8),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor])
            }
            return true
        }
    }
}
