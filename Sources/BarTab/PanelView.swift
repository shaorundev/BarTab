import AppKit
import Charts
import SwiftUI
import BarTabCore

/// The window under the menu bar item. Everything is laid out flat: no tabs, no disclosure.
struct PanelView: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Only ticks while the panel is open; nothing redraws while it is closed.
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 0) {
                header(now: ctx.date)
                if model.menuBarWatcher.unreachable {
                    MenuBarNotice(model: model).padding(.bottom, 10)
                }
                VStack(spacing: 8) {
                    if model.loaded && model.visibleTools.isEmpty {
                        NothingFound(model: model).panelCard()
                    }
                    ForEach(model.visibleTools) { tool in
                        ToolRow(tool: tool, summary: model.summaries[tool], indexing: model.indexing.contains(tool), now: ctx.date)
                            .panelCard()
                    }
                }
                footer
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .frame(width: 640)
        }
        .background {
            if !Snapshot.isActive {
                PanelVisibility { visible in
                    if visible { model.system.start() } else { model.system.stop() }
                }
            }
        }
        .onAppear { model.system.start() }
        .onDisappear { model.system.stop() }
        .task {
            model.discoverFolders()
            await model.refreshAll()
        }
    }

    private func header(now: Date) -> some View {
        HStack(spacing: 6) {
            BrandMark(size: 22).help("BarTab")
            Spacer(minLength: 4)
            SystemStrip(s: model.system.now)
            Spacer(minLength: 4)
            Group {
                if let err = model.errorText {
                    Text(err).foregroundStyle(.red).lineLimit(1).help(err)
                } else if model.isIndexing {
                    HStack(spacing: 4) { ProgressView().controlSize(.mini); Text("读取中…") }
                } else {
                    Text(Format.updated(model.lastUpdate, now: now))
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            .frame(minWidth: 52, alignment: .trailing)
            Button {
                Task { await model.syncNow() }
            } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(PanelButtonStyle(shape: .circle))
            .disabled(model.isIndexing)
            .help("刷新：立即读取新的使用记录")
            .keyboardShortcut("r", modifiers: .command)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 10)
    }

    /// Opens a window of its own and puts the panel away, as a menu would.
    private func open(_ id: String) {
        dismiss()
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: id)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(AppInfo.version).font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1)
            Spacer()
            Button { open("details") } label: { Label("详情", systemImage: "chart.bar.xaxis") }
                .buttonStyle(PanelButtonStyle())
            Button { open("settings") } label: { Label("设置", systemImage: "gearshape") }
                .buttonStyle(PanelButtonStyle())
            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "power").frame(width: 14)
            }
            .buttonStyle(PanelButtonStyle())
            .help("退出 BarTab")
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}

extension View {
    /// A tool's card in the panel: a faint fill and hairline, like grouped content in macOS.
    func panelCard() -> some View {
        background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
    }
}

/// Quiet buttons that light up under the pointer.
struct PanelButtonStyle: ButtonStyle {
    enum Shape { case capsule, circle }
    var shape: Shape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        Inner(configuration: configuration, shape: shape)
    }

    private struct Inner: View {
        let configuration: Configuration
        let shape: Shape
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let fill = Color.primary.opacity(configuration.isPressed ? 0.14 : hover ? 0.09 : 0.05)
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(enabled ? (hover ? Color.primary : Color.secondary) : Color.secondary.opacity(0.5))
                .padding(.horizontal, shape == .capsule ? 10 : 0)
                .frame(height: 24)
                .background {
                    if shape == .capsule { Capsule().fill(fill) } else { Circle().fill(fill) }
                }
                .contentShape(Rectangle())
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
        }
    }
}

/// No tool to show: none has records on this Mac yet, or the user turned off all that do.
struct NothingFound: View {
    let model: AppModel

