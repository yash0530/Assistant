import SwiftUI

// MARK: - Sheet & Toast Models

public struct ConfirmTrashPayload: Identifiable, Equatable, Sendable {
    public var id: String { "\(scanType.rawValue)-\(scanId)-\(entries.count)" }
    public let scanType: ScanType
    public let scanId: String
    public let entries: [FileEntry]
    public let putBackAvailable: Bool
}

public struct ConfirmEmptyTrashPayload: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let trash: TrashInfo?
}

public struct AdminCommandPayload: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let count: Int
    public let bytesHuman: String
    public let command: String
}

public enum CleanerSheet: Identifiable, Equatable, Sendable {
    case confirmTrash(ConfirmTrashPayload)
    case confirmEmptyTrash(ConfirmEmptyTrashPayload)
    case adminCommand(AdminCommandPayload)

    public var id: String {
        switch self {
        case .confirmTrash(let payload): "trash-\(payload.id)"
        case .confirmEmptyTrash(let payload): "empty-\(payload.id.uuidString)"
        case .adminCommand(let payload): "admin-\(payload.id.uuidString)"
        }
    }
}

public struct CleanerToast: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let detail: String?
    public let tone: StatusTone

    public init(id: UUID = UUID(), title: String, detail: String? = nil, tone: StatusTone = .info) {
        self.id = id
        self.title = title
        self.detail = detail
        self.tone = tone
    }
}

// MARK: - Sheet Host

public struct CleanerSheetHostView: View {
    @ObservedObject private var store: MacCleanerStore
    private let sheet: CleanerSheet

    public init(store: MacCleanerStore, sheet: CleanerSheet) {
        self.store = store
        self.sheet = sheet
    }

    public var body: some View {
        switch sheet {
        case .confirmTrash(let payload):
            ConfirmTrashSheet(store: store, payload: payload)
        case .confirmEmptyTrash(let payload):
            ConfirmEmptyTrashSheet(store: store, payload: payload)
        case .adminCommand(let payload):
            AdminCommandSheet(store: store, payload: payload)
        }
    }
}

// MARK: - Confirm Move to Trash Sheet

