import SwiftUI

public struct TokenAnatomyCard: View {
    @Environment(\.colorScheme) private var colorScheme

    public let buckets: [UsageTokenAnatomyBucket]

    @State private var hoveredSegment: (bucketID: String, seg: UsageTokenAnatomySegment, cachedOut: Int64)?

    public init(buckets: [UsageTokenAnatomyBucket]) {
        self.buckets = buckets
    }

    private var legendItems: [(label: String, color: Color)] {
        [
            ("Input", UsageViewModel.TokenColors.input),
            ("Cache Read", UsageViewModel.TokenColors.cacheRead),
            ("Cache Write", UsageViewModel.TokenColors.cacheWrite),
            ("Output", UsageViewModel.TokenColors.output),
            ("Thinking", UsageViewModel.TokenColors.thinking)
        ]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Token Anatomy", subtitle: "Non-overlapping token mix & cache efficiency") {
                if let hovered = hoveredSegment {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(hovered.seg.color)
                            .frame(width: 6, height: 6)
                        Text("\(hovered.seg.name): \(UsageFormatters.formatMillions(hovered.seg.tokens)) (\(UsageFormatters.formatPercent(hovered.seg.share)))")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if hovered.cachedOut > 0 {
                            Text("· \(UsageFormatters.formatMillions(hovered.cachedOut)) cached")
                                .font(AssistantTheme.Typography.monoCaption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AssistantTheme.Colors.subtleControlFill(colorScheme), in: Capsule(style: .continuous))
                }
            }

            HStack(spacing: 12) {
                ForEach(legendItems, id: \.label) { item in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 7, height: 7)
                        Text(item.label)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if buckets.isEmpty {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                    .frame(height: 150)
                    .overlay {
                        Text("No token anatomy data for this filter.")
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(buckets.enumerated()), id: \.element.id) { idx, bucket in
                        anatomyRow(bucket)
                        if idx < buckets.count - 1 {
                            Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    @ViewBuilder
    private func anatomyRow(_ bucket: UsageTokenAnatomyBucket) -> some View {
        let m = bucket.metrics
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(bucket.color)
                    .frame(width: 7, height: 7)
                Text(bucket.title)
                    .font(AssistantTheme.Typography.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(UsageFormatters.formatMillions(m.totalTokens)) · \(UsageFormatters.formatPercent(bucket.shareOfScope))")
                    .font(AssistantTheme.Typography.monoValue)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                let gap: CGFloat = 1
                let widths = segmentWidths(for: bucket.segments, availableWidth: geo.size.width, gap: gap)
                HStack(spacing: gap) {
                    if bucket.segments.isEmpty {
                        Capsule(style: .continuous)
                            .fill(AssistantTheme.Colors.storageTrack(colorScheme))
                    } else {
                        ForEach(Array(bucket.segments.enumerated()), id: \.element.id) { idx, seg in
                            let isHovered = hoveredSegment?.bucketID == bucket.id && hoveredSegment?.seg.id == seg.id
                            Rectangle()
                                .fill(seg.color.opacity(isHovered ? 1.0 : 0.90))
                                .frame(width: widths[idx])
                                .onHover { inside in
                                    if inside {
                                        hoveredSegment = (bucket.id, seg, m.cachedOutputTokens)
                                    } else if hoveredSegment?.bucketID == bucket.id && hoveredSegment?.seg.id == seg.id {
                                        hoveredSegment = nil
                                    }
                                }
                        }
                    }
                }
                .clipShape(Capsule(style: .continuous))
            }
            .frame(height: 8)
            .background(Capsule(style: .continuous).fill(AssistantTheme.Colors.storageTrack(colorScheme)))

            Text(metricsCaption(for: m))
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.vertical, 10)
    }

    private func segmentWidths(
        for segments: [UsageTokenAnatomySegment],
        availableWidth: CGFloat,
        gap: CGFloat
    ) -> [CGFloat] {
        guard !segments.isEmpty else { return [] }
        let totalGaps = CGFloat(max(0, segments.count - 1)) * gap
        let usable = max(0, availableWidth - totalGaps)
        guard usable > 0 else { return Array(repeating: 0, count: segments.count) }

        let minW = min(2.0, usable / CGFloat(segments.count))
        var widths = segments.map { max(minW, usable * CGFloat(max(0, $0.share))) }
        let sum = widths.reduce(0, +)

        if sum > usable {
            let excess = sum - usable
            let reducible = widths.reduce(0) { $0 + max(0, $1 - minW) }
            if reducible > 0.001 {
                widths = widths.map { w in
                    let flex = max(0, w - minW)
                    return max(0, w - excess * (flex / reducible))
                }
            } else {
                let scale = usable / max(0.001, sum)
                widths = widths.map { $0 * scale }
            }
        }
        return widths
    }

    private func metricsCaption(for m: UsageMetricsSummary) -> String {
        var parts = [
            "\(UsageFormatters.formatMillions(m.inputTokens)) in",
            "\(UsageFormatters.formatMillions(m.cacheReadTokens)) cache (\(UsageFormatters.formatPercent(m.cacheHitRate)))"
        ]
        if m.cacheWriteTokens > 0 {
            parts.append("\(UsageFormatters.formatMillions(m.cacheWriteTokens)) cw")
        }
        parts.append("\(UsageFormatters.formatMillions(m.outputTokens)) out")
        if m.thinkingTokens > 0 {
            parts.append("\(UsageFormatters.formatMillions(m.thinkingTokens)) think")
        }
        if m.cachedOutputTokens > 0 {
            parts.append("\(UsageFormatters.formatMillions(m.cachedOutputTokens)) cached out")
        }
        return parts.joined(separator: " · ")
    }
}
