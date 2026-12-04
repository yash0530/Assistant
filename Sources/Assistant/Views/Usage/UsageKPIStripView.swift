import SwiftUI

public struct UsageKPIStripView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let kpis: UsageKPISnapshot
    public let selectedDay: String?

    public init(kpis: UsageKPISnapshot, selectedDay: String?) {
        self.kpis = kpis
        self.selectedDay = selectedDay
    }

    private struct KPIItem {
        let title: String
        let value: String
        let numericValue: Double
        let subtitle: String
        let badge: (label: String, tone: StatusTone)?
    }

    private var items: [KPIItem] {
        let m = kpis.metrics
        let activeDays = kpis.activeWindowDays
        let activeScopeDays = kpis.activeScopeDays

        let totalSub = m.cacheWriteTokens > 0
            ? "\(UsageFormatters.formatInt(m.calls)) calls · \(UsageFormatters.formatMillions(m.cacheWriteTokens)) cw"
            : "\(UsageFormatters.formatInt(m.calls)) calls · \(activeScopeDays)d active"

        let ioBadge: (String, StatusTone)? = m.ioRatio.map { (String(format: "%.1f:1", $0), .info) }
        let thinkPart = m.thinkingTokens > 0 ? " · \(UsageFormatters.formatMillions(m.thinkingTokens)) think" : ""
        let cachedOutPart = m.cachedOutputTokens > 0 ? " · \(UsageFormatters.formatMillions(m.cachedOutputTokens)) cached" : ""
        let outSub = "\(UsageFormatters.formatMillions(m.outputTokens)) out\(thinkPart)\(cachedOutPart)"

        let cacheBadge: (String, StatusTone)? = m.promptDenom > 0
            ? ("\(UsageFormatters.formatPercent(m.cacheHitRate)) hit", .positive)
            : nil
        let cacheSub = "Saved \(UsageFormatters.formatUSD(m.cacheSavingsUSD))"

        let avgDenom = (activeScopeDays > 0 && activeScopeDays < activeDays) ? activeScopeDays : activeDays
        let apiSub = (activeScopeDays > 0 && activeScopeDays < activeDays)
            ? "\(UsageFormatters.formatUSD(m.valueUSD / Double(max(1, avgDenom))))/active day (\(activeScopeDays)d)"
            : "\(UsageFormatters.formatUSD(m.valueUSD / Double(max(1, avgDenom))))/day avg"

        let subCost = kpis.scopedSubscriptionCost
        let roiBadge: (String, StatusTone)? = kpis.roiMultiple.map {
            (String(format: "%.1f×", $0), $0 >= 1.0 ? .positive : .critical)
        }
        let roiValue = subCost > 0.005
            ? UsageFormatters.formatSignedUSD(kpis.netValueUSD)
            : UsageFormatters.formatUSD(m.valueUSD)
        let roiSub: String = {
            if let note = kpis.scopedSubscriptionNote {
                return note
            }
            return subCost > 0.005
                ? "vs \(UsageFormatters.formatUSD(subCost)) prorated"
                : "Pay-as-you-go scope"
        }()

        return [
            KPIItem(
                title: "Total Tokens",
                value: UsageFormatters.formatMillions(m.totalTokens),
                numericValue: Double(m.totalTokens),
                subtitle: totalSub,
                badge: (selectedDay ?? "\(activeDays)d", .neutral)
            ),
            KPIItem(
                title: "Input / Output",
                value: "\(UsageFormatters.formatMillions(m.inputTokens)) in",
                numericValue: Double(m.inputTokens),
                subtitle: outSub,
                badge: ioBadge
            ),
            KPIItem(
                title: "Prompt Cache",
                value: UsageFormatters.formatMillions(m.cacheReadTokens),
                numericValue: Double(m.cacheReadTokens),
                subtitle: cacheSub,
                badge: cacheBadge
            ),
            KPIItem(
                title: "Extracted API Value",
                value: UsageFormatters.formatUSD(m.valueUSD),
                numericValue: m.valueUSD,
                subtitle: apiSub,
                badge: m.isEstimated ? ("Est.", .warning) : nil
            ),
            KPIItem(
                title: "Subscription ROI",
                value: roiValue,
                numericValue: subCost > 0.005 ? kpis.netValueUSD : m.valueUSD,
                subtitle: roiSub,
                badge: roiBadge
            )
        ]
    }

    public var body: some View {
        let kpiItems = items

        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Array(kpiItems.enumerated()), id: \.offset) { idx, item in
                    kpiCell(item)
                        .frame(minWidth: 170, maxWidth: .infinity, alignment: .leading)

                    if idx < kpiItems.count - 1 {
                        Rectangle()
                            .fill(AssistantTheme.Colors.hairline(colorScheme))
                            .frame(width: 0.5)
                            .padding(.vertical, 10)
                    }
                }
            }
            .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 0)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AssistantTheme.Layout.gridSpacing),
                    GridItem(.flexible(), spacing: AssistantTheme.Layout.gridSpacing)
                ],
                spacing: AssistantTheme.Layout.gridSpacing
            ) {
                ForEach(Array(kpiItems.enumerated()), id: \.offset) { _, item in
                    kpiCell(item)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 0)
                }
            }
        }
    }

    private func kpiCell(_ item: KPIItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badge = item.badge {
                    StatusBadge(badge.label, tone: badge.tone)
                }
            }
            .frame(minHeight: 18)

            Text(item.value)
                .font(AssistantTheme.Typography.tileMetric)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText(value: item.numericValue))

            Text(item.subtitle)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