    var body: some View {
        let turnedOff = Tool.allCases.contains { model.hidden.contains($0) && model.summaries[$0]?.hasData == true }
        VStack(spacing: 6) {
            Image(systemName: "tray").font(.system(size: 22)).foregroundStyle(.tertiary)
            Text(turnedOff ? "有记录的工具都在设置里关掉了" : "还没有找到使用记录")
                .font(.system(size: 13, weight: .semibold))
            Text(turnedOff
                 ? "在 设置 → 工具顺序与显示 里重新打开。"
                 : "BarTab 读取 Antigravity、Codex 和 Claude Code 在这台 Mac 上的本地记录。用过其中任何一个后，它会自动出现在这里。")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 40)
    }
}

/// Shown while the menu bar item cannot be seen: why, and the two ways to fix it.
struct MenuBarNotice: View {
    let model: AppModel

    var body: some View {
        let removed = !model.menuBarWatcher.inserted
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "menubar.rectangle").font(.system(size: 15)).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(removed ? "BarTab 已从菜单栏移除" : "菜单栏放不下，BarTab 被系统隐藏了")
                    .font(.system(size: 12.5, weight: .semibold))
                Text(removed
                     ? "在这期间可以从 Dock 打开 BarTab。"
                     : "菜单栏图标太多时，macOS 会隐藏放不下的图标。在这期间可以从 Dock 打开 BarTab；换成更窄的样式，或按住 ⌘ 把不常用的图标拖出菜单栏，它就会回来。")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if removed {
                        Button("放回菜单栏") { model.menuBarWatcher.inserted = true }
                    } else if model.menuBarStyle != .totalCost {
                        Button("换成“今日合计”样式") { model.menuBarStyle = .totalCost }
                    } else if !model.menuBarCompact {
                        Button("改为紧凑显示") { model.menuBarCompact = true }
                    }
                }
                .controlSize(.small)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.orange.opacity(0.09)))
    }
}

/// This Mac at a glance: one quiet pill in the middle of the header.
struct SystemStrip: View {
    let s: SystemMonitor.Snapshot

    var body: some View {
        HStack(spacing: 0) {
            item("cpu", "CPU", Format.fraction(s.cpu), width: 30, help: "CPU 占用（全部核心）")
            sep
            item("memorychip", nil, s.memoryTotal > 0 ? Format.memory(s.memoryUsed, s.memoryTotal) : "–", width: 70,
                 help: "已用内存 / 总内存（与活动监视器的“已使用内存”一致）")
            if s.gpu != nil {
                sep
                item("cube.transparent", "GPU", Format.fraction(s.gpu), width: 30, help: "GPU 占用")
            }
            sep
            HStack(spacing: 2) {
                Image(systemName: "arrow.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.secondary)
                Text(Format.rate(s.down)).frame(width: 50, alignment: .leading)
                Image(systemName: "arrow.up").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.secondary)
                Text(Format.rate(s.up)).frame(width: 50, alignment: .leading)
            }
            .help("网络下载 / 上传速度（所有网络接口）")
            sep
            item("internaldrive", nil, s.diskTotal > 0 ? Format.bytes(s.diskFree) : "–", width: 44,
                 help: s.diskTotal > 0 ? "启动磁盘可用空间（共 \(Format.bytes(s.diskTotal))）" : "")
        }
        .font(.system(size: 11, weight: .medium))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.055)))
    }

    private var sep: some View {
        Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1, height: 10).padding(.horizontal, 6)
    }

    private func item(_ symbol: String, _ label: String?, _ value: String, width: CGFloat, help: String) -> some View {
        HStack(spacing: 4) {
            if let label {
                Text(label).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Text(value).frame(width: width, alignment: .leading)
        }
        .help(help)
    }
}

struct ToolRow: View {
    let tool: Tool
    let summary: ToolSummary?
    let indexing: Bool
    let now: Date

