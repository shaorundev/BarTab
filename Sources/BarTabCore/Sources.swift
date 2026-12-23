import Foundation
import SQLite3

/// A tool's local logs. The engine lists the files, then syncs them one at a time so other
/// work (a panel refresh) can run in between.
public protocol UsageSource: Sendable {
    var tool: Tool { get }
    /// Directories to watch for changes.
    var roots: [String] { get }
    /// Every log file currently on disk.
    func files() -> [String]
    /// Reads what is new in `path` since the last pass. Returns how many requests it stored.
    func sync(file path: String, store: Store, pricing: PricingTable) throws -> Int
}

private let home = FileManager.default.homeDirectoryForCurrentUser.path

private func existing(_ paths: [String]) -> [String] {
    var seen = Set<String>()
    return paths.filter { p in
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue else { return false }
        return seen.insert((p as NSString).resolvingSymlinksInPath).inserted
    }
}

private func projectName(fromPath path: String?) -> String? {
    guard let path, !path.isEmpty else { return nil }
    return path
}

// MARK: - Claude Code

/// `~/.claude/projects/<project>/<session>.jsonl` (subagent logs live in subfolders).
/// Each assistant line carries the response's `usage`; one response can span several lines,
/// and resumed or forked sessions copy old lines, so requests are keyed by message id + request id.
public struct ClaudeCodeSource: UsageSource {
    public let tool = Tool.claudeCode
    private let candidates: [String]
    private let fixedRoots: [String]?
    /// Checked on every use, so a folder that appears after launch (first use of the tool) is found.
    public var roots: [String] { fixedRoots ?? existing(candidates) }

    public init(roots: [String]? = nil) {
        var r: [String] = []
        if let env = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !env.isEmpty {
            r += env.split(separator: ",").map { "\($0)/projects" }
        }
        r += ["\(home)/.claude/projects", "\(home)/.config/claude/projects"]
        candidates = r
        fixedRoots = roots
    }

    public func files() -> [String] {
        roots.flatMap { findFiles(under: $0) { $0.hasSuffix(".jsonl") } }
    }

    public func sync(file path: String, store: Store, pricing: PricingTable) throws -> Int {
        guard let (sig, size) = fileSignature(path), let ino = inode(path) else { return 0 }
        let prev = try store.fileState(path)
        if prev?.signature == sig { return 0 }
        var start: Int64 = 0
        if let prev, prev.context == "\(ino)", size >= prev.position { start = prev.position }

        var count = 0
        let end = try store.transaction { () -> Int64 in
            try LineScanner.scan(path: path, from: start, prefixLength: .max,
                                 wants: { LineScanner.contains($0, "\"usage\"") && LineScanner.contains($0, "\"assistant\"") },
                                 onLine: { line in
                guard let r = Self.parse(line) else { return }
                try store.upsert(r, costMicros: pricing.costMicros(r))
                count += 1
            })
        }
        try store.saveFileState(FileState(path: path, tool: tool, signature: sig, position: end, context: "\(ino)"))
        return count
    }

    static func parse(_ line: UnsafeRawBufferPointer) -> UsageRecord? {
        guard let obj = JSON.object(line), obj.str("type") == "assistant",
              let msg = obj.dict("message"), let usage = msg.dict("usage"),
              let model = msg.str("model"), !model.hasPrefix("<"),
              let ts = JSON.date(obj.str("timestamp")) else { return nil }
        let id = msg.str("id") ?? obj.str("uuid") ?? ""
        let key = "\(id)|\(obj.str("requestId") ?? "")"
        var c5 = usage.int("cache_creation_input_tokens") ?? 0
        var c1: Int64 = 0
        if let cc = usage.dict("cache_creation") {
            c5 = cc.int("ephemeral_5m_input_tokens") ?? 0
            c1 = cc.int("ephemeral_1h_input_tokens") ?? 0
        }
        return UsageRecord(tool: .claudeCode, dedupeKey: key, timestamp: ts, model: model,
                           project: projectName(fromPath: obj.str("cwd")), session: obj.str("sessionId"),
                           input: usage.int("input_tokens") ?? 0, cacheWrite5m: c5, cacheWrite1h: c1,
                           cacheRead: usage.int("cache_read_input_tokens") ?? 0,
                           output: usage.int("output_tokens") ?? 0,
                           thinking: usage.dict("output_tokens_details")?.int("thinking_tokens") ?? 0)
    }
}

