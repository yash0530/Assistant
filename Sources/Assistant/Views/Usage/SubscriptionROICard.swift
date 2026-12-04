import SwiftUI

public struct SubscriptionROICard: View {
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
        VStack(alignment: .leading, spacing: 14) {
            GlassSectionHeader(
                "Subscription vs. API Value",
                subtitle: "Prorated to active provider spans within \(activeWindowDays)d window",
                systemImage: "creditcard"
            ) {
                Button("Edit plans", systemImage: "slider.horizontal.3", action: onEditPlans)
                    .font(AssistantTheme.Typography.caption)
                    .assistantGlassButton(prominent: false)
                    .controlSize(.small)
            }

            if rows.isEmpty {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleFill)
                    .frame(height: 150)
                    .overlay {
                        Text("No subscription data in selected scope.")
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
            } else {
                VStack(spacing: 10) {
                    ForEach(rows) { row in
                        roiRowView(row)
                    }
                }
            }
        }
        .glassCard()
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

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(row.color)
                    .frame(width: 7, height: 7)
                Text(row.label)
                    .font(AssistantTheme.Typography.body.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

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

            VStack(spacing: 5) {
                comparisonBar(
                    label: "Plan Cost",
                    ratio: subRatio,
                    barColor: Color.secondary.opacity(0.45),
                    amount: UsageFormatters.formatUSD(row.subProrated)
                )
                comparisonBar(
                    label: "API Value",
                    ratio: valRatio,
                    barColor: row.color,
                    amount: UsageFormatters.formatUSD(row.valueUSD)
                )
            }

            Text(row.note)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .fill(row.isCombined ? row.color.opacity(0.10) : AssistantTheme.Colors.subtleFill.opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .strokeBorder(row.isCombined ? row.color.opacity(0.28) : Color.clear, lineWidth: 1)
        )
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
                        .fill(AssistantTheme.Colors.subtleFill)
                    Capsule(style: .continuous)
                        .fill(barColor)
                        .frame(width: max(ratio > 0 ? 3 : 0, geo.size.width * ratio))
                }
            }
            .frame(height: 6)

            Text(amount)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.primary)
                .frame(width: 66, alignment: .trailing)
        }
    }
}
