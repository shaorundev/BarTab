import AppKit
import BarTabCore

/// What the menu bar item shows: one number per tool in that tool's color, or one total.
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case todayCost, totalCost, todayOutput, quota
    var id: String { rawValue }

    var title: String {
        switch self {
        case .todayCost: return "今日 API 等价"
        case .totalCost: return "今日合计（一个数字）"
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

/// One column of the menu bar item: a name above a number.
struct MenuBarPart {
    var name: String
    var color: NSColor
    var value: String
}

/// The menu bar item is a single image (a menu bar label can show only one), drawn by hand:
/// for each tool its name above its number, tools separated by thin vertical lines; or, compact,
/// one line of numbers.
@MainActor
enum MenuBarImage {
    static let height: CGFloat = 22

    static func dollars(_ micros: Int64) -> String {
        let d = Double(micros) / 1e6
        return d >= 10 ? "$\(Int(d.rounded()))" : String(format: "$%.2f", d)
    }

    static func parts(_ style: MenuBarStyle, items: [MenuBarItem]) -> [MenuBarPart] {
        switch style {
        case .todayCost:
            return items.map { MenuBarPart(name: $0.tool.displayName, color: $0.tool.nsColor, value: dollars($0.todayCostMicros)) }
        case .totalCost:
            guard !items.isEmpty else { return [] }
            return [MenuBarPart(name: "今日合计", color: .labelColor, value: dollars(items.reduce(0) { $0 + $1.todayCostMicros }))]
        case .todayOutput:
            return items.map { MenuBarPart(name: $0.tool.displayName, color: $0.tool.nsColor, value: Format.tokens($0.todayOutput)) }
        case .quota:
            return items.compactMap { i in
                i.quota.map { MenuBarPart(name: i.tool.displayName, color: i.tool.nsColor, value: Format.quotaValue($0, short: true)) }
            }
        }
    }

    static func render(_ style: MenuBarStyle, items: [MenuBarItem], compact: Bool = false) -> NSImage {
        let parts = parts(style, items: items)
        guard !parts.isEmpty else {
            let img = NSImage(systemSymbolName: "chart.line.uptrend.xyaxis", accessibilityDescription: "用量")!
            img.isTemplate = true
            return img
        }
        if compact { return renderCompact(parts) }
        let nameFont = NSFont.systemFont(ofSize: 8.5, weight: .medium)
        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .bold)
        let pad: CGFloat = 8          // from a divider to the text on either side
        // Between the number's cap height and the name's baseline. Large enough that the name's
        // descenders (g, y) stay clear of the "$", which rises above the cap height.
        let lineGap: CGFloat = 4.25
        let names = parts.map { $0.name as NSString }
        let values = parts.map { $0.value as NSString }
        let columns = parts.indices.map { i in
            ceil(max(names[i].size(withAttributes: [.font: nameFont, .kern: 0.2]).width,
                     values[i].size(withAttributes: [.font: valueFont]).width))
        }
        let width = columns.reduce(0, +) + CGFloat(parts.count - 1) * (pad * 2 + 1)

        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            // Center the ink: number baseline to name cap height. draw(at:) takes the bottom of the
            // line box, |descender| below the baseline.
            let block = valueFont.capHeight + lineGap + nameFont.capHeight
            let valueBase = (height - block) / 2
            let nameBase = valueBase + valueFont.capHeight + lineGap
            let nameColor = NSColor.labelColor.withAlphaComponent(0.55)
            let rule = NSColor.labelColor.withAlphaComponent(0.18)
            var x: CGFloat = 0
            for i in parts.indices {
                if i > 0 {
                    rule.setFill()
                    NSRect(x: x + pad, y: valueBase, width: 1, height: block).fill()
                    x += pad * 2 + 1
                }
                names[i].draw(at: NSPoint(x: x, y: nameBase + nameFont.descender),
                              withAttributes: [.font: nameFont, .foregroundColor: nameColor, .kern: 0.2])
                values[i].draw(at: NSPoint(x: x, y: valueBase + valueFont.descender),
                               withAttributes: [.font: valueFont, .foregroundColor: parts[i].color])
                x += columns[i]
            }
            return true
        }
        img.accessibilityDescription = parts.map { "\($0.name) \($0.value)" }.joined(separator: "，")
        return img
    }

    /// One line of numbers in the tools' colors, no names: for a crowded menu bar.
    private static func renderCompact(_ parts: [MenuBarPart]) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold)
        let gap: CGFloat = 6
        let strings = parts.map { $0.value as NSString }
        let widths = strings.map { ceil($0.size(withAttributes: [.font: font]).width) }
        let width = widths.reduce(0, +) + gap * CGFloat(parts.count - 1)
        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            let y = (height - font.capHeight) / 2 + font.descender
            var x: CGFloat = 0
            for (i, p) in parts.enumerated() {
                strings[i].draw(at: NSPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: p.color])
                x += widths[i] + gap
            }
            return true
        }
        img.accessibilityDescription = parts.map { "\($0.name) \($0.value)" }.joined(separator: "，")
        return img
    }

    /// Development aid: every style, on a light and a dark menu bar, one PNG.
    static func previewSheet(items: [MenuBarItem]) -> NSImage {
        let styles = MenuBarStyle.allCases.flatMap { [($0, false), ($0, true)] }
        let rowH: CGFloat = 34, labelW: CGFloat = 190, colW: CGFloat = 300
        let size = NSSize(width: labelW + colW * 2, height: rowH * CGFloat(styles.count) + 24)
        return NSImage(size: size, flipped: true) { _ in
            NSColor.windowBackgroundColor.setFill(); NSRect(origin: .zero, size: size).fill()
            for (c, name) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
                let x = labelW + CGFloat(c) * colW
                NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
                    (name == .aqua ? NSColor(white: 0.93, alpha: 1) : NSColor(white: 0.17, alpha: 1)).setFill()
                    NSRect(x: x, y: 24, width: colW - 8, height: rowH * CGFloat(styles.count)).fill()
                    for (r, style) in styles.enumerated() {
                        let img = render(style.0, items: items, compact: style.1)
                        let y = 24 + CGFloat(r) * rowH + (rowH - img.size.height) / 2
                        img.draw(in: NSRect(x: x + colW - 20 - img.size.width, y: y, width: img.size.width, height: img.size.height),
                                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    }
                }
                (["浅色菜单栏", "深色菜单栏"][c] as NSString).draw(at: NSPoint(x: x, y: 4),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
            }
            for (r, style) in styles.enumerated() {
                ((style.0.title + (style.1 ? " · 紧凑" : "")) as NSString).draw(at: NSPoint(x: 8, y: 24 + CGFloat(r) * rowH + 8),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor])
            }
            return true
        }
    }
}
