import Foundation

/// Prices per million tokens.
public struct PriceRates: Codable, Sendable, Equatable {
    public var input: Double
    public var cacheWrite5m: Double?
    public var cacheWrite1h: Double?
    public var cacheRead: Double
    public var output: Double
}

public struct PriceEntry: Codable, Sendable {
    /// First day (local calendar, inclusive) this price applies; nil means "since before tracking".
    public var from: String?
    /// Last day (inclusive); nil means "still current".
    public var until: String?
    public var input: Double
    public var cacheWrite5m: Double?
    public var cacheWrite1h: Double?
    public var cacheRead: Double
    public var output: Double
    public var longContext: LongContext?

    public struct LongContext: Codable, Sendable {
        /// Requests whose prompt is over this many tokens pay `rates`.
        public var overPromptTokens: Int64
        public var input: Double
        public var cacheWrite5m: Double?
        public var cacheWrite1h: Double?
        public var cacheRead: Double
        public var output: Double
    }

    var base: PriceRates { PriceRates(input: input, cacheWrite5m: cacheWrite5m, cacheWrite1h: cacheWrite1h, cacheRead: cacheRead, output: output) }
}

public struct ModelPrice: Codable, Sendable {
    public var id: String
    public var name: String
    public var provider: String
    public var prices: [PriceEntry]
}

public struct PricingTable: Codable, Sendable {
    public var version: String
    public var checked: String
    public var sources: [String: String]
    public var models: [ModelPrice]

    public static let bundled: PricingTable = {
        do {
            return try JSONDecoder().decode(PricingTable.self, from: Data(pricingJSON.utf8))
        } catch {
            fatalError("pricing table is invalid: \(error)")
        }
    }()

    private var byID: [String: ModelPrice] {
        Dictionary(models.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Turns any spelling a tool uses into a price-table id:
    /// "Gemini 4 Neon (XHigh)" -> "gemini-4-neon", "gpt-6.2-astra" -> "gpt-6-2-astra",
    /// "Claude Sonnet 4.6 (Thinking)" -> "claude-sonnet-4-6".
    public static func normalize(_ model: String) -> String {
        var s = model.lowercased()
        if let paren = s.firstIndex(of: "(") { s = String(s[..<paren]) }
        s = s.trimmingCharacters(in: .whitespaces)
        var out = ""
        var lastDash = false
        for ch in s {
            if ch.isLetter || ch.isNumber {
                out.append(ch); lastDash = false
            } else if !lastDash && !out.isEmpty {
                out.append("-"); lastDash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out
    }

    public func model(for name: String) -> ModelPrice? {
        byID[Self.normalize(name)]
    }

    /// Display name for a model as the tool reported it; keeps tool-specific suffixes like "(High)".
    public func displayName(for name: String) -> String {
        if name.contains(" ") { return name }            // already human readable (Antigravity)
        return model(for: name)?.name ?? name
    }

    /// What one request would cost on the API, split by kind of token (micro-dollars, unrounded).
    public struct CostParts: Sendable, Equatable {
        public var input = 0.0, cacheWrite = 0.0, cacheRead = 0.0, output = 0.0
        public var total: Double { input + cacheWrite + cacheRead + output }
        public init() {}
        public static func += (a: inout CostParts, b: CostParts) {
            a.input += b.input; a.cacheWrite += b.cacheWrite; a.cacheRead += b.cacheRead; a.output += b.output
        }
    }

    /// nil when the model has no public price.
    public func costParts(_ r: UsageRecord) -> CostParts? {
        guard let m = model(for: r.model) else { return nil }
        let day = Self.dayString(r.timestamp)
        guard let entry = m.prices.first(where: { e in
            (e.from == nil || e.from! <= day) && (e.until == nil || day <= e.until!)
        }) else { return nil }
        var rates = entry.base
        if let lc = entry.longContext, r.promptTokens > lc.overPromptTokens {
            // The whole request pays the long-context prices, cached part included.
            rates = PriceRates(input: lc.input, cacheWrite5m: lc.cacheWrite5m, cacheWrite1h: lc.cacheWrite1h, cacheRead: lc.cacheRead, output: lc.output)
        }
        // Dollars per million tokens × tokens = micro-dollars.
        var p = CostParts()
        p.input = Double(r.input) * rates.input
        // Tools that report cache writes (Claude) have cache-write prices; others never report them.
        p.cacheWrite = Double(r.cacheWrite5m) * (rates.cacheWrite5m ?? rates.input)
            + Double(r.cacheWrite1h) * (rates.cacheWrite1h ?? rates.input)
        p.cacheRead = Double(r.cacheRead) * rates.cacheRead
        p.output = Double(r.output) * rates.output
        return p
    }

    /// API-equivalent cost in micro-dollars, or nil when the model has no public price.
    public func costMicros(_ r: UsageRecord) -> Int64? {
        costParts(r).map { Int64($0.total.rounded()) }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")   // providers date price changes in UTC
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func dayString(_ d: Date) -> String { dayFormatter.string(from: d) }
}
