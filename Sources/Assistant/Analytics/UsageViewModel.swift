import Foundation
import SwiftUI

// MARK: - Filter & Selection Enums

public enum UsagePeriodPreset: String, CaseIterable, Identifiable, Sendable {
    case daily
    case weekly
    case monthly
    case yearly
    case all
    case custom

    public var id: String { rawValue }

    public static var selectableCases: [UsagePeriodPreset] {
        [.daily, .weekly, .monthly, .yearly, .all]
    }

    public var title: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        case .all: "All Time"
        case .custom: "Custom"
        }
    }

    public var shortTitle: String {
        switch self {
        case .daily: "Day"
        case .weekly: "Week"
        case .monthly: "30d"
        case .yearly: "Year"
        case .all: "All"
        case .custom: "Custom"
        }
    }
}

public enum UsageProviderScope: String, CaseIterable, Identifiable, Sendable {
    case all
    case antigravity
    case claude
    case kiro
    case local

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All Providers"
        case .antigravity: "Antigravity"
        case .claude: "Claude Code"
        case .kiro: "Kiro CLI"
        case .local: "Local"
        }
    }

    public var shortTitle: String {
        switch self {
        case .all: "All"
        case .antigravity: "Antigravity"
        case .claude: "Claude"
        case .kiro: "Kiro"
        case .local: "Local"
        }
    }

    public var color: Color {
        switch self {
        case .all: AssistantTheme.Colors.aiUsageAccent
        case .antigravity: Color(red: 0.23, green: 0.51, blue: 0.96)
        case .claude: Color(red: 0.55, green: 0.36, blue: 0.96)
        case .kiro: Color(red: 0.96, green: 0.62, blue: 0.04)
        case .local: Color(red: 0.39, green: 0.45, blue: 0.55)
        }
    }
}

public enum UsageChartMetric: String, CaseIterable, Identifiable, Sendable {
    case tokens
    case value

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .tokens: "Tokens"
        case .value: "Value $"
        }
    }
}

public enum UsageChartStack: String, CaseIterable, Identifiable, Sendable {
    case provider
    case tokenType

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .provider: "Provider"
        case .tokenType: "Token Type"
        }
    }
}

public enum UsageShareMetric: String, CaseIterable, Identifiable, Sendable {
    case tokens
    case value

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .tokens: "Tokens"
        case .value: "Value $"
        }
    }
}

public enum UsageTrajectoryGranularity: String, Sendable {
    case daily
    case weekly
    case monthly
}

public enum UsageTableSortKey: String, CaseIterable, Sendable {
    case displayName
    case providerLabel
    case inputTokens
    case cacheReadTokens
    case cacheWriteTokens
    case outputTokens
    case thinkingTokens
    case totalTokens
    case cacheHitRate
    case valueUSD
}

public enum UsageSortDirection: Sendable {
    case ascending
    case descending

    public mutating func toggle() {
        self = (self == .ascending) ? .descending : .ascending
    }
}

// MARK: - Derived View Data Models

public struct UsageTokenTypeAttribution: Sendable, Equatable {
    public let input: Double
    public let cacheRead: Double
    public let cacheWrite: Double
    public let output: Double
    public let thinking: Double

    public static let zero = UsageTokenTypeAttribution(input: 0, cacheRead: 0, cacheWrite: 0, output: 0, thinking: 0)
}

public struct UsageMetricsSummary: Sendable, Equatable {
    public var inputTokens: Int64 = 0
    public var cacheReadTokens: Int64 = 0
    public var cacheWriteTokens: Int64 = 0
    public var outputTokens: Int64 = 0
    public var thinkingTokens: Int64 = 0
    public var cachedOutputTokens: Int64 = 0
    public var totalTokens: Int64 = 0
    public var calls: Int64 = 0
    public var credits: Double = 0
    public var valueUSD: Double = 0
    public var cacheSavingsUSD: Double = 0
    public var isEstimated: Bool = false

    public var promptDenom: Int64 {
        inputTokens + cacheReadTokens + cacheWriteTokens
    }

    public var responseOutputTokens: Int64 {
        max(0, outputTokens - thinkingTokens)
    }

    public var clampedThinkingTokens: Int64 {
        min(outputTokens, thinkingTokens)
    }

    public var cacheHitRate: Double {
        promptDenom > 0 ? Double(cacheReadTokens) / Double(promptDenom) : 0
    }

    public var ioRatio: Double? {
        outputTokens > 0 ? Double(promptDenom) / Double(outputTokens) : nil
    }
}

public struct UsageKPISnapshot: Sendable, Equatable {
    public let metrics: UsageMetricsSummary
    public let activeWindowDays: Int
    public let activeScopeDays: Int
    public let scopedSubscriptionCost: Double
    public let scopedSubscriptionNote: String?
    public let netValueUSD: Double
    public let roiMultiple: Double?

    public static let empty = UsageKPISnapshot(
        metrics: UsageMetricsSummary(),
        activeWindowDays: 30,
        activeScopeDays: 0,
        scopedSubscriptionCost: 0,
        scopedSubscriptionNote: nil,
        netValueUSD: 0,
        roiMultiple: nil
    )
}

public struct UsageTrajectorySeriesItem: Identifiable, Sendable {
    public let id: String
    public let label: String
    public let color: Color
    public let totalValue: Double
}

public struct UsageTrajectorySegment: Identifiable, Sendable {
    public var id: String { "\(bucketKey)-\(seriesKey)" }
    public let bucketKey: String
    public let bucketLabel: String
    public let seriesKey: String
    public let seriesLabel: String
    public let value: Double
    public let color: Color
}

public struct UsageTrajectoryBucket: Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let startDay: String
    public let endDay: String
    public let label: String
    public let granularity: UsageTrajectoryGranularity

    public var antigravity: Double = 0
    public var claude: Double = 0
    public var kiro: Double = 0
    public var local: Double = 0

    public var input: Double = 0
    public var cacheRead: Double = 0
    public var cacheWrite: Double = 0
    public var output: Double = 0
    public var thinking: Double = 0

    public var total: Double = 0
    public var calls: Int64 = 0

    public func value(for seriesKey: String) -> Double {
        switch seriesKey {
        case "antigravity": antigravity
        case "claude": claude
        case "kiro": kiro
        case "local": local
        case "input": input
        case "cacheRead": cacheRead
        case "cacheWrite": cacheWrite
        case "output": output
        case "thinking": thinking
        default: 0
        }
    }
}

public struct UsageModelShareEntry: Identifiable, Sendable {
    public var id: String { label }
    public let label: String
    public let isOther: Bool
    public let value: Double
    public let tokens: Int64
    public let usd: Double
    public let calls: Int64
    public let pct: Double
    public let color: Color
}

public struct UsageTokenAnatomySegment: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let tokens: Int64
    public let share: Double
    public let color: Color
}

public struct UsageTokenAnatomyBucket: Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let title: String
    public let color: Color
    public let metrics: UsageMetricsSummary
    public let shareOfScope: Double
    public let segments: [UsageTokenAnatomySegment]
}

public struct UsageSubscriptionROIRow: Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let color: Color
    public let subMonthly: Double
    public let subProrated: Double
    public let valueUSD: Double
    public let isCombined: Bool
    public let note: String

    public var netValue: Double { valueUSD - subProrated }
    public var multiple: Double? { subProrated > 0.005 ? valueUSD / subProrated : nil }
}

