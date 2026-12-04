import Foundation

public struct ModelPricing: Codable, Sendable, Equatable {
    public var inputPerMillion: Double
    public var cacheReadPerMillion: Double
    public var cacheWritePerMillion: Double
    public var outputPerMillion: Double
    public var cacheWrite1hPerMillion: Double?

    public var effectiveCacheWrite1hPerMillion: Double {
        cacheWrite1hPerMillion ?? (cacheWritePerMillion * 1.6)
    }

    public init(
        inputPerMillion: Double,
        cacheReadPerMillion: Double,
        cacheWritePerMillion: Double,
        outputPerMillion: Double,
        cacheWrite1hPerMillion: Double? = nil
    ) {
        self.inputPerMillion = inputPerMillion
        self.cacheReadPerMillion = cacheReadPerMillion
        self.cacheWritePerMillion = cacheWritePerMillion
        self.outputPerMillion = outputPerMillion
        self.cacheWrite1hPerMillion = cacheWrite1hPerMillion
    }
}

public struct SubscriptionConfig: Codable, Sendable, Equatable {
    public var claudeMonthlyUSD: Double
    public var antigravityMonthlyUSD: Double
    public var kiroMonthlyUSD: Double

    public init(
        claudeMonthlyUSD: Double = 20.0,
        antigravityMonthlyUSD: Double = 20.0,
        kiroMonthlyUSD: Double = 0.0
    ) {
        self.claudeMonthlyUSD = claudeMonthlyUSD
        self.antigravityMonthlyUSD = antigravityMonthlyUSD
        self.kiroMonthlyUSD = kiroMonthlyUSD
    }
}

public struct PricingConfiguration: Codable, Sendable, Equatable {
    public var pricingVersion: Int?
    public var subscriptions: SubscriptionConfig
    public var kiroCreditRateUSD: Double
    public var rates: [String: ModelPricing]

    public static let currentPricingVersion = 3

    public init(
        pricingVersion: Int? = PricingConfiguration.currentPricingVersion,
        subscriptions: SubscriptionConfig = SubscriptionConfig(),
        kiroCreditRateUSD: Double = 0.04,
        rates: [String: ModelPricing] = PricingConfiguration.defaultRates
    ) {
        self.pricingVersion = pricingVersion
        self.subscriptions = subscriptions
        self.kiroCreditRateUSD = kiroCreditRateUSD
        self.rates = rates
    }

