import SwiftUI

public struct CleanerOverviewView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var store: MacCleanerStore
    private let onSelectScan: (ScanType) -> Void

    public init(store: MacCleanerStore, onSelectScan: @escaping (ScanType) -> Void) {
        self.store = store
        self.onSelectScan = onSelectScan
    }

    private var hostSummary: String? {
        guard let sys = store.system else { return nil }
        return "\(sys.hostname) · macOS \(sys.macosVersion) · \(sys.machine)"
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
                if !store.isConnected {
                    connectionBanner
                }

                heroStorageCard
                actionableScansSection
            }
            .frame(maxWidth: AssistantTheme.Layout.maxContentWidth, alignment: .leading)
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .assistantScrollChrome()
        .task {
            store.connectIfNeeded()
        }
    }

    // MARK: - Connection Banner

    @ViewBuilder
    private var connectionBanner: some View {
        if store.isConnecting {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Starting Mac Cleaner service…")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 12)
        } else if let error = store.connectionError {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(AssistantTheme.Colors.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac Cleaner backend unavailable")
                        .font(AssistantTheme.Typography.cardTitle)
                    Text(error)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Retry") {
                    store.connectIfNeeded(force: true)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            }
            .surfaceCard(
                cornerRadius: AssistantTheme.Layout.tileRadius,
                padding: 14,
                tint: AssistantTheme.Colors.warning
            )
        }
    }

    // MARK: - Hero Disk Space Card

    private var heroStorageCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("AVAILABLE STORAGE")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .tracking(0.6)

                    if let disk = store.disk {
                        let parts = MacCleanerFormat.splitDecimalBytes(disk.free)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(parts.value)
                                .font(AssistantTheme.Typography.heroMetric)
                                .foregroundStyle(.primary)
                                .contentTransition(.numericText(value: Double(disk.free)))
                            Text("\(parts.unit) free")
                                .font(AssistantTheme.Typography.heroUnit)
                                .foregroundStyle(.secondary)
                        }

                        Text("\(disk.usedHuman) used of \(disk.totalHuman) (\(Int(disk.usePercent.rounded()))%)")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—")
                            .font(AssistantTheme.Typography.heroMetric)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 16)

                HStack(alignment: .center, spacing: 14) {
                    if store.totalReclaimableBytes > 0 {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("RECLAIMABLE")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .tracking(0.6)
                            Text(MacCleanerFormat.formatDecimalBytes(store.totalReclaimableBytes))
                                .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                                .contentTransition(.numericText(value: Double(store.totalReclaimableBytes)))
                        }
                    }

                    Button {
                        store.runAllActionableScans()
                    } label: {
                        if store.anyScanRunning {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Scanning…")
                            }
                        } else {
                            Label("Scan Everything", systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .disabled(store.anyScanRunning)
                }
            }

            StorageStripView(
                disk: store.disk,
                reclaimableBytes: store.totalReclaimableBytes,
                trashBytes: store.trash?.size,
                hostSubtitle: hostSummary,
                compact: false
            )
        }
        .surfaceCard(cornerRadius: AssistantTheme.Layout.heroCardRadius, padding: 20)
    }

    // MARK: - 6 Actionable Scan Rows

    private var actionableScansSection: some View {
        let maxBytes = max(1, store.maxActionableScanBytes)

        return VStack(alignment: .leading, spacing: 10) {
            Text("Cleanup Categories")
                .font(AssistantTheme.Typography.sectionHeader)
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                ForEach(Array(ScanType.actionableCases.enumerated()), id: \.element.id) { index, scanType in
                    ActionableScanRow(
                        scanType: scanType,
                        summary: store.summary(for: scanType),
                        maxBytes: maxBytes,
                        onOpen: { onSelectScan(scanType) },
                        onScan: { store.runScan(scanType) },
                        onCancel: { store.cancelScan(scanType) }
                    )

                    if index < ScanType.actionableCases.count - 1 {
                        Divider()
                            .opacity(0.35)
                            .padding(.leading, 52)
                    }
                }
            }
            .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 6)
        }
    }
}

private struct ActionableScanRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let scanType: ScanType
    let summary: ScanSummary?
    let maxBytes: Int64
    let onOpen: () -> Void
    let onScan: () -> Void
    let onCancel: () -> Void

    @State private var isHovered = false

    private var isRunning: Bool {
        summary?.status == .running
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: scanType.symbolName)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.80))
                .frame(width: 30, height: 30)
                .background(
                    AssistantTheme.Colors.iconWellFill(colorScheme),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(scanType.title)
                    .font(AssistantTheme.Typography.cardTitle)
                    .foregroundStyle(.primary)
                Text(isRunning ? (summary?.progress ?? "Scanning…") : scanType.summary)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            if isRunning {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    if let examined = summary?.itemsExamined, examined > 0 {
                        Text("\(examined.formatted()) items")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }
                    quietPillButton("Cancel", action: onCancel)
                }
            } else {
                statusCluster

                if isHovered {
                    quietPillButton(summary == nil ? "Scan" : "Rescan", action: onScan)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? AssistantTheme.Colors.rowHoverFill(colorScheme) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(perform: onOpen)
    }

    @ViewBuilder
    private var statusCluster: some View {
        if let summary {
            switch summary.status {
            case .running:
                EmptyView()
            case .failed:
                StatusBadge("Failed", tone: .critical)
            case .cancelled:
                StatusBadge("Cancelled", tone: .neutral)
            case .completed:
                HStack(spacing: 12) {
                    Text(summary.fileCount == 0 ? "Clean" : MacCleanerFormat.plural(summary.fileCount, "item"))
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)

                    proportionalMiniBar(bytes: summary.totalSize)

                    Text(summary.totalSizeHuman)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(summary.totalSize > 0 ? .primary : .secondary)
                        .frame(width: 72, alignment: .trailing)
                }
            }
        } else {
            Text("Not scanned")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
    }

    private func quietPillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(AssistantTheme.Colors.cardBorder(colorScheme), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }

    private func proportionalMiniBar(bytes: Int64) -> some View {
        let ratio = bytes > 0 ? CGFloat(Double(bytes) / Double(maxBytes)) : 0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AssistantTheme.Colors.storageTrack(colorScheme))
                Capsule()
                    .fill(Color.accentColor.opacity(0.85))
                    .frame(width: bytes > 0 ? max(4, geo.size.width * ratio) : 0)
            }
        }
        .frame(width: 64, height: 4)
    }
}