// MARK: - Codex

/// `~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl` and `~/.codex/archived_sessions/`.
/// `session_meta` and `turn_context` lines give the session's folder and model; each
/// `token_count` event gives the last response's usage and the account's rate-limit windows.
public struct CodexSource: UsageSource {
    public let tool = Tool.codex
    private let candidates: [String]
    private let fixedRoots: [String]?
    public var roots: [String] { fixedRoots ?? existing(candidates) }

    public init(roots: [String]? = nil) {
        let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? "\(home)/.codex"
        candidates = ["\(codexHome)/sessions", "\(codexHome)/archived_sessions"]
        fixedRoots = roots
    }

    /// For tests: look in these folders, whichever of them exist at the time.
    init(lookIn candidates: [String]) {
        self.candidates = candidates
        fixedRoots = nil
    }

    public func files() -> [String] {
        roots.flatMap { findFiles(under: $0) { $0.hasPrefix("rollout-") && $0.hasSuffix(".jsonl") } }
    }

    /// Carried between passes so reading can resume in the middle of a session.
    struct Context: Codable {
        var inode: UInt64
        var session: String?
        var cwd: String?
        var model: String?
        var lastTotal: Int64?
    }

    public func sync(file path: String, store: Store, pricing: PricingTable) throws -> Int {
        guard let (sig, size) = fileSignature(path), let ino = inode(path) else { return 0 }
        let prev = try store.fileState(path)
        if prev?.signature == sig { return 0 }
        var ctx = Context(inode: ino)
        var start: Int64 = 0
        if let prev, let data = prev.context?.data(using: .utf8),
           let old = try? JSONDecoder().decode(Context.self, from: data), old.inode == ino, size >= prev.position {
            ctx = old
            start = prev.position
        }

        var count = 0
        let end = try store.transaction { () -> Int64 in
            try LineScanner.scan(path: path, from: start, prefixLength: 200,
                                 wants: { LineScanner.contains($0, "\"token_count\"")
                                          || LineScanner.contains($0, "\"turn_context\"")
                                          || LineScanner.contains($0, "\"session_meta\"") },
                                 onLine: { line in
                guard let obj = JSON.object(line) else { return }
                for item in Self.handle(obj, &ctx) {
                    switch item {
                    case .record(let r): try store.upsert(r, costMicros: pricing.costMicros(r)); count += 1
                    case .quota(let q): try store.saveQuota(q)
                    }
                }
            })
        }
        let ctxJSON = String(data: try JSONEncoder().encode(ctx), encoding: .utf8)
        try store.saveFileState(FileState(path: path, tool: tool, signature: sig, position: end, context: ctxJSON))
        return count
    }

    enum Item { case record(UsageRecord), quota(QuotaWindow) }