    public static let defaultRates: [String: ModelPricing] = [
        // Anthropic Claude (USD per 1M tokens)
        "claude-opus": ModelPricing(inputPerMillion: 4.0, cacheReadPerMillion: 0.20, cacheWritePerMillion: 5.0, outputPerMillion: 20.0, cacheWrite1hPerMillion: 8.0),
        "claude-opus-legacy": ModelPricing(inputPerMillion: 5.0, cacheReadPerMillion: 0.50, cacheWritePerMillion: 6.25, outputPerMillion: 25.0, cacheWrite1hPerMillion: 10.0),
        "claude-sonnet": ModelPricing(inputPerMillion: 2.0, cacheReadPerMillion: 0.10, cacheWritePerMillion: 2.50, outputPerMillion: 10.0, cacheWrite1hPerMillion: 4.0),
        "claude-sonnet-5": ModelPricing(inputPerMillion: 2.0, cacheReadPerMillion: 0.20, cacheWritePerMillion: 2.50, outputPerMillion: 10.0, cacheWrite1hPerMillion: 4.0),
        "claude-sonnet-46": ModelPricing(inputPerMillion: 3.0, cacheReadPerMillion: 0.30, cacheWritePerMillion: 3.75, outputPerMillion: 15.0, cacheWrite1hPerMillion: 6.0),
        "claude-fable": ModelPricing(inputPerMillion: 8.0, cacheReadPerMillion: 0.20, cacheWritePerMillion: 10.0, outputPerMillion: 40.0, cacheWrite1hPerMillion: 16.0),
        "claude-fable-5": ModelPricing(inputPerMillion: 10.0, cacheReadPerMillion: 1.00, cacheWritePerMillion: 12.50, outputPerMillion: 50.0, cacheWrite1hPerMillion: 20.0),
        "claude-haiku": ModelPricing(inputPerMillion: 0.10, cacheReadPerMillion: 0.01, cacheWritePerMillion: 0.125, outputPerMillion: 0.50, cacheWrite1hPerMillion: 0.20),
        "claude-haiku-45": ModelPricing(inputPerMillion: 1.00, cacheReadPerMillion: 0.10, cacheWritePerMillion: 1.25, outputPerMillion: 5.00, cacheWrite1hPerMillion: 2.00),

        // Google Gemini / Antigravity (implicit caching has $0 write surcharge; thinking billed as output)
        "agy-neon": ModelPricing(inputPerMillion: 3.00, cacheReadPerMillion: 0.15, cacheWritePerMillion: 0.0, outputPerMillion: 15.0),
        "agy-hydrogen": ModelPricing(inputPerMillion: 1.50, cacheReadPerMillion: 0.075, cacheWritePerMillion: 0.0, outputPerMillion: 7.50),
        "agy-carbon": ModelPricing(inputPerMillion: 2.00, cacheReadPerMillion: 0.10, cacheWritePerMillion: 0.0, outputPerMillion: 10.0),
        "agy-pro-31": ModelPricing(inputPerMillion: 2.00, cacheReadPerMillion: 0.20, cacheWritePerMillion: 0.0, outputPerMillion: 12.0),
        "agy-flash-38": ModelPricing(inputPerMillion: 0.75, cacheReadPerMillion: 0.075, cacheWritePerMillion: 0.0, outputPerMillion: 3.75),
        "agy-flash": ModelPricing(inputPerMillion: 0.50, cacheReadPerMillion: 0.05, cacheWritePerMillion: 0.0, outputPerMillion: 3.0),
        "agy-legacy": ModelPricing(inputPerMillion: 1.25, cacheReadPerMillion: 0.125, cacheWritePerMillion: 0.0, outputPerMillion: 10.0),
        "agy-claude": ModelPricing(inputPerMillion: 3.0, cacheReadPerMillion: 0.30, cacheWritePerMillion: 3.75, outputPerMillion: 15.0),

        "stealth": ModelPricing(inputPerMillion: 0.0, cacheReadPerMillion: 0.0, cacheWritePerMillion: 0.0, outputPerMillion: 0.0),
        "local": ModelPricing(inputPerMillion: 0.0, cacheReadPerMillion: 0.0, cacheWritePerMillion: 0.0, outputPerMillion: 0.0),
    ]

    public static func rateKey(provider: String, modelId: String, family: String) -> String {
        if provider == "local" {
            return "local"
        }
        let lowerModel = modelId.lowercased()
        let lowerFam = family.lowercased()

        if lowerModel.contains("stealth") || lowerFam.contains("stealth") {
            return "stealth"
        }

        if provider == "claude" {
            if lowerFam.contains("opus") || lowerModel.contains("opus") {
                if lowerModel.contains("5-5") || lowerModel.contains("5.5") { return "claude-opus" }
                if lowerModel.contains("opus-5") || lowerModel.contains("opus 5")
                    || lowerModel.contains("4-8") || lowerModel.contains("4.8")
                    || lowerModel.contains("4-7") || lowerModel.contains("4.7")
                    || lowerModel.contains("4-6") || lowerModel.contains("4.6") {
                    return "claude-opus-legacy"
                }
                return "claude-opus"
            }
            if lowerFam.contains("fable") || lowerModel.contains("fable") {
                if lowerModel.contains("5-2") || lowerModel.contains("5.2") { return "claude-fable" }
                if lowerModel.contains("fable-5") || lowerModel.contains("fable 5") { return "claude-fable-5" }
                return "claude-fable"
            }
            if lowerFam.contains("haiku") || lowerModel.contains("haiku") {
                if lowerModel.contains("5-5") || lowerModel.contains("5.5") { return "claude-haiku" }
                if lowerModel.contains("4-5") || lowerModel.contains("4.5") { return "claude-haiku-45" }
                return "claude-haiku"
            }
            if lowerModel.contains("5-5") || lowerModel.contains("5.5") { return "claude-sonnet" }
            if lowerModel.contains("sonnet-5") || lowerModel.contains("sonnet 5") { return "claude-sonnet-5" }
            if lowerModel.contains("4-6") || lowerModel.contains("4.6") || lowerModel.contains("4-5") || lowerModel.contains("4.5") {
                return "claude-sonnet-46"
            }
            return "claude-sonnet"
        }

        if provider == "antigravity" {
            if lowerFam.contains("neon") || lowerModel.contains("neon") { return "agy-neon" }
            if lowerModel.contains("3.1-pro") || lowerModel.contains("3.1 pro") { return "agy-pro-31" }
            if lowerFam.contains("hydrogen") || lowerModel.contains("hydrogen") { return "agy-hydrogen" }
            if lowerFam.contains("carbon") || lowerModel.contains("carbon") { return "agy-carbon" }
            if lowerModel.contains("3.8-flash") || lowerModel.contains("3.8 flash") { return "agy-flash-38" }
            if lowerFam.contains("flash") || lowerModel.contains("flash") { return "agy-flash" }
            if lowerFam.contains("claude") || lowerModel.contains("claude") { return "agy-claude" }
            return "agy-legacy"
        }

        if provider == "kiro" {
            if lowerModel.contains("opus") { return "claude-opus" }
            if lowerModel.contains("haiku") { return "claude-haiku" }
            return "claude-sonnet"
        }

        return "claude-sonnet"
    }

