import SwiftUI

public struct SubscriptionROICard: View {
    @Environment(\.colorScheme) private var colorScheme

    public let rows: [UsageSubscriptionROIRow]
    public let activeWindowDays: Int
    public let onEditPlans: () -> Void

    public init(
        rows: [UsageSubscriptionROIRow],
        activeWindowDays: Int,
        onEditPlans: @escaping () -> Void
    ) {
        self.rows = rows
        self.activeWindowDays = activeWindowDays
        self.onEditPlans = onEditPlans
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(
                "Subscription ROI",
                subtitle: "Prorated over \(activeWindowDays)d active window"
            ) {
                Button("Edit Plans…", action: onEditPlans)
                    .buttonStyle(.plain)
                    .font(AssistantTheme.Typography.caption.weight(.medium))
                    .foregroundStyle(AssistantTheme.Colors.aiUsageAccent)
            }

            if rows.isEmpty {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                    .frame(height: 150)
                    .overlay {
                        Text("No subscription data in selected scope.")
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                        if idx > 0 {
                            Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                        }
                        roiRowView(row)
                    }
                }
            }
        }
        .surfaceCard()
    }

    @ViewBuilder
    private func roiRowView(_ row: UsageSubscriptionROIRow) -> some View {
        let net = row.netValue
        let mult = row.multiple
        let maxBar = max(row.subProrated, row.valueUSD, 1.0)
        let subRatio = CGFloat(min(1.0, max(0.0, row.subProrated / maxBar)))
        let valRatio = CGFloat(min(1.0, max(0.0, row.valueUSD / maxBar)))
        let netColor: Color = net > 0.005
            ? AssistantTheme.Colors.positive
            : (net < -0.005 ? AssistantTheme.Colors.critical : .secondary)
        let accentColor = row.isCombined ? AssistantTheme.Colors.aiUsageAccent : row.color

        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 7, height: 7)
                Text(row.label)
                    .font(AssistantTheme.Typography.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if let mult {
                    StatusBadge(
                        String(format: "%.1f×", mult),
                        tone: mult >= 1.0 ? .positive : .critical
                    )
                } else {
                    StatusBadge("—", tone: .neutral)
                }

                Text(UsageFormatters.formatSignedUSD(net))
                    .font(AssistantTheme.Typography.monoValue.weight(.semibold))
                    .foregroundStyle(netColor)
                    .frame(minWidth: 70, alignment: .trailing)
            }

            VStack(spacing: 4) {
                comparisonBar(
                    label: "Plan Cost",
                    ratio: subRatio,
                    barColor: Color.secondary.opacity(0.38),
                    amount: UsageFormatters.formatUSD(row.subProrated)
                )
                comparisonBar(
                    label: "API Value",
                    ratio: valRatio,
                    barColor: accentColor,
                    amount: UsageFormatters.formatUSD(row.valueUSD)
                )
            }

            Text(row.note)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, row.isCombined ? 10 : 0)
        .background {
            if row.isCombined {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AssistantTheme.Colors.aiUsageAccent.opacity(0.05))
            }
        }
    }

    private func comparisonBar(label: String, ratio: CGFloat, barColor: Color, amount: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
                .frame(width: 62, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AssistantTheme.Colors.storageTrack(colorScheme))
                    Capsule(style: .continuous)
                        .fill(barColor)
                        .frame(width: max(ratio > 0 ? 3 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 5)

            Text(amount)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.primary)
                .frame(width: 68, alignment: .trailing)
        }
    }
}