    static func handle(_ obj: [String: Any], _ ctx: inout Context) -> [Item] {
        guard let payload = obj.dict("payload") else { return [] }
        switch obj.str("type") {
        case "session_meta":
            ctx.session = payload.str("id") ?? payload.str("session_id") ?? ctx.session
            ctx.cwd = payload.str("cwd") ?? ctx.cwd
            return []
        case "turn_context":
            ctx.model = payload.str("model") ?? ctx.model
            ctx.cwd = payload.str("cwd") ?? ctx.cwd
            return []
        case "event_msg" where payload.str("type") == "token_count":
            break
        default:
            return []
        }
        guard let tsString = obj.str("timestamp"), let ts = JSON.date(tsString) else { return [] }
        var items: [Item] = []

        if let rl = payload.dict("rate_limits"), (rl.str("limit_id") ?? "codex") == "codex" {
            for key in ["primary", "secondary"] {
                guard let w = rl.dict(key), let used = w.double("used_percent"),
                      let minutes = w.int("window_minutes") else { continue }
                let resets: Date
                if let at = w.int("resets_at") { resets = Date(timeIntervalSince1970: TimeInterval(at)) }
                else if let inSec = w.int("resets_in_seconds") { resets = ts.addingTimeInterval(TimeInterval(inSec)) }
                else { continue }
                items.append(.quota(QuotaWindow(tool: .codex, windowMinutes: Int(minutes), usedPercent: used,
                                                resetsAt: resets, observedAt: ts)))
            }
        }

        if let info = payload.dict("info"), let last = info.dict("last_token_usage") {
            let total = info.dict("total_token_usage")?.int("total_tokens")
            // Codex repeats the event without new usage (e.g. after a rate-limit refresh).
            if let total, total == ctx.lastTotal { return items }
            ctx.lastTotal = total
            let inputAll = last.int("input_tokens") ?? 0
            let cached = last.int("cached_input_tokens") ?? 0
            var output = last.int("output_tokens") ?? 0
            let reasoning = last.int("reasoning_output_tokens") ?? 0
            if (info["last_usage_includes_reasoning"] as? Bool) == false { output += reasoning }
            // After a compaction Codex reports the context size with an empty breakdown and an
            // unchanged running total: no new usage.
            if inputAll == 0 && cached == 0 && output == 0 { return items }
            // Copies of a session (archive, fork) repeat events verbatim: key on content, not file.
            let key = "\(tsString)|\(total ?? -1)|\(inputAll)|\(output)"
            items.append(.record(UsageRecord(tool: .codex, dedupeKey: key, timestamp: ts, model: ctx.model ?? "unknown",
                                             project: projectName(fromPath: ctx.cwd), session: ctx.session,
                                             input: max(0, inputAll - cached), cacheRead: cached,
                                             output: output, thinking: reasoning)))
        }
        return items
    }
}

// MARK: - Antigravity

/// `~/.gemini/antigravity/conversations/<uuid>.db` (and the CLI's own folder): one SQLite
/// database per conversation. `gen_metadata` has one protobuf row per model request; the
/// request's time is on the `steps` row it points to. Field numbers: docs/DATA-SOURCES.md.
public struct AntigravitySource: UsageSource {
    public let tool = Tool.antigravity
    private let candidates: [String]
    private let fixedRoots: [String]?
    public var roots: [String] { fixedRoots ?? existing(candidates) }

    public init(roots: [String]? = nil) {
        candidates = ["\(home)/.gemini/antigravity/conversations", "\(home)/.gemini/antigravity-cli/conversations"]
        fixedRoots = roots
    }

    public func files() -> [String] {
        roots.flatMap { findFiles(under: $0) { $0.hasSuffix(".db") } }
    }

