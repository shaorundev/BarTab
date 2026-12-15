import Foundation
import BarTabCore

/// `BarTab --demo`: made-up usage for screenshots and the README animation. Nothing real is read:
/// the database is a fresh temporary file seeded with invented projects and plausible numbers, every
/// log folder is ignored, and settings are neither read nor saved.
enum Demo {
    static let isActive = CommandLine.arguments.contains("--demo")

    static func sources() -> [any UsageSource] {
        [AntigravitySource(roots: []), CodexSource(roots: []), ClaudeCodeSource(roots: [])]
    }

    /// A new database under the temporary folder, filled with 45 days of invented requests.
    static func seededStore(now: Date = Date()) throws -> String {
        let dir = (NSTemporaryDirectory() as NSString).appendingPathComponent("BarTab-demo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let path = (dir as NSString).appendingPathComponent("usage.sqlite")
        let store = try Store(path: path)
        let pricing = PricingTable.bundled
        var rng = Seeded(seed: 20261215)
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)

        struct Profile {
            let tool: Tool
            let models: [(String, Double)]
            let projects: [(String, Double)]
            let perDay: ClosedRange<Int>
            let output: ClosedRange<Int64>
            let input: ClosedRange<Int64>
            let cacheShare: Double
            let writes: Bool
        }
        let profiles = [
            Profile(tool: .antigravity,
                    models: [("Gemini 4 Neon (XHigh)", 0.6), ("Gemini 4 Carbon (High)", 0.3), ("Claude Opus 5.5 (High)", 0.1)],
                    projects: [("weather-app", 0.5), ("portfolio-site", 0.3), ("ml-notebooks", 0.2)],
                    perDay: 14...40, output: 1_500...9_000, input: 20_000...140_000, cacheShare: 0.55, writes: false),
            Profile(tool: .codex,
                    models: [("gpt-6.3-astra", 0.75), ("gpt-6.2-sol", 0.25)],
                    projects: [("api-server", 0.55), ("cli-tools", 0.3), ("weather-app", 0.15)],
                    perDay: 18...46, output: 800...5_000, input: 15_000...120_000, cacheShare: 0.8, writes: false),
            Profile(tool: .claudeCode,
                    models: [("claude-opus-5-5", 0.85), ("claude-haiku-5-5", 0.15)],
                    projects: [("design-system", 0.45), ("api-server", 0.35), ("docs-site", 0.2)],
                    perDay: 30...80, output: 600...4_500, input: 30_000...180_000, cacheShare: 0.92, writes: true),
        ]

        try store.transaction {
            for p in profiles {
                for back in (0..<45).reversed() {
                    guard let day = cal.date(byAdding: .day, value: -back, to: today) else { continue }
                    // Quieter weekends, a busier recent stretch, and today only up to now.
                    let weekend = cal.isDateInWeekend(day)
                    let boost = back < 10 ? 1.4 : 1.0
                    var count = Int(Double(rng.int(p.perDay)) * (weekend ? 0.35 : 1) * boost)
                    if back == 0 { count = max(6, count * 2 / 3) }
                    for i in 0..<count {
                        var t = day.addingTimeInterval(Double(rng.int(9 * 3600...22 * 3600)))
                        if back == 0, t > now { t = now.addingTimeInterval(-Double(rng.int(60...4 * 3600))) }
                        let prompt = rng.int64(p.input)
                        let read = Int64(Double(prompt) * p.cacheShare * rng.double(0.85...1.0))
                        let write = p.writes ? Int64(Double(prompt - read) * 0.9) : 0
                        let output = rng.int64(p.output)
                        let r = UsageRecord(tool: p.tool, dedupeKey: "demo-\(p.tool.rawValue)-\(back)-\(i)", timestamp: t,
                                            model: rng.pick(p.models), project: rng.pick(p.projects), session: "demo-\(back)",
                                            input: prompt - read - write, cacheWrite5m: write / 2, cacheWrite1h: write - write / 2,
                                            cacheRead: read, output: output, thinking: output / 6)
                        try store.upsert(r, costMicros: pricing.costMicros(r))
                    }
                }
            }
            let week = cal.dateInterval(of: .weekOfYear, for: now)
            try store.saveQuota(QuotaWindow(tool: .codex, windowMinutes: 10080, usedPercent: 38,
                                            resetsAt: week?.end ?? now.addingTimeInterval(3 * 86400), observedAt: now))
        }
        return path
    }
}

/// A small deterministic generator, so the demo looks the same on every run.
struct Seeded {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 11
    }
    mutating func double(_ r: ClosedRange<Double>) -> Double {
        r.lowerBound + (r.upperBound - r.lowerBound) * Double(next() % 1_000_000) / 1_000_000
    }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
    mutating func int64(_ r: ClosedRange<Int64>) -> Int64 { r.lowerBound + Int64(next() % UInt64(r.upperBound - r.lowerBound + 1)) }
    mutating func pick(_ items: [(String, Double)]) -> String {
        var x = double(0...1)
        for (name, w) in items { if x < w { return name }; x -= w }
        return items.last!.0
    }
}
