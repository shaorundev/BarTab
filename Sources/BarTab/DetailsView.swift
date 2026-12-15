import SwiftUI
import Charts
import BarTabCore

extension DetailPeriod {
    var title: String {
        switch self {
        case .today: return "今天"
        case .week: return "本周"
        case .last30: return "近 30 天"
        case .all: return "累计"
        }
    }
}

/// Surfaces of the details window, per appearance.
struct DashPalette {
    let page: Color, card: Color, sidebar: Color, hairline: Color, track: Color
    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            page = Color(white: 0.105); card = Color(white: 0.155); sidebar = Color(white: 0.13)
            hairline = Color.white.opacity(0.07); track = Color.white.opacity(0.08)
        } else {
            page = Color(red: 0.955, green: 0.957, blue: 0.965); card = .white; sidebar = Color(red: 0.93, green: 0.932, blue: 0.94)
            hairline = Color.black.opacity(0.06); track = Color.black.opacity(0.06)
        }
    }
}

// MARK: - Window

/// The details window: a sidebar of tools and a dashboard for the selected one.
struct DetailsView: View {
    let model: AppModel
    @State private var tool: Tool?
    @State private var period: DetailPeriod = .week
    @State private var details: ToolDetails?

    init(model: AppModel, initialTool: Tool? = nil, initialPeriod: DetailPeriod = .week) {
        self.model = model
        _tool = State(initialValue: initialTool)
        _period = State(initialValue: initialPeriod)
    }

    var body: some View {
        let selected = tool ?? model.visibleTools.first ?? .antigravity
        let current = details.flatMap { $0.tool == selected && $0.period == period ? $0 : nil }
        DetailsPage(model: model, selected: selected, details: current, period: $period, scrolls: true) { tool = $0 }
            .frame(minWidth: 1000, idealWidth: 1060, minHeight: 640, idealHeight: 800)
            .task(id: "\(selected.rawValue)-\(period.rawValue)-\(model.lastUpdate?.timeIntervalSince1970 ?? 0)") {
                details = await model.details(selected, period: period)
            }
    }
}

/// Sidebar plus dashboard, edge to edge: the window has no title bar strip, its buttons sit on
/// the translucent sidebar, and the dashboard's header stays put as a translucent bar while the
/// cards scroll under it. `scrolls` is off for snapshots, which render the whole height.
struct DetailsPage: View {
    let model: AppModel
    let selected: Tool
    let details: ToolDetails?
    @Binding var period: DetailPeriod
    var scrolls: Bool
    let pick: (Tool) -> Void
    @Environment(\.colorScheme) private var scheme

    static let headerHeight: CGFloat = 92