    public func sync(file path: String, store: Store, pricing: PricingTable) throws -> Int {
        // Writes land in the -wal file first, so it is part of the signature.
        guard let (dbSig, _) = fileSignature(path) else { return 0 }
        let sig = dbSig + "|" + (fileSignature(path + "-wal")?.signature ?? "")
        let prev = try store.fileState(path)
        if prev?.signature == sig { return 0 }
        let lastIdx = prev?.position ?? -1

        let (db, cleanup) = try Self.openForReading(path)
        defer { cleanup() }
        let conversation = ((path as NSString).lastPathComponent as NSString).deletingPathExtension

        let hasTable = try db.prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'gen_metadata'")
        guard try hasTable.step() else {
            try store.saveFileState(FileState(path: path, tool: tool, signature: sig, position: lastIdx, context: nil))
            return 0
        }

        var project: String? = prev?.context
        if project == nil, let s = try? db.prepare("SELECT data FROM trajectory_metadata_blob LIMIT 1"), (try? s.step()) == true {
            let blob = s.blob(0)
            if let uri = Protobuf.findString(blob[...], prefix: "file://") {
                project = URL(string: uri)?.path ?? String(uri.dropFirst("file://".count))
            }
        }

        let ids = try db.prepare("SELECT idx FROM gen_metadata WHERE idx > ? ORDER BY idx").bind(lastIdx)
        var rows: [Int64] = []
        while try ids.step() { rows.append(ids.int(0)) }

        let stepTime = try db.prepare("SELECT metadata FROM steps WHERE idx <= ? AND metadata IS NOT NULL ORDER BY idx DESC LIMIT 1")
        var maxIdx = lastIdx
        var count = 0
        try store.transaction {
            for idx in rows {
                guard let parsed = Self.readRequest(db: db.handle, rowid: idx) else { maxIdx = idx; continue }
                guard let ts = Self.stepTimestamp(stepTime, index: parsed.lastStepIndex) else {
                    // The step row is not written yet: stop here and retry this row next pass.
                    break
                }
                let r = UsageRecord(tool: .antigravity, dedupeKey: "\(conversation):\(idx)", timestamp: ts,
                                    model: parsed.model, project: project, session: conversation,
                                    input: parsed.input, cacheRead: parsed.cached,
                                    output: parsed.output, thinking: parsed.thinking)
                try store.upsert(r, costMicros: pricing.costMicros(r))
                count += 1
                maxIdx = idx
            }
        }
        try store.saveFileState(FileState(path: path, tool: tool, signature: maxIdx == (rows.last ?? lastIdx) ? sig : "",
                                          position: maxIdx, context: project))
        return count
    }

    /// Opens a conversation database without touching Antigravity's folder in any way: no
    /// writes, no new files, no lock marks. A plain read-only SQLite connection is not enough:
    /// it creates -wal/-shm files when they are missing and writes read marks into -shm.
    ///
    /// - No data in the -wal file: everything is in the main file, so it is opened with
    ///   `immutable=1` (SQLite then takes no locks and creates nothing).
    /// - Data in the -wal file (Antigravity is writing): the database and its -wal are cloned
    ///   into BarTab's own temporary folder (APFS clones: instant, no extra disk) and the
    ///   copy is read. If the two files were caught mid-checkpoint the read fails and the next
    ///   file event retries.
    static func openForReading(_ path: String) throws -> (SQLiteDB, cleanup: () -> Void) {
        let fm = FileManager.default
        let wal = path + "-wal"
        let walSize = ((try? fm.attributesOfItem(atPath: wal))?[.size] as? NSNumber)?.int64Value ?? 0
        if walSize == 0 {
            let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
            let db = try SQLiteDB(path: "file:\(encoded)?mode=ro&immutable=1", readOnly: true)
            _ = try db.prepare("SELECT 1 FROM sqlite_master LIMIT 1").step()
            return (db, {})
        }
        let dir = (NSTemporaryDirectory() as NSString).appendingPathComponent("BarTab-read-\(UUID().uuidString)")
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cleanup = { _ = try? fm.removeItem(atPath: dir) }
        do {
            let copy = (dir as NSString).appendingPathComponent("conversation.db")
            try cloneOrCopy(path, to: copy)
            try cloneOrCopy(wal, to: copy + "-wal")
            let db = try SQLiteDB(path: copy)          // our own copy: SQLite may replay the WAL into it
            try db.exec("PRAGMA query_only = 1")
            _ = try db.prepare("SELECT 1 FROM sqlite_master LIMIT 1").step()
            return (db, cleanup)
        } catch {
            cleanup()
            throw error
        }
    }

    private static func cloneOrCopy(_ src: String, to dst: String) throws {
        if clonefile(src, dst, 0) == 0 { return }
        try FileManager.default.copyItem(atPath: src, toPath: dst)   // another volume: a real copy
    }

