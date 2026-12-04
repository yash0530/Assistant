import SwiftUI

public struct StorageStripView: View {
    @Environment(\.colorScheme) private var colorScheme

    private let disk: DiskInfo?
    private let reclaimableBytes: Int64
    private let trashBytes: Int64?
    private let compact: Bool

    public init(
        disk: DiskInfo?,
        reclaimableBytes: Int64 = 0,
        trashBytes: Int64? = nil,
        compact: Bool = false
    ) {
        self.disk = disk
        self.reclaimableBytes = reclaimableBytes
        self.trashBytes = trashBytes
        self.compact = compact
    }

    private struct Segment: Identifiable {
        let id: String
        let label: String
        let bytes: Int64
        let color: Color
    }

    private var segments: [Segment] {
        guard let disk, disk.total > 0 else { return [] }

        let clampedReclaimable = min(max(0, reclaimableBytes), disk.used)
        let keptUsed = max(0, disk.used - clampedReclaimable)
        let showPurgeable = disk.purgeable >= 1_000_000_000
        let purgeable = showPurgeable ? min(disk.purgeable, disk.free) : 0
        let immediateFree = max(0, disk.free - purgeable)

        var list: [Segment] = [
            Segment(
                id: "used",
                label: "Used",
                bytes: keptUsed,
                color: colorScheme == .dark
                    ? Color.white.opacity(0.32)
                    : Color.black.opacity(0.28)
            )
        ]
        if clampedReclaimable > 0 {
            list.append(
                Segment(
                    id: "reclaimable",
                    label: "Reclaimable",
                    bytes: clampedReclaimable,
                    color: AssistantTheme.Colors.macCleanerAccent
                )
            )
        }
        if purgeable > 0 {
            list.append(
                Segment(
                    id: "purgeable",
                    label: "Purgeable",
                    bytes: purgeable,
                    color: AssistantTheme.Colors.info.opacity(0.55)
                )
            )
        }
        if immediateFree > 0 {
            list.append(
                Segment(
                    id: "free",
                    label: "Available",
                    bytes: immediateFree,
                    color: Color.clear
                )
            )
        }
        return list
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            GeometryReader { geo in
                let total = max(1, disk?.total ?? 1)
                let visibleSegments = segments.filter { $0.bytes > 0 }

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AssistantTheme.Colors.subtleFill)

                    HStack(spacing: 1.5) {
                        ForEach(visibleSegments) { segment in
                            let fraction = CGFloat(segment.bytes) / CGFloat(total)
                            let width = max(segment.color == .clear ? 0 : 4, geo.size.width * fraction)
                            Rectangle()
                                .fill(segment.color)
                                .frame(width: width)
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                    .animation(.spring(response: 0.45, dampingFraction: 0.86), value: reclaimableBytes)
                    .animation(.spring(response: 0.45, dampingFraction: 0.86), value: disk?.used ?? 0)
                }
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.5)
                )
            }
            .frame(height: compact ? 7 : 11)

            if !compact, let disk {
                HStack(spacing: 16) {
                    legendItem(
                        color: colorScheme == .dark ? Color.white.opacity(0.32) : Color.black.opacity(0.28),
                        label: "Used",
                        value: MacCleanerFormat.formatDecimalBytes(max(0, disk.used - min(max(0, reclaimableBytes), disk.used)))
                    )

                    if reclaimableBytes > 0 {
                        legendItem(
                            color: AssistantTheme.Colors.macCleanerAccent,
                            label: "Reclaimable",
                            value: MacCleanerFormat.formatDecimalBytes(min(reclaimableBytes, disk.used))
                        )
                    }

                    if disk.purgeable >= 1_000_000_000 {
                        legendItem(
                            color: AssistantTheme.Colors.info.opacity(0.55),
                            label: "Purgeable",
                            value: disk.purgeableHuman
                        )
                    }

                    if let trashBytes, trashBytes > 0 {
                        legendItem(
                            color: AssistantTheme.Colors.warning.opacity(0.8),
                            label: "Trash",
                            value: MacCleanerFormat.formatDecimalBytes(trashBytes)
                        )
                    }

                    Spacer(minLength: 8)

                    Text("\(disk.freeHuman) free of \(disk.totalHuman)")
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func legendItem(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.primary)
        }
    }
}