    var body: some View {
        let palette = DashPalette(scheme)
        HStack(spacing: 0) {
            DetailsSidebar(model: model, selected: selected, pick: pick)
                .frame(maxHeight: .infinity, alignment: .top)
                .background {
                    if scrolls { VisualEffect(material: .sidebar) } else { palette.sidebar }
                }
            Rectangle().fill(palette.hairline).frame(width: 1)
            Group {
                if scrolls {
                    ZStack(alignment: .top) {
                        ScrollView {
                            Dashboard(tool: selected, details: details, period: $period, showsHeader: false)
                                .padding(.top, Self.headerHeight - 8)
                        }
                        .scrollIndicators(Demo.isActive ? .never : .automatic)
                        header
                            .background(VisualEffect(material: .headerView, blending: .withinWindow).opacity(0.97))
                            .overlay(alignment: .bottom) { Rectangle().fill(palette.hairline).frame(height: 1) }
                    }
                } else {
                    VStack(spacing: 0) {
                        header
                        Dashboard(tool: selected, details: details, period: $period, showsHeader: false)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.page)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        DashHeader(tool: selected, details: details, period: $period)
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .frame(height: Self.headerHeight, alignment: .center)
    }
}

// MARK: - Sidebar

struct DetailsSidebar: View {
    let model: AppModel
    let selected: Tool
    let pick: (Tool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                BrandMark(size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text("BarTab").font(.system(size: 14, weight: .semibold))
                    Text("用量详情").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8).padding(.top, 40).padding(.bottom, 18)

            Text("工具").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.bottom, 4)

            ForEach(model.visibleTools) { t in
                let on = t == selected
                Button { pick(t) } label: {
                    HStack(spacing: 10) {
                        Image(nsImage: AppIcons.icon(for: t)).resizable().frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.displayName).font(.system(size: 13, weight: on ? .semibold : .medium))
                            if let s = model.summaries[t], s.hasData {
                                Text("今天 \(Format.dollars(micros: s.today.costMicros))")
                                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(on ? t.color.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Text("BarTab \(AppInfo.version)").font(.system(size: 10.5)).foregroundStyle(.tertiary)
                .padding(.horizontal, 10).padding(.bottom, 4)
        }
        .padding(.horizontal, 12).padding(.bottom, 12)
        .frame(width: 220)
    }
}

// MARK: - Dashboard

/// The tool's name, how recent its records are, and the period switch.
struct DashHeader: View {
    let tool: Tool
    let details: ToolDetails?
    @Binding var period: DetailPeriod

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: AppIcons.icon(for: tool)).resizable().frame(width: 38, height: 38)
                .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(tool.displayName).font(.system(size: 21, weight: .bold))
                HStack(spacing: 6) {
                    if let last = details?.lastActivity {
                        let recent = Date().timeIntervalSince(last) < 600
                        Circle().fill(recent ? Color.green : Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                        Text(Format.activity(last, now: Date()))
                    }
                    if let first = details?.firstActivity {
                        Text("·").foregroundStyle(.tertiary)
                        Text("本机记录自 \(first.formatted(.dateTime.year().month().day()))")
                    }
                }
                .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            PeriodSwitch(period: $period, color: tool.color)
        }
    }
}


struct Dashboard: View {
    let tool: Tool
    let details: ToolDetails?
    @Binding var period: DetailPeriod
    var showsHeader = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsHeader { DashHeader(tool: tool, details: details, period: $period).padding(.bottom, 4) }
            if let d = details {
                if d.requests == 0 {
                    DashCard { EmptyState(period: d.period) }
                } else {
                    kpis(d)
                    HStack(alignment: .top, spacing: 16) {
                        DashCard("费用走势", trailing: d.hourly ? "按小时" : "按天") { TrendChart(details: d, color: tool.color) }
                            .frame(maxHeight: .infinity)
                        DashCard("费用组成") { Composition(details: d, color: tool.color) }
                            .frame(width: 320).frame(maxHeight: .infinity)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 16) {
                        DashCard("按模型", trailing: "\(d.models.count) 个") { Ranking(rows: d.models, total: d.cost.total, color: tool.color) }
                            .fixedSize(horizontal: false, vertical: true)
                        DashCard("按项目", trailing: "\(d.projects.count) 个") { Ranking(rows: d.projects, total: d.cost.total, color: tool.color) }
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    DashCard("计算说明") { Notes(details: d) }
                }
            } else {
                DashCard { ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 120) }
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 24)
    }

    // MARK: KPI row

    private func kpis(_ d: ToolDetails) -> some View {
        let prompt = d.input + d.cacheWrite5m + d.cacheWrite1h + d.cacheRead
        let costSub: String = {
            if d.hourly {
                guard let peak = d.series.max(by: { $0.micros < $1.micros }), peak.micros > 0 else { return " " }
                return "高峰 \(peak.start.formatted(.dateTime.hour())) · \(money(peak.micros))"
            }
            let elapsed = d.series.filter { $0.start <= Date() }.count
            return "日均 \(money(d.cost.total / Double(max(elapsed, 1))))"
        }()
        return HStack(spacing: 16) {
            KPI(icon: "dollarsign", label: "\(d.period.title) API 等价", value: money(d.cost.total), sub: costSub, color: tool.color, hero: true)
            KPI(icon: "arrow.left.arrow.right", label: "请求", value: Format.count(d.requests),
                sub: d.pricedRequests > 0 ? "平均每次 \(money(d.cost.total / Double(d.pricedRequests)))" : " ", color: tool.color)
            KPI(icon: "arrow.down.to.line", label: "输入 Token", value: Format.tokens(prompt),
                sub: prompt > 0 ? "缓存命中 \(Int((Double(d.cacheRead) / Double(prompt) * 100).rounded()))%" : " ", color: tool.color)
            KPI(icon: "arrow.up.to.line", label: "输出 Token", value: Format.tokens(d.output),
                sub: d.thinking > 0 ? "其中思考 \(Format.tokens(d.thinking))" : "平均每次 \(Format.tokens(d.output / max(d.requests, 1)))",
                color: tool.color)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Pieces

struct DashCard<Content: View>: View {
    var title: String?
    var trailing: String?
    var content: Content
    @Environment(\.colorScheme) private var scheme

    init(_ title: String? = nil, trailing: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.trailing = trailing; self.content = content()
    }

    var body: some View {
        let palette = DashPalette(scheme)
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    if let trailing { Text(trailing).font(.system(size: 11.5)).foregroundStyle(.secondary) }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.hairline))
        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.035), radius: 8, y: 2)
    }
}

struct KPI: View {
    let icon: String, label: String, value: String, sub: String
    let color: Color
    var hero = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = DashPalette(scheme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hero ? Color.white.opacity(0.92) : color.opacity(0.13)))
                Text(label).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hero ? Color.white.opacity(0.88) : Color.secondary)
            }
            Text(value).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(hero ? Color.white : Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(sub).font(.system(size: 11.5)).monospacedDigit()
                .foregroundStyle(hero ? Color.white.opacity(0.8) : Color.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(
                hero ? AnyShapeStyle(LinearGradient(colors: [color, Color(nsColor: NSColor(color).blended(withFraction: 0.2, of: .black) ?? NSColor(color))], startPoint: .topLeading, endPoint: .bottomTrailing))
                     : AnyShapeStyle(palette.card))
        }
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(hero ? .clear : palette.hairline))
        .shadow(color: hero ? color.opacity(0.28) : .black.opacity(scheme == .dark ? 0 : 0.035), radius: hero ? 10 : 8, y: hero ? 4 : 2)
    }
}