    struct Parsed {
        var model: String
        var input: Int64, cached: Int64, output: Int64, thinking: Int64
        var lastStepIndex: Int64
    }

    /// gen_metadata.data: field 1 is the request; inside it 4 = usage, 21 = model display name,
    /// 19 = model id, 20 = repeated key/value pairs (holds last_step_index).
    static func readRequest(db: OpaquePointer, rowid: Int64) -> Parsed? {
        guard let w = BlobWalker(db: db, table: "gen_metadata", column: "data", rowid: rowid) else { return nil }
        var req: (Int, Int)?
        var firstOwnStep: Int64?
        w.walk(from: 0, to: w.size) { field, off, len in
            if field == 1 { req = (off, len) }
            // Field 2: packed indices of the steps this request produced. Subagent
            // conversations have no last_step_index, so the step before the first one stands in.
            if field == 2, len <= 64, let b = w.read(off, len) {
                var i = b.startIndex
                if let v = Protobuf.varint(b[...], &i) { firstOwnStep = Int64(v) }
            }
            return true
        }
        guard let (rOff, rLen) = req else { return nil }
        var usage: [(Int, Protobuf.Value)]?
        var displayName: String?
        var modelID: String?
        var stepIndex: Int64?
        w.walk(from: rOff, to: rOff + rLen) { field, off, len in
            switch field {
            case 4 where len < 4096:
                if let b = w.read(off, len) { usage = Protobuf.fields(b[...]) }
            case 21 where len < 256:
                if let b = w.read(off, len) { displayName = String(bytes: b, encoding: .utf8) }
            case 19 where len < 256:
                if let b = w.read(off, len) { modelID = String(bytes: b, encoding: .utf8) }
            case 20 where len < 1024 && stepIndex == nil:
                if let b = w.read(off, len), let kv = Protobuf.fields(b[...]),
                   Protobuf.first(kv, 1)?.string == "last_step_index",
                   let v = Protobuf.first(kv, 2)?.string { stepIndex = Int64(v) }
            default: break
            }
            return true
        }
        guard let u = usage, let stepIndex = stepIndex ?? firstOwnStep.map({ max(0, $0 - 1) }) else { return nil }
        func n(_ f: Int) -> Int64 { Int64(Protobuf.first(u, f)?.uint ?? 0) }
        let model = modelName(display: displayName, id: modelID)
        return Parsed(model: model, input: n(2), cached: n(5), output: n(3), thinking: n(10), lastStepIndex: stepIndex)
    }

    /// The display name, unless it has no price and the model id does: Antigravity sometimes
    /// relabels a model ("Gemini Neon (XHigh)" for gemini-4-neon) while its id stays the same.
    /// Then the priced name is used, keeping the label's suffix: "Gemini 4 Neon (XHigh)".
    static func modelName(display: String?, id: String?, pricing: PricingTable = .bundled) -> String {
        let id = id?.isEmpty == false ? id : nil
        guard let display, !display.isEmpty else { return id ?? "unknown" }
        // Some ids also carry the effort setting: "gemini-4-hydrogen-tiered-high".
        if pricing.model(for: display) == nil, let id,
           let m = pricing.model(for: id)
            ?? pricing.model(for: id.replacing(#/(-tiered)?-(low|medium|high|xhigh)$/#, with: "")) {
            let suffix = display.firstIndex(of: "(").map { " " + display[$0...] } ?? ""
            return m.name + suffix
        }
        return display
    }

    /// steps.metadata: field 1 is a timestamp message whose field 1 is unix seconds.
    static func stepTimestamp(_ stmt: Statement, index: Int64) -> Date? {
        stmt.bind(index)
        guard (try? stmt.step()) == true else { return nil }
        let md = stmt.blob(0)
        guard let f = Protobuf.fields(md[...]), let tsMsg = Protobuf.first(f, 1)?.data,
              let tf = Protobuf.fields(tsMsg), let secs = Protobuf.first(tf, 1)?.uint, secs > 1_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(secs))
    }
}
