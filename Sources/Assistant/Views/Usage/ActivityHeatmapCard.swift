import SwiftUI

public struct ActivityHeatmapCard: View {
    @Environment(\.colorScheme) private var colorScheme

    public let heatmap: UsageHeatmapSnapshot
    public let selectedDay: String?
    public let scope: UsageProviderScope
    public let onToggleDay: (String) -> Void

    @State private var hoveredCell: UsageHeatmapCell?
    @State private var hoverLocation: CGPoint = .zero
    @State private var cardSize: CGSize = CGSize(width: 960, height: 220)
    @State private var canvasOriginInCard: CGPoint = .zero

    public init(
        heatmap: UsageHeatmapSnapshot,
        selectedDay: String?,
        scope: UsageProviderScope,
        onToggleDay: @escaping (String) -> Void
    ) {
        self.heatmap = heatmap
        self.selectedDay = selectedDay
        self.scope = scope
        self.onToggleDay = onToggleDay
    }

    private struct GridMetrics {
        let cellSize: CGFloat
        let cellGap: CGFloat
        let needsScroll: Bool

        var cellPitch: CGFloat { cellSize + cellGap }
    }

    private let weekdayColumnWidth: CGFloat = 22
    private let weekdaySpacing: CGFloat = 6
    private var leadingOffset: CGFloat { weekdayColumnWidth + weekdaySpacing }

    private var gridMetrics: GridMetrics {
        let cols = CGFloat(max(1, heatmap.columnCount))
        if cardSize.width < 680 {
            return GridMetrics(cellSize: 11, cellGap: 3, needsScroll: true)
        }
        let innerWidth = max(300, cardSize.width - AssistantTheme.Layout.cardPadding * 2)
        let availableGrid = innerWidth - leadingOffset
        let defaultGap: CGFloat = 3
        let rawCell = (availableGrid - (cols - 1) * defaultGap) / cols
        if rawCell >= 10 {
            return GridMetrics(cellSize: min(14, rawCell), cellGap: defaultGap, needsScroll: false)
        }
        let tightGap = max(1.5, (availableGrid - cols * 10) / max(1, cols - 1))
        let tightCell = min(14, max(10, (availableGrid - (cols - 1) * tightGap) / cols))
        let overflows = cols * tightCell + (cols - 1) * tightGap > availableGrid + 0.5
        return GridMetrics(cellSize: tightCell, cellGap: tightGap, needsScroll: overflows)
    }

    private func gridWidth(_ metrics: GridMetrics) -> CGFloat {
        CGFloat(max(1, heatmap.columnCount)) * metrics.cellPitch - metrics.cellGap
    }

    private func gridHeight(_ metrics: GridMetrics) -> CGFloat {
        7 * metrics.cellPitch - metrics.cellGap
    }

