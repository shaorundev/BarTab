import Foundation

public struct Share: Sendable, Equatable {
    public var name: String
    public var fraction: Double
}

public struct DayOutput: Sendable, Equatable {
    public var day: Date
    public var output: Int64
    public var inCurrentWeek: Bool
}

/// Everything the panel shows for one tool.
public struct ToolSummary: Sendable, Equatable {
    public var tool: Tool
    public var hasData: Bool
    public var lastActivity: Date?
    public var firstActivity: Date?
    public var today: Store.Totals
    public var week: Store.Totals
    /// Everything in the local history, since `firstActivity`.
    public var total: Store.Totals
    /// The last `ToolSummary.dayCount` local days, oldest first.
    public var days: [DayOutput]
    /// This week's largest models and projects by output, at most `ToolSummary.listLength` each.
    public var models: [Share]
    public var projects: [Share]
    /// Models with no public price (left out of the cost): this week, and in all history.
    public var unpricedThisWeek: [String]
    public var unpricedModels: [String]
    /// Windows reported by the tool itself, newest observation of each.
    public var quotas: [QuotaWindow]

    public static let dayCount = 30
    public static let listLength = 3
}

/// The time spans the details window offers.
public enum DetailPeriod: String, CaseIterable, Identifiable, Sendable {
    case today, week, last30, all
    public var id: String { rawValue }
}

/// One line of a breakdown (a model or a project).
public struct DetailRow: Sendable, Equatable, Identifiable {
    public var name: String
    public var requests: Int64 = 0
    /// Every input token: uncached, cache writes and cache reads.
    public var prompt: Int64 = 0
    public var output: Int64 = 0
    /// nil when no request of this line has a public price.
    public var micros: Double?
    public var id: String { name }
}

/// One bar of the details window's cost chart: an hour (today) or a day.
public struct DetailPoint: Sendable, Equatable, Identifiable {
    public var start: Date
    public var micros: Double = 0
    public var requests: Int64 = 0
    public var output: Int64 = 0
    public var id: Date { start }
}

/// Everything the details window shows for one tool and one period.
public struct ToolDetails: Sendable, Equatable {
    public var tool: Tool
    public var period: DetailPeriod
    public var since: Date
    public var firstActivity: Date?
    public var requests: Int64 = 0
    public var pricedRequests: Int64 = 0
    // Tokens of all requests.
    public var input: Int64 = 0
    public var cacheWrite5m: Int64 = 0
    public var cacheWrite1h: Int64 = 0
    public var cacheRead: Int64 = 0
    public var output: Int64 = 0
    public var thinking: Int64 = 0
    /// Cost of the priced requests, by kind of token.
    public var cost = PricingTable.CostParts()
    public var models: [DetailRow] = []
    public var projects: [DetailRow] = []
    /// Models without a public price and how many requests they made.
    public var unpriced: [DetailRow] = []
    public var pricingChecked: String = ""
    /// Cost over the period, oldest first, with empty hours or days included.
    public var series: [DetailPoint] = []
    /// True when `series` is by hour (today), false when by day.
    public var hourly = false
    public var lastActivity: Date?
}

