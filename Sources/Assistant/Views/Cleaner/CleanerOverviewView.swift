import SwiftUI

public struct CleanerOverviewView: View {
    @ObservedObject private var store: MacCleanerStore
    private let onSelectScan: (ScanType) -> Void

    public init(store: MacCleanerStore, onSelectScan: @escaping (ScanType) -> Void) {
        self.store = store
        self.onSelectScan = onSelectScan
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
                if !store.isConnected {
                    connectionBanner
                }

                heroStorageCard
                actionableScansSection
                spaceExplorerSection
            }
            .padding(AssistantTheme.Layout.pagePadding)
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
            .glassCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 12)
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
                .assistantGlassButton(prominent: true)
            }
            .glassCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 14, tint: AssistantTheme.Colors.warning)
        }
    }

    // MARK: - Hero Disk Space Glass Card

    private var heroStorageCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("AVAILABLE DISK SPACE")
                        .font(AssistantTheme.Typography.sectionHeader)
                        .foregroundStyle(.secondary)
                        .tracking(0.6)

                    if let disk = store.disk {
                        let parts = MacCleanerFormat.splitDecimalBytes(disk.free)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(parts.value)
                                .font(AssistantTheme.Typography.heroMetric)
                                .contentTransition(.numericText(value: Double(disk.free)))
                            Text("\(parts.unit) free")
                                .font(AssistantTheme.Typography.pageTitle)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 8) {
                            Text("\(disk.usedHuman) used of \(disk.totalHuman) (\(Int(disk.usePercent.rounded()))%)")
                                .font(AssistantTheme.Typography.body)
                                .foregroundStyle(.secondary)

                            if disk.purgeable >= 1_000_000_000 {
                                Text("• includes \(disk.purgeableHuman) Finder purgeable")
                                    .font(AssistantTheme.Typography.caption)
                                    .foregroundStyle(AssistantTheme.Colors.info)
                            }
                        }
                    } else {
                        Text("—")
                            .font(AssistantTheme.Typography.heroMetric)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 16)

                VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 10) {
                        if store.totalReclaimableBytes > 0 {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("RECLAIMABLE")
                                    .font(AssistantTheme.Typography.caption)
                                    .foregroundStyle(.secondary)
                                Text(MacCleanerFormat.formatDecimalBytes(store.totalReclaimableBytes))
                                    .font(AssistantTheme.Typography.tileMetric)
                                    .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                                    .contentTransition(.numericText(value: Double(store.totalReclaimableBytes)))
                            }
                            .padding(.trailing, 6)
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
                        .assistantGlassButton(prominent: true)
                        .disabled(store.anyScanRunning)
                    }

                    if let trash = store.trash, trash.accessible {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            if let sizeHuman = trash.sizeHuman, let items = trash.items {
                                Text("Trash: \(sizeHuman) (\(MacCleanerFormat.plural(items, "item")))")
                                    .font(AssistantTheme.Typography.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Trash")
                                    .font(AssistantTheme.Typography.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if (trash.size ?? 0) > 0 || (trash.items ?? 0) > 0 {
                                Button("Empty Trash") {
                                    store.requestEmptyTrash()
                                }
                                .buttonStyle(.plain)
                                .font(AssistantTheme.Typography.caption.weight(.semibold))
                                .foregroundStyle(AssistantTheme.Colors.critical)
                                .glassPill(tint: AssistantTheme.Colors.critical, interactive: true, horizontalPadding: 8, verticalPadding: 3)
                            }
                        }
                    }
                }
            }

            StorageStripView(
                disk: store.disk,
                reclaimableBytes: store.totalReclaimableBytes,
                trashBytes: store.trash?.size,
                compact: false
            )

            if let sys = store.system {
                HStack(spacing: 8) {
                    Text("\(sys.hostname) • macOS \(sys.macosVersion) • \(sys.machine)")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button {
                        store.refreshDiskAndTrash()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .glassCard(tint: AssistantTheme.Colors.macCleanerAccent)
    }

    // MARK: - 6 Actionable Scan Rows

    private var actionableScansSection: some View {
        let maxBytes = max(1, store.maxActionableScanBytes)

        return VStack(alignment: .leading, spacing: 10) {
            GlassSectionHeader(
                "Cleanup Categories",
                subtitle: "Select any category to review findings or trigger a targeted scan",
                systemImage: "internaldrive"
            )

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
                        Divider().opacity(0.35)
                    }
                }
            }
            .glassCard(padding: 8)
        }
    }

    // MARK: - Space Explorer Quick Entry

    private var spaceExplorerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlassSectionHeader(
                "Folder Breakdown",
                subtitle: "Interactive directory size explorer for your home folder",
                systemImage: "map"
            )

            Button {
                onSelectScan(.homeBreakdown)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: ScanType.homeBreakdown.symbolName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                        .frame(width: 32, height: 32)
                        .background(
                            AssistantTheme.Colors.macCleanerAccent.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(ScanType.homeBreakdown.title)
                            .font(AssistantTheme.Typography.cardTitle)
                            .foregroundStyle(.primary)
                        Text(ScanType.homeBreakdown.summary)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let listing = store.spaceListing {
                        Text("\(MacCleanerFormat.tildify(listing.path, home: store.homePath)) • \(listing.totalHuman)")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .glassCard(padding: 12, interactive: true)
        }
    }
}

private struct ActionableScanRow: View {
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                .frame(width: 32, height: 32)
                .background(
                    AssistantTheme.Colors.macCleanerAccent.opacity(0.14),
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

            statusCluster

            if isRunning {
                Button(action: onCancel) {
                    Text("Cancel")
                        .font(AssistantTheme.Typography.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .glassPill(interactive: true, horizontalPadding: 10, verticalPadding: 4)
            } else if isHovered || summary == nil {
                Button(action: onScan) {
                    Text(summary == nil ? "Scan" : "Rescan")
                        .font(AssistantTheme.Typography.caption.weight(.semibold))
                        .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                }
                .buttonStyle(.plain)
                .glassPill(
                    tint: AssistantTheme.Colors.macCleanerAccent,
                    interactive: true,
                    horizontalPadding: 10,
                    verticalPadding: 4
                )
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .fill(isHovered ? AssistantTheme.Colors.subtleFill : Color.clear)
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
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    if summary.itemsExamined > 0 {
                        Text("\(summary.itemsExamined.formatted()) items")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }
                }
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
                        .font(AssistantTheme.Typography.compactMetric)
                        .foregroundStyle(summary.totalSize > 0 ? .primary : .secondary)
                        .frame(width: 72, alignment: .trailing)
                }
            }
        } else {
            Text("Not scanned")
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private func proportionalMiniBar(bytes: Int64) -> some View {
        let ratio = bytes > 0 ? CGFloat(Double(bytes) / Double(maxBytes)) : 0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AssistantTheme.Colors.subtleFill)
                Capsule()
                    .fill(AssistantTheme.Colors.macCleanerAccent)
                    .frame(width: bytes > 0 ? max(4, geo.size.width * ratio) : 0)
            }
        }
        .frame(width: 70, height: 5)
    }
}
