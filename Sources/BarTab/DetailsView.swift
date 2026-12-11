import SwiftUI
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

/// The details window: one tool at a time, picked in the sidebar.
struct DetailsView: View {
    let model: AppModel
    @State private var tool: Tool?
    @State private var period: DetailPeriod = .week
    @State private var details: ToolDetails?

    var body: some View {
        let selected = tool ?? model.visibleTools.first ?? .antigravity
        HStack(spacing: 0) {
            DetailsSidebar(tools: model.visibleTools, selected: selected) { tool = $0 }
            Divider()
            ScrollView {
                if let details, details.tool == selected, details.period == period {
                    DetailsContent(details: details, period: $period)
                } else {
                    DetailsContent.placeholder(tool: selected, period: $period)
                }
            }
        }
        .frame(width: 800, height: 640)
        .task(id: "\(selected.rawValue)-\(period.rawValue)-\(model.lastUpdate?.timeIntervalSince1970 ?? 0)") {
            details = await model.details(selected, period: period)
        }
    }
}

struct DetailsSidebar: View {
    let tools: [Tool]
    let selected: Tool
    let pick: (Tool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(tools) { t in
                Button { pick(t) } label: {
                    HStack(spacing: 8) {
                        Image(nsImage: AppIcons.icon(for: t)).resizable().frame(width: 20, height: 20)
                        Text(t.displayName).font(.system(size: 13, weight: t == selected ? .semibold : .regular))
                        Spacer()
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 7).fill(t == selected ? t.color.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(10)
        .frame(width: 180)
        .background(Color.primary.opacity(0.03))
    }
}

struct DetailsContent: View {
    let details: ToolDetails?
    let tool: Tool
    @Binding var period: DetailPeriod

    init(details: ToolDetails, period: Binding<DetailPeriod>) {
        self.details = details; self.tool = details.tool; self._period = period
    }
    private init(tool: Tool, period: Binding<DetailPeriod>) {
        self.details = nil; self.tool = tool; self._period = period
    }
    static func placeholder(tool: Tool, period: Binding<DetailPeriod>) -> DetailsContent {
        DetailsContent(tool: tool, period: period)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            if let d = details {
                if d.requests == 0 {
                    Text("这段时间没有记录。").foregroundStyle(.secondary)
                } else {
                    composition(d)
                    breakdown("按模型", d.models, limit: 12)
                    breakdown("按项目", d.projects, limit: 12)
                    notes(d)
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Image(nsImage: AppIcons.icon(for: tool)).resizable().frame(width: 26, height: 26)
                Text(tool.displayName).font(.system(size: 19, weight: .semibold))
                Spacer()
                PeriodSwitch(period: $period, color: tool.color)
            }
            if let d = details, d.requests > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(money(d.cost.total)).font(.system(size: 28, weight: .semibold)).monospacedDigit()
                        Text("\(d.period.title) API 等价").font(.caption).foregroundStyle(.secondary)
                    }
                    headerStat(Format.count(d.requests), "请求")
                    headerStat(Format.tokens(d.input + d.cacheWrite5m + d.cacheWrite1h + d.cacheRead), "输入")
                    headerStat(Format.tokens(d.output), "输出")
                }
            }
        }
    }

    private func headerStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 17, weight: .semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Cost by kind of token

