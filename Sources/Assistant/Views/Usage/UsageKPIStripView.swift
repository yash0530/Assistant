import SwiftUI

public struct UsageKPIStripView: View {
    public let kpis: UsageKPISnapshot
    public let selectedDay: String?

    public init(kpis: UsageKPISnapshot, selectedDay: String?) {
        self.kpis = kpis
        self.selectedDay = selectedDay
    }

    private let columns = [
        GridItem(.adaptive(minimum: 200, maximum: 340), spacing: AssistantTheme.Layout.gridSpacing)
    ]

    public var body: some View {
        let m = kpis.metrics
        let activeDays = kpis.activeWindowDays
        let activeScopeDays = kpis.activeScopeDays

        let totalSub = m.cacheWriteTokens > 0
            ? "\(UsageFormatters.formatInt(m.calls)) calls · \(UsageFormatters.formatMillions(m.cacheWriteTokens)) cache write"
            : "\(UsageFormatters.formatInt(m.calls)) calls · \(activeScopeDays) active day\(activeScopeDays == 1 ? "" : "s")"

        let ioBadge = m.ioRatio.map { String(format: "%.1f:1", $0) } ?? "—"
        let thinkPart = m.thinkingTokens > 0 ? " (\(UsageFormatters.formatMillions(m.thinkingTokens)) think)" : ""
        let cachedOutPart = m.cachedOutputTokens > 0 ? " · \(UsageFormatters.formatMillions(m.cachedOutputTokens)) cached out" : ""
        let outSub = "\(UsageFormatters.formatMillions(m.outputTokens)) out\(thinkPart)\(cachedOutPart)"

        let cacheBadge = m.promptDenom > 0 ? "\(UsageFormatters.formatPercent(m.cacheHitRate)) hit" : "0.0% hit"
        let cacheSub = "Saved \(UsageFormatters.formatUSD(m.cacheSavingsUSD)) vs uncached input"

        let avgDenom = (activeScopeDays > 0 && activeScopeDays < activeDays) ? activeScopeDays : activeDays
        let apiSub = (activeScopeDays > 0 && activeScopeDays < activeDays)
            ? "\(UsageFormatters.formatUSD(m.valueUSD / Double(max(1, avgDenom))))/active day (\(activeScopeDays)d active)"
            : "\(UsageFormatters.formatUSD(m.valueUSD / Double(max(1, avgDenom))))/day avg extracted"

        let subCost = kpis.scopedSubscriptionCost
        let roiBadge: (label: String, tone: StatusTone) = {
            if let mult = kpis.roiMultiple {
                return (String(format: "%.1f× ROI", mult), mult >= 1.0 ? .positive : .critical)
            }
            return ("No Plan Cost", .info)
        }()
        let roiValue = subCost > 0.005
            ? UsageFormatters.formatSignedUSD(kpis.netValueUSD)
            : UsageFormatters.formatUSD(m.valueUSD)
        let roiSub: String = {
            if let note = kpis.scopedSubscriptionNote {
                return "vs \(UsageFormatters.formatUSD(subCost)) · \(note)"
            }
            return subCost > 0.005
                ? "vs \(UsageFormatters.formatUSD(subCost)) prorated active plan cost"
                : "Free / pay-as-you-go scope"
        }()

        AssistantGlassContainer(spacing: AssistantTheme.Layout.gridSpacing) {
            LazyVGrid(columns: columns, spacing: AssistantTheme.Layout.gridSpacing) {
                GlassMetricTile(
                    title: "Total Tokens",
                    value: UsageFormatters.formatMillions(m.totalTokens),
                    numericValue: Double(m.totalTokens),
                    subtitle: totalSub,
                    systemImage: "cpu",
                    accent: AssistantTheme.Colors.aiUsageAccent,
                    badge: (label: selectedDay ?? "\(activeDays)d", tone: .neutral)
                )

                GlassMetricTile(
                    title: "Input / Output",
                    value: "\(UsageFormatters.formatMillions(m.inputTokens)) in",
                    numericValue: Double(m.inputTokens),
                    subtitle: outSub,
                    systemImage: "arrow.left.arrow.right",
                    accent: AssistantTheme.Colors.info,
                    badge: (label: ioBadge, tone: .info)
                )

                GlassMetricTile(
                    title: "Prompt Cache",
                    value: UsageFormatters.formatMillions(m.cacheReadTokens),
                    numericValue: Double(m.cacheReadTokens),
                    subtitle: cacheSub,
                    systemImage: "bolt.circle",
                    accent: AssistantTheme.Colors.positive,
                    badge: (label: cacheBadge, tone: .positive)
                )

                GlassMetricTile(
                    title: "Extracted API Value",
                    value: UsageFormatters.formatUSD(m.valueUSD),
                    numericValue: m.valueUSD,
                    subtitle: apiSub,
                    systemImage: "dollarsign.circle",
                    accent: AssistantTheme.Colors.warning,
                    badge: (label: m.isEstimated ? "Incl. Est." : "Metered", tone: .warning)
                )

                GlassMetricTile(
                    title: "Subscription ROI",
                    value: roiValue,
                    numericValue: subCost > 0.005 ? kpis.netValueUSD : m.valueUSD,
                    subtitle: roiSub,
                    systemImage: "chart.line.uptrend.xyaxis",
                    accent: roiBadge.tone == .critical ? AssistantTheme.Colors.critical : AssistantTheme.Colors.positive,
                    badge: roiBadge
                )
            }
        }
    }
}