public struct ConfirmTrashSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var store: MacCleanerStore
    private let payload: ConfirmTrashPayload

    public init(store: MacCleanerStore, payload: ConfirmTrashPayload) {
        self.store = store
        self.payload = payload
    }

    private var totalBytes: Int64 {
        payload.entries.reduce(0) { $0 + $1.size }
    }

    private var adminCount: Int {
        payload.entries.filter(\.needsAdmin).count
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.80))
                    .frame(width: 40, height: 40)
                    .background(
                        AssistantTheme.Colors.iconWellFill(colorScheme),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Move \(MacCleanerFormat.plural(payload.entries.count, "item")) to Trash?")
                        .font(.title3.weight(.semibold))

                    Text("Reclaims \(MacCleanerFormat.formatDecimalBytes(totalBytes)) from \(payload.scanType.title)")
                        .font(AssistantTheme.Typography.body)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text(
                payload.putBackAvailable
                    ? "Items are moved to Finder Trash and can be put back until you empty the Trash."
                    : "Items are moved to ~/.Trash and can be restored from there until you empty the Trash."
            )
            .font(AssistantTheme.Typography.caption)
            .foregroundStyle(.secondary)

            if adminCount > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .foregroundStyle(AssistantTheme.Colors.warning)
                    Text("\(MacCleanerFormat.plural(adminCount, "item")) require an admin password and will provide a Terminal command.")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard(
                    cornerRadius: AssistantTheme.Layout.innerRadius,
                    padding: 10,
                    tint: AssistantTheme.Colors.warning
                )
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(payload.entries.enumerated()), id: \.element.id) { idx, entry in
                        HStack(spacing: 10) {
                            Image(systemName: entry.isDir ? "folder.fill" : "doc")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(width: 16)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.name)
                                    .font(AssistantTheme.Typography.body.weight(.medium))
                                    .lineLimit(1)
                                Text(MacCleanerFormat.tildify(entry.path, home: store.homePath))
                                    .font(AssistantTheme.Typography.monoCaption)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer(minLength: 8)

                            if entry.needsAdmin {
                                StatusBadge("Admin", tone: .warning)
                            }

                            Text(entry.sizeHuman)
                                .font(AssistantTheme.Typography.monoValue)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)

                        if idx < payload.entries.count - 1 {
                            Divider().opacity(0.35)
                        }
                    }
                }
            }
            .frame(maxHeight: 240)
            .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 4)

            HStack {
                Spacer()
                Button("Cancel") {
                    store.activeSheet = nil
                }
                .buttonStyle(.bordered)
                .disabled(store.isMovingToTrash)

                Button {
                    store.executeMoveToTrash()
                } label: {
                    if store.isMovingToTrash {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Moving…")
                        }
                    } else {
                        Text("Move to Trash")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isMovingToTrash)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Confirm Empty Trash Sheet

public struct ConfirmEmptyTrashSheet: View {
    @ObservedObject private var store: MacCleanerStore
    private let payload: ConfirmEmptyTrashPayload

    public init(store: MacCleanerStore, payload: ConfirmEmptyTrashPayload) {
        self.store = store
        self.payload = payload
    }

    private var summaryText: String {
        if let sizeHuman = payload.trash?.sizeHuman, let items = payload.trash?.items {
            return "This will permanently erase \(MacCleanerFormat.plural(items, "item")) (\(sizeHuman)) in your Trash. This action cannot be undone."
        }
        if let sizeHuman = payload.trash?.sizeHuman {
            return "This will permanently erase \(sizeHuman) in your Trash. This action cannot be undone."
        }
        return "This will permanently erase all items currently in your Trash. This action cannot be undone."
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "trash.slash.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AssistantTheme.Colors.critical)
                    .frame(width: 40, height: 40)
                    .background(
                        AssistantTheme.Colors.critical.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Empty Trash?")
                        .font(.headline)
                    Text("Permanent deletion")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text(summaryText)
                .font(AssistantTheme.Typography.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel") {
                    store.activeSheet = nil
                }
                .buttonStyle(.bordered)
                .disabled(store.isEmptyingTrash)

                Button(role: .destructive) {
                    store.executeEmptyTrash()
                } label: {
                    if store.isEmptyingTrash {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Emptying…")
                        }
                    } else {
                        Text("Empty Trash")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(AssistantTheme.Colors.critical)
                .disabled(store.isEmptyingTrash)
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Admin Command Sheet

public struct AdminCommandSheet: View {
    @ObservedObject private var store: MacCleanerStore
    private let payload: AdminCommandPayload

    public init(store: MacCleanerStore, payload: AdminCommandPayload) {
        self.store = store
        self.payload = payload
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "terminal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AssistantTheme.Colors.warning)
                    .frame(width: 40, height: 40)
                    .background(
                        AssistantTheme.Colors.warning.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Admin Permission Needed")
                        .font(.headline)
                    Text("\(MacCleanerFormat.plural(payload.count, "item")) (\(payload.bytesHuman))")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text("These items are owned by root or another user. Copy and run this command in Terminal to move them to your Trash:")
                .font(AssistantTheme.Typography.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(payload.command)
                    .font(AssistantTheme.Typography.monoCaption)
                    .textSelection(.enabled)
                    .padding(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard(cornerRadius: AssistantTheme.Layout.innerRadius, padding: 10)

            HStack {
                Spacer()
                Button("Done") {
                    store.activeSheet = nil
                }
                .buttonStyle(.bordered)

                Button {
                    store.copyToClipboard(payload.command)
                } label: {
                    Label("Copy Command", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Toast Stack

public struct CleanerToastStack: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var store: MacCleanerStore

    public init(store: MacCleanerStore) {
        self.store = store
    }

    public var body: some View {
        if !store.toasts.isEmpty {
            AssistantGlassContainer(spacing: 8) {
                VStack(alignment: .trailing, spacing: 8) {
                    ForEach(store.toasts) { toast in
                        toastRow(toast)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
            }
            .padding(.top, 16)
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .allowsHitTesting(true)
        }
    }

    private func toastRow(_ toast: CleanerToast) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName(for: toast.tone))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(toast.tone.foreground(for: colorScheme))
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title)
                    .font(AssistantTheme.Typography.body.weight(.semibold))
                    .foregroundStyle(.primary)
                if let detail = toast.detail, !detail.isEmpty {
                    Text(detail)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 6)

            Button {
                store.dismissToast(toast.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .padding(4)
            }
            .buttonStyle(.plain)
        }
        .frame(width: 320, alignment: .leading)
        .floatingGlassSurface(cornerRadius: 14, padding: 12)
    }

    private func iconName(for tone: StatusTone) -> String {
        switch tone {
        case .positive: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        case .info, .neutral: "info.circle.fill"
        }
    }
}
