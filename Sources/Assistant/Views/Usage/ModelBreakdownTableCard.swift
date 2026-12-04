import SwiftUI

public struct ModelBreakdownTableCard: View {
    public let rows: [UsageModelTableRow]
    public let totals: UsageMetricsSummary
    public let sortKey: UsageTableSortKey
    public let sortDirection: UsageSortDirection
    public let searchQuery: String
    public let onSearchChange: (String) -> Void
    public let onToggleSort: (UsageTableSortKey) -> Void

    @State private var hoveredRowID: String?

    public init(
        rows: [UsageModelTableRow],
        totals: UsageMetricsSummary,
        sortKey: UsageTableSortKey,
        sortDirection: UsageSortDirection,
        searchQuery: String,
        onSearchChange: @escaping (String) -> Void,
        onToggleSort: @escaping (UsageTableSortKey) -> Void
    ) {
        self.rows = rows
        self.totals = totals
        self.sortKey = sortKey
        self.sortDirection = sortDirection
        self.searchQuery = searchQuery
        self.onSearchChange = onSearchChange
        self.onToggleSort = onToggleSort
    }

    private func providerColor(_ provider: String) -> Color {
        switch provider {
        case "antigravity": return UsageProviderScope.antigravity.color
        case "claude": return UsageProviderScope.claude.color
        case "kiro": return UsageProviderScope.kiro.color
        default: return UsageProviderScope.local.color
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                GlassSectionHeader(
                    "Model Breakdown",
                    subtitle: "\(rows.count) model\(rows.count == 1 ? "" : "s") shown",
                    systemImage: "tablecells"
                )

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField(
                        "Filter model or provider…",
                        text: Binding(
                            get: { searchQuery },
                            set: { onSearchChange($0) }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(AssistantTheme.Typography.body)
                    .frame(width: 200)

                    if !searchQuery.isEmpty {
                        Button {
                            onSearchChange("")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .glassPill(horizontalPadding: 10, verticalPadding: 6)
            }

            if rows.isEmpty {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleFill)
                    .frame(height: 120)
                    .overlay {
                        Text("No models match the active filters.")
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        headerRow
                        Divider().overlay(AssistantTheme.Colors.hairline)

                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                            dataRow(row, isEven: idx % 2 == 1)
                            if idx < rows.count - 1 {
                                Divider().overlay(AssistantTheme.Colors.hairline.opacity(0.45))
                            }
                        }

                        Divider().overlay(AssistantTheme.Colors.hairline)
                        totalsRow
                    }
                    .frame(minWidth: 940)
                }
                .background(
                    RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                        .fill(AssistantTheme.Colors.subtleFill.opacity(0.35))
                )
                .clipShape(RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous))
            }
        }
        .glassCard()
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            sortHeader("Model", key: .displayName, alignment: .leading)
                .frame(minWidth: 190, maxWidth: .infinity, alignment: .leading)
            sortHeader("Provider", key: .providerLabel, alignment: .leading)
                .frame(width: 118, alignment: .leading)
            sortHeader("Input (M)", key: .inputTokens, alignment: .trailing)
                .frame(width: 78, alignment: .trailing)
            sortHeader("Cache Read (M)", key: .cacheReadTokens, alignment: .trailing)
                .frame(width: 96, alignment: .trailing)
            sortHeader("Cache Write (M)", key: .cacheWriteTokens, alignment: .trailing)
                .frame(width: 98, alignment: .trailing)
            sortHeader("Output (M)", key: .outputTokens, alignment: .trailing)
                .frame(width: 80, alignment: .trailing)
            sortHeader("Thinking (M)", key: .thinkingTokens, alignment: .trailing)
                .frame(width: 86, alignment: .trailing)
            sortHeader("Total (M)", key: .totalTokens, alignment: .trailing)
                .frame(width: 80, alignment: .trailing)
            sortHeader("Cache Hit", key: .cacheHitRate, alignment: .trailing)
                .frame(width: 72, alignment: .trailing)
            sortHeader("API Value", key: .valueUSD, alignment: .trailing)
                .frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(AssistantTheme.Colors.subtleFill.opacity(0.65))
    }

    private func sortHeader(_ title: String, key: UsageTableSortKey, alignment: Alignment) -> some View {
        let isSorted = sortKey == key
        return Button {
            onToggleSort(key)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing {
                    Spacer(minLength: 0)
                }
                Text(title)
                    .font(AssistantTheme.Typography.caption.weight(isSorted ? .bold : .semibold))
                    .foregroundStyle(isSorted ? .primary : .secondary)
                    .lineLimit(1)
                if isSorted {
                    Image(systemName: sortDirection == .ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(AssistantTheme.Colors.aiUsageAccent)
                }
                if alignment == .leading {
                    Spacer(minLength: 0)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func dataRow(_ row: UsageModelTableRow, isEven: Bool) -> some View {
        let isHovered = hoveredRowID == row.id
        let subBits: String = {
            var bits = ["\(UsageFormatters.formatInt(row.calls)) calls"]
            if row.credits > 0 {
                bits.append(String(format: "%.1f cr", row.credits))
            }
            if row.cachedOutputTokens > 0 {
                bits.append("\(UsageFormatters.formatMillions(row.cachedOutputTokens)) cached out")
            }
            return bits.joined(separator: " · ")
        }()

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.displayName)
                        .font(AssistantTheme.Typography.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if row.isEstimated {
                        Text("EST")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(AssistantTheme.Colors.warning)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(AssistantTheme.Colors.warning.opacity(0.15), in: Capsule())
                    }
                }
                Text(subBits)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(minWidth: 190, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Circle()
                    .fill(providerColor(row.provider))
                    .frame(width: 6, height: 6)
                Text(row.providerLabel)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(AssistantTheme.Colors.subtleFill.opacity(0.65), in: Capsule())
            .frame(width: 118, alignment: .leading)

            numCell(UsageFormatters.formatMillions(row.inputTokens))
                .frame(width: 78, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.cacheReadTokens))
                .frame(width: 96, alignment: .trailing)
            numCell(row.cacheWriteTokens > 0 ? UsageFormatters.formatMillions(row.cacheWriteTokens) : "—", muted: row.cacheWriteTokens == 0)
                .frame(width: 98, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.outputTokens))
                .frame(width: 80, alignment: .trailing)
            numCell(row.thinkingTokens > 0 ? UsageFormatters.formatMillions(row.thinkingTokens) : "—", muted: row.thinkingTokens == 0)
                .frame(width: 86, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.totalTokens), bold: true)
                .frame(width: 80, alignment: .trailing)
            numCell(row.cacheHitRate.map(UsageFormatters.formatPercent) ?? "—", muted: row.cacheHitRate == nil)
                .frame(width: 72, alignment: .trailing)
            numCell(UsageFormatters.formatUSD(row.valueUSD), bold: true)
                .frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isHovered ? AssistantTheme.Colors.subtleFill.opacity(0.75) : (isEven ? AssistantTheme.Colors.subtleFill.opacity(0.25) : Color.clear))
        .onHover { inside in
            hoveredRowID = inside ? row.id : (hoveredRowID == row.id ? nil : hoveredRowID)
        }
    }

    private var totalsRow: some View {
        HStack(spacing: 8) {
            Text("Total (\(rows.count) models)")
                .font(AssistantTheme.Typography.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minWidth: 190, maxWidth: .infinity, alignment: .leading)

            Text("\(UsageFormatters.formatInt(totals.calls)) calls")
                .font(AssistantTheme.Typography.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 118, alignment: .leading)

            numCell(UsageFormatters.formatMillions(totals.inputTokens), bold: true)
                .frame(width: 78, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.cacheReadTokens), bold: true)
                .frame(width: 96, alignment: .trailing)
            numCell(totals.cacheWriteTokens > 0 ? UsageFormatters.formatMillions(totals.cacheWriteTokens) : "—", bold: true, muted: totals.cacheWriteTokens == 0)
                .frame(width: 98, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.outputTokens), bold: true)
                .frame(width: 80, alignment: .trailing)
            numCell(totals.thinkingTokens > 0 ? UsageFormatters.formatMillions(totals.thinkingTokens) : "—", bold: true, muted: totals.thinkingTokens == 0)
                .frame(width: 86, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.totalTokens), bold: true)
                .frame(width: 80, alignment: .trailing)
            numCell(totals.promptDenom > 0 ? UsageFormatters.formatPercent(totals.cacheHitRate) : "—", bold: true, muted: totals.promptDenom == 0)
                .frame(width: 72, alignment: .trailing)
            numCell(UsageFormatters.formatUSD(totals.valueUSD), bold: true)
                .frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(AssistantTheme.Colors.subtleFill.opacity(0.65))
    }

    private func numCell(_ text: String, bold: Bool = false, muted: Bool = false) -> some View {
        Text(text)
            .font(bold ? AssistantTheme.Typography.monoValue.weight(.semibold) : AssistantTheme.Typography.monoCaption)
            .foregroundStyle(muted ? .tertiary : .primary)
            .lineLimit(1)
    }
}
