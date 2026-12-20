import Foundation

/// Where reading of one source file stopped, so the next pass reads only what was appended.
public struct FileState: Sendable, Equatable {
    public var path: String
    public var tool: Tool
    /// Change signature (inode, size, mtime...) of the file when it was last read.
    public var signature: String
    /// Byte offset after the last complete line, or a row index, depending on the source.
    public var position: Int64
    /// Source-specific context carried across passes, as JSON (e.g. the Codex session's model).
    public var context: String?
}

/// The app's own database: one compact row per model request, plus reading state and quotas.
/// It keeps history after the tools delete their own logs.
public final class Store {
    public static let schemaVersion: Int64 = 1

    let db: SQLiteDB
    private var insertStmt: Statement?

    public init(path: String) throws {
        db = try SQLiteDB(path: path)
        try db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA temp_store=MEMORY; PRAGMA cache_size=-2000;")
        try migrate()
    }

    public static func defaultPath() throws -> String {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("BarTab", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("usage.sqlite").path
    }

    private func migrate() throws {
        let v = try db.prepare("PRAGMA user_version")
        _ = try v.step()
        let current = v.int(0)
        if current >= Self.schemaVersion { return }
        try db.transaction {
            try db.exec("""
            CREATE TABLE IF NOT EXISTS requests (
              id INTEGER PRIMARY KEY,
              tool INTEGER NOT NULL,
              dedupe TEXT NOT NULL,
              ts INTEGER NOT NULL,
              model TEXT NOT NULL,
              project TEXT,
              session TEXT,
              input INTEGER NOT NULL,
              cache_write_5m INTEGER NOT NULL,
              cache_write_1h INTEGER NOT NULL,
              cache_read INTEGER NOT NULL,
              output INTEGER NOT NULL,
              thinking INTEGER NOT NULL,
              cost_micros INTEGER,
              UNIQUE(tool, dedupe)
            );
            CREATE INDEX IF NOT EXISTS requests_tool_ts ON requests(tool, ts);
            CREATE TABLE IF NOT EXISTS file_state (
              path TEXT PRIMARY KEY,
              tool INTEGER NOT NULL,
              signature TEXT NOT NULL,
              position INTEGER NOT NULL,
              context TEXT
            );
            CREATE TABLE IF NOT EXISTS quota (
              tool INTEGER NOT NULL,
              window_minutes INTEGER NOT NULL,
              used_percent REAL NOT NULL,
              resets_at INTEGER NOT NULL,
              observed_at INTEGER NOT NULL,
              PRIMARY KEY (tool, window_minutes)
            );
            CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
            PRAGMA user_version = \(Self.schemaVersion);
            """)
        }
    }

    // MARK: meta

    public func meta(_ key: String) throws -> String? {
        let s = try db.prepare("SELECT value FROM meta WHERE key = ?").bind(key)
        return try s.step() ? s.string(0) : nil
    }

    public func setMeta(_ key: String, _ value: String) throws {
        try db.prepare("INSERT INTO meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value")
            .bind(key, value).run()
    }

    // MARK: writes

    public func transaction<T>(_ body: () throws -> T) throws -> T { try db.transaction(body) }

    /// Inserts a request; if one with the same key exists, keeps the copy with more output
    /// (a tool can log the same response more than once while it is still streaming).
    public func upsert(_ r: UsageRecord, costMicros: Int64?) throws {
        if insertStmt == nil {
            insertStmt = try db.prepare("""
            INSERT INTO requests(tool, dedupe, ts, model, project, session, input, cache_write_5m, cache_write_1h, cache_read, output, thinking, cost_micros)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(tool, dedupe) DO UPDATE SET
              ts = excluded.ts, model = excluded.model, project = excluded.project, session = excluded.session,
              input = excluded.input, cache_write_5m = excluded.cache_write_5m, cache_write_1h = excluded.cache_write_1h,
              cache_read = excluded.cache_read, output = excluded.output, thinking = excluded.thinking, cost_micros = excluded.cost_micros
            WHERE excluded.output > requests.output
               OR (excluded.output = requests.output AND excluded.model != requests.model)
            """)
        }
        try insertStmt!.bind(r.tool.rawValue, r.dedupeKey, Int64(r.timestamp.timeIntervalSince1970), r.model, r.project, r.session,
                             r.input, r.cacheWrite5m, r.cacheWrite1h, r.cacheRead, r.output, r.thinking, costMicros).run()
    }

    public func fileState(_ path: String) throws -> FileState? {
        let s = try db.prepare("SELECT tool, signature, position, context FROM file_state WHERE path = ?").bind(path)
        guard try s.step() else { return nil }
        return FileState(path: path, tool: Tool(rawValue: Int(s.int(0))) ?? .codex,
                         signature: s.string(1) ?? "", position: s.int(2), context: s.string(3))
    }

    public func saveFileState(_ f: FileState) throws {
        try db.prepare("""
        INSERT INTO file_state(path, tool, signature, position, context) VALUES(?,?,?,?,?)
        ON CONFLICT(path) DO UPDATE SET tool = excluded.tool, signature = excluded.signature, position = excluded.position, context = excluded.context
        """).bind(f.path, f.tool.rawValue, f.signature, f.position, f.context).run()
    }

    /// Records with no tokens at all carry no usage (see the Codex parser).
    public func deleteEmptyRequests(_ tool: Tool) throws {
        try db.prepare("DELETE FROM requests WHERE tool = ? AND input + cache_write_5m + cache_write_1h + cache_read + output = 0")
            .bind(tool.rawValue).run()
    }

    public func forgetFileStates(_ tool: Tool) throws {
        try db.prepare("DELETE FROM file_state WHERE tool = ?").bind(tool.rawValue).run()
    }

    /// Keeps only the newest observation of each window.
    public func saveQuota(_ q: QuotaWindow) throws {
        try db.prepare("""
        INSERT INTO quota(tool, window_minutes, used_percent, resets_at, observed_at) VALUES(?,?,?,?,?)
        ON CONFLICT(tool, window_minutes) DO UPDATE SET used_percent = excluded.used_percent, resets_at = excluded.resets_at, observed_at = excluded.observed_at
        WHERE excluded.observed_at >= quota.observed_at
        """).bind(q.tool.rawValue, q.windowMinutes, q.usedPercent,
                  Int64(q.resetsAt.timeIntervalSince1970), Int64(q.observedAt.timeIntervalSince1970)).run()
    }

    /// Recomputes every stored cost, after the price table changed.
    public func repriceAll(_ pricing: PricingTable) throws {
        let read = try db.prepare("SELECT id, tool, ts, model, input, cache_write_5m, cache_write_1h, cache_read, output FROM requests")
        var updates: [(Int64, Int64?)] = []
        while try read.step() {
            let r = UsageRecord(tool: Tool(rawValue: Int(read.int(1))) ?? .codex, dedupeKey: "",
                                timestamp: Date(timeIntervalSince1970: TimeInterval(read.int(2))),
                                model: read.string(3) ?? "", project: nil, session: nil,
                                input: read.int(4), cacheWrite5m: read.int(5), cacheWrite1h: read.int(6),
                                cacheRead: read.int(7), output: read.int(8), thinking: 0)
            updates.append((read.int(0), pricing.costMicros(r)))
        }
        try db.transaction {
            let w = try db.prepare("UPDATE requests SET cost_micros = ? WHERE id = ?")
            for (id, cost) in updates { try w.bind(cost, id).run() }
        }
    }

    // MARK: reads

    public func quotas(_ tool: Tool) throws -> [QuotaWindow] {
        let s = try db.prepare("SELECT window_minutes, used_percent, resets_at, observed_at FROM quota WHERE tool = ? ORDER BY window_minutes")
            .bind(tool.rawValue)
        var out: [QuotaWindow] = []
        while try s.step() {
            out.append(QuotaWindow(tool: tool, windowMinutes: Int(s.int(0)), usedPercent: s.double(1),
                                   resetsAt: Date(timeIntervalSince1970: TimeInterval(s.int(2))),
                                   observedAt: Date(timeIntervalSince1970: TimeInterval(s.int(3)))))
        }
        return out
    }

    public struct Totals: Sendable, Equatable {
        public var requests: Int64 = 0
        public var input: Int64 = 0
        public var cacheRead: Int64 = 0
        public var output: Int64 = 0
        /// Cost of the requests that have a public price.
        public var costMicros: Int64 = 0
        public var pricedRequests: Int64 = 0
    }

    public func totals(_ tool: Tool, since: Date) throws -> Totals {
        let s = try db.prepare("""
        SELECT COUNT(*), TOTAL(input + cache_write_5m + cache_write_1h), TOTAL(cache_read), TOTAL(output),
               TOTAL(cost_micros), COUNT(cost_micros)
        FROM requests WHERE tool = ? AND ts >= ?
        """).bind(tool.rawValue, Int64(since.timeIntervalSince1970))
        _ = try s.step()
        return Totals(requests: s.int(0), input: Int64(s.double(1)), cacheRead: Int64(s.double(2)),
                      output: Int64(s.double(3)), costMicros: Int64(s.double(4)), pricedRequests: s.int(5))
    }

    /// Output tokens per local calendar day ("yyyy-MM-dd").
    public func dailyOutput(_ tool: Tool, since: Date) throws -> [String: Int64] {
        let s = try db.prepare("""
        SELECT date(ts, 'unixepoch', 'localtime') AS d, TOTAL(output) FROM requests
        WHERE tool = ? AND ts >= ? GROUP BY d
        """).bind(tool.rawValue, Int64(since.timeIntervalSince1970))
        var out: [String: Int64] = [:]
        while try s.step() { out[s.string(0) ?? ""] = Int64(s.double(1)) }
        return out
    }

    /// Output tokens per model or per project, largest first.
    public func breakdown(_ tool: Tool, by column: BreakdownColumn, since: Date) throws -> [(key: String, output: Int64)] {
        let s = try db.prepare("""
        SELECT \(column.rawValue) AS k, TOTAL(output) AS o FROM requests
        WHERE tool = ? AND ts >= ? AND \(column.rawValue) IS NOT NULL AND \(column.rawValue) != ''
        GROUP BY k ORDER BY o DESC
        """).bind(tool.rawValue, Int64(since.timeIntervalSince1970))
        var out: [(String, Int64)] = []
        while try s.step() { out.append((s.string(0) ?? "", Int64(s.double(1)))) }
        return out
    }

    public enum BreakdownColumn: String { case model, project }

    public func unpricedModels(_ tool: Tool, since: Date) throws -> [String] {
        let s = try db.prepare("SELECT DISTINCT model FROM requests WHERE tool = ? AND ts >= ? AND cost_micros IS NULL ORDER BY model")
            .bind(tool.rawValue, Int64(since.timeIntervalSince1970))
        var out: [String] = []
        while try s.step() { if let m = s.string(0) { out.append(m) } }
        return out
    }

    public func lastActivity(_ tool: Tool) throws -> Date? {
        let s = try db.prepare("SELECT MAX(ts) FROM requests WHERE tool = ?").bind(tool.rawValue)
        guard try s.step(), !s.isNull(0) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(s.int(0)))
    }