public struct UsageHeatmapCell: Identifiable, Sendable {
    public let id: String
    public let column: Int
    public let weekdayRow: Int
    public let isPadding: Bool
    public let day: String
    public let tokens: Int64
    public let calls: Int64
    public let allProviderUSD: Double
    public let level: Int
}

public struct UsageHeatmapMonthLabel: Identifiable, Sendable {
    public var id: String { "\(column)-\(title)" }
    public let column: Int
    public let title: String
}

public struct UsageHeatmapSnapshot: Sendable {
    public let cells: [UsageHeatmapCell]
    public let monthLabels: [UsageHeatmapMonthLabel]
    public let columnCount: Int
    public let activeDays: Int
    public let totalTokens: Int64

    public static let empty = UsageHeatmapSnapshot(
        cells: [],
        monthLabels: [],
        columnCount: 53,
        activeDays: 0,
        totalTokens: 0
    )
}

public struct UsageModelTableRow: Identifiable, Sendable {
    public var id: String { "\(provider)::\(modelId)" }
    public let modelId: String
    public let displayName: String
    public let provider: String
    public let providerLabel: String
    public let family: String
    public let inputTokens: Int64
    public let cacheReadTokens: Int64
    public let cacheWriteTokens: Int64
    public let outputTokens: Int64
    public let thinkingTokens: Int64
    public let cachedOutputTokens: Int64
    public let totalTokens: Int64
    public let calls: Int64
    public let credits: Double
    public let valueUSD: Double
    public let isEstimated: Bool
    public let cacheHitRate: Double?
}

public struct UsagePricingPreset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let subscriptions: SubscriptionConfig

    public static let allPresets: [UsagePricingPreset] = [
        UsagePricingPreset(
            id: "pro",
            title: "Pro Tiers",
            subtitle: "$20 / $20 / $0 Kiro",
            subscriptions: SubscriptionConfig(claudeMonthlyUSD: 20, antigravityMonthlyUSD: 20, kiroMonthlyUSD: 0)
        ),
        UsagePricingPreset(
            id: "max",
            title: "Max / Power",
            subtitle: "$100 / $20 / $40",
            subscriptions: SubscriptionConfig(claudeMonthlyUSD: 100, antigravityMonthlyUSD: 20, kiroMonthlyUSD: 40)
        ),
        UsagePricingPreset(
            id: "payg",
            title: "Pay-as-you-go",
            subtitle: "$0 subscriptions",
            subscriptions: SubscriptionConfig(claudeMonthlyUSD: 0, antigravityMonthlyUSD: 0, kiroMonthlyUSD: 0)
        )
    ]

    public func matches(_ config: SubscriptionConfig) -> Bool {
        abs(config.claudeMonthlyUSD - subscriptions.claudeMonthlyUSD) < 0.01
            && abs(config.antigravityMonthlyUSD - subscriptions.antigravityMonthlyUSD) < 0.01
            && abs(config.kiroMonthlyUSD - subscriptions.kiroMonthlyUSD) < 0.01
    }
}

public struct UsageRateMeta: Identifiable, Sendable {
    public let id: String
    public let label: String

    public static let orderedKeys: [UsageRateMeta] = [
        UsageRateMeta(id: "agy-neon", label: "Antigravity · Gemini 4 Neon"),
        UsageRateMeta(id: "agy-hydrogen", label: "Antigravity · Gemini 4 Hydrogen"),
        UsageRateMeta(id: "agy-carbon", label: "Antigravity · Gemini 4 Carbon (Promo)"),
        UsageRateMeta(id: "agy-pro-31", label: "Antigravity · Gemini 3.1 Pro"),
        UsageRateMeta(id: "agy-flash-38", label: "Antigravity · Gemini 3.8 Flash (Intro)"),
        UsageRateMeta(id: "agy-flash", label: "Antigravity · Gemini 3 Flash / Workers"),
        UsageRateMeta(id: "agy-claude", label: "Antigravity · Claude Hosted"),
        UsageRateMeta(id: "agy-legacy", label: "Antigravity · Gemini 2.5 / Legacy"),
        UsageRateMeta(id: "claude-opus", label: "Claude Code · Opus 5.5"),
        UsageRateMeta(id: "claude-opus-legacy", label: "Claude Code · Opus 4.7 / 4.8 / 5"),
        UsageRateMeta(id: "claude-sonnet", label: "Claude Code · Sonnet 5.5"),
        UsageRateMeta(id: "claude-sonnet-5", label: "Claude Code · Sonnet 5"),
        UsageRateMeta(id: "claude-sonnet-46", label: "Claude Code · Sonnet 4.6"),
        UsageRateMeta(id: "claude-fable", label: "Claude Code · Fable 5.2"),
        UsageRateMeta(id: "claude-fable-5", label: "Claude Code · Fable 5"),
        UsageRateMeta(id: "claude-haiku", label: "Claude Code · Haiku 5.5"),
        UsageRateMeta(id: "claude-haiku-45", label: "Claude Code · Haiku 4.5"),
        UsageRateMeta(id: "stealth", label: "Claude Code · Stealth / Free"),
        UsageRateMeta(id: "local", label: "Local · Qwen / LM Studio")
    ]
}

// MARK: - Formatting Helpers

