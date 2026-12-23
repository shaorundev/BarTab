import Foundation
import Testing
@testable import BarTabCore

private func tempPath(_ name: String) -> String {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bartab-tests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent(name).path
}

private func record(_ model: String, input: Int64 = 0, w5: Int64 = 0, w1: Int64 = 0, read: Int64 = 0, output: Int64 = 0,
                    at date: String = "2026-12-10T12:00:00Z", key: String = "k") -> UsageRecord {
    UsageRecord(tool: .claudeCode, dedupeKey: key, timestamp: JSON.date(date)!, model: model, project: nil, session: nil,
                input: input, cacheWrite5m: w5, cacheWrite1h: w1, cacheRead: read, output: output, thinking: 0)
}

@Suite struct PricingTests {
    let p = PricingTable.bundled

    @Test func normalizesToolSpellings() {
        #expect(PricingTable.normalize("Gemini 4 Neon (XHigh)") == "gemini-4-neon")
        #expect(PricingTable.normalize("gpt-6.2-astra") == "gpt-6-2-astra")
        #expect(PricingTable.normalize("Claude Sonnet 4.6 (Thinking)") == "claude-sonnet-4-6")
        #expect(PricingTable.normalize("claude-opus-5-5") == "claude-opus-5-5")
        #expect(PricingTable.normalize("Gemini 3.5 Flash-Lite") == "gemini-3-5-flash-lite")
    }

    @Test func claudeCostUsesEveryTokenKind() {
        // 1M of each kind on Opus 5.5: 4 + 5 + 8 + 0.20 + 20 = 37.20 dollars.
        let r = record("claude-opus-5-5", input: 1_000_000, w5: 1_000_000, w1: 1_000_000, read: 1_000_000, output: 1_000_000)
        #expect(p.costMicros(r) == 37_200_000)
    }

    @Test func newModelsHavePrices() {
        let opus = record("claude-opus-5-6", input: 1_000_000, w5: 1_000_000, w1: 1_000_000, read: 1_000_000, output: 1_000_000)
        #expect(p.costMicros(opus) == 37_200_000)
        for id in ["claude-sonnet-5-6", "gpt-6.1-terra", "gpt-6-luna", "gemini-helium"] { #expect(p.model(for: id) != nil) }
    }

    @Test func longContextPriceAppliesPerRequest() {
        let short = record("claude-haiku-5-5", input: 100_000, output: 1_000)
        let long = record("claude-haiku-5-5", input: 100_001, output: 1_000)
        let shortCost: Int64? = p.costMicros(short)
        let longCost: Int64? = p.costMicros(long)
        #expect(shortCost == Int64(10_500))                   // 0.10 and 0.50 per MTok
        #expect(longCost == Int64(52_501))                    // 0.50 and 2.50 per MTok (rounded)
        let gpt = record("gpt-6.2-astra", input: 200_000, read: 72_001, output: 0)
        #expect(p.costMicros(gpt) == Int64(3_257_601))        // over 272K: 16 and 0.80 per MTok
    }

    @Test func datedPriceChange() {
        let before = record("Gemini 3.8 Flash (High)", output: 1_000_000, at: "2026-12-31T23:00:00Z")
        let after = record("Gemini 3.8 Flash (High)", output: 1_000_000, at: "2027-01-01T01:00:00Z")
        #expect(p.costMicros(before) == 3_750_000)
        #expect(p.costMicros(after) == 7_500_000)
    }

    @Test func relabeledAntigravityModelUsesItsID() {
        let name = AntigravitySource.modelName(display: "Gemini Neon (XHigh)", id: "gemini-4-neon")
        #expect(name == "Gemini 4 Neon (XHigh)")
        #expect(AntigravitySource.modelName(display: "Gemini 4 Neon (XHigh)", id: "gemini-4-neon") == "Gemini 4 Neon (XHigh)")
        #expect(AntigravitySource.modelName(display: "Gemini Hydrogen (High)", id: "gemini-4-hydrogen-tiered-high") == "Gemini 4 Hydrogen (High)")
        #expect(AntigravitySource.modelName(display: "Some New Model", id: "unpriced-model") == "Some New Model")
        #expect(AntigravitySource.modelName(display: "Gemini Neon Lite", id: "gemini-4-neon-lite") == "Gemini Neon Lite")
        #expect(AntigravitySource.modelName(display: nil, id: "gemini-4-neon") == "gemini-4-neon")
        #expect(p.model(for: name)?.id == "gemini-4-neon")
    }

    @Test func unknownModelHasNoCost() {
        #expect(p.costMicros(record("codex-auto-review", output: 100)) == nil)
    }
}

@Suite struct LineScannerTests {
    @Test func readsCompleteLinesAndResumes() throws {
        let path = tempPath("log.jsonl")
        let long = String(repeating: "x", count: LineScanner.chunkSize + 10)
        let text = "{\"keep\":1}\n{\"skip\":\"\(long)\"}\n{\"keep\":2}\n{\"keep\":3"   // last line unfinished
        try text.write(toFile: path, atomically: true, encoding: .utf8)

        var seen: [String] = []
        let end = try LineScanner.scan(path: path, from: 0, prefixLength: 8,
                                       wants: { LineScanner.contains($0, "keep") },
                                       onLine: { seen.append(String(decoding: $0, as: UTF8.self)) })
        #expect(seen == ["{\"keep\":1}", "{\"keep\":2}"])

        // Finish the line and read again from where we stopped.
        let h = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        h.seekToEndOfFile(); h.write("}\n".data(using: .utf8)!); try h.close()
        seen = []
        _ = try LineScanner.scan(path: path, from: end, prefixLength: 8,
                                 wants: { LineScanner.contains($0, "keep") },
                                 onLine: { seen.append(String(decoding: $0, as: UTF8.self)) })
        #expect(seen == ["{\"keep\":3}"])
    }