    public func pricing(provider: String, modelId: String, family: String) -> ModelPricing {
        let key = Self.rateKey(provider: provider, modelId: modelId, family: family)
        return rates[key] ?? Self.defaultRates[key] ?? ModelPricing(inputPerMillion: 2.0, cacheReadPerMillion: 0.10, cacheWritePerMillion: 2.50, outputPerMillion: 10.0, cacheWrite1hPerMillion: 4.0)
    }

    public func estimateCostUSD(
        provider: String,
        modelId: String,
        family: String,
        inputTokens: Int64,
        cacheReadTokens: Int64,
        cacheWriteTokens: Int64,
        cacheWrite1hTokens: Int64 = 0,
        outputTokens: Int64,
        credits: Double
    ) -> (valueUSD: Double, cacheSavingsUSD: Double) {
        if provider == "local" {
            return (0.0, 0.0)
        }
        if provider == "kiro" {
            return (max(0.0, credits) * kiroCreditRateUSD, 0.0)
        }
        let rate = pricing(provider: provider, modelId: modelId, family: family)
        if rate.inputPerMillion == 0 && rate.cacheReadPerMillion == 0 && rate.cacheWritePerMillion == 0 && rate.outputPerMillion == 0 {
            return (0.0, 0.0)
        }
        let cw1h = min(max(0, cacheWrite1hTokens), max(0, cacheWriteTokens))
        let cw5m = max(0, cacheWriteTokens - cw1h)
        let inputCost = (Double(inputTokens) * rate.inputPerMillion) / 1_000_000.0
        let cacheReadCost = (Double(cacheReadTokens) * rate.cacheReadPerMillion) / 1_000_000.0
        let cacheWriteCost = (Double(cw5m) * rate.cacheWritePerMillion + Double(cw1h) * rate.effectiveCacheWrite1hPerMillion) / 1_000_000.0
        let outputCost = (Double(outputTokens) * rate.outputPerMillion) / 1_000_000.0
        let savings = (Double(cacheReadTokens) * max(0.0, rate.inputPerMillion - rate.cacheReadPerMillion)) / 1_000_000.0
        return (inputCost + cacheReadCost + cacheWriteCost + outputCost, savings)
    }
}

public final class PricingStore: @unchecked Sendable {
    public static let shared = PricingStore()

    private let lock = NSLock()
    private var cached: PricingConfiguration?
    private var cachedMtime: TimeInterval?