public enum UsageFormatters {
    private static let integerFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f
    }()

    private static let decimalOneFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        return f
    }()

    private static let usdThousandsFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    public static func formatMillions(_ tokens: Int64) -> String {
        if tokens > 0 && tokens < 5_000 {
            return "<0.01M"
        }
        let m = Double(tokens) / 1_000_000.0
        if m >= 1_000 {
            return (decimalOneFormatter.string(from: NSNumber(value: m)) ?? String(format: "%.1f", m)) + "M"
        }
        if m >= 10 {
            return String(format: "%.1fM", m)
        }
        return String(format: "%.2fM", m)
    }

    public static func formatCompactTokens(_ tokens: Int64) -> String {
        if tokens > 0 && tokens < 10_000 {
            return "\(formatInt(tokens)) tok"
        }
        return formatMillions(tokens)
    }

    public static func formatInt(_ n: Int64) -> String {
        integerFormatter.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    public static func formatInt(_ n: Int) -> String {
        integerFormatter.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    public static func formatUSD(_ val: Double) -> String {
        let absVal = abs(val)
        let formatted = absVal >= 1_000
            ? (usdThousandsFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.2f", absVal))
            : String(format: "%.2f", absVal)
        return val < -0.005 ? "-$\(formatted)" : "$\(formatted)"
    }

    public static func formatSignedUSD(_ val: Double) -> String {
        if abs(val) < 0.005 { return "$0.00" }
        return val > 0 ? "+\(formatUSD(val))" : formatUSD(val)
    }

    public static func formatPercent(_ ratio: Double) -> String {
        String(format: "%.1f%%", ratio * 100.0)
    }

    public static func formatAxisValue(_ val: Double, isMoney: Bool) -> String {
        if isMoney {
            if val >= 1_000 {
                let k = val / 1_000.0
                return abs(val.truncatingRemainder(dividingBy: 1_000)) < 0.001
                    ? String(format: "$%.0fk", k)
                    : String(format: "$%.1fk", k)
            }
            if val >= 10 || abs(val - val.rounded()) < 0.001 {
                return String(format: "$%.0f", val.rounded())
            }
            return String(format: "$%.2f", val)
        }
        let m = val / 1_000_000.0
        if m >= 1_000 { return String(format: "%.1fB", m / 1_000.0) }
        if m >= 10 { return String(format: "%.0fM", m.rounded()) }
        if m >= 1 {
            return abs(m - m.rounded()) < 0.05 ? String(format: "%.0fM", m.rounded()) : String(format: "%.1fM", m)
        }
        if m <= 0 { return "0" }
        return String(format: "%.2fM", m)
    }

    public static func formatChartValue(_ val: Double, isMoney: Bool) -> String {
        isMoney ? formatUSD(val) : formatMillions(Int64(val.rounded()))
    }
}

// MARK: - ViewModel

@MainActor
public final class UsageViewModel: ObservableObject {

    // MARK: Filter & UI State

    @Published public var period: UsagePeriodPreset = .monthly
    @Published public var customStartDate: Date
    @Published public var customEndDate: Date
    @Published public var scope: UsageProviderScope = .all

    @Published public var chartMetric: UsageChartMetric = .tokens {
        didSet { recomputeTrajectory() }
    }
    @Published public var chartStack: UsageChartStack = .provider {
        didSet { recomputeTrajectory() }
    }
    @Published public var shareMetric: UsageShareMetric = .tokens {
        didSet { recomputeShare() }
    }

    @Published public private(set) var selectedDay: String?
    @Published public private(set) var familyFilter: String?
    @Published public var searchQuery: String = ""
    @Published public private(set) var sortKey: UsageTableSortKey = .totalTokens
    @Published public private(set) var sortDirection: UsageSortDirection = .descending

    @Published public var isPricingSheetPresented: Bool = false

    // MARK: Loaded Data State

    @Published public private(set) var report: UsageReport?
    @Published public private(set) var pricing: PricingConfiguration = PricingStore.shared.load()
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var isReindexing: Bool = false
    @Published public private(set) var errorMessage: String?

    // MARK: Derived Snapshots

    @Published public private(set) var kpis: UsageKPISnapshot = .empty
    @Published public private(set) var trajectoryBuckets: [UsageTrajectoryBucket] = []
    @Published public private(set) var trajectoryGranularity: UsageTrajectoryGranularity = .daily
    @Published public private(set) var trajectorySpanDays: Int = 30
    @Published public private(set) var trajectorySeries: [UsageTrajectorySeriesItem] = []
    @Published public private(set) var modelShareEntries: [UsageModelShareEntry] = []
    @Published public private(set) var tokenAnatomyBuckets: [UsageTokenAnatomyBucket] = []
    @Published public private(set) var subscriptionROIRows: [UsageSubscriptionROIRow] = []
    @Published public private(set) var heatmap: UsageHeatmapSnapshot = .empty
    @Published public private(set) var tableRows: [UsageModelTableRow] = []
    @Published public private(set) var tableTotals: UsageMetricsSummary = UsageMetricsSummary()

    private var startDateString: String
    private var endDateString: String
    private var loadTask: Task<Void, Never>?
    private var loadSeq: UInt64 = 0

    // MARK: Palette Constants

    public enum TokenColors {
        public static let input = Color(red: 0.22, green: 0.74, blue: 0.97)
        public static let cacheRead = Color(red: 0.06, green: 0.73, blue: 0.51)
        public static let cacheWrite = Color(red: 0.08, green: 0.72, blue: 0.65)
        public static let output = Color(red: 0.96, green: 0.25, blue: 0.37)
        public static let thinking = Color(red: 0.92, green: 0.70, blue: 0.03)
        public static let combined: Color = AssistantTheme.Colors.aiUsageAccent
    }

    public init() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -29, to: today) ?? today
        self.customStartDate = start
        self.customEndDate = today
        self.startDateString = Self.isoString(from: start)
        self.endDateString = Self.isoString(from: today)
    }

    // MARK: - Public Actions

    public func load(forceRefresh: Bool = false) {
        loadTask?.cancel()
        loadSeq &+= 1
        let seq = loadSeq

        isLoading = true
        if forceRefresh {
            isReindexing = true
        }
        errorMessage = nil

        if forceRefresh, period != .custom, period != .all {
            let range = Self.computeDates(for: period)
            startDateString = range.startString
            endDateString = range.endString
            customStartDate = range.startDate
            customEndDate = range.endDate
        }

        let effectiveStart = period == .all ? "all" : startDateString
        let effectiveEnd = period == .all ? "all" : endDateString

        loadTask = Task { @MainActor [weak self] in
            let loadedReport = await Task.detached(priority: .userInitiated) {
                UsageAnalyticsEngine.shared.query(
                    start: effectiveStart,
                    end: effectiveEnd,
                    forceRefresh: forceRefresh
                )
            }.value
            guard let self, seq == self.loadSeq, !Task.isCancelled else { return }
            self.report = loadedReport
            self.pricing = loadedReport.pricing
            if self.period == .all {
                self.startDateString = loadedReport.range.start
                self.endDateString = loadedReport.range.end
                if let sd = Self.date(fromISO: loadedReport.range.start) {
                    self.customStartDate = sd
                }
                if let ed = Self.date(fromISO: loadedReport.range.end) {
                    self.customEndDate = ed
                }
            }
            self.isLoading = false
            self.isReindexing = false
            self.recomputeAll()
        }
    }

    public func setPeriod(_ period: UsagePeriodPreset) {
        self.period = period
        self.selectedDay = nil
        if period != .all && period != .custom {
            let range = Self.computeDates(for: period)
            self.startDateString = range.startString
            self.endDateString = range.endString
            self.customStartDate = range.startDate
            self.customEndDate = range.endDate
        }
        load(forceRefresh: false)
    }

    public func setCustomStart(_ date: Date) {
        let dayStart = Calendar.current.startOfDay(for: date)
        let s = Self.isoString(from: dayStart)
        var e = Self.isoString(from: Calendar.current.startOfDay(for: customEndDate))
        if s > e {
            e = s
            customEndDate = dayStart
        }
        customStartDate = dayStart
        startDateString = s
        endDateString = e
        period = .custom
        selectedDay = nil
        load(forceRefresh: false)
    }

    public func setCustomEnd(_ date: Date) {
        let dayEnd = Calendar.current.startOfDay(for: date)
        let e = Self.isoString(from: dayEnd)
        var s = Self.isoString(from: Calendar.current.startOfDay(for: customStartDate))
        if s > e {
            s = e
            customStartDate = dayEnd
        }
        customEndDate = dayEnd
        startDateString = s
        endDateString = e
        period = .custom
        selectedDay = nil
        load(forceRefresh: false)
    }

    public func setScope(_ scope: UsageProviderScope) {
        self.scope = scope
        recomputeAll()
    }

    public func toggleHeatmapDay(_ day: String) {
        if let cell = heatmap.cells.first(where: { !$0.isPadding && $0.day == day }) {
            if cell.tokens <= 0 && selectedDay != day { return }
        }
        let nextSelected: String? = (selectedDay == day) ? nil : day
        selectedDay = nextSelected

        let curStart = report?.range.start ?? startDateString
        let curEnd = report?.range.end ?? endDateString
        if let nextSelected, (nextSelected < curStart || nextSelected > curEnd) {
            period = .custom
            let newStart = min(nextSelected, curStart)
            let newEnd = max(nextSelected, curEnd)
            startDateString = newStart
            endDateString = newEnd
            if let sd = Self.date(fromISO: newStart) { customStartDate = sd }
            if let ed = Self.date(fromISO: newEnd) { customEndDate = ed }
            load(forceRefresh: false)
            return
        }
        recomputeAll()
    }

    public func selectTrajectoryBucket(_ bucket: UsageTrajectoryBucket) {
        guard bucket.total > 0 else { return }
        if bucket.granularity == .daily {
            selectedDay = (selectedDay == bucket.startDay) ? nil : bucket.startDay
            recomputeAll()
        } else {
            period = .custom
            selectedDay = nil
            startDateString = bucket.startDay
            endDateString = bucket.endDay
            if let sd = Self.date(fromISO: bucket.startDay) { customStartDate = sd }
            if let ed = Self.date(fromISO: bucket.endDay) { customEndDate = ed }
            load(forceRefresh: false)
        }
    }

    public func clearDayFilter() {
        guard selectedDay != nil else { return }
        selectedDay = nil
        recomputeAll()
    }

    public func toggleFamilyFilter(_ family: String) {
        guard family != "Other models" else { return }
        let next: String? = (familyFilter == family) ? nil : family
        familyFilter = next
        searchQuery = next ?? ""
        recomputeShare()
        recomputeTable()
    }

    public func clearFamilyFilter() {
        guard familyFilter != nil || !searchQuery.isEmpty else { return }
        familyFilter = nil
        searchQuery = ""
        recomputeShare()
        recomputeTable()
    }

    public func updateSearchQuery(_ query: String) {
        searchQuery = query
        familyFilter = nil
        recomputeShare()
        recomputeTable()
    }

    public func toggleSort(key: UsageTableSortKey) {
        if sortKey == key {
            sortDirection.toggle()
        } else {
            sortKey = key
            sortDirection = (key == .displayName || key == .providerLabel) ? .ascending : .descending
        }
        recomputeTable()
    }

    public func savePricing(_ config: PricingConfiguration) async throws {
        var normalized = config
        let prevRates = pricing.rates
        for (key, rate) in normalized.rates where key.hasPrefix("claude-") {
            let oldCw = prevRates[key]?.cacheWritePerMillion ?? rate.cacheWritePerMillion
            if abs(rate.cacheWritePerMillion - oldCw) > 0.0001 {
                var updated = rate
                updated.cacheWrite1hPerMillion = ((rate.cacheWritePerMillion * 1.6) * 10_000.0).rounded() / 10_000.0
                normalized.rates[key] = updated
            }
        }

        let savedConfig = normalized
        try await Task.detached(priority: .userInitiated) {
            try PricingStore.shared.save(savedConfig)
        }.value

        pricing = savedConfig
        load(forceRefresh: false)
    }

    public func resetPricingToDefaults() async throws {
        let defaults = PricingConfiguration()
        try await Task.detached(priority: .userInitiated) {
            try PricingStore.shared.save(defaults)
        }.value

        pricing = defaults
        load(forceRefresh: false)
    }

    // MARK: - Helper Text Properties

    public var indexStatsSummary: String {
        guard let stats = report?.indexStats else {
            return isLoading ? "Indexing local telemetry…" : "Waiting for index…"
        }
        let timeText: String
        if let date = Self.parseISO8601Date(stats.lastIndexedAt) {
            timeText = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
        } else {
            timeText = "—"
        }
        return "\(UsageFormatters.formatInt(stats.indexedFiles)) files · \(stats.indexDurationMs)ms · \(timeText)"
    }

    public var activeRangeDisplayText: String {
        if let selectedDay {
            return selectedDay
        }
        if let range = report?.range {
            return "\(range.start) → \(range.end)"
        }
        return "\(startDateString) → \(endDateString)"
    }

    // MARK: - Core Calculation Pipelines

    private func recomputeAll() {
        recomputeKPIs()
        recomputeTrajectory()
        recomputeShare()
        recomputeAnatomy()
        recomputeSubscriptionROI()
        recomputeHeatmap()
        recomputeTable()
    }

    private func filteredRows() -> [DailyModelUsageRow] {
        guard let rows = report?.dailyBreakdown else { return [] }
        return rows.filter { row in
            if scope != .all && row.provider != scope.rawValue {
                return false
            }
            if let selectedDay, row.day != selectedDay {
                return false
            }
            return true
        }
    }

    private func sumMetrics(_ rows: [DailyModelUsageRow]) -> UsageMetricsSummary {
        var acc = UsageMetricsSummary()
        for r in rows {
            acc.inputTokens += r.inputTokens
            acc.cacheReadTokens += r.cacheReadTokens
            acc.cacheWriteTokens += r.cacheWriteTokens
            acc.outputTokens += r.outputTokens
            acc.thinkingTokens += r.thinkingTokens
            acc.cachedOutputTokens += r.cachedOutputTokens
            acc.totalTokens += r.totalTokens
            acc.calls += r.calls
            acc.credits += r.credits
            acc.valueUSD += r.valueUSD
            acc.cacheSavingsUSD += r.cacheSavingsUSD
            acc.isEstimated = acc.isEstimated || r.isEstimated
        }
        return acc
    }

    public func clampedBillableDays(for provider: String) -> Int {
        let span = report?.providerSpans.first(where: { $0.provider == provider })
        if let selectedDay {
            guard let span else { return 1 }
            return selectedDay >= span.firstDay ? 1 : 0
        }
        let rStart = report?.range.start ?? startDateString
        let rEnd = report?.range.end ?? endDateString
        let ceiling = Self.isoString(from: Date())
        let effEnd = min(rEnd, ceiling)
        guard let span else {
            return Self.civilDaysBetweenInclusive(rStart, effEnd)
        }
        let effStart = max(rStart, span.firstDay)
        return Self.civilDaysBetweenInclusive(effStart, effEnd)
    }

    private func computeScopedSubscriptionCost() -> (cost: Double, days: Int, note: String?) {
        let subs = pricing.subscriptions
        switch scope {
        case .claude:
            let days = clampedBillableDays(for: "claude")
            return (subs.claudeMonthlyUSD * (Double(days) / 30.437), days, nil)
        case .antigravity:
            let days = clampedBillableDays(for: "antigravity")
            return (subs.antigravityMonthlyUSD * (Double(days) / 30.437), days, nil)
        case .kiro:
            let days = clampedBillableDays(for: "kiro")
            return (subs.kiroMonthlyUSD * (Double(days) / 30.437), days, nil)
        case .local:
            return (0, 0, "Local inference — $0 subscription cost")
        case .all:
            let cDays = clampedBillableDays(for: "claude")
            let aDays = clampedBillableDays(for: "antigravity")
            let kDays = clampedBillableDays(for: "kiro")
            let cCost = subs.claudeMonthlyUSD * (Double(cDays) / 30.437)
            let aCost = subs.antigravityMonthlyUSD * (Double(aDays) / 30.437)
            let kCost = subs.kiroMonthlyUSD * (Double(kDays) / 30.437)
            return (cCost + aCost + kCost, max(cDays, max(aDays, kDays)), nil)
        }
    }

    private func activeWindowDays() -> Int {
        if selectedDay != nil { return 1 }
        return max(1, report?.range.days ?? 30)
    }

    public func tokenTypeDollars(for row: DailyModelUsageRow) -> UsageTokenTypeAttribution {
        let totalUSD = row.valueUSD
        guard totalUSD > 0 else { return .zero }

        let respOut = max(0, row.outputTokens - row.thinkingTokens)
        let think = min(row.outputTokens, row.thinkingTokens)
        let cw1h = min(row.cacheWriteTokens, row.cacheWrite1hTokens)
        let cw5m = max(0, row.cacheWriteTokens - cw1h)

        let rateKey = PricingConfiguration.rateKey(provider: row.provider, modelId: row.modelId, family: row.family)
        guard let rate = pricing.rates[rateKey] ?? PricingConfiguration.defaultRates[rateKey] else {
            let sum = Double(row.inputTokens + row.cacheReadTokens + row.cacheWriteTokens + respOut + think)
            guard sum > 0 else {
                return UsageTokenTypeAttribution(input: totalUSD, cacheRead: 0, cacheWrite: 0, output: 0, thinking: 0)
            }
            return UsageTokenTypeAttribution(
                input: totalUSD * (Double(row.inputTokens) / sum),
                cacheRead: totalUSD * (Double(row.cacheReadTokens) / sum),
                cacheWrite: totalUSD * (Double(row.cacheWriteTokens) / sum),
                output: totalUSD * (Double(respOut) / sum),
                thinking: totalUSD * (Double(think) / sum)
            )
        }

        let r5m = rate.cacheWritePerMillion
        let r1h = rate.effectiveCacheWrite1hPerMillion
        let rawInput = (Double(row.inputTokens) / 1_000_000.0) * rate.inputPerMillion
        let rawCacheRead = (Double(row.cacheReadTokens) / 1_000_000.0) * rate.cacheReadPerMillion
        let rawCacheWrite = (Double(cw5m) / 1_000_000.0) * r5m + (Double(cw1h) / 1_000_000.0) * r1h
        let rawOutput = (Double(respOut) / 1_000_000.0) * rate.outputPerMillion
        let rawThinking = (Double(think) / 1_000_000.0) * rate.outputPerMillion
        let rawSum = rawInput + rawCacheRead + rawCacheWrite + rawOutput + rawThinking

        guard rawSum > 0 else {
            let sum = Double(row.inputTokens + row.cacheReadTokens + row.cacheWriteTokens + respOut + think)
            guard sum > 0 else { return .zero }
            return UsageTokenTypeAttribution(
                input: totalUSD * (Double(row.inputTokens) / sum),
                cacheRead: totalUSD * (Double(row.cacheReadTokens) / sum),
                cacheWrite: totalUSD * (Double(row.cacheWriteTokens) / sum),
                output: totalUSD * (Double(respOut) / sum),
                thinking: totalUSD * (Double(think) / sum)
            )
        }

        let scale = totalUSD / rawSum
        return UsageTokenTypeAttribution(
            input: rawInput * scale,
            cacheRead: rawCacheRead * scale,
            cacheWrite: rawCacheWrite * scale,
            output: rawOutput * scale,
            thinking: rawThinking * scale
        )
    }

    private func recomputeKPIs() {
        let rows = filteredRows()
        let m = sumMetrics(rows)
        let activeDays = activeWindowDays()
        let activeScopeDays = Set(rows.map(\.day)).count
        let subInfo = computeScopedSubscriptionCost()
        let net = m.valueUSD - subInfo.cost
        let multiple = subInfo.cost > 0.005 ? m.valueUSD / subInfo.cost : nil

        kpis = UsageKPISnapshot(
            metrics: m,
            activeWindowDays: activeDays,
            activeScopeDays: activeScopeDays,
            scopedSubscriptionCost: subInfo.cost,
            scopedSubscriptionNote: subInfo.note,
            netValueUSD: net,
            roiMultiple: multiple
        )
    }

    private func recomputeTrajectory() {
        guard let report else {
            trajectoryBuckets = []
            trajectorySeries = []
            return
        }
        let startStr = selectedDay ?? report.range.start
        let endStr = selectedDay ?? report.range.end
        let spanDays = max(1, Self.civilDaysBetweenInclusive(startStr, endStr))
        let granularity: UsageTrajectoryGranularity = spanDays > 540 ? .monthly : (spanDays > 90 ? .weekly : .daily)

        var bucketDefs: [UsageTrajectoryBucket] = []
        var dayToBucketKey: [String: String] = [:]

        let startD = Self.date(fromISO: startStr) ?? Date()
        let endD = Self.date(fromISO: endStr) ?? startD
        let cal = Calendar.current

        switch granularity {
        case .daily:
            var cur = startD
            while cur <= endD {
                let d = Self.isoString(from: cur)
                dayToBucketKey[d] = d
                bucketDefs.append(UsageTrajectoryBucket(
                    key: d, startDay: d, endDay: d,
                    label: Self.shortAxisDate(d), granularity: .daily
                ))
                guard let next = cal.date(byAdding: .day, value: 1, to: cur) else { break }
                cur = next
            }
        case .weekly:
            var cur = startD
            while cur <= endD {
                let wStart = Self.isoString(from: cur)
                let wEndRaw = cal.date(byAdding: .day, value: 6, to: cur) ?? cur
                let wEndDate = min(wEndRaw, endD)
                let wEnd = Self.isoString(from: wEndDate)
                let bKey = "w:\(wStart)"
                var dIter = cur
                while dIter <= wEndDate {
                    dayToBucketKey[Self.isoString(from: dIter)] = bKey
                    guard let next = cal.date(byAdding: .day, value: 1, to: dIter) else { break }
                    dIter = next
                }
                bucketDefs.append(UsageTrajectoryBucket(
                    key: bKey, startDay: wStart, endDay: wEnd,
                    label: Self.shortAxisDate(wStart), granularity: .weekly
                ))
                guard let next = cal.date(byAdding: .day, value: 7, to: cur) else { break }
                cur = next
            }
        case .monthly:
            var cur = startD
            var seenMonths: [String: Int] = [:]
            while cur <= endD {
                let d = Self.isoString(from: cur)
                let ym = String(d.prefix(7))
                dayToBucketKey[d] = ym
                if let idx = seenMonths[ym] {
                    let prev = bucketDefs[idx]
                    bucketDefs[idx] = UsageTrajectoryBucket(
                        key: prev.key, startDay: prev.startDay, endDay: d,
                        label: prev.label, granularity: .monthly
                    )
                } else {
                    seenMonths[ym] = bucketDefs.count
                    bucketDefs.append(UsageTrajectoryBucket(
                        key: ym, startDay: "\(ym)-01", endDay: d,
                        label: Self.shortAxisDate(ym), granularity: .monthly
                    ))
                }
                guard let next = cal.date(byAdding: .day, value: 1, to: cur) else { break }
                cur = next
            }
        }

        var keyToIndex: [String: Int] = [:]
        for (idx, def) in bucketDefs.enumerated() {
            keyToIndex[def.key] = idx
        }

        let rows = filteredRows()
        let isMoney = chartMetric == .value

        let seriesDefs: [(key: String, label: String, color: Color)] = chartStack == .provider
            ? [
                ("antigravity", "Antigravity", UsageProviderScope.antigravity.color),
                ("claude", "Claude Code", UsageProviderScope.claude.color),
                ("kiro", "Kiro CLI", UsageProviderScope.kiro.color),
                ("local", "Local", UsageProviderScope.local.color)
            ]
            : [
                ("input", "Input", TokenColors.input),
                ("cacheRead", "Cache Read", TokenColors.cacheRead),
                ("cacheWrite", "Cache Write", TokenColors.cacheWrite),
                ("output", "Output", TokenColors.output),
                ("thinking", "Thinking", TokenColors.thinking)
            ]

        var totalsByKey: [String: Double] = Dictionary(uniqueKeysWithValues: seriesDefs.map { ($0.key, 0.0) })

        for r in rows {
            if chartStack == .provider {
                let val = isMoney ? r.valueUSD : Double(r.totalTokens)
                totalsByKey[r.provider, default: 0] += val
            } else if isMoney {
                let td = tokenTypeDollars(for: r)
                totalsByKey["input", default: 0] += td.input
                totalsByKey["cacheRead", default: 0] += td.cacheRead
                totalsByKey["cacheWrite", default: 0] += td.cacheWrite
                totalsByKey["output", default: 0] += td.output
                totalsByKey["thinking", default: 0] += td.thinking
            } else {
                let respOut = max(0, r.outputTokens - r.thinkingTokens)
                let think = min(r.outputTokens, r.thinkingTokens)
                totalsByKey["input", default: 0] += Double(r.inputTokens)
                totalsByKey["cacheRead", default: 0] += Double(r.cacheReadTokens)
                totalsByKey["cacheWrite", default: 0] += Double(r.cacheWriteTokens)
                totalsByKey["output", default: 0] += Double(respOut)
                totalsByKey["thinking", default: 0] += Double(think)
            }

            guard let bKey = dayToBucketKey[r.day], let idx = keyToIndex[bKey] else { continue }
            var b = bucketDefs[idx]
            b.calls += r.calls
            let totalMetric = isMoney ? r.valueUSD : Double(r.totalTokens)
            b.total += totalMetric

            switch r.provider {
            case "antigravity": b.antigravity += totalMetric
            case "claude": b.claude += totalMetric
            case "kiro": b.kiro += totalMetric
            default: b.local += totalMetric
            }

            if isMoney {
                let td = tokenTypeDollars(for: r)
                b.input += td.input
                b.cacheRead += td.cacheRead
                b.cacheWrite += td.cacheWrite
                b.output += td.output
                b.thinking += td.thinking
            } else {
                let respOut = max(0, r.outputTokens - r.thinkingTokens)
                let think = min(r.outputTokens, r.thinkingTokens)
                b.input += Double(r.inputTokens)
                b.cacheRead += Double(r.cacheReadTokens)
                b.cacheWrite += Double(r.cacheWriteTokens)
                b.output += Double(respOut)
                b.thinking += Double(think)
            }
            bucketDefs[idx] = b
        }

        trajectoryGranularity = granularity
        trajectorySpanDays = spanDays
        trajectoryBuckets = bucketDefs
        trajectorySeries = seriesDefs.compactMap { def in
            let total = totalsByKey[def.key] ?? 0
            guard total > 0 || bucketDefs.isEmpty else { return nil }
            return UsageTrajectorySeriesItem(id: def.key, label: def.label, color: def.color, totalValue: total)
        }
    }

    private func recomputeShare() {
        let rows = filteredRows()
        let isMoney = shareMetric == .value

        struct Acc {
            var label: String
            var value: Double = 0
            var tokens: Int64 = 0
            var usd: Double = 0
            var calls: Int64 = 0
        }

        var byFamily: [String: Acc] = [:]
        for r in rows {
            let label: String
            if !r.family.isEmpty {
                label = r.family
            } else if !r.displayName.isEmpty {
                label = r.displayName
            } else {
                label = "Other"
            }
            let val = isMoney ? r.valueUSD : Double(r.totalTokens)
            var cur = byFamily[label] ?? Acc(label: label)
            cur.value += val
            cur.tokens += r.totalTokens
            cur.usd += r.valueUSD
            cur.calls += r.calls
            byFamily[label] = cur
        }

        let sorted = byFamily.values
            .filter { $0.value > 0 }
            .sorted { $0.value > $1.value }

        var combined: [(label: String, isOther: Bool, value: Double, tokens: Int64, usd: Double, calls: Int64)] =
            sorted.prefix(6).map { ($0.label, false, $0.value, $0.tokens, $0.usd, $0.calls) }

        let rest = sorted.dropFirst(6)
        if !rest.isEmpty {
            combined.append((
                label: "Other models",
                isOther: true,
                value: rest.reduce(0) { $0 + $1.value },
                tokens: rest.reduce(0) { $0 + $1.tokens },
                usd: rest.reduce(0) { $0 + $1.usd },
                calls: rest.reduce(0) { $0 + $1.calls }
            ))
        }

        let total = combined.reduce(0.0) { $0 + $1.value }
        let palette = AssistantTheme.Colors.chartPalette
        modelShareEntries = combined.enumerated().map { idx, item in
            UsageModelShareEntry(
                label: item.label,
                isOther: item.isOther,
                value: item.value,
                tokens: item.tokens,
                usd: item.usd,
                calls: item.calls,
                pct: total > 0 ? item.value / total : 0,
                color: palette[idx % palette.count]
            )
        }
    }

    private func recomputeAnatomy() {
        let rows = filteredRows()
        let grandTotal = rows.reduce(Int64(0)) { $0 + $1.totalTokens }

        let defs: [(key: String, title: String, color: Color)] = [
            ("antigravity", "Antigravity", UsageProviderScope.antigravity.color),
            ("claude", "Claude Code", UsageProviderScope.claude.color),
            ("kiro", "Kiro CLI", UsageProviderScope.kiro.color),
            ("local", "Local (Qwen / LM Studio)", UsageProviderScope.local.color)
        ]

        tokenAnatomyBuckets = defs.compactMap { def in
            let matching = rows.filter { $0.provider == def.key }
            let m = sumMetrics(matching)
            guard m.totalTokens > 0 || scope.rawValue == def.key else { return nil }

            let respOut = max(0, m.outputTokens - m.thinkingTokens)
            let think = min(m.outputTokens, m.thinkingTokens)
            let denom = m.inputTokens + m.cacheReadTokens + m.cacheWriteTokens + respOut + think

            let rawSegs: [(name: String, tokens: Int64, color: Color)] = [
                ("Input", m.inputTokens, TokenColors.input),
                ("Cache Read", m.cacheReadTokens, TokenColors.cacheRead),
                ("Cache Write", m.cacheWriteTokens, TokenColors.cacheWrite),
                ("Output", respOut, TokenColors.output),
                ("Thinking", think, TokenColors.thinking)
            ]

            let segs: [UsageTokenAnatomySegment] = rawSegs.compactMap { seg in
                guard seg.tokens > 0 && denom > 0 else { return nil }
                return UsageTokenAnatomySegment(
                    name: seg.name,
                    tokens: seg.tokens,
                    share: Double(seg.tokens) / Double(denom),
                    color: seg.color
                )
            }

            let shareOfScope = grandTotal > 0 ? Double(m.totalTokens) / Double(grandTotal) : 0
            return UsageTokenAnatomyBucket(
                key: def.key,
                title: def.title,
                color: def.color,
                metrics: m,
                shareOfScope: shareOfScope,
                segments: segs
            )
        }
    }

    private func recomputeSubscriptionROI() {
        let subs = pricing.subscriptions
        let rows = filteredRows()
        var cards: [UsageSubscriptionROIRow] = []

        if scope == .all || scope == .claude {
            let days = clampedBillableDays(for: "claude")
            let m = sumMetrics(rows.filter { $0.provider == "claude" })
            cards.append(UsageSubscriptionROIRow(
                key: "claude",
                label: "Claude Code",
                color: UsageProviderScope.claude.color,
                subMonthly: subs.claudeMonthlyUSD,
                subProrated: subs.claudeMonthlyUSD * (Double(days) / 30.437),
                valueUSD: m.valueUSD,
                isCombined: false,
                note: "\(UsageFormatters.formatMillions(m.totalTokens)) tokens · \(UsageFormatters.formatInt(m.calls)) calls · \(days)d billable"
            ))
        }

        if scope == .all || scope == .antigravity {
            let days = clampedBillableDays(for: "antigravity")
            let m = sumMetrics(rows.filter { $0.provider == "antigravity" })
            cards.append(UsageSubscriptionROIRow(
                key: "antigravity",
                label: "Antigravity",
                color: UsageProviderScope.antigravity.color,
                subMonthly: subs.antigravityMonthlyUSD,
                subProrated: subs.antigravityMonthlyUSD * (Double(days) / 30.437),
                valueUSD: m.valueUSD,
                isCombined: false,
                note: "\(UsageFormatters.formatMillions(m.totalTokens)) tokens · \(UsageFormatters.formatInt(m.calls)) calls · \(days)d billable"
            ))
        }

        if scope == .all || scope == .kiro {
            let days = clampedBillableDays(for: "kiro")
            let m = sumMetrics(rows.filter { $0.provider == "kiro" })
            cards.append(UsageSubscriptionROIRow(
                key: "kiro",
                label: "Kiro CLI",
                color: UsageProviderScope.kiro.color,
                subMonthly: subs.kiroMonthlyUSD,
                subProrated: subs.kiroMonthlyUSD * (Double(days) / 30.437),
                valueUSD: m.valueUSD,
                isCombined: false,
                note: String(format: "%.1f credits × $%.3f/cr", m.credits, pricing.kiroCreditRateUSD)
            ))
        }

        if scope == .local {
            let m = sumMetrics(rows.filter { $0.provider == "local" })
            cards.append(UsageSubscriptionROIRow(
                key: "local",
                label: "Local (LM Studio)",
                color: UsageProviderScope.local.color,
                subMonthly: 0,
                subProrated: 0,
                valueUSD: 0,
                isCombined: false,
                note: "\(UsageFormatters.formatMillions(m.totalTokens)) local tokens · $0 cloud API spend"
            ))
        }

        if cards.count > 1 {
            let totalSub = cards.reduce(0.0) { $0 + $1.subProrated }
            let totalVal = cards.reduce(0.0) { $0 + $1.valueUSD }
            let totalMonthly = cards.reduce(0.0) { $0 + $1.subMonthly }
            cards.append(UsageSubscriptionROIRow(
                key: "combined",
                label: "Combined Subscriptions",
                color: TokenColors.combined,
                subMonthly: totalMonthly,
                subProrated: totalSub,
                valueUSD: totalVal,
                isCombined: true,
                note: String(format: "Combined $%.0f/mo plan stack", totalMonthly)
            ))
        }

        subscriptionROIRows = cards
    }

    private func scopedHeatmapTokens(_ row: HeatmapDayRow?) -> Int64 {
        guard let row else { return 0 }
        switch scope {
        case .antigravity: return row.agyTokens
        case .claude: return row.claudeTokens
        case .kiro: return row.kiroTokens
        case .local: return max(0, row.totalTokens - row.claudeTokens - row.agyTokens - row.kiroTokens)
        case .all: return row.totalTokens
        }
    }

    private func recomputeHeatmap() {
        let yearData = report?.heatmapYear ?? []
        let byDay: [String: HeatmapDayRow] = Dictionary(uniqueKeysWithValues: yearData.map { ($0.day, $0) })

        let cal = Calendar.current
        let endDate = cal.startOfDay(for: Date())
        let startDate = cal.date(byAdding: .day, value: -364, to: endDate) ?? endDate

        let leadingPads = max(0, cal.component(.weekday, from: startDate) - 1)

        struct RawCell {
            let isPadding: Bool
            let day: String
            let tokens: Int64
            let entry: HeatmapDayRow?
            let date: Date?
        }

        var rawCells: [RawCell] = []
        rawCells.reserveCapacity(leadingPads + 365)
        for _ in 0..<leadingPads {
            rawCells.append(RawCell(isPadding: true, day: "", tokens: 0, entry: nil, date: nil))
        }

        var activeVals: [Int64] = []
        var cur = startDate
        while cur <= endDate {
            let ds = Self.isoString(from: cur)
            let entry = byDay[ds]
            let tokens = scopedHeatmapTokens(entry)
            if tokens > 0 { activeVals.append(tokens) }
            rawCells.append(RawCell(isPadding: false, day: ds, tokens: tokens, entry: entry, date: cur))
            guard let next = cal.date(byAdding: .day, value: 1, to: cur) else { break }
            cur = next
        }

        activeVals.sort()
        func quantile(_ p: Double) -> Int64 {
            guard !activeVals.isEmpty else { return 0 }
            let idx = min(activeVals.count - 1, Int(floor(Double(activeVals.count) * p)))
            return activeVals[idx]
        }

        let t1 = quantile(0.25)
        let t2 = quantile(0.55)
        let t3 = quantile(0.82)

        func level(for v: Int64) -> Int {
            if v <= 0 { return 0 }
            if activeVals.count <= 2 { return 4 }
            if activeVals.count == 3 { return v == activeVals[0] ? 2 : 4 }
            if v <= t1 { return 1 }
            if v <= t2 { return 2 }
            if v <= t3 { return 3 }
            return 4
        }

        var cells: [UsageHeatmapCell] = []
        cells.reserveCapacity(rawCells.count)

        let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var monthLabels: [UsageHeatmapMonthLabel] = []
        var lastMonth = -1
        var lastLeftPx = -999
        let cellPitchPx = 19

        for (idx, raw) in rawCells.enumerated() {
            let col = idx / 7
            let row = idx % 7
            if raw.isPadding {
                cells.append(UsageHeatmapCell(
                    id: "pad-\(idx)", column: col, weekdayRow: row, isPadding: true,
                    day: "", tokens: 0, calls: 0, allProviderUSD: 0, level: 0
                ))
            } else {
                cells.append(UsageHeatmapCell(
                    id: raw.day, column: col, weekdayRow: row, isPadding: false,
                    day: raw.day, tokens: raw.tokens,
                    calls: raw.entry?.calls ?? 0,
                    allProviderUSD: raw.entry?.valueUSD ?? 0,
                    level: level(for: raw.tokens)
                ))
                if let date = raw.date {
                    let monthIdx = cal.component(.month, from: date) - 1
                    if monthIdx != lastMonth, monthIdx >= 0, monthIdx < monthNames.count {
                        let leftPx = col * cellPitchPx
                        let label = UsageHeatmapMonthLabel(column: col, title: monthNames[monthIdx])
                        if monthLabels.count == 1 && leftPx - lastLeftPx < 28 {
                            monthLabels[0] = label
                            lastLeftPx = leftPx
                        } else if leftPx - lastLeftPx >= 28 {
                            monthLabels.append(label)
                            lastLeftPx = leftPx
                        }
                        lastMonth = monthIdx
                    }
                }
            }
        }

        let colCount = max(1, (rawCells.count + 6) / 7)
        let totalYearTokens = activeVals.reduce(0, +)
        heatmap = UsageHeatmapSnapshot(
            cells: cells,
            monthLabels: monthLabels,
            columnCount: colCount,
            activeDays: activeVals.count,
            totalTokens: totalYearTokens
        )
    }

    private func recomputeTable() {
        let rows = filteredRows()

        struct Acc {
            let modelId: String
            let displayName: String
            let provider: String
            let providerLabel: String
            let family: String
            var inputTokens: Int64 = 0
            var cacheReadTokens: Int64 = 0
            var cacheWriteTokens: Int64 = 0
            var outputTokens: Int64 = 0
            var thinkingTokens: Int64 = 0
            var cachedOutputTokens: Int64 = 0
            var totalTokens: Int64 = 0
            var calls: Int64 = 0
            var credits: Double = 0
            var valueUSD: Double = 0
            var isEstimated: Bool = false
        }

        var byModel: [String: Acc] = [:]
        for r in rows {
            let key = "\(r.provider)::\(r.modelId)"
            var cur = byModel[key] ?? Acc(
                modelId: r.modelId,
                displayName: r.displayName.isEmpty ? r.modelId : r.displayName,
                provider: r.provider,
                providerLabel: r.providerLabel.isEmpty ? r.provider : r.providerLabel,
                family: r.family
            )
            cur.inputTokens += r.inputTokens
            cur.cacheReadTokens += r.cacheReadTokens
            cur.cacheWriteTokens += r.cacheWriteTokens
            cur.outputTokens += r.outputTokens
            cur.thinkingTokens += r.thinkingTokens
            cur.cachedOutputTokens += r.cachedOutputTokens
            cur.totalTokens += r.totalTokens
            cur.calls += r.calls
            cur.credits += r.credits
            cur.valueUSD += r.valueUSD
            cur.isEstimated = cur.isEstimated || r.isEstimated
            byModel[key] = cur
        }

        var list: [UsageModelTableRow] = byModel.values.map { r in
            let denom = r.inputTokens + r.cacheReadTokens + r.cacheWriteTokens
            let hitRate: Double? = denom > 0 ? Double(r.cacheReadTokens) / Double(denom) : nil
            return UsageModelTableRow(
                modelId: r.modelId,
                displayName: r.displayName,
                provider: r.provider,
                providerLabel: r.providerLabel,
                family: r.family,
                inputTokens: r.inputTokens,
                cacheReadTokens: r.cacheReadTokens,
                cacheWriteTokens: r.cacheWriteTokens,
                outputTokens: r.outputTokens,
                thinkingTokens: r.thinkingTokens,
                cachedOutputTokens: r.cachedOutputTokens,
                totalTokens: r.totalTokens,
                calls: r.calls,
                credits: r.credits,
                valueUSD: r.valueUSD,
                isEstimated: r.isEstimated,
                cacheHitRate: hitRate
            )
        }

        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { r in
                r.displayName.lowercased().contains(q)
                    || r.modelId.lowercased().contains(q)
                    || r.family.lowercased().contains(q)
                    || r.providerLabel.lowercased().contains(q)
            }
        }

        let asc = sortDirection == .ascending
        list.sort { a, b in
            switch sortKey {
            case .displayName:
                let cmp = a.displayName.localizedCaseInsensitiveCompare(b.displayName)
                return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            case .providerLabel:
                let cmp = a.providerLabel.localizedCaseInsensitiveCompare(b.providerLabel)
                return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            case .inputTokens:
                return asc ? (a.inputTokens < b.inputTokens) : (a.inputTokens > b.inputTokens)
            case .cacheReadTokens:
                return asc ? (a.cacheReadTokens < b.cacheReadTokens) : (a.cacheReadTokens > b.cacheReadTokens)
            case .cacheWriteTokens:
                return asc ? (a.cacheWriteTokens < b.cacheWriteTokens) : (a.cacheWriteTokens > b.cacheWriteTokens)
            case .outputTokens:
                return asc ? (a.outputTokens < b.outputTokens) : (a.outputTokens > b.outputTokens)
            case .thinkingTokens:
                return asc ? (a.thinkingTokens < b.thinkingTokens) : (a.thinkingTokens > b.thinkingTokens)
            case .totalTokens:
                return asc ? (a.totalTokens < b.totalTokens) : (a.totalTokens > b.totalTokens)
            case .cacheHitRate:
                let av = a.cacheHitRate ?? -1
                let bv = b.cacheHitRate ?? -1
                return asc ? (av < bv) : (av > bv)
            case .valueUSD:
                return asc ? (a.valueUSD < b.valueUSD) : (a.valueUSD > b.valueUSD)
            }
        }

        var tot = UsageMetricsSummary()
        for r in list {
            tot.inputTokens += r.inputTokens
            tot.cacheReadTokens += r.cacheReadTokens
            tot.cacheWriteTokens += r.cacheWriteTokens
            tot.outputTokens += r.outputTokens
            tot.thinkingTokens += r.thinkingTokens
            tot.cachedOutputTokens += r.cachedOutputTokens
            tot.totalTokens += r.totalTokens
            tot.calls += r.calls
            tot.credits += r.credits
            tot.valueUSD += r.valueUSD
            tot.isEstimated = tot.isEstimated || r.isEstimated
        }

        tableRows = list
        tableTotals = tot
    }

    // MARK: - Date Utilities

    private static func computeDates(for preset: UsagePeriodPreset) -> (startDate: Date, endDate: Date, startString: String, endString: String) {
        let cal = Calendar.current
        let end = cal.startOfDay(for: Date())
        let offsetDays: Int
        switch preset {
        case .daily: offsetDays = 0
        case .weekly: offsetDays = -6
        case .monthly: offsetDays = -29
        case .yearly: offsetDays = -364
        case .all, .custom: offsetDays = -29
        }
        let start = cal.date(byAdding: .day, value: offsetDays, to: end) ?? end
        return (start, end, isoString(from: start), isoString(from: end))
    }

    public static func isoString(from date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    public static func date(fromISO str: String) -> Date? {
        let parts = str.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        return Calendar.current.date(from: comps)
    }

    public static func civilDaysBetweenInclusive(_ startStr: String, _ endStr: String) -> Int {
        guard !startStr.isEmpty, !endStr.isEmpty, startStr <= endStr,
              let s = date(fromISO: startStr),
              let e = date(fromISO: endStr) else {
            return 0
        }
        let days = Calendar.current.dateComponents([.day], from: s, to: e).day ?? 0
        return max(0, days + 1)
    }

    public static func shortAxisDate(_ str: String) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let parts = str.split(separator: "-")
        if parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]), m >= 1 && m <= 12 {
            return "\(months[m - 1]) \(d)"
        }
        if parts.count == 2, let m = Int(parts[1]), m >= 1 && m <= 12 {
            let yr = String(parts[0].suffix(2))
            return "\(months[m - 1]) '\(yr)"
        }
        return str
    }

    private static func parseISO8601Date(_ str: String) -> Date? {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fmt.date(from: str) { return d }
        let basic = ISO8601DateFormatter()
        return basic.date(from: str)
    }
}