    @Test func keepsLongWantedLines() throws {
        let path = tempPath("long.jsonl")
        let long = "{\"keep\":\"" + String(repeating: "y", count: LineScanner.chunkSize * 2) + "\"}"
        try (long + "\n").write(toFile: path, atomically: true, encoding: .utf8)
        var lengths: [Int] = []
        _ = try LineScanner.scan(path: path, from: 0, prefixLength: 16,
                                 wants: { LineScanner.contains($0, "keep") }, onLine: { lengths.append($0.count) })
        #expect(lengths == [long.utf8.count])
    }
}

@Suite struct ParserTests {
    @Test func protobufFields() {
        // field 2 varint 150, field 21 string "hi"
        let bytes: [UInt8] = [0x10, 0x96, 0x01, 0xAA, 0x01, 0x02, 0x68, 0x69]
        let f = Protobuf.fields(bytes[...])!
        #expect(Protobuf.first(f, 2)?.uint == 150)
        #expect(Protobuf.first(f, 21)?.string == "hi")
    }

    @Test func codexEvents() {
        var ctx = CodexSource.Context(inode: 1)
        _ = CodexSource.handle(["type": "session_meta", "payload": ["id": "s1", "cwd": "/w/proj"]], &ctx)
        _ = CodexSource.handle(["type": "turn_context", "payload": ["model": "gpt-6.2-astra", "cwd": "/w/proj"]], &ctx)
        let event: [String: Any] = [
            "timestamp": "2026-12-05T17:45:20.877Z", "type": "event_msg",
            "payload": [
                "type": "token_count",
                "info": [
                    "total_token_usage": ["total_tokens": 1000],
                    "last_token_usage": ["input_tokens": 900, "cached_input_tokens": 800, "output_tokens": 100, "reasoning_output_tokens": 30],
                    "last_usage_includes_reasoning": true,
                ],
                "rate_limits": ["limit_id": "codex", "primary": ["used_percent": 5.0, "window_minutes": 10080, "resets_at": 1797070818]],
            ],
        ]
        let items = CodexSource.handle(event, &ctx)
        #expect(items.count == 2)
        var rec: UsageRecord?
        var quota: QuotaWindow?
        for i in items {
            switch i { case .record(let r): rec = r; case .quota(let q): quota = q }
        }
        #expect(rec?.input == 100 && rec?.cacheRead == 800 && rec?.output == 100 && rec?.thinking == 30)
        #expect(rec?.model == "gpt-6.2-astra" && rec?.project == "/w/proj" && rec?.session == "s1")
        #expect(quota?.usedPercent == 5 && quota?.windowMinutes == 10080)
        // The same total again carries no new usage.
        let again = CodexSource.handle(event, &ctx)
        #expect(again.count == 1)
    }