    public var body: some View {
        let metrics = gridMetrics

        VStack(alignment: .leading, spacing: 12) {
            CardHeader(
                "Activity Heatmap",
                subtitle: "\(heatmap.activeDays) active days · \(UsageFormatters.formatMillions(heatmap.totalTokens)) tokens over 365 days"
            ) {
                HStack(spacing: 4) {
                    Text("Less")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                    ForEach(0...4, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(AssistantTheme.Colors.heatmapFill(level: level, scheme: colorScheme))
                            .frame(width: 10, height: 10)
                    }
                    Text("More")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if metrics.needsScroll {
                ScrollView(.horizontal, showsIndicators: false) {
                    heatmapContent(metrics: metrics)
                }
                .defaultScrollAnchor(.trailing)
            } else {
                heatmapContent(metrics: metrics)
            }
        }
        .surfaceCard()
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { cardSize = geo.size }
                    .onChange(of: geo.size) { _, newSize in
                        cardSize = newSize
                    }
            }
        }
        .coordinateSpace(name: "ActivityHeatmapCard")
        .overlay(alignment: .topLeading) {
            if let hovered = hoveredCell {
                tooltipView(for: hovered)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func heatmapContent(metrics: GridMetrics) -> some View {
        let gWidth = gridWidth(metrics)
        let gHeight = gridHeight(metrics)

        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: gWidth + leadingOffset, height: 14)
                ForEach(heatmap.monthLabels) { m in
                    Text(m.title)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .offset(x: leadingOffset + CGFloat(m.column) * metrics.cellPitch)
                }
            }

            HStack(alignment: .top, spacing: weekdaySpacing) {
                VStack(alignment: .trailing, spacing: metrics.cellGap) {
                    ForEach(0..<7, id: \.self) { row in
                        Text(weekdayLabel(for: row))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .frame(width: weekdayColumnWidth, height: metrics.cellSize, alignment: .trailing)
                    }
                }

                Canvas { context, _ in
                    let corner = max(2, metrics.cellSize * 0.22)
                    for cell in heatmap.cells where !cell.isPadding {
                        let x = CGFloat(cell.column) * metrics.cellPitch
                        let y = CGFloat(cell.weekdayRow) * metrics.cellPitch
                        let rect = CGRect(x: x, y: y, width: metrics.cellSize, height: metrics.cellSize)
                        let path = Path(roundedRect: rect, cornerRadius: corner)

                        context.fill(
                            path,
                            with: .color(AssistantTheme.Colors.heatmapFill(level: cell.level, scheme: colorScheme))
                        )

                        if selectedDay == cell.day {
                            context.stroke(
                                path,
                                with: .color(AssistantTheme.Colors.selectionGold),
                                lineWidth: 1.75
                            )
                        } else if hoveredCell?.day == cell.day {
                            context.stroke(
                                path,
                                with: .color(Color.primary.opacity(0.65)),
                                lineWidth: 1.25
                            )
                        }
                    }
                }
                .frame(width: gWidth, height: gHeight)
                .background {
                    GeometryReader { geo in
                        let origin = geo.frame(in: .named("ActivityHeatmapCard")).origin
                        Color.clear
                            .onAppear { canvasOriginInCard = origin }
                            .onChange(of: origin) { _, newOrigin in
                                canvasOriginInCard = newOrigin
                            }
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        hoverLocation = location
                        hoveredCell = resolveCell(at: location, metrics: metrics, gridWidth: gWidth, gridHeight: gHeight)
                    case .ended:
                        hoveredCell = nil
                    }
                }
                .onTapGesture {
                    if let cell = hoveredCell, (cell.tokens > 0 || selectedDay == cell.day) {
                        onToggleDay(cell.day)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func weekdayLabel(for row: Int) -> String {
        switch row {
        case 1: return "Mon"
        case 3: return "Wed"
        case 5: return "Fri"
        default: return ""
        }
    }

    private func resolveCell(
        at location: CGPoint,
        metrics: GridMetrics,
        gridWidth: CGFloat,
        gridHeight: CGFloat
    ) -> UsageHeatmapCell? {
        guard location.x >= 0, location.y >= 0,
              location.x <= gridWidth, location.y <= gridHeight else {
            return nil
        }
        let col = Int(floor(location.x / metrics.cellPitch))
        let row = Int(floor(location.y / metrics.cellPitch))
        let inCellX = location.x - CGFloat(col) * metrics.cellPitch
        let inCellY = location.y - CGFloat(row) * metrics.cellPitch
        guard inCellX <= metrics.cellSize, inCellY <= metrics.cellSize else { return nil }
        return heatmap.cells.first { !$0.isPadding && $0.column == col && $0.weekdayRow == row }
    }

    @ViewBuilder
    private func tooltipView(for cell: UsageHeatmapCell) -> some View {
        let isScoped = scope != .all
        let showValueDetails = !isScoped || cell.tokens > 0
        let tooltipWidth: CGFloat = 220
        let estimatedHeight: CGFloat = showValueDetails ? 114 : 64

        let hoverInCard = CGPoint(
            x: canvasOriginInCard.x + hoverLocation.x,
            y: canvasOriginInCard.y + hoverLocation.y
        )
        let placeLeft = hoverInCard.x + 14 + tooltipWidth > cardSize.width - 8
        let xOffset = placeLeft
            ? max(8, hoverInCard.x - tooltipWidth - 12)
            : min(max(8, cardSize.width - tooltipWidth - 8), hoverInCard.x + 14)
        let maxY = max(8, cardSize.height - estimatedHeight - 8)
        let yOffset = max(8, min(maxY, hoverInCard.y - estimatedHeight * 0.5))

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(cell.day)
                    .font(AssistantTheme.Typography.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text(UsageFormatters.formatCompactTokens(cell.tokens))
                    .font(AssistantTheme.Typography.monoValue)
                    .foregroundStyle(.primary)
            }

            if showValueDetails {
                Divider()
                HStack {
                    Text(isScoped ? "All-provider value" : "Day API value")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(UsageFormatters.formatUSD(cell.allProviderUSD))
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.primary)
                }
                HStack {
                    Text(isScoped ? "All-provider calls" : "Calls")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(UsageFormatters.formatInt(cell.calls))
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.primary)
                }
            }

            Text(cell.tokens > 0 ? "Click square to filter dashboard" : "No usage recorded for this scope")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .frame(width: tooltipWidth - 20)
        .floatingGlassSurface(cornerRadius: 10, padding: 10)
        .offset(x: xOffset, y: yOffset)
    }
}