struct TrendChart: View {
    let details: ToolDetails
    let color: Color
    @State private var hover: Date?

    var body: some View {
        let points = details.series
        let unit: Calendar.Component = details.hourly ? .hour : .day
        let dense = points.count > 45
        let selected = hover.flatMap { h in points.min { abs($0.start.timeIntervalSince(h)) < abs($1.start.timeIntervalSince(h)) } }
        Chart {
            ForEach(points) { p in
                if dense {
                    AreaMark(x: .value("时间", p.start, unit: unit), y: .value("费用", p.micros / 1e6))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [color.opacity(0.32), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("时间", p.start, unit: unit), y: .value("费用", p.micros / 1e6))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 2))
                } else {
                    BarMark(x: .value("时间", p.start, unit: unit), y: .value("费用", p.micros / 1e6), width: .ratio(0.62))
                        .foregroundStyle(LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(4)
                        .opacity(selected == nil || selected?.start == p.start ? 1 : 0.45)
                }
            }
            if let s = selected {
                RuleMark(x: .value("时间", s.start, unit: unit))
                    .foregroundStyle(Color.secondary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(details.hourly ? s.start.formatted(.dateTime.hour()) : s.start.formatted(.dateTime.month().day().weekday()))
                                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                            Text(money(s.micros)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                            Text("\(Format.count(s.requests)) 次 · 输出 \(Format.tokens(s.output))").font(.system(size: 10.5)).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.regularMaterial))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
                    }
            }
        }
        .chartXSelection(value: $hover)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [2, 3])).foregroundStyle(Color.secondary.opacity(0.3))
                AxisValueLabel {
                    if let d = v.as(Double.self) { Text(d == 0 ? "$0" : d >= 10 ? "$\(Int(d))" : String(format: "$%.1f", d)).font(.system(size: 10)) }
                }
            }
        }
        .chartXAxis {
            if details.hourly {
                AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                    AxisValueLabel(format: .dateTime.hour(), centered: false).font(.system(size: 10))
                }
            } else if points.count <= 7 {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true).font(.system(size: 10))
                }
            } else {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day(), centered: true).font(.system(size: 10))
                }
            }
        }
        .frame(minHeight: 220, maxHeight: .infinity)
    }
}

struct Composition: View {
    let details: ToolDetails
    let color: Color

    private struct Part: Identifiable {
        let name: String, tokens: Int64, micros: Double, shade: Double, note: String?
        var id: String { name }
    }

    var body: some View {
        let d = details
        let all = [
            Part(name: "输出", tokens: d.output, micros: d.cost.output, shade: 1.0,
                 note: d.thinking > 0 ? "含思考 \(Format.tokens(d.thinking))" : nil),
            Part(name: "未缓存输入", tokens: d.input, micros: d.cost.input, shade: 0.72, note: nil),
            Part(name: "缓存写入", tokens: d.cacheWrite5m + d.cacheWrite1h, micros: d.cost.cacheWrite, shade: 0.48,
                 note: d.cacheWrite1h > 0 ? "1 小时 \(Format.tokens(d.cacheWrite1h)) · 5 分钟 \(Format.tokens(d.cacheWrite5m))" : nil),
            Part(name: "缓存读取", tokens: d.cacheRead, micros: d.cost.cacheRead, shade: 0.28, note: nil),
        ]
        let parts = all.filter { $0.tokens > 0 }
        let total = max(d.cost.total, 1)
        VStack(spacing: 16) {
            Chart(parts) { p in
                SectorMark(angle: .value("费用", max(p.micros, 0.0001)), innerRadius: .ratio(0.66), angularInset: 1.5)
                    .cornerRadius(3)
                    .foregroundStyle(color.opacity(p.shade))
            }
            .frame(width: 150, height: 150)
            .overlay {
                VStack(spacing: 1) {
                    Text(money(d.cost.total)).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text("合计").font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 10) {
                ForEach(parts) { p in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        RoundedRectangle(cornerRadius: 2.5).fill(color.opacity(p.shade)).frame(width: 9, height: 9)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).font(.system(size: 12.5))
                            Text(Format.tokens(p.tokens) + " token").font(.system(size: 10.5)).foregroundStyle(.secondary)
                            if let note = p.note { Text(note).font(.system(size: 10.5)).foregroundStyle(.tertiary) }
                        }
                        Spacer(minLength: 6)
                        Text(money(p.micros)).font(.system(size: 12.5, weight: .medium)).monospacedDigit()
                        Text(share(p.micros / total)).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                            .frame(width: 34, alignment: .trailing)
                    }
                }
            }
        }
    }
}

