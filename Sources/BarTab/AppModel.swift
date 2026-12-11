import AppKit
import Observation
import BarTabCore

@MainActor
@Observable
final class AppModel {
    private(set) var summaries: [Tool: ToolSummary] = [:]
    private(set) var indexing: Set<Tool> = []
    private(set) var lastUpdate: Date?
    private(set) var errorText: String?
    private(set) var pricingChecked: String = PricingTable.bundled.checked
    let system = SystemMonitor()
    let menuBarGuard = MenuBarGuard()

    var order: [Tool] { didSet { savePrefs() } }
    var menuBarStyle: MenuBarStyle {
        didSet { UserDefaults.standard.set(menuBarStyle.rawValue, forKey: "menuBarStyle") }
    }
    /// Moves forward when something time-based changes (a tool goes idle, a quota resets).
    private(set) var clock = Date()

    var hidden: Set<Tool> { didSet { savePrefs() } }

    var visibleTools: [Tool] { order.filter { !hidden.contains($0) } }

    @ObservationIgnored private var engine: UsageEngine?
    @ObservationIgnored private var watcher: FileWatcher?
    @ObservationIgnored private var pending: [Tool: Task<Void, Never>] = [:]
    @ObservationIgnored private var resetTimer: Timer?

    init() {
        let d = UserDefaults.standard
        let saved = (d.array(forKey: "toolOrder") as? [Int])?.compactMap(Tool.init(rawValue:)) ?? []
        order = saved + Tool.defaultOrder.filter { !saved.contains($0) }
        hidden = Set((d.array(forKey: "hiddenTools") as? [Int])?.compactMap(Tool.init(rawValue:)) ?? [])
        menuBarStyle = d.string(forKey: "menuBarStyle").flatMap(MenuBarStyle.init(rawValue:)) ?? .todayCost
        Task(priority: .utility) { await self.start() }
        if !Snapshot.isActive { menuBarGuard.start() }
        if CommandLine.arguments.contains("--preview") { PreviewWindow.show(model: self) }
        Snapshot.runIfRequested(model: self)
    }

    private func savePrefs() {
        UserDefaults.standard.set(order.map(\.rawValue), forKey: "toolOrder")
        UserDefaults.standard.set(hidden.map(\.rawValue), forKey: "hiddenTools")
    }

    private func start() async {
        do {
            engine = try UsageEngine(storePath: try Store.defaultPath())
        } catch {
            errorText = "无法打开数据库：\(error)"
            return
        }
        await refreshAll()                       // show what is already stored right away
        guard let engine else { return }
        for tool in order {                      // then read what is new, tool by tool
            indexing.insert(tool)
            await engine.sync(tool)
            indexing.remove(tool)
            await refresh(tool)
        }
        var byRoot: [String: Tool] = [:]
        for (tool, roots) in engine.watchedRoots { for r in roots { byRoot[r] = tool } }
        watcher = FileWatcher(roots: byRoot) { [weak self] tool in
            Task { @MainActor in self?.scheduleSync(tool) }
        }
    }

    /// Coalesces bursts of file events: one sync per tool, a moment after writing stops.
    private func scheduleSync(_ tool: Tool) {
        pending[tool]?.cancel()
        pending[tool] = Task(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, let engine = self.engine else { return }
            await engine.sync(tool)
            await self.refresh(tool)
        }
    }

    func details(_ tool: Tool, period: DetailPeriod) async -> ToolDetails? {
        guard let engine else { return nil }
        return try? await engine.details(tool, period: period)
    }

    /// Cheap: a handful of indexed queries. Called when the panel opens so "today" stays right.
    func refreshAll() async {
        for tool in Tool.allCases { await refresh(tool) }
    }

    private func refresh(_ tool: Tool) async {
        guard let engine else { return }
        do {
            let s = try await engine.summary(tool)
            if summaries[tool] != s { summaries[tool] = s }
            lastUpdate = Date()
        } catch {
            errorText = "\(tool.displayName)：\(error)"
        }
        scheduleResetRefresh()
    }

    /// The menu bar must not keep showing a window's percentage after it resets, nor yesterday's
    /// numbers after midnight: wake once at the next such moment (and only then).
    private func scheduleResetRefresh() {
        let resets = summaries.values.flatMap(\.quotas).map(\.resetsAt)
        // "Today" in the menu bar starts over at midnight even when nothing is running.
        let midnight = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime)
        let next = (resets + [midnight].compactMap { $0 }).filter { $0 > Date() }.min()
        resetTimer?.invalidate()
        guard let next else { return }
        let t = Timer(fire: next.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.clock = Date()
                await self?.refreshAll()
            }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        resetTimer = t
    }

    /// The visible tools that have any data, for the menu bar. Quota: exact, current windows only,
    /// the fullest one per tool.
    var menuBarItems: [MenuBarItem] {
        let now = max(clock, Date())
        return visibleTools.compactMap { tool in
            guard let s = summaries[tool], s.hasData else { return nil }
            return MenuBarItem(
                tool: tool,
                todayOutput: s.today.output,
                todayCostMicros: s.today.costMicros,
                quota: s.quotas.filter { $0.resetsAt > now }.max(by: { $0.usedPercent < $1.usedPercent })
            )
        }
    }

    var isIndexing: Bool { !indexing.isEmpty }
}
