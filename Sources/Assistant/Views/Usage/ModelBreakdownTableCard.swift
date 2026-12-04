import SwiftUI

public struct ModelBreakdownTableCard: View {
    @Environment(\.colorScheme) private var colorScheme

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
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(
                "Model Breakdown",
                subtitle: "\(rows.count) model\(rows.count == 1 ? "" : "s") · tokens in millions (M)"
            ) {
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
                    .frame(width: 190)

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
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    AssistantTheme.Colors.subtleControlFill(colorScheme),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
            }
            .padding(16)

            if rows.isEmpty {
                Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                Text("No models match the active filters.")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        headerRow
                        Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))

                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                            dataRow(row)
                            if idx < rows.count - 1 {
                                Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                            }
                        }

                        Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                        totalsRow
                    }
                    .frame(minWidth: 780)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AssistantTheme.Layout.cardRadius, style: .continuous))
        .surfaceCard(padding: 0)
    }

    private var headerRow: some View {
        HStack(spacing: 4) {
            sortHeader("Model", key: .displayName, alignment: .leading)
                .frame(minWidth: 128, maxWidth: .infinity, alignment: .leading)
            sortHeader("Provider", key: .providerLabel, alignment: .leading)
                .frame(width: 82, alignment: .leading)
            sortHeader("Input", key: .inputTokens, alignment: .trailing)
                .frame(width: 50, alignment: .trailing)
            sortHeader("Cache Read", key: .cacheReadTokens, alignment: .trailing)
                .frame(width: 76, alignment: .trailing)
            sortHeader("Cache Write", key: .cacheWriteTokens, alignment: .trailing)
                .frame(width: 80, alignment: .trailing)
            sortHeader("Output", key: .outputTokens, alignment: .trailing)
                .frame(width: 54, alignment: .trailing)
            sortHeader("Thinking", key: .thinkingTokens, alignment: .trailing)
                .frame(width: 62, alignment: .trailing)
            sortHeader("Total", key: .totalTokens, alignment: .trailing)
                .frame(width: 52, alignment: .trailing)
            sortHeader("Cache Hit", key: .cacheHitRate, alignment: .trailing)
                .frame(width: 68, alignment: .trailing)
            sortHeader("API Value", key: .valueUSD, alignment: .trailing)
                .frame(width: 68, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(AssistantTheme.Colors.subtleControlFill(colorScheme).opacity(0.6))
    }

    private func sortHeader(_ title: String, key: UsageTableSortKey, alignment: Alignment) -> some View {
        let isSorted = sortKey == key
        return Button {
            onToggleSort(key)
        } label: {
            HStack(spacing: 3) {
                if alignment == .trailing {
                    Spacer(minLength: 0)
                }
                Text(title)
                    .font(AssistantTheme.Typography.caption.weight(isSorted ? .bold : .semibold))
                    .foregroundStyle(isSorted ? .primary : .secondary)
                    .lineLimit(1)
                if isSorted {
                    Image(systemName: sortDirection == .ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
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
    private func dataRow(_ row: UsageModelTableRow) -> some View {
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

        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(row.displayName)
                        .font(AssistantTheme.Typography.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if row.isEstimated {
                        StatusBadge("Est.", tone: .warning)
                    }
                }
                Text(subBits)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .frame(minWidth: 128, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                Circle()
                    .fill(providerColor(row.provider))
                    .frame(width: 6, height: 6)
                Text(row.providerLabel)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 82, alignment: .leading)

            numCell(UsageFormatters.formatMillions(row.inputTokens))
                .frame(width: 50, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.cacheReadTokens))
                .frame(width: 76, alignment: .trailing)
            numCell(row.cacheWriteTokens > 0 ? UsageFormatters.formatMillions(row.cacheWriteTokens) : "—", muted: row.cacheWriteTokens == 0)
                .frame(width: 80, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.outputTokens))
                .frame(width: 54, alignment: .trailing)
            numCell(row.thinkingTokens > 0 ? UsageFormatters.formatMillions(row.thinkingTokens) : "—", muted: row.thinkingTokens == 0)
                .frame(width: 62, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(row.totalTokens), bold: true)
                .frame(width: 52, alignment: .trailing)
            numCell(row.cacheHitRate.map(UsageFormatters.formatPercent) ?? "—", muted: row.cacheHitRate == nil)
                .frame(width: 68, alignment: .trailing)
            numCell(UsageFormatters.formatUSD(row.valueUSD), bold: true)
                .frame(width: 68, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(isHovered ? AssistantTheme.Colors.rowHoverFill(colorScheme) : Color.clear)
        .onHover { inside in
            hoveredRowID = inside ? row.id : (hoveredRowID == row.id ? nil : hoveredRowID)
        }
    }

    private var totalsRow: some View {
        HStack(spacing: 4) {
            Text("Total (\(rows.count) models)")
                .font(AssistantTheme.Typography.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minWidth: 128, maxWidth: .infinity, alignment: .leading)

            Text("\(UsageFormatters.formatInt(totals.calls)) calls")
                .font(AssistantTheme.Typography.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 82, alignment: .leading)

            numCell(UsageFormatters.formatMillions(totals.inputTokens), bold: true)
                .frame(width: 50, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.cacheReadTokens), bold: true)
                .frame(width: 76, alignment: .trailing)
            numCell(totals.cacheWriteTokens > 0 ? UsageFormatters.formatMillions(totals.cacheWriteTokens) : "—", bold: true, muted: totals.cacheWriteTokens == 0)
                .frame(width: 80, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.outputTokens), bold: true)
                .frame(width: 54, alignment: .trailing)
            numCell(totals.thinkingTokens > 0 ? UsageFormatters.formatMillions(totals.thinkingTokens) : "—", bold: true, muted: totals.thinkingTokens == 0)
                .frame(width: 62, alignment: .trailing)
            numCell(UsageFormatters.formatMillions(totals.totalTokens), bold: true)
                .frame(width: 52, alignment: .trailing)
            numCell(totals.promptDenom > 0 ? UsageFormatters.formatPercent(totals.cacheHitRate) : "—", bold: true, muted: totals.promptDenom == 0)
                .frame(width: 68, alignment: .trailing)
            numCell(UsageFormatters.formatUSD(totals.valueUSD), bold: true)
                .frame(width: 68, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(AssistantTheme.Colors.subtleControlFill(colorScheme).opacity(0.6))
    }

    private func numCell(_ text: String, bold: Bool = false, muted: Bool = false) -> some View {
        Text(text)
            .font(bold ? AssistantTheme.Typography.monoValue.weight(.semibold) : AssistantTheme.Typography.monoCaption)
            .foregroundStyle(muted ? .tertiary : .primary)
            .lineLimit(1)
    }
}
