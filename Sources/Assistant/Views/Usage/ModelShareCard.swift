import Charts
import SwiftUI

public struct ModelShareCard: View {
    public let entries: [UsageModelShareEntry]
    @Binding public var shareMetric: UsageShareMetric
    public let familyFilter: String?
    public let onToggleFamily: (String) -> Void

    @State private var hoveredID: String?

    public init(
        entries: [UsageModelShareEntry],
        shareMetric: Binding<UsageShareMetric>,
        familyFilter: String?,
        onToggleFamily: @escaping (String) -> Void
    ) {
        self.entries = entries
        self._shareMetric = shareMetric
        self.familyFilter = familyFilter
        self.onToggleFamily = onToggleFamily
    }

    private var isMoney: Bool { shareMetric == .value }

    private var totalValue: Double {
        entries.reduce(0.0) { $0 + $1.value }
    }

    private var hoveredEntry: UsageModelShareEntry? {
        guard let hoveredID else { return nil }
        return entries.first(where: { $0.id == hoveredID })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                GlassSectionHeader(
                    "What Am I Using More?",
                    subtitle: "Share by model family — click to filter table",
                    systemImage: "chart.pie"
                )

                Picker("Share Metric", selection: $shareMetric) {
                    ForEach(UsageShareMetric.allCases) { m in
                        Text(m.title).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            if entries.isEmpty || totalValue <= 0 {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleFill)
                    .frame(height: 210)
                    .overlay {
                        VStack(spacing: 6) {
                            Image(systemName: "chart.pie")
                                .font(.system(size: 20))
                                .foregroundStyle(.tertiary)
                            Text("No model activity in selected range.")
                                .font(AssistantTheme.Typography.body)
                                .foregroundStyle(.secondary)
                        }
                    }
            } else {
                HStack(alignment: .center, spacing: 20) {
                    donutChart
                    rankedList
                }
            }
        }
        .glassCard()
    }

    private var donutChart: some View {
        ZStack {
            Circle()
                .stroke(AssistantTheme.Colors.subtleFill, lineWidth: 20)
                .frame(width: 154, height: 154)

            Chart(entries) { entry in
                let isHovered = hoveredID == entry.id
                let isDimmed = hoveredID != nil && !isHovered
                SectorMark(
                    angle: .value("Share", entry.value),
                    innerRadius: .ratio(0.67),
                    outerRadius: isHovered ? .ratio(1.0) : .ratio(0.94),
                    angularInset: entries.count > 1 ? 1.5 : 0
                )
                .foregroundStyle(entry.color)
                .opacity(isDimmed ? 0.36 : 0.96)
                .cornerRadius(4)
            }
            .chartLegend(.hidden)
            .frame(width: 192, height: 192)
            .overlay {
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Circle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let loc):
                                hoveredID = resolveEntryID(at: loc, size: geo.size)
                            case .ended:
                                hoveredID = nil
                            }
                        }
                        .onTapGesture {
                            if let entry = hoveredEntry, !entry.isOther {
                                onToggleFamily(entry.label)
                            }
                        }
                }
            }

            VStack(spacing: 2) {
                if let hovered = hoveredEntry {
                    Text(UsageFormatters.formatPercent(hovered.pct))
                        .font(AssistantTheme.Typography.compactMetric)
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                    Text(hovered.label)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 96)
                } else {
                    Text(isMoney
                         ? UsageFormatters.formatUSD(totalValue)
                         : UsageFormatters.formatMillions(Int64(totalValue.rounded())))
                        .font(AssistantTheme.Typography.compactMetric)
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                    Text(isMoney ? "API Value" : "Total Tokens")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .allowsHitTesting(false)
        }
        .frame(width: 192, height: 192)
    }

    private var rankedList: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(entries) { entry in
                let isHovered = hoveredID == entry.id
                let isFiltered = familyFilter == entry.label
                let metricText = isMoney
                    ? UsageFormatters.formatUSD(entry.usd)
                    : UsageFormatters.formatMillions(entry.tokens)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(entry.color)
                            .frame(width: 7, height: 7)
                        Text(entry.label)
                            .font(AssistantTheme.Typography.body.weight(isFiltered ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if isFiltered {
                            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(entry.color)
                        }
                        Spacer(minLength: 8)
                        Text(metricText)
                            .font(AssistantTheme.Typography.monoValue)
                            .foregroundStyle(.primary)
                        Text(UsageFormatters.formatPercent(entry.pct))
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                            .frame(width: 46, alignment: .trailing)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(AssistantTheme.Colors.subtleFill)
                            Capsule(style: .continuous)
                                .fill(entry.color.opacity(isHovered || isFiltered ? 1.0 : 0.85))
                                .frame(width: max(2, geo.size.width * CGFloat(max(0, min(1, entry.pct)))))
                        }
                    }
                    .frame(height: 5)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            isFiltered
                                ? entry.color.opacity(0.12)
                                : (isHovered ? AssistantTheme.Colors.subtleFill : Color.clear)
                        )
                )
                .contentShape(Rectangle())
                .onHover { inside in
                    hoveredID = inside ? entry.id : (hoveredID == entry.id ? nil : hoveredID)
                }
                .onTapGesture {
                    if !entry.isOther {
                        onToggleFamily(entry.label)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func resolveEntryID(at point: CGPoint, size: CGSize) -> String? {
        guard !entries.isEmpty, totalValue > 0 else { return nil }
        let cx = size.width / 2
        let cy = size.height / 2
        let dx = point.x - cx
        let dy = point.y - cy
        let dist = hypot(dx, dy)
        let outerR = min(size.width, size.height) / 2
        let innerR = outerR * 0.62
        guard dist >= innerR && dist <= outerR else { return nil }

        // Swift Charts SectorMark starts at 12 o'clock (-pi/2) and proceeds clockwise
        var angle = atan2(dy, dx) + (.pi / 2)
        if angle < 0 { angle += 2 * .pi }
        let targetFraction = angle / (2 * .pi)

        var cumulative = 0.0
        for entry in entries {
            cumulative += entry.pct
            if targetFraction <= cumulative {
                return entry.id
            }
        }
        return entries.last?.id
    }
}