    /// Three bands that span both halves, so neither half is ever left with a gap:
    /// title | quota, then stats | trend (same height), then models | projects.
    static let bandHeight: CGFloat = 76
    static let columnGap: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: Self.columnGap) {
                titleLine.frame(maxWidth: .infinity)
                Group {
                    let quotas = (summary?.quotas ?? []).sorted { $0.windowMinutes < $1.windowMinutes }
                    if summary?.hasData != true || quotas.isEmpty {
                        Color.clear
                    } else if quotas.count == 1 {
                        QuotaLine(quota: quotas[0], color: tool.color, now: now)
                    } else {
                        HStack(spacing: 14) {
                            ForEach(quotas, id: \.windowMinutes) { QuotaChip(quota: $0, color: tool.color, now: now) }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 22)

            if let s = summary, s.hasData {
                HStack(alignment: .top, spacing: Self.columnGap) {
                    stats(s).frame(maxWidth: .infinity, alignment: .leading)
                    Trend(days: s.days, color: tool.color).frame(maxWidth: .infinity)
                }
                .frame(height: Self.bandHeight)

                HStack(alignment: .top, spacing: Self.columnGap) {
                    VStack(spacing: 2.5) { shareList("模型", s.models) }.frame(maxWidth: .infinity, alignment: .top)
                    VStack(spacing: 2.5) { shareList("项目", s.projects) }.frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                Text(indexing ? "正在读取…" : "这台 Mac 上还没有 \(tool.displayName) 的本地记录。")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(.leading, 31)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
    }

    private var titleLine: some View {
        HStack(spacing: 9) {
            Image(nsImage: AppIcons.icon(for: tool)).resizable().frame(width: 22, height: 22)
            Text(tool.displayName).font(.system(size: 13.5, weight: .semibold))
            Spacer()
            if let last = summary?.lastActivity {
                Text(Format.activity(last, now: now)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Two rows, three columns: today / this week / all history, for output and for cost.
    private func stats(_ s: ToolSummary) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 9) {
            GridRow {
                stat(Format.tokens(s.today.output), "今天输出")
                stat(Format.tokens(s.week.output), "本周输出")
                stat(Format.tokens(s.total.output), "累计输出")
            }
            GridRow {
                stat(cost(s.today), "今天 API 等价", tint: tool.color)
                stat(cost(s.week), "本周 API 等价")
                stat(cost(s.total), "累计 API 等价")
            }
        }
    }

    private func cost(_ t: Store.Totals) -> String {
        guard t.pricedRequests > 0 else { return t.requests > 0 ? "–" : "$0.00" }
        return Format.dollars(micros: t.costMicros)
    }

    private func stat(_ value: String, _ label: String, tint: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func shareList(_ label: String, _ items: [Share]) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { i, share in
            HStack(spacing: 8) {
                Text(i == 0 ? label : "").foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
                Text(share.name).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(i == 0 ? .primary : .secondary)
                Spacer(minLength: 6)
                Text(share.fraction < 0.01 ? "<1%" : "\(Int((share.fraction * 100).rounded()))%")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.system(size: 12))
        }
    }
}

/// Daily output over the last 30 days as a smooth line with a soft fill; this week is drawn
/// stronger. Hovering shows the exact value of a day in the caption.
struct Trend: View {
    let days: [DayOutput]
    let color: Color
    @State private var selected: Date?

    var body: some View {
        let peak = days.map(\.output).max() ?? 0
        let weekStart = days.first(where: \.inCurrentWeek)?.day
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                if let weekStart, let last = days.last?.day {
                    RectangleMark(xStart: .value("", weekStart), xEnd: .value("", last.addingTimeInterval(43200)))
                        .foregroundStyle(color.opacity(0.07))
                }
                ForEach(days, id: \.day) { d in
                    AreaMark(x: .value("日期", d.day), y: .value("输出", d.output))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [color.opacity(0.32), color.opacity(0.02)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("日期", d.day), y: .value("输出", d.output))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                if let sel = selectedDay {
                    RuleMark(x: .value("日期", sel.day)).foregroundStyle(Color.secondary.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    PointMark(x: .value("日期", sel.day), y: .value("输出", sel.output))
                        .foregroundStyle(color).symbolSize(28)
                } else if let today = days.last {
                    PointMark(x: .value("日期", today.day), y: .value("输出", today.output))
                        .foregroundStyle(color).symbolSize(22)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...max(1, Double(peak) * 1.08))
            .chartLegend(.hidden)
            .chartXSelection(value: $selected)
            .frame(maxHeight: .infinity)

            HStack {
                if let sel = selectedDay {
                    Text("\(sel.day.formatted(.dateTime.month().day().weekday()))  \(Format.tokens(sel.output))")
                        .foregroundStyle(.primary)
                } else {
                    Text("近 30 天每日输出")
                }
                Spacer()
                Text("峰值 \(Format.tokens(peak))")
            }
            .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var selectedDay: DayOutput? {
        guard let selected else { return nil }
        let cal = Calendar.current
        return days.first { cal.isDate($0.day, inSameDayAs: selected) }
    }
}

/// A quota on one line: name and percentage, a slim bar, and when it resets.
struct QuotaLine: View {
    let quota: QuotaWindow
    let color: Color
    let now: Date

    var body: some View {
        let expired = quota.resetsAt <= now
        HStack(spacing: 8) {
            // Words never truncate: the bar takes whatever width is left.
            Text(Format.windowName(quota.windowMinutes)).foregroundStyle(.secondary).fixedSize()
            if !expired {
                Text(Format.quotaValue(quota)).fontWeight(.semibold).monospacedDigit().fixedSize()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    if !expired {
                        Capsule().fill(color).frame(width: max(3, g.size.width * Format.quotaFraction(quota)))
                    }
                }
                .frame(height: 5)
                .frame(maxHeight: .infinity)
            }
            .frame(minWidth: 24)
            Text(expired ? "已重置，等待新数据" : Format.resetsIn(quota.resetsAt, now: now))
                .foregroundStyle(.secondary).fixedSize()
        }
        .font(.system(size: 12))
    }
}

/// A quota in half the width, for tools with two windows (Claude Code: 5 hours and 7 days).
struct QuotaChip: View {
    let quota: QuotaWindow
    let color: Color
    let now: Date

    var body: some View {
        let expired = quota.resetsAt <= now
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(Format.shortWindowName(quota.windowMinutes)).foregroundStyle(.secondary).fixedSize()
                Text(expired ? "已重置" : Format.quotaValue(quota)).fontWeight(.semibold).monospacedDigit().fixedSize()
                Spacer(minLength: 4)
                if !expired { Text(Format.shortResetsIn(quota.resetsAt, now: now)).foregroundStyle(.secondary).monospacedDigit() }
            }
            .font(.system(size: 11.5))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    if !expired {
                        Capsule().fill(color).frame(width: max(3, g.size.width * Format.quotaFraction(quota)))
                    }
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
    }
}

struct QuotaBar: View {
    let quota: QuotaWindow
    let color: Color
    let now: Date

    var body: some View {
        let expired = quota.resetsAt <= now
        VStack(spacing: 4) {
            HStack {
                Text(Format.windowName(quota.windowMinutes)).font(.system(size: 12))
                if !expired {
                    Text(Format.quotaValue(quota)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                }
                Spacer()
                // After a reset the old percentage is no longer true, and the new one is
                // unknown until the tool reports again: say exactly that.
                Text(expired ? "已重置，等待新数据" : Format.resetsIn(quota.resetsAt, now: now))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    if !expired {
                        Capsule().fill(color).frame(width: max(3, g.size.width * Format.quotaFraction(quota)))
                    }
                }
            }
            .frame(height: 5)
        }
    }
}

/// Tells whether the panel is actually on screen, so the system monitor samples only then.
/// A menu bar window is ordered out rather than destroyed, so onDisappear alone is not enough.
struct PanelVisibility: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> NSView { Probe(onChange: onChange) }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class Probe: NSView {
        let onChange: (Bool) -> Void
        private var observer: NSObjectProtocol?
        init(onChange: @escaping (Bool) -> Void) { self.onChange = onChange; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            guard let window else { return }
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self, weak window] _ in
                guard let window else { return }
                let visible = window.isVisible && window.occlusionState.contains(.visible)
                MainActor.assumeIsolated { self?.onChange(visible) }
            }
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}