struct Ranking: View {
    let rows: [DetailRow]
    let total: Double
    let color: Color
    var limit = 6
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = DashPalette(scheme)
        let shown = Array(rows.prefix(limit))
        let rest = rows.dropFirst(limit)
        let top = max(shown.compactMap(\.micros).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 13) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(i == 0 ? color : Color.secondary).frame(width: 12, alignment: .leading)
                        Text(r.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        if let m = r.micros {
                            Text(money(m)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                            Text(share(m / max(total, 1))).font(.system(size: 10.5)).foregroundStyle(.secondary).monospacedDigit()
                                .frame(width: 32, alignment: .trailing)
                        } else {
                            Text("无公开单价").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        }
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.track)
                            if let m = r.micros, m > 0 {
                                Capsule().fill(LinearGradient(colors: [color.opacity(0.75), color], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(4, g.size.width * m / top))
                            }
                        }
                    }
                    .frame(height: 5)
                    .padding(.leading, 20)
                    Text("\(Format.count(r.requests)) 次 · 输入 \(Format.tokens(r.prompt)) · 输出 \(Format.tokens(r.output))")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary).monospacedDigit()
                        .padding(.leading, 20)
                }
            }
            if !rest.isEmpty {
                let micros = rest.reduce(0) { $0 + ($1.micros ?? 0) }
                HStack {
                    Text("其余 \(rest.count) 个").font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Format.count(rest.reduce(0) { $0 + $1.requests })) 次 · \(money(micros))")
                        .font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(.leading, 20)
            }
        }
    }
}

struct Notes: View {
    let details: ToolDetails

    var body: some View {
        let d = details
        var lines: [(String, String)] = [
            ("dollarsign.circle", "API 等价：每次请求按官网 API 标准单价折算（单价核对于 \(d.pricingChecked)），不是订阅实际支付的金额。"),
            ("square.stack.3d.up", "输入包括未缓存输入、缓存写入和缓存读取；输出包括思考 / 推理 token。"),
        ]
        if let first = d.firstActivity {
            lines.append(("calendar", "本机记录从 \(first.formatted(.dateTime.year().month().day())) 开始，“累计”从这一天算起。"))
        }
        for u in d.unpriced {
            lines.append(("exclamationmark.circle", "未计入费用：\(u.name)（\(Format.count(u.requests)) 次请求），官网没有公开单价。"))
        }
        if d.tool == .antigravity {
            lines.append(("info.circle", "Antigravity 不单独记录缓存写入，这部分按未缓存输入计价。"))
        }
        if d.tool == .claudeCode {
            lines.append(("archivebox", "Claude Code 会定期清理旧日志，BarTab 的本地库会保留已读到的历史。"))
        }
        return VStack(alignment: .leading, spacing: 9) {
            ForEach(lines, id: \.1) { icon, text in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: icon).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 14)
                    Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct EmptyState: View {
    let period: DetailPeriod

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray").font(.system(size: 28, weight: .light)).foregroundStyle(.tertiary)
            Text("\(period.title)没有记录").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }
}

/// A segmented switch drawn by hand (renders in snapshots).
struct PeriodSwitch: View {
    @Binding var period: DetailPeriod
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = DashPalette(scheme)
        HStack(spacing: 2) {
            ForEach(DetailPeriod.allCases) { p in
                let on = p == period
                Button { period = p } label: {
                    Text(p.title)
                        .font(.system(size: 12, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                        .padding(.horizontal, 13).padding(.vertical, 6)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.card)
                                    .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.track))
    }
}

private func money(_ micros: Double) -> String {
    Format.dollars(micros: Int64(micros.rounded()))
}

private func share(_ f: Double) -> String {
    f > 0 && f < 0.01 ? "<1%" : "\(Int((f * 100).rounded()))%"
}
