import Foundation

/// The coding tools whose usage is tracked.
public enum Tool: Int, CaseIterable, Codable, Sendable, Identifiable {
    case antigravity = 1
    case codex = 2
    case claudeCode = 3

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claudeCode: return "Claude Code"
        }
    }

    /// Default order in the panel.
    public static let defaultOrder: [Tool] = [.antigravity, .codex, .claudeCode]

    /// Bundle identifiers of the desktop apps whose icons represent the tool.
    public var iconBundleIDs: [String] {
        switch self {
        case .antigravity: return ["com.google.antigravity"]
        case .codex: return ["com.openai.codex", "com.openai.chat"]
        case .claudeCode: return ["com.anthropic.claudefordesktop"]
        }
    }
}

/// One model request, normalized across tools.
public struct UsageRecord: Sendable, Equatable {
    public var tool: Tool
    /// Stable key that identifies the request inside its tool, used to drop duplicates.
    public var dedupeKey: String
    public var timestamp: Date
    public var model: String
    public var project: String?
    public var session: String?
    /// Input tokens that were neither read from nor written to a cache.
    public var input: Int64
    public var cacheWrite5m: Int64
    public var cacheWrite1h: Int64
    public var cacheRead: Int64
    /// All output tokens, thinking included.
    public var output: Int64
    /// The thinking part of `output`, when the tool reports it.
    public var thinking: Int64

    public init(tool: Tool, dedupeKey: String, timestamp: Date, model: String, project: String?, session: String?,
                input: Int64, cacheWrite5m: Int64 = 0, cacheWrite1h: Int64 = 0, cacheRead: Int64,
                output: Int64, thinking: Int64) {
        self.tool = tool
        self.dedupeKey = dedupeKey
        self.timestamp = timestamp
        self.model = model
        self.project = project
        self.session = session
        self.input = input
        self.cacheWrite5m = cacheWrite5m
        self.cacheWrite1h = cacheWrite1h
        self.cacheRead = cacheRead
        self.output = output
        self.thinking = thinking
    }

    /// Every input token of the request: what providers use to pick long-context prices.
    public var promptTokens: Int64 { input + cacheWrite5m + cacheWrite1h + cacheRead }
}

/// A usage-limit window reported by a tool itself (never estimated).
public struct QuotaWindow: Sendable, Equatable {
    public var tool: Tool
    public var windowMinutes: Int
    public var usedPercent: Double
    public var resetsAt: Date
    public var observedAt: Date

    public init(tool: Tool, windowMinutes: Int, usedPercent: Double, resetsAt: Date, observedAt: Date) {
        self.tool = tool
        self.windowMinutes = windowMinutes
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.observedAt = observedAt
    }
}
