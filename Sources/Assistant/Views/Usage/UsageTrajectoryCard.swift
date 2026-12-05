import Charts
import SwiftUI

public struct UsageTrajectoryCard: View {
    @Environment(\.colorScheme) private var colorScheme

    public let buckets: [UsageTrajectoryBucket]
    public let series: [UsageTrajectorySeriesItem]
    public let granularity: UsageTrajectoryGranularity
    public let spanDays: Int
    public let selectedDay: String?
    @Binding public var chartMetric: UsageChartMetric
    @Binding public var chartStack: UsageChartStack
    public let onSelectBucket: (UsageTrajectoryBucket) -> Void

    @State private var hoveredBucketKey: String?
    @State private var hoverLocation: CGPoint = .zero

    public init(
        buckets: [UsageTrajectoryBucket],
        series: [UsageTrajectorySeriesItem],
        granularity: UsageTrajectoryGranularity,
        spanDays: Int,
        selectedDay: String?,
        chartMetric: Binding<UsageChartMetric>,
        chartStack: Binding<UsageChartStack>,
        onSelectBucket: @escaping (UsageTrajectoryBucket) -> Void
    ) {
        self.buckets = buckets
        self.series = series
        self.granularity = granularity
        self.spanDays = spanDays
        self.selectedDay = selectedDay
        self._chartMetric = chartMetric
        self._chartStack = chartStack
        self.onSelectBucket = onSelectBucket
    }

    private var isMoney: Bool { chartMetric == .value }

    private var subtitleText: String {
        if let selectedDay {
            return "Single-day slice (\(selectedDay))"
        }
        let granNote: String = {
            switch granularity {
            case .monthly: return "\(buckets.count) months"
            case .weekly: return "\(buckets.count) weeks (\(spanDays)d)"
            case .daily: return "\(buckets.count) days"
            }
        }()
        return "\(granNote) · \(isMoney ? "API value ($)" : "Token volume")"
    }

    private var maxTotal: Double {
        buckets.reduce(0.0) { max($0, $1.total) }
    }

    private var hoveredBucket: UsageTrajectoryBucket? {
        guard let hoveredBucketKey else { return nil }
        return buckets.first(where: { $0.key == hoveredBucketKey })
    }

    private var axisBucketKeys: [String] {
        guard !buckets.isEmpty else { return [] }
        let n = buckets.count
        let step = max(1, Int(ceil(Double(n) / 7.0)))
        let startIdx = n >= 8 ? 1 : 0
        var keys: [String] = []
        for idx in stride(from: startIdx, to: n, by: step) {
            keys.append(buckets[idx].key)
        }
        let lastRegular = startIdx + ((n - 1 - startIdx) / step) * step
        if n > 1 && (n - 1 - lastRegular) >= max(2, step / 2) {
            keys.append(buckets[n - 1].key)
        }
        return keys
    }

    private func compactLegendLabel(_ label: String) -> String {
        switch label {
        case "Claude Code": return "Claude"
        case "Kiro CLI": return "Kiro"
        default: return label
        }
    }

    private var labelByKey: [String: String] {
        Dictionary(uniqueKeysWithValues: buckets.map { ($0.key, $0.label) })
    }

    private var chartSegments: [UsageTrajectorySegment] {
        var result: [UsageTrajectorySegment] = []
        result.reserveCapacity(buckets.count * max(1, series.count))
        for b in buckets {
            for s in series {
                let v = b.value(for: s.id)
                if v > 0 {
                    result.append(UsageTrajectorySegment(
                        bucketKey: b.key,
                        bucketLabel: b.label,
                        seriesKey: s.id,
                        seriesLabel: s.label,
                        value: v,
                        color: s.color
                    ))
                }
            }
        }
        return result
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    CardHeader("Usage Trajectory", subtitle: subtitleText)
                    pickers
                }

