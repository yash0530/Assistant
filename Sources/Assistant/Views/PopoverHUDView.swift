import SwiftUI

public struct PopoverHUDView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var store: TelemetryStore
    public let onOpenAssistant: () -> Void
    public let onViewUsage: () -> Void
    public let onOpenMacCleaner: () -> Void
    @State private var spinDegrees: Double = 0.0
    @State private var isHoveringRefresh: Bool = false
    @State private var isHoveringQuit: Bool = false

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private var activeGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.28, green: 0.90, blue: 0.54)
            : Color(red: 0.08, green: 0.52, blue: 0.26)
    }

    public init(
        store: TelemetryStore,
        onOpenAssistant: @escaping () -> Void = {},
        onViewUsage: @escaping () -> Void = {},
        onOpenMacCleaner: @escaping () -> Void = {}
    ) {
        self.store = store
        self.onOpenAssistant = onOpenAssistant
        self.onViewUsage = onViewUsage
        self.onOpenMacCleaner = onOpenMacCleaner
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Header Bar
            HStack(spacing: 7) {
                Button(action: onOpenAssistant) {
                    HStack(spacing: 7) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.84))

                        Text("Assistant")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .help("Open Assistant window")

                activeStatusPill

                Spacer()

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        spinDegrees += 360
                    }
                    store.refresh(force: true)
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle((store.isRefreshing || isHoveringRefresh) ? Color.primary : AssistantTheme.Colors.popoverSecondaryText(colorScheme))
                        .rotationEffect(.degrees(spinDegrees))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(isHoveringRefresh ? 0.11 : 0.04))
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(Color.primary.opacity(isHoveringRefresh ? 0.14 : 0.0), lineWidth: 0.5)
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.15)) {
                        isHoveringRefresh = hovering
                    }
                }
                .help("Refresh telemetry")
                .disabled(store.isRefreshing)
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 1)

            // 1. Claude Code Card
            LiquidGlassCard(isActive: store.telemetry.claude.process.isRunning) {
                VStack(spacing: 7.5) {
                    cardHeader(
                        title: "Claude Code",
                        isRunning: store.telemetry.claude.process.isRunning,
                        badgeText: store.telemetry.claude.staleLabel
                    )

                    // Session Limit (5-Hour) -> Resets in Xh Ym
                    PrecisionProgressBar(
                        label: "Session",
                        remainingPercent: store.telemetry.claude.fiveHourRemainingPct,
                        resetText: store.telemetry.claude.resetsInString,
                        baseTint: Color(red: 0.62, green: 0.36, blue: 0.96),
                        trailingTint: Color(red: 0.80, green: 0.54, blue: 1.00)
                    )

                    // Weekly Limit -> Resets in Xd Yh
                    PrecisionProgressBar(
                        label: "Weekly",
                        remainingPercent: store.telemetry.claude.sevenDayRemainingPct,
                        resetText: store.telemetry.claude.weeklyResetsInString,
                        baseTint: Color(red: 0.38, green: 0.42, blue: 0.96),
                        trailingTint: Color(red: 0.56, green: 0.62, blue: 1.00)
                    )

                    // Extra credits line
                    if let credits = store.telemetry.claude.remainingDollars {
                        HStack(spacing: 4) {
                            Image(systemName: "dollarsign.circle")
                                .font(.system(size: 10, weight: .medium))
                            Text(String(format: "$%.2f credits remaining", credits))
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            Spacer()
                        }
                        .foregroundStyle(AssistantTheme.Colors.popoverTertiaryText(colorScheme))
                        .padding(.top, 1)
                    }
                }
            }

            // 2. Antigravity Card (Consistent ordering: 5-Hour above Weekly)
            LiquidGlassCard(isActive: store.telemetry.agy.process.isRunning) {
                VStack(spacing: 7.5) {
                    cardHeader(
                        title: "Antigravity",
                        isRunning: store.telemetry.agy.process.isRunning
                    )

                    // 5-Hour Limit Bar -> Resets in Xh Ym
                    PrecisionProgressBar(
                        label: "5-Hour",
                        remainingPercent: store.telemetry.agy.geminiFiveHourRemainingPct,
                        resetText: store.telemetry.agy.geminiFiveHourResetString,
                        baseTint: Color(red: 0.20, green: 0.54, blue: 0.98),
                        trailingTint: Color(red: 0.38, green: 0.74, blue: 1.00)
                    )

                    // Weekly Limit Bar -> Resets in Xd Yh
                    PrecisionProgressBar(
                        label: "Weekly",
                        remainingPercent: store.telemetry.agy.geminiWeeklyRemainingPct,
                        resetText: store.telemetry.agy.geminiWeeklyResetString,
                        baseTint: Color(red: 0.12, green: 0.70, blue: 0.92),
                        trailingTint: Color(red: 0.28, green: 0.86, blue: 0.98)
                    )
                }
            }

            // 3. Kiro CLI Card
            LiquidGlassCard(isActive: store.telemetry.kiro.process.isRunning) {
                VStack(spacing: 7.5) {
                    cardHeader(
                        title: "Kiro CLI",
                        isRunning: store.telemetry.kiro.process.isRunning
                    )

                    // Monthly Bar
                    PrecisionProgressBar(
                        label: "Monthly",
                        remainingPercent: store.telemetry.kiro.creditsRemainingPct,
                        resetText: store.telemetry.kiro.resetsOnString,
                        baseTint: Color(red: 0.96, green: 0.48, blue: 0.14),
                        trailingTint: Color(red: 1.00, green: 0.68, blue: 0.26)
                    )
                }
            }

            // Grouped Navigation Actions Card
            PopoverActionGroup(
                onViewUsage: onViewUsage,
                onOpenMacCleaner: onOpenMacCleaner
            )

            // Footer
            HStack {
                Text("Checked · \(Self.timeFormatter.string(from: store.telemetry.lastUpdated))")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(AssistantTheme.Colors.popoverTertiaryText(colorScheme))

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isHoveringQuit ? Color.primary : AssistantTheme.Colors.popoverTertiaryText(colorScheme))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule()
                        .fill(Color.primary.opacity(isHoveringQuit ? 0.08 : 0.0))
                )
                .buttonStyle(PlainButtonStyle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.15)) {
                        isHoveringQuit = hovering
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }
        .padding(12)
        .frame(width: 344)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var activeStatusPill: some View {
        let count = store.telemetry.activeRunningCount
        let isAnyActive = count > 0

        HStack(spacing: 4) {
            Circle()
                .fill(isAnyActive ? activeGreen : (colorScheme == .dark ? Color.white.opacity(0.38) : Color.black.opacity(0.30)))
                .frame(width: 5, height: 5)

            Text(isAnyActive ? "\(count) Active" : "Idle")
                .font(.system(size: 10, weight: isAnyActive ? .semibold : .medium))
                .foregroundStyle(isAnyActive ? activeGreen : AssistantTheme.Colors.popoverTertiaryText(colorScheme))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(isAnyActive ? activeGreen.opacity(colorScheme == .dark ? 0.16 : 0.12) : Color.primary.opacity(0.06))
        )
        .overlay(
            Capsule()
                .strokeBorder(isAnyActive ? activeGreen.opacity(colorScheme == .dark ? 0.30 : 0.24) : Color.primary.opacity(0.10), lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private func cardHeader(title: String, isRunning: Bool, badgeText: String? = nil) -> some View {
        HStack(spacing: 6) {
            StatusDot(isRunning: isRunning)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.primary)
                .layoutPriority(1)
            Spacer(minLength: 6)
            if let badgeText = badgeText {
                HStack(spacing: 3.5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(badgeText)
                        .font(.system(size: 9.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(StatusTone.warning.foreground(for: colorScheme))
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.12))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(Color.orange.opacity(0.30), lineWidth: 0.5)
                )
            }
        }
    }
}

private struct PopoverActionGroup: View {
    @Environment(\.colorScheme) private var colorScheme
    let onViewUsage: () -> Void
    let onOpenMacCleaner: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        VStack(spacing: 0) {
            PopoverActionRow(
                title: "View Usage",
                icon: "chart.bar.xaxis",
                helpText: "Open Usage & Value Analytics in Assistant",
                action: onViewUsage
            )

            Divider()
                .frame(height: 0.5)
                .overlay(AssistantTheme.Colors.hairline(colorScheme))
                .padding(.leading, 36)

            PopoverActionRow(
                title: "Mac Cleaner",
                icon: "internaldrive",
                helpText: "Open Mac Cleaner in Assistant",
                action: onOpenMacCleaner
            )
        }
        .background(shape.fill(AssistantTheme.Colors.popoverCardFill(colorScheme)))
        .clipShape(shape)
        .overlay(shape.strokeBorder(AssistantTheme.Colors.popoverCardBorder(colorScheme), lineWidth: 0.5))
    }
}

private struct PopoverActionRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering: Bool = false

    let title: String
    let icon: String
    let helpText: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.84))
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isHovering ? AssistantTheme.Colors.popoverSecondaryText(colorScheme) : AssistantTheme.Colors.popoverTertiaryText(colorScheme))
            }
            .padding(.horizontal, 12)
            .frame(height: 35)
            .frame(maxWidth: .infinity)
            .background(
                isHovering
                    ? (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                    : Color.clear
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .help(helpText)
    }
}
