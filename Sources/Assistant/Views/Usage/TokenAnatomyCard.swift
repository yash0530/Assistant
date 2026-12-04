import SwiftUI

public struct TokenAnatomyCard: View {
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
        VStack(alignment: .leading, spacing: 14) {
            GlassSectionHeader(
                "Token Anatomy",
                subtitle: "Non-overlapping million-token breakdown & cache depth",
                systemImage: "square.stack.3d.up"
            )

            HStack(spacing: 12) {
                ForEach(legendItems, id: \.label) { item in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 7, height: 7)
                        Text(item.label)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if let hovered = hoveredSegment {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(hovered.seg.color)
                            .frame(width: 6, height: 6)
                        Text("\(hovered.seg.name): \(UsageFormatters.formatMillions(hovered.seg.tokens)) (\(UsageFormatters.formatPercent(hovered.seg.share)))")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.primary)
                        if hovered.cachedOut > 0 {
                            Text("· \(UsageFormatters.formatMillions(hovered.cachedOut)) cached out")
                                .font(AssistantTheme.Typography.monoCaption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .glassPill(horizontalPadding: 8, verticalPadding: 3)
                }
            }

            if buckets.isEmpty {
                RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                    .fill(AssistantTheme.Colors.subtleFill)
                    .frame(height: 150)
                    .overlay {
                        Text("No token anatomy data for this filter.")
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
            } else {
                VStack(spacing: 12) {
                    ForEach(buckets) { bucket in
                        anatomyRow(bucket)
                    }
                }
            }
        }
        .glassCard()
    }

    @ViewBuilder
    private func anatomyRow(_ bucket: UsageTokenAnatomyBucket) -> some View {
        let m = bucket.metrics
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(bucket.color)
                        .frame(width: 7, height: 7)
                    Text(bucket.title)
                        .font(AssistantTheme.Typography.body.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                Spacer()
                Text("\(UsageFormatters.formatMillions(m.totalTokens)) · \(UsageFormatters.formatPercent(bucket.shareOfScope))")
                    .font(AssistantTheme.Typography.monoValue)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                HStack(spacing: 1) {
                    if bucket.segments.isEmpty {
                        Capsule(style: .continuous)
                            .fill(AssistantTheme.Colors.subtleFill)
                    } else {
                        ForEach(bucket.segments) { seg in
                            let isHovered = hoveredSegment?.bucketID == bucket.id && hoveredSegment?.seg.id == seg.id
                            let w = max(2, (geo.size.width - CGFloat(max(0, bucket.segments.count - 1))) * CGFloat(seg.share))
                            Rectangle()
                                .fill(seg.color.opacity(isHovered ? 1.0 : 0.88))
                                .frame(width: w)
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
            .frame(height: 10)
            .background(Capsule(style: .continuous).fill(AssistantTheme.Colors.subtleFill))

            HStack(spacing: 10) {
                metricSnippet(UsageFormatters.formatMillions(m.inputTokens), suffix: "in")
                metricSnippet(UsageFormatters.formatMillions(m.cacheReadTokens), suffix: "cache hit (\(UsageFormatters.formatPercent(m.cacheHitRate)))")
                if m.cacheWriteTokens > 0 {
                    metricSnippet(UsageFormatters.formatMillions(m.cacheWriteTokens), suffix: "cache write")
                }
                metricSnippet(UsageFormatters.formatMillions(m.outputTokens), suffix: "out")
                if m.thinkingTokens > 0 {
                    metricSnippet(UsageFormatters.formatMillions(m.thinkingTokens), suffix: "thinking")
                }
                if m.cachedOutputTokens > 0 {
                    metricSnippet(UsageFormatters.formatMillions(m.cachedOutputTokens), suffix: "cached out")
                }
                Spacer(minLength: 0)
            }
            .lineLimit(1)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .fill(AssistantTheme.Colors.subtleFill.opacity(0.6))
        )
    }

    private func metricSnippet(_ value: String, suffix: String) -> some View {
        HStack(spacing: 3) {
            Text(value)
                .font(AssistantTheme.Typography.monoCaption.weight(.semibold))
                .foregroundStyle(.primary)
            Text(suffix)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }
}
