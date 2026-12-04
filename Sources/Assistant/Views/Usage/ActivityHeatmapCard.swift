import SwiftUI

public struct ActivityHeatmapCard: View {
    @Environment(\.colorScheme) private var colorScheme

    public let heatmap: UsageHeatmapSnapshot
    public let selectedDay: String?
    public let scope: UsageProviderScope
    public let onToggleDay: (String) -> Void

    @State private var hoveredCell: UsageHeatmapCell?
    @State private var hoverLocation: CGPoint = .zero

    private let cellSize: CGFloat = 14
    private let cellGap: CGFloat = 4
    private var cellPitch: CGFloat { cellSize + cellGap }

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

    private var gridWidth: CGFloat {
        CGFloat(max(1, heatmap.columnCount)) * cellPitch - cellGap
    }

    private var gridHeight: CGFloat {
        7 * cellPitch - cellGap
    }

    private func colorForLevel(_ level: Int) -> Color {
        let accent = AssistantTheme.Colors.aiUsageAccent
        switch level {
        case 1: return accent.opacity(colorScheme == .dark ? 0.30 : 0.22)
        case 2: return accent.opacity(colorScheme == .dark ? 0.52 : 0.45)
        case 3: return accent.opacity(colorScheme == .dark ? 0.76 : 0.70)
        case 4: return accent.opacity(colorScheme == .dark ? 0.98 : 0.94)
        default: return colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                GlassSectionHeader(
                    "365-Day Activity Heatmap",
                    subtitle: "\(heatmap.activeDays) active days · \(UsageFormatters.formatMillions(heatmap.totalTokens)) tokens over last 365 days — click any active square to inspect",
                    systemImage: "calendar"
                )

                HStack(spacing: 4) {
                    Text("Less")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                    ForEach(0...4, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(colorForLevel(level))
                            .frame(width: 11, height: 11)
                    }
                    Text("More")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    // Month labels header
                    ZStack(alignment: .topLeading) {
                        Color.clear.frame(width: gridWidth + 32, height: 15)
                        ForEach(heatmap.monthLabels) { m in
                            Text(m.title)
                                .font(AssistantTheme.Typography.caption)
                                .foregroundStyle(.secondary)
                                .offset(x: 32 + CGFloat(m.column) * cellPitch)
                        }
                    }

                    HStack(alignment: .top, spacing: 6) {
                        // Weekday labels (Mon, Wed, Fri)
                        VStack(alignment: .trailing, spacing: cellGap) {
                            ForEach(0..<7, id: \.self) { row in
                                Text(weekdayLabel(for: row))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 26, height: cellSize, alignment: .trailing)
                            }
                        }

                        // 53x7 Canvas
                        ZStack(alignment: .topLeading) {
                            Canvas { context, _ in
                                for cell in heatmap.cells where !cell.isPadding {
                                    let x = CGFloat(cell.column) * cellPitch
                                    let y = CGFloat(cell.weekdayRow) * cellPitch
                                    let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                                    let path = Path(roundedRect: rect, cornerRadius: 3)

                                    context.fill(path, with: .color(colorForLevel(cell.level)))

                                    if selectedDay == cell.day {
                                        context.stroke(
                                            path,
                                            with: .color(AssistantTheme.Colors.selectionGold),
                                            lineWidth: 2.0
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
                            .frame(width: gridWidth, height: gridHeight)
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let location):
                                    hoverLocation = location
                                    hoveredCell = resolveCell(at: location)
                                case .ended:
                                    hoveredCell = nil
                                }
                            }
                            .onTapGesture {
                                if let cell = hoveredCell, (cell.tokens > 0 || selectedDay == cell.day) {
                                    onToggleDay(cell.day)
                                }
                            }

                            if let hovered = hoveredCell {
                                tooltipView(for: hovered)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .glassCard()
    }

    private func weekdayLabel(for row: Int) -> String {
        switch row {
        case 1: return "Mon"
        case 3: return "Wed"
        case 5: return "Fri"
        default: return ""
        }
    }

    private func resolveCell(at location: CGPoint) -> UsageHeatmapCell? {
        guard location.x >= 0, location.y >= 0,
              location.x <= gridWidth, location.y <= gridHeight else {
            return nil
        }
        let col = Int(floor(location.x / cellPitch))
        let row = Int(floor(location.y / cellPitch))
        let inCellX = location.x - CGFloat(col) * cellPitch
        let inCellY = location.y - CGFloat(row) * cellPitch
        guard inCellX <= cellSize, inCellY <= cellSize else { return nil }
        return heatmap.cells.first { !$0.isPadding && $0.column == col && $0.weekdayRow == row }
    }

    @ViewBuilder
    private func tooltipView(for cell: UsageHeatmapCell) -> some View {
        let isScoped = scope != .all
        let tooltipWidth: CGFloat = 216
        let placeLeft = hoverLocation.x + 14 + tooltipWidth > gridWidth
        let xOffset = placeLeft
            ? max(0, hoverLocation.x - tooltipWidth - 10)
            : min(max(0, gridWidth - tooltipWidth), hoverLocation.x + 14)
        let yOffset = max(-8, min(gridHeight - 86, hoverLocation.y - 36))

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

            if !isScoped || cell.tokens > 0 {
                Divider()
                HStack {
                    Text(isScoped ? "All-provider day value" : "Day API value")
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
        .glassCard(cornerRadius: 12, padding: 10)
        .offset(x: xOffset, y: yOffset)
    }
}
