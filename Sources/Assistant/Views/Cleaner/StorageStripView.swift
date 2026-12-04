import SwiftUI

public struct StorageStripView: View {
    @Environment(\.colorScheme) private var colorScheme

    private let disk: DiskInfo?
    private let reclaimableBytes: Int64
    private let trashBytes: Int64?
    private let hostSubtitle: String?
    private let compact: Bool

    public init(
        disk: DiskInfo?,
        reclaimableBytes: Int64 = 0,
        trashBytes: Int64? = nil,
        hostSubtitle: String? = nil,
        compact: Bool = false
    ) {
        self.disk = disk
        self.reclaimableBytes = reclaimableBytes
        self.trashBytes = trashBytes
        self.hostSubtitle = hostSubtitle
        self.compact = compact
    }

    private struct Segment: Identifiable {
        let id: String
        let bytes: Int64
        let color: Color
    }

    private var clampedReclaimable: Int64 {
        guard let disk else { return 0 }
        return min(max(0, reclaimableBytes), disk.used)
    }

    private var clampedTrash: Int64 {
        guard let disk else { return 0 }
        let remainingUsed = max(0, disk.used - clampedReclaimable)
        return min(max(0, trashBytes ?? 0), remainingUsed)
    }

    private var keptUsedBytes: Int64 {
        guard let disk else { return 0 }
        return max(0, disk.used - clampedReclaimable - clampedTrash)
    }

    private var purgeableBytes: Int64 {
        guard let disk, disk.purgeable >= 1_000_000_000 else { return 0 }
        return min(disk.purgeable, disk.free)
    }

    private var segments: [Segment] {
        guard let disk, disk.total > 0 else { return [] }

        var list: [Segment] = []
        if keptUsedBytes > 0 {
            list.append(
                Segment(
                    id: "used",
                    bytes: keptUsedBytes,
                    color: AssistantTheme.Colors.storageUsed(colorScheme)
                )
            )
        }
        if clampedReclaimable > 0 {
            list.append(
                Segment(
                    id: "reclaimable",
                    bytes: clampedReclaimable,
                    color: AssistantTheme.Colors.storageReclaimable
                )
            )
        }
        if clampedTrash > 0 {
            list.append(
                Segment(
                    id: "trash",
                    bytes: clampedTrash,
                    color: AssistantTheme.Colors.storageTrash
                )
            )
        }
        if purgeableBytes > 0 {
            list.append(
                Segment(
                    id: "purgeable",
                    bytes: purgeableBytes,
                    color: AssistantTheme.Colors.storagePurgeable(colorScheme)
                )
            )
        }
        return list
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            GeometryReader { geo in
                let total = max(1, disk?.total ?? 1)
                let gapTotal = CGFloat(max(0, segments.count - 1)) * 2
                let usableWidth = max(0, geo.size.width - gapTotal)

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AssistantTheme.Colors.storageTrack(colorScheme))

                    HStack(spacing: 2) {
                        ForEach(segments) { segment in
                            let fraction = CGFloat(segment.bytes) / CGFloat(total)
                            let width = max(4, usableWidth * fraction)
                            Rectangle()
                                .fill(segment.color)
                                .frame(width: width)
                        }
                    }
                    .animation(.spring(response: 0.45, dampingFraction: 0.86), value: reclaimableBytes)
                    .animation(.spring(response: 0.45, dampingFraction: 0.86), value: trashBytes ?? 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.86), value: disk?.used ?? 0)
                }
                .frame(width: geo.size.width, alignment: .leading)
                .clipShape(Capsule(style: .continuous))
            }
            .frame(height: compact ? 6 : 10)

            if let disk {
                HStack(spacing: compact ? 12 : 16) {
                    legendItem(
                        color: AssistantTheme.Colors.storageUsed(colorScheme),
                        label: "Used",
                        value: MacCleanerFormat.formatDecimalBytes(keptUsedBytes)
                    )

                    if clampedReclaimable > 0 {
                        legendItem(
                            color: AssistantTheme.Colors.storageReclaimable,
                            label: "Reclaimable",
                            value: MacCleanerFormat.formatDecimalBytes(clampedReclaimable)
                        )
                    }

                    if let trashBytes, trashBytes > 0 {
                        legendItem(
                            color: AssistantTheme.Colors.storageTrash,
                            label: "Trash",
                            value: MacCleanerFormat.formatDecimalBytes(trashBytes)
                        )
                    }

                    if disk.purgeable >= 1_000_000_000 {
                        legendItem(
                            color: AssistantTheme.Colors.storagePurgeable(colorScheme),
                            label: "Purgeable",
                            value: disk.purgeableHuman
                        )
                    }

                    if compact {
                        legendItem(
                            color: AssistantTheme.Colors.storageTrack(colorScheme),
                            label: "Available",
                            value: disk.freeHuman,
                            bordered: true
                        )
                    }

                    Spacer(minLength: 8)

                    if let hostSubtitle, !hostSubtitle.isEmpty {
                        Text(hostSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private func legendItem(color: Color, label: String, value: String, bordered: Bool = false) -> some View {
        let swatch = RoundedRectangle(cornerRadius: 2, style: .continuous)
        return HStack(spacing: 5) {
            swatch
                .fill(color)
                .frame(width: 7, height: 7)
                .overlay {
                    if bordered {
                        swatch.strokeBorder(AssistantTheme.Colors.cardBorder(colorScheme), lineWidth: 0.5)
                    }
                }
            Text(label)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.primary)
        }
    }
}
