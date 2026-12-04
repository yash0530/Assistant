import SwiftUI

/// Live agent quota limits (Claude Code, Antigravity, Kiro CLI) displayed inside Usage & ROI.
public struct LiveQuotasStripView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var store: TelemetryStore

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    public init(store: TelemetryStore) {
        self.store = store
    }

    private let columns = [
        GridItem(.adaptive(minimum: 270), spacing: AssistantTheme.Layout.gridSpacing, alignment: .top)
    ]

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow

            LazyVGrid(columns: columns, spacing: AssistantTheme.Layout.gridSpacing) {
                claudeCard
                antigravityCard
                kiroCard
            }
        }
    }

    private var headerRow: some View {
        let activeCount = store.telemetry.activeRunningCount
        let updatedText = Self.timeFormatter.string(from: store.telemetry.lastUpdated)

        return HStack(spacing: 8) {
            Text("Usage Limits")
                .font(AssistantTheme.Typography.sectionHeader)
                .foregroundStyle(.secondary)

            StatusBadge(
                activeCount > 0 ? "\(activeCount) Active" : "Idle",
                tone: activeCount > 0 ? .positive : .neutral
            )

            Spacer()

            Text("Updated · \(updatedText)")
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.secondary)

            Button {
                store.refresh(force: true)
            } label: {
                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(store.isRefreshing)
            .help("Refresh live usage limits")
        }
    }

    private var claudeCard: some View {
        let claude = store.telemetry.claude
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                StatusDot(isRunning: claude.process.isRunning)
                Text("Claude Code")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 6)
                if let badge = claude.staleLabel {
                    StatusBadge(badge, tone: .warning, systemImage: "exclamationmark.triangle.fill")
                }
            }

            PrecisionProgressBar(
                label: "Session",
                remainingPercent: claude.fiveHourRemainingPct,
                resetText: claude.resetsInString,
                baseTint: Color(red: 0.55, green: 0.36, blue: 0.96),
                trailingTint: Color(red: 0.72, green: 0.52, blue: 1.00)
            )

            PrecisionProgressBar(
                label: "Weekly",
                remainingPercent: claude.sevenDayRemainingPct,
                resetText: claude.weeklyResetsInString,
                baseTint: Color(red: 0.37, green: 0.42, blue: 0.84),
                trailingTint: Color(red: 0.54, green: 0.60, blue: 0.98)
            )

            if let credits = claude.remainingDollars {
                HStack(spacing: 4) {
                    Image(systemName: "dollarsign.circle")
                        .font(.system(size: 10, weight: .medium))
                    Text(String(format: "$%.2f credits remaining", credits))
                        .font(AssistantTheme.Typography.monoCaption)
                    Spacer()
                }
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 14)
    }

    private var antigravityCard: some View {
        let agy = store.telemetry.agy
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                StatusDot(isRunning: agy.process.isRunning)
                Text("Antigravity")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 6)
                if !agy.planTier.isEmpty {
                    Text(agy.planTier)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            PrecisionProgressBar(
                label: "5-Hour",
                remainingPercent: agy.geminiFiveHourRemainingPct,
                resetText: agy.geminiFiveHourResetString,
                baseTint: Color(red: 0.23, green: 0.51, blue: 0.96),
                trailingTint: Color(red: 0.38, green: 0.72, blue: 1.00)
            )

            PrecisionProgressBar(
                label: "Weekly",
                remainingPercent: agy.geminiWeeklyRemainingPct,
                resetText: agy.geminiWeeklyResetString,
                baseTint: Color(red: 0.12, green: 0.68, blue: 0.88),
                trailingTint: Color(red: 0.28, green: 0.84, blue: 0.96)
            )
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 14)
    }

    private var kiroCard: some View {
        let kiro = store.telemetry.kiro
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                StatusDot(isRunning: kiro.process.isRunning)
                Text("Kiro CLI")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 6)
                if !kiro.planTier.isEmpty {
                    Text(kiro.planTier)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            PrecisionProgressBar(
                label: "Monthly",
                remainingPercent: kiro.creditsRemainingPct,
                resetText: kiro.resetsOnString,
                baseTint: Color(red: 0.96, green: 0.52, blue: 0.14),
                trailingTint: Color(red: 1.00, green: 0.70, blue: 0.28)
            )

            HStack(spacing: 4) {
                Text(String(format: "%.1f / %.0f credits used", kiro.creditsUsed, kiro.creditsTotal))
                    .font(AssistantTheme.Typography.monoCaption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 14)
    }
}