    /// Every stored request of a tool since a moment, oldest first (for the details window).
    public func forEachRequest(_ tool: Tool, since: Date, _ body: (UsageRecord) -> Void) throws {
        let s = try db.prepare("""
        SELECT dedupe, ts, model, project, session, input, cache_write_5m, cache_write_1h, cache_read, output, thinking
        FROM requests WHERE tool = ? AND ts >= ? ORDER BY ts
        """).bind(tool.rawValue, Int64(since.timeIntervalSince1970))
        while try s.step() {
            body(UsageRecord(tool: tool, dedupeKey: s.string(0) ?? "", timestamp: Date(timeIntervalSince1970: TimeInterval(s.int(1))),
                             model: s.string(2) ?? "unknown", project: s.string(3), session: s.string(4),
                             input: s.int(5), cacheWrite5m: s.int(6), cacheWrite1h: s.int(7), cacheRead: s.int(8),
                             output: s.int(9), thinking: s.int(10)))
        }
    }

    public func firstActivity(_ tool: Tool) throws -> Date? {
        let s = try db.prepare("SELECT MIN(ts) FROM requests WHERE tool = ?").bind(tool.rawValue)
        guard try s.step(), !s.isNull(0) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(s.int(0)))
    }

    public func requestCount() throws -> Int64 {
        let s = try db.prepare("SELECT COUNT(*) FROM requests")
        _ = try s.step()
        return s.int(0)
    }
}