    @Test func claudeLine() {
        let line = #"{"type":"assistant","timestamp":"2026-12-10T08:00:00.000Z","cwd":"/w/app","sessionId":"abc","requestId":"req_1","message":{"id":"msg_1","model":"claude-opus-5-5","usage":{"input_tokens":2,"cache_creation_input_tokens":300,"cache_read_input_tokens":4000,"cache_creation":{"ephemeral_1h_input_tokens":300,"ephemeral_5m_input_tokens":0},"output_tokens":50,"output_tokens_details":{"thinking_tokens":20}}}}"#
        let r = Array(line.utf8).withUnsafeBytes { ClaudeCodeSource.parse($0) }
        #expect(r?.dedupeKey == "msg_1|req_1")
        #expect(r?.cacheWrite1h == 300 && r?.cacheWrite5m == 0 && r?.cacheRead == 4000 && r?.output == 50 && r?.thinking == 20)
    }
}

@Suite struct StoreTests {
    @Test func duplicatesKeepTheFullerCopy() throws {
        let store = try Store(path: tempPath("s.sqlite"))
        try store.upsert(record("claude-opus-5-5", output: 10, key: "a"), costMicros: 1)
        try store.upsert(record("claude-opus-5-5", output: 50, key: "a"), costMicros: 5)
        try store.upsert(record("claude-opus-5-5", output: 20, key: "a"), costMicros: 2)
        let t = try store.totals(.claudeCode, since: Date(timeIntervalSince1970: 0))
        #expect(t.requests == 1 && t.output == 50 && t.costMicros == 5)
    }

    @Test func rereadWithFixedModelNameUpdatesTheRow() throws {
        let store = try Store(path: tempPath("s.sqlite"))
        try store.upsert(record("Gemini Neon (XHigh)", output: 50, key: "a"), costMicros: nil)
        try store.upsert(record("Gemini 4 Neon (XHigh)", output: 50, key: "a"), costMicros: 7)
        let t = try store.totals(.claudeCode, since: Date(timeIntervalSince1970: 0))
        #expect(t.requests == 1 && t.costMicros == 7)
    }
}

/// Reads the real logs on this Mac into a throwaway database and prints the result.
/// Run with: BARTAB_INTEGRATION=1 swift test --filter Integration
@Suite struct Integration {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BARTAB_INTEGRATION"] == "1"))
    func realLogs() async throws {
        let engine = try UsageEngine(storePath: tempPath("real.sqlite"))
        for tool in Tool.defaultOrder {
            let t0 = Date()
            let n = await engine.sync(tool)
            let first = Date().timeIntervalSince(t0)
            let t1 = Date()
            let again = await engine.sync(tool)
            let second = Date().timeIntervalSince(t1)
            let s = try await engine.summary(tool)
            print("== \(tool.displayName): stored \(n) in \(String(format: "%.1f", first))s; re-sync \(again) in \(String(format: "%.2f", second))s")
            print("   today out=\(s.today.output) req=\(s.today.requests) cost=$\(Double(s.today.costMicros) / 1e6)")
            print("   week  out=\(s.week.output) req=\(s.week.requests) in=\(s.week.input) cached=\(s.week.cacheRead) cost=$\(Double(s.week.costMicros) / 1e6)")
            print("   models \(s.models.map { "\($0.name) \(Int($0.fraction * 100))%" }); projects \(s.projects.map { "\($0.name) \(Int($0.fraction * 100))%" })")
            print("   total out \(s.total.output) cost \(s.total.costMicros) since \(s.firstActivity.map { "\($0)" } ?? "-")")
            print("   unpriced \(s.unpricedModels); quotas \(s.quotas.map { "\($0.windowMinutes)m \($0.usedPercent)% resets \($0.resetsAt)" })")
            print("   days \(s.days.map(\.output))")
        }
    }
}


/// Someone with only some of the tools installed: the missing ones read nothing and report no data.
@Suite struct MissingTools {
    @Test func missingToolsAreEmptyNotErrors() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bartab-missing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let nowhere = dir.appendingPathComponent("not-installed").path
        let engine = try UsageEngine(storePath: dir.appendingPathComponent("u.sqlite").path, sources: [
            AntigravitySource(roots: []), CodexSource(roots: [nowhere]), ClaudeCodeSource(roots: []),
        ])
        for tool in Tool.allCases {
            #expect(await engine.sync(tool) == 0)
            let s = try await engine.summary(tool)
            #expect(!s.hasData)
            #expect(s.total.output == 0)
        }
    }
}

extension MissingTools {
    /// A tool first used while BarTab runs: its folder appears later and is found without a restart.
    @Test func folderCreatedLaterIsFound() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bartab-late-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sessions = dir.appendingPathComponent("sessions").path
        let engine = try UsageEngine(storePath: dir.appendingPathComponent("u.sqlite").path,
                                     sources: [CodexSource(lookIn: [sessions])])
        #expect(engine.watchedRoots[.codex] == [])
        try FileManager.default.createDirectory(atPath: sessions + "/2026/12/15", withIntermediateDirectories: true)
        #expect(engine.watchedRoots[.codex]?.count == 1)
    }
}