                VStack(alignment: .leading, spacing: 8) {
                    CardHeader("Usage Trajectory", subtitle: subtitleText)
                    pickers
                }
            }

            if !series.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 11) {
                        ForEach(series) { item in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 6.5, height: 6.5)
                                Text(compactLegendLabel(item.label))
                                    .font(AssistantTheme.Typography.caption)
                                    .foregroundStyle(.secondary)
                                Text(UsageFormatters.formatChartValue(item.totalValue, isMoney: isMoney))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced).monospacedDigit())
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }

            ZStack {
                if maxTotal <= 0 || buckets.isEmpty {
                    RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                        .fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                        .frame(height: 240)
                        .overlay {
                            VStack(spacing: 6) {
                                Image(systemName: "chart.bar.doc.horizontal")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.tertiary)
                                Text("No usage recorded in this period.")
                                    .font(AssistantTheme.Typography.body)
                                    .foregroundStyle(.secondary)
                            }
                        }
                } else {
                    chartView
                }
            }
        }
        .surfaceCard()
    }

    private var pickers: some View {
        HStack(spacing: 6) {
            Picker("Metric", selection: $chartMetric) {
                ForEach(UsageChartMetric.allCases) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.regular)
            .fixedSize()

            Picker("Breakdown", selection: $chartStack) {
                ForEach(UsageChartStack.allCases) { s in
                    Text(s.title).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.regular)
            .fixedSize()
        }
    }

    @ViewBuilder
    private var chartView: some View {
        let domain = series.map(\.label)
        let range = series.map(\.color)

        Chart(chartSegments) { seg in
            let isSelected = selectedDay == seg.bucketKey
            let isDimmedByHover = hoveredBucketKey != nil && hoveredBucketKey != seg.bucketKey
            let isDimmedBySelection = selectedDay != nil && !isSelected && hoveredBucketKey == nil

            BarMark(
                x: .value("Period", seg.bucketKey),
                y: .value(isMoney ? "API Value" : "Tokens", seg.value)
            )
            .foregroundStyle(by: .value("Series", seg.seriesLabel))
            .opacity((isDimmedByHover || isDimmedBySelection) ? 0.35 : 0.96)
        }
        .chartForegroundStyleScale(domain: domain, range: range)
        .chartLegend(.hidden)
        .chartXScale(domain: buckets.map(\.key))
        .chartXAxis {
            AxisMarks(values: axisBucketKeys) { value in
                if let key = value.as(String.self), let lbl = labelByKey[key] {
                    AxisValueLabel {
                        Text(lbl)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    .foregroundStyle(AssistantTheme.Colors.hairline(colorScheme))
                if let num = value.as(Double.self) {
                    AxisValueLabel {
                        Text(UsageFormatters.formatAxisValue(num, isMoney: isMoney))
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(height: 240)
        .chartOverlay { proxy in
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    if let selectedDay,
                       buckets.contains(where: { $0.key == selectedDay }),
                       let plotAnchor = proxy.plotFrame {
                        let plotFrame = geo[plotAnchor]
                        if let barX = proxy.position(forX: selectedDay) {
                            let bandWidth = max(10, plotFrame.width / CGFloat(max(1, buckets.count)))
                            ZStack {
                                Rectangle()
                                    .fill(AssistantTheme.Colors.selectionGold.opacity(0.14))
                                    .frame(width: bandWidth, height: plotFrame.height)
                                Rectangle()
                                    .fill(AssistantTheme.Colors.selectionGold.opacity(0.75))
                                    .frame(width: 1.5, height: plotFrame.height)
                            }
                            .position(x: plotFrame.minX + barX, y: plotFrame.midY)
                            .allowsHitTesting(false)
                        }
                    }

                    if let hovered = hoveredBucket, let plotAnchor = proxy.plotFrame {
                        let plotFrame = geo[plotAnchor]
                        if let barX = proxy.position(forX: hovered.key) {
                            let bandWidth = max(8, plotFrame.width / CGFloat(max(1, buckets.count)))
                            ZStack {
                                Rectangle()
                                    .fill(AssistantTheme.Colors.aiUsageAccent.opacity(0.08))
                                    .frame(width: bandWidth, height: plotFrame.height)
                                Rectangle()
                                    .fill(AssistantTheme.Colors.aiUsageAccent.opacity(0.45))
                                    .frame(width: 1, height: plotFrame.height)
                            }
                            .position(x: plotFrame.minX + barX, y: plotFrame.midY)
                            .allowsHitTesting(false)
                        }
                    }

                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                hoverLocation = location
                                hoveredBucketKey = resolveBucketKey(at: location, proxy: proxy, geo: geo)
                            case .ended:
                                hoveredBucketKey = nil
                            }
                        }
                        .onTapGesture {
                            if let hovered = hoveredBucket {
                                onSelectBucket(hovered)
                            }
                        }

                    if let hovered = hoveredBucket {
                        tooltipView(for: hovered, in: geo.size)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func resolveBucketKey(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) -> String? {
        guard !buckets.isEmpty, let plotAnchor = proxy.plotFrame else { return nil }
        let frame = geo[plotAnchor]
        guard frame.contains(location) else { return nil }
        let xRel = location.x - frame.minX
        if let direct: String = proxy.value(atX: xRel, as: String.self),
           buckets.contains(where: { $0.key == direct }) {
            return direct
        }
        let ratio = max(0, min(0.9999, xRel / max(1, frame.width)))
        let idx = Int(floor(ratio * Double(buckets.count)))
        return buckets[min(buckets.count - 1, max(0, idx))].key
    }

    @ViewBuilder
    private func tooltipView(for bucket: UsageTrajectoryBucket, in containerSize: CGSize) -> some View {
        let headLabel = bucket.granularity == .daily
            ? bucket.startDay
            : "\(bucket.startDay) → \(bucket.endDay)"
        let hint = bucket.granularity == .daily
            ? "Click bar to filter day"
            : "Click bar to zoom into span"
        let activeSeries = series.filter { bucket.value(for: $0.id) > 0 }

        let tooltipWidth: CGFloat = 228
        let estimatedHeight = CGFloat(66 + max(1, activeSeries.count) * 18)
        let placeLeft = hoverLocation.x + 16 + tooltipWidth > containerSize.width
        let xOffset = placeLeft
            ? max(6, hoverLocation.x - tooltipWidth - 14)
            : min(max(6, containerSize.width - tooltipWidth - 6), hoverLocation.x + 14)
        let maxY = max(6, containerSize.height - estimatedHeight - 6)
        let yOffset = max(6, min(maxY, hoverLocation.y - estimatedHeight * 0.45))

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(headLabel)
                    .font(AssistantTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(UsageFormatters.formatChartValue(bucket.total, isMoney: isMoney))
                    .font(AssistantTheme.Typography.monoValue)
                    .foregroundStyle(.primary)
            }

            Divider()

            if activeSeries.isEmpty {
                Text("No activity")
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(activeSeries) { item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 6, height: 6)
                        Text(item.label)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(UsageFormatters.formatChartValue(bucket.value(for: item.id), isMoney: isMoney))
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.primary)
                    }
                }
            }

            Text("\(UsageFormatters.formatInt(bucket.calls)) calls · \(hint)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
                .padding(.top, 2)
        }
        .frame(width: tooltipWidth - 20)
        .floatingGlassSurface(cornerRadius: 10, padding: 10)
        .offset(x: xOffset, y: yOffset)
    }
}