    private var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("llm-track", isDirectory: true)
            .appendingPathComponent("pricing.json")
    }

    public init() {}

    private func currentFileMtime() -> TimeInterval? {
        (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970
    }

    public func load() -> PricingConfiguration {
        lock.lock()
        defer { lock.unlock() }

        let diskMtime = currentFileMtime()
        if let existing = cached,
           (diskMtime == nil && cachedMtime == nil) || (diskMtime != nil && cachedMtime != nil && abs(diskMtime! - cachedMtime!) < 0.001) {
            return existing
        }

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(PricingConfiguration.self, from: data) {
            var merged = decoded
            var needsSave = false
            if (merged.pricingVersion ?? 1) < PricingConfiguration.currentPricingVersion {
                // Migrate untouched v1/v2 auto-generated rates to calibrated v3 rates while preserving user edits & subscriptions.
                let v1Opus = ModelPricing(inputPerMillion: 15.0, cacheReadPerMillion: 1.50, cacheWritePerMillion: 18.75, outputPerMillion: 75.0)
                let v1Sonnet = ModelPricing(inputPerMillion: 3.0, cacheReadPerMillion: 0.30, cacheWritePerMillion: 3.75, outputPerMillion: 15.0)
                let v1Haiku = ModelPricing(inputPerMillion: 1.0, cacheReadPerMillion: 0.10, cacheWritePerMillion: 1.25, outputPerMillion: 5.0)
                if merged.rates["claude-opus"] == v1Opus { merged.rates["claude-opus"] = PricingConfiguration.defaultRates["claude-opus"] }
                if merged.rates["claude-sonnet"] == v1Sonnet { merged.rates["claude-sonnet"] = PricingConfiguration.defaultRates["claude-sonnet"] }
                if merged.rates["claude-fable"] == v1Sonnet { merged.rates["claude-fable"] = PricingConfiguration.defaultRates["claude-fable"] }
                if merged.rates["claude-haiku"] == v1Haiku { merged.rates["claude-haiku"] = PricingConfiguration.defaultRates["claude-haiku"] }

                let v2Neon = ModelPricing(inputPerMillion: 2.50, cacheReadPerMillion: 0.25, cacheWritePerMillion: 2.50, outputPerMillion: 15.0)
                let v2Hydrogen = ModelPricing(inputPerMillion: 2.50, cacheReadPerMillion: 0.25, cacheWritePerMillion: 2.50, outputPerMillion: 15.0)
                let v2Carbon = ModelPricing(inputPerMillion: 1.25, cacheReadPerMillion: 0.125, cacheWritePerMillion: 1.25, outputPerMillion: 10.0)
                let v2Legacy = ModelPricing(inputPerMillion: 1.25, cacheReadPerMillion: 0.125, cacheWritePerMillion: 1.25, outputPerMillion: 10.0)
                let v2Flash = ModelPricing(inputPerMillion: 0.50, cacheReadPerMillion: 0.05, cacheWritePerMillion: 0.50, outputPerMillion: 3.0)
                let v2FableA = ModelPricing(inputPerMillion: 8.0, cacheReadPerMillion: 0.80, cacheWritePerMillion: 10.0, outputPerMillion: 40.0, cacheWrite1hPerMillion: 16.0)
                let v2FableB = ModelPricing(inputPerMillion: 8.0, cacheReadPerMillion: 0.80, cacheWritePerMillion: 10.0, outputPerMillion: 40.0)
                if merged.rates["agy-neon"] == v2Neon { merged.rates["agy-neon"] = PricingConfiguration.defaultRates["agy-neon"] }
                if merged.rates["agy-hydrogen"] == v2Hydrogen { merged.rates["agy-hydrogen"] = PricingConfiguration.defaultRates["agy-hydrogen"] }
                if merged.rates["agy-carbon"] == v2Carbon { merged.rates["agy-carbon"] = PricingConfiguration.defaultRates["agy-carbon"] }
                if merged.rates["agy-legacy"] == v2Legacy { merged.rates["agy-legacy"] = PricingConfiguration.defaultRates["agy-legacy"] }
                if merged.rates["agy-flash"] == v2Flash { merged.rates["agy-flash"] = PricingConfiguration.defaultRates["agy-flash"] }
                if merged.rates["claude-fable"] == v2FableA || merged.rates["claude-fable"] == v2FableB {
                    merged.rates["claude-fable"] = PricingConfiguration.defaultRates["claude-fable"]
                }

                merged.pricingVersion = PricingConfiguration.currentPricingVersion
                needsSave = true
            }
            for (k, v) in PricingConfiguration.defaultRates where merged.rates[k] == nil {
                merged.rates[k] = v
                needsSave = true
            }
            cached = merged
            if needsSave { saveLocked(merged) }
            cachedMtime = currentFileMtime() ?? diskMtime
            return merged
        }

        let fallback = PricingConfiguration()
        cached = fallback
        saveLocked(fallback)
        cachedMtime = currentFileMtime()
        return fallback
    }

    public func save(_ config: PricingConfiguration) throws {
        lock.lock()
        defer { lock.unlock() }
        var normalized = config
        normalized.pricingVersion = PricingConfiguration.currentPricingVersion
        for (k, v) in PricingConfiguration.defaultRates where normalized.rates[k] == nil {
            normalized.rates[k] = v
        }
        try saveLockedThrowing(normalized)
        cached = normalized
        cachedMtime = currentFileMtime()
    }

    private func saveLocked(_ config: PricingConfiguration) {
        try? saveLockedThrowing(config)
    }

    private func saveLockedThrowing(_ config: PricingConfiguration) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}