/// Owns the database. All reading of logs and all queries go through here, one at a time.
public actor UsageEngine {
    public let store: Store
    public let pricing: PricingTable
    public let sources: [Tool: any UsageSource]

    public init(storePath: String, pricing: PricingTable = .bundled, sources: [any UsageSource]? = nil) throws {
        store = try Store(path: storePath)
        self.pricing = pricing
        let list = sources ?? [AntigravitySource(), CodexSource(), ClaudeCodeSource()]
        self.sources = Dictionary(list.map { ($0.tool, $0) }, uniquingKeysWith: { a, _ in a })
        if try store.meta("pricing_version") != pricing.version {
            try store.repriceAll(pricing)
            try store.setMeta("pricing_version", pricing.version)
        }
        // A fixed parser re-reads that tool's logs from the start; stored rows dedupe.
        for (tool, version) in Self.parserVersions where try store.meta("parser_version_\(tool.rawValue)") != "\(version)" {
            try store.forgetFileStates(tool)
            try store.deleteEmptyRequests(tool)
            try store.setMeta("parser_version_\(tool.rawValue)", "\(version)")
        }
    }

    /// Bump a tool's number when its parser changes in a way that needs old logs read again.
    static let parserVersions: [Tool: Int] = [.antigravity: 3, .codex: 2, .claudeCode: 1]

    public nonisolated var watchedRoots: [Tool: [String]] {
        sources.mapValues(\.roots)
    }

    /// Reads whatever is new for one tool. Yields between files so queries are not starved
    /// during the first, long indexing pass. Returns the number of requests stored.
    @discardableResult
    public func sync(_ tool: Tool) async -> Int {
        guard let source = sources[tool] else { return 0 }
        var total = 0
        for file in source.files() {
            autoreleasepool {      // JSON parsing makes temporary objects; free them per file
                do { total += try source.sync(file: file, store: store, pricing: pricing) }
                catch { NSLog("BarTab: \(tool.displayName) \(file): \(error)") }
            }
            await Task.yield()
        }
        if total > 0 {
            // Parsing leaves freed pages behind; hand them back so the idle footprint stays small.
            malloc_zone_pressure_relief(nil, 0)
        }
        return total
    }

    public func details(_ tool: Tool, period: DetailPeriod, now: Date = Date()) throws -> ToolDetails {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let today = cal.startOfDay(for: now)
        let since: Date = switch period {
        case .today: today
        case .week: cal.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        case .last30: cal.date(byAdding: .day, value: -29, to: today)!
        case .all: Date(timeIntervalSince1970: 0)
        }
        var d = ToolDetails(tool: tool, period: period, since: since, firstActivity: try store.firstActivity(tool),
                            pricingChecked: pricing.checked)
        // Buckets for the chart, every one present so gaps show as zero.
        d.hourly = period == .today
        let first = period == .all ? (d.firstActivity.map { cal.startOfDay(for: $0) } ?? today) : since
        var buckets: [Date: DetailPoint] = [:]
        // Today and this week show their whole span (empty hours / days ahead) so the axis stays put.
        var cursor = first
        let end: Date = switch period {
        case .today: cal.date(byAdding: .day, value: 1, to: today)!
        case .week: cal.date(byAdding: .day, value: 7, to: since)!
        case .last30, .all: now.addingTimeInterval(1)
        }
        while cursor < end {
            buckets[cursor] = DetailPoint(start: cursor)
            cursor = cal.date(byAdding: d.hourly ? .hour : .day, value: 1, to: cursor)!
        }
        var models: [String: DetailRow] = [:], projects: [String: DetailRow] = [:], unpriced: [String: DetailRow] = [:]
        func add(_ rows: inout [String: DetailRow], _ name: String, _ r: UsageRecord, _ micros: Double?) {
            var row = rows[name] ?? DetailRow(name: name)
            row.requests += 1
            row.prompt += r.promptTokens
            row.output += r.output
            if let micros { row.micros = (row.micros ?? 0) + micros }
            rows[name] = row
        }
        try store.forEachRequest(tool, since: since) { r in
            d.requests += 1
            d.input += r.input; d.cacheWrite5m += r.cacheWrite5m; d.cacheWrite1h += r.cacheWrite1h
            d.cacheRead += r.cacheRead; d.output += r.output; d.thinking += r.thinking
            let parts = pricing.costParts(r)
            if let parts { d.cost += parts; d.pricedRequests += 1 }
            let model = pricing.displayName(for: r.model)
            add(&models, model, r, parts?.total)
            add(&projects, (r.project.map { ($0 as NSString).lastPathComponent }).flatMap { $0.isEmpty ? nil : $0 } ?? "（未知）", r, parts?.total)
            if parts == nil { add(&unpriced, model, r, nil) }
            let key = d.hourly ? cal.dateInterval(of: .hour, for: r.timestamp)!.start : cal.startOfDay(for: r.timestamp)
            var point = buckets[key] ?? DetailPoint(start: key)
            point.micros += parts?.total ?? 0
            point.requests += 1
            point.output += r.output
            buckets[key] = point
            d.lastActivity = r.timestamp
        }
        d.series = buckets.values.sorted { $0.start < $1.start }
        let order: (DetailRow, DetailRow) -> Bool = { ($0.micros ?? -1, $0.output) > ($1.micros ?? -1, $1.output) }
        d.models = models.values.sorted(by: order)
        d.projects = projects.values.sorted(by: order)
        d.unpriced = unpriced.values.sorted { $0.requests > $1.requests }
        return d
    }

    public func summary(_ tool: Tool, now: Date = Date(), calendar inCal: Calendar = .current) throws -> ToolSummary {
        var cal = Calendar(identifier: .iso8601)         // weeks start on Monday
        cal.timeZone = inCal.timeZone
        cal.locale = inCal.locale
        let todayStart = cal.startOfDay(for: now)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? todayStart
        let daysStart = cal.date(byAdding: .day, value: -(ToolSummary.dayCount - 1), to: todayStart)!

        let today = try store.totals(tool, since: todayStart)
        let week = try store.totals(tool, since: weekStart)

        let daily = try store.dailyOutput(tool, since: daysStart)
        let fmt = DateFormatter()
        fmt.calendar = cal; fmt.timeZone = cal.timeZone; fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        var days: [DayOutput] = []
        for i in 0..<ToolSummary.dayCount {
            let d = cal.date(byAdding: .day, value: i, to: daysStart)!
            days.append(DayOutput(day: d, output: daily[fmt.string(from: d)] ?? 0, inCurrentWeek: d >= weekStart))
        }

        func top(_ col: Store.BreakdownColumn, _ name: (String) -> String) throws -> [Share] {
            let rows = try store.breakdown(tool, by: col, since: weekStart)
            let sum = rows.reduce(Int64(0)) { $0 + $1.output }
            guard sum > 0 else { return [] }
            // Different raw names can share a display name (e.g. "gpt-6.2-astra" in two spellings).
            var merged: [(String, Int64)] = []
            for r in rows {
                let n = name(r.key)
                if let i = merged.firstIndex(where: { $0.0 == n }) { merged[i].1 += r.output } else { merged.append((n, r.output)) }
            }
            return merged.sorted { $0.1 > $1.1 }.prefix(ToolSummary.listLength)
                .filter { $0.1 > 0 }
                .map { Share(name: $0.0, fraction: Double($0.1) / Double(sum)) }
        }

        let last = try store.lastActivity(tool)
        return ToolSummary(
            tool: tool,
            hasData: last != nil,
            lastActivity: last,
            firstActivity: try store.firstActivity(tool),
            today: today,
            week: week,
            total: try store.totals(tool, since: Date(timeIntervalSince1970: 0)),
            days: days,
            models: try top(.model) { pricing.displayName(for: $0) },
            projects: try top(.project) { ($0 as NSString).lastPathComponent },
            unpricedThisWeek: try store.unpricedModels(tool, since: weekStart).map { pricing.displayName(for: $0) },
            unpricedModels: try store.unpricedModels(tool, since: Date(timeIntervalSince1970: 0)).map { pricing.displayName(for: $0) },
            quotas: try store.quotas(tool)
        )
    }
}