    private func composition(_ d: ToolDetails) -> some View {
        let total = max(d.cost.total, 1)
        let all: [(String, String, Double, String?)] = [
            ("未缓存输入", Format.tokens(d.input), d.cost.input, nil),
            ("缓存写入", Format.tokens(d.cacheWrite5m + d.cacheWrite1h), d.cost.cacheWrite,
             d.cacheWrite5m + d.cacheWrite1h > 0 ? "5 分钟 \(Format.tokens(d.cacheWrite5m)) · 1 小时 \(Format.tokens(d.cacheWrite1h))" : nil),
            ("缓存读取", Format.tokens(d.cacheRead), d.cost.cacheRead, nil),
            ("输出", Format.tokens(d.output), d.cost.output, d.thinking > 0 ? "其中思考 \(Format.tokens(d.thinking))" : nil),
        ]
        // A tool that never reports cache writes gets no empty row for them.
        let rows = all.filter { $0.0 != "缓存写入" || d.cacheWrite5m + d.cacheWrite1h > 0 }
        return section("费用组成") {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    header("种类"); header("Token").gridColumnAlignment(.trailing)
                    header("费用").gridColumnAlignment(.trailing); header("占比")
                }
                ForEach(rows, id: \.0) { name, tokens, micros, sub in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name)
                            if let sub { Text(sub).font(.caption).foregroundStyle(.secondary) }
                        }
                        Text(tokens).monospacedDigit()
                        Text(money(micros)).monospacedDigit()
                        ShareBar(fraction: micros / total, color: tool.color)
                    }
                }
                Divider().gridCellUnsizedAxes(.horizontal)
                GridRow {
                    Text("合计").fontWeight(.semibold)
                    Text(Format.tokens(d.input + d.cacheWrite5m + d.cacheWrite1h + d.cacheRead + d.output)).monospacedDigit()
                    Text(money(d.cost.total)).fontWeight(.semibold).monospacedDigit()
                    Color.clear.frame(height: 1)
                }
            }
            .font(.system(size: 13))
        }
    }

    // MARK: By model / by project

    private func breakdown(_ title: String, _ rows: [DetailRow], limit: Int) -> some View {
        let shown = Array(rows.prefix(limit))
        let rest = rows.dropFirst(limit)
        return section(title) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                GridRow {
                    header("名称"); header("请求").gridColumnAlignment(.trailing)
                    header("输入").gridColumnAlignment(.trailing); header("输出").gridColumnAlignment(.trailing)
                    header("费用").gridColumnAlignment(.trailing)
                }
                ForEach(shown) { r in
                    GridRow {
                        Text(r.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 260, alignment: .leading)
                        Text(Format.count(r.requests)).monospacedDigit()
                        Text(Format.tokens(r.prompt)).monospacedDigit()
                        Text(Format.tokens(r.output)).monospacedDigit()
                        Text(r.micros.map(money) ?? "无公开单价").monospacedDigit()
                            .foregroundStyle(r.micros == nil ? .secondary : .primary)
                    }
                }
                if !rest.isEmpty {
                    GridRow {
                        Text("其余 \(rest.count) 个").foregroundStyle(.secondary)
                        Text(Format.count(rest.reduce(0) { $0 + $1.requests })).monospacedDigit().foregroundStyle(.secondary)
                        Text(Format.tokens(rest.reduce(0) { $0 + $1.prompt })).monospacedDigit().foregroundStyle(.secondary)
                        Text(Format.tokens(rest.reduce(0) { $0 + $1.output })).monospacedDigit().foregroundStyle(.secondary)
                        Text(money(rest.reduce(0) { $0 + ($1.micros ?? 0) })).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            .font(.system(size: 13))
        }
    }

    // MARK: Notes

    private func notes(_ d: ToolDetails) -> some View {
        var lines: [String] = []
        if let first = d.firstActivity {
            lines.append("本机记录从 \(first.formatted(.dateTime.year().month().day())) 开始，“累计”从这一天算起。")
        }
        lines.append("API 等价：每次请求按官网 API 标准单价折算（单价核对于 \(d.pricingChecked)），不是订阅实际支付的金额。")
        lines.append("输入包括未缓存输入、缓存写入和缓存读取；输出包括思考 / 推理 token。")
        for u in d.unpriced {
            lines.append("未计入费用：\(u.name)（\(Format.count(u.requests)) 次请求），官网没有公开单价。")
        }
        if tool == .antigravity {
            lines.append("Antigravity 不单独记录缓存写入，这部分按未缓存输入计价。")
        }
        if tool == .claudeCode {
            lines.append("Claude Code 会定期清理旧日志，BarTab 的本地库会保留已读到的历史。")
        }
        return section("说明") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("·")
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    // MARK: Pieces

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 14, weight: .semibold))
            content()
        }
    }

    private func header(_ s: String) -> some View {
        Text(s).font(.system(size: 11.5)).foregroundStyle(.secondary)
    }

    private func money(_ micros: Double) -> String {
        Format.dollars(micros: Int64(micros.rounded()))
    }
}

/// A segmented switch drawn by hand (renders in snapshots, tinted with the tool's color).
struct PeriodSwitch: View {
    @Binding var period: DetailPeriod
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DetailPeriod.allCases) { p in
                Button { period = p } label: {
                    Text(p.title)
                        .font(.system(size: 12, weight: p == period ? .semibold : .regular))
                        .foregroundStyle(p == period ? Color.primary : Color.secondary)
                        .padding(.horizontal, 11).padding(.vertical, 4)
                        .background(Capsule().fill(p == period ? color.opacity(0.18) : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }
}

struct ShareBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule().fill(color).frame(width: fraction > 0 ? max(3, g.size.width * min(1, fraction)) : 0)
                }
            }
            .frame(width: 140, height: 6)
            Text(fraction > 0 && fraction < 0.01 ? "<1%" : "\(Int((fraction * 100).rounded()))%")
                .font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: 36, alignment: .trailing)
        }
    }
}
