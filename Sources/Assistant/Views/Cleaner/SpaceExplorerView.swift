import SwiftUI

public struct SpaceExplorerView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var store: MacCleanerStore

    public init(store: MacCleanerStore) {
        self.store = store
    }

    private var activePath: String {
        store.spaceListing?.path ?? (store.currentSpacePath.isEmpty ? store.homePath : store.currentSpacePath)
    }

    private var breadcrumbs: [(name: String, path: String)] {
        store.spaceBreadcrumbs(for: activePath)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
                headerSection
                breadcrumbBar

                if store.isLoadingSpace {
                    loadingCard
                } else if let error = store.spaceError {
                    errorCard(error)
                } else if let listing = store.spaceListing {
                    listingSection(listing)
                } else {
                    emptyInitialCard
                }
            }
            .frame(maxWidth: AssistantTheme.Layout.maxContentWidth, alignment: .leading)
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .assistantScrollChrome()
        .task {
            store.connectIfNeeded()
            if store.spaceListing == nil && !store.isLoadingSpace {
                store.navigateSpace(to: store.currentSpacePath.isEmpty ? store.homePath : store.currentSpacePath)
            }
        }
    }

    // MARK: - Header & Breadcrumbs

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: ScanType.homeBreakdown.symbolName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.80))
                .frame(width: 36, height: 36)
                .background(
                    AssistantTheme.Colors.iconWellFill(colorScheme),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(ScanType.homeBreakdown.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(ScanType.homeBreakdown.summary)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)
        }
    }

    private var breadcrumbBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(breadcrumbs.enumerated()), id: \.element.path) { index, crumb in
                    let isLast = index == breadcrumbs.count - 1
                    Button {
                        if !isLast {
                            store.navigateSpace(to: crumb.path)
                        }
                    } label: {
                        Text(crumb.name)
                            .font(AssistantTheme.Typography.body.weight(isLast ? .semibold : .medium))
                            .foregroundStyle(isLast ? .primary : .secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background {
                                if isLast {
                                    Capsule(style: .continuous)
                                        .fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                                }
                            }
                    }
                    .buttonStyle(.plain)

                    if !isLast {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 10)
    }

    // MARK: - States

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text("Measuring folder sizes…")
                    .font(AssistantTheme.Typography.cardTitle)
                Text(MacCleanerFormat.tildify(activePath, home: store.homePath))
                    .font(AssistantTheme.Typography.monoCaption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .surfaceCard()
    }

    private func errorCard(_ message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(AssistantTheme.Colors.critical)
            VStack(alignment: .leading, spacing: 2) {
                Text("Couldn’t inspect folder")
                    .font(AssistantTheme.Typography.cardTitle)
                Text(message)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Retry") {
                store.navigateSpace(to: activePath)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
        }
        .surfaceCard(tint: AssistantTheme.Colors.critical)
    }

    private var emptyInitialCard: some View {
        HStack(spacing: 12) {
            Text("Inspect your home directory to see which folders take the most space.")
                .font(AssistantTheme.Typography.body)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Inspect Home") {
                store.navigateSpace(to: store.homePath)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
        }
        .surfaceCard()
    }

    // MARK: - Listing

    private func listingSection(_ listing: SpaceListing) -> some View {
        let maxChildSize = listing.children.map(\.size).max() ?? 1

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(MacCleanerFormat.tildify(listing.path, home: store.homePath))
                        .font(AssistantTheme.Typography.monoValue)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(listing.totalHuman)
                            .font(AssistantTheme.Typography.tileMetric)
                        Text("across \(MacCleanerFormat.plural(listing.children.count, "item"))")
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if listing.truncated {
                    StatusBadge("Top 300 shown", tone: .info)
                }

                Button {
                    store.reveal(path: listing.path)
                } label: {
                    Label("Reveal in Finder", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 14)

            if listing.children.isEmpty {
                Text("This folder is empty.")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surfaceCard()
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(Array(listing.children.enumerated()), id: \.element.id) { index, child in
                        SpaceChildRow(
                            child: child,
                            folderTotal: max(1, listing.total),
                            maxChildSize: max(1, maxChildSize),
                            onOpen: {
                                if child.isDir {
                                    store.navigateSpace(to: child.path)
                                }
                            },
                            onReveal: {
                                store.reveal(path: child.path)
                            }
                        )

                        if index < listing.children.count - 1 {
                            Divider()
                                .opacity(0.35)
                                .padding(.leading, 44)
                        }
                    }
                }
                .surfaceCard(cornerRadius: AssistantTheme.Layout.cardRadius, padding: 6)
            }

            Text(ScanType.homeBreakdown.guidance)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct SpaceChildRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let child: SpaceChild
    let folderTotal: Int64
    let maxChildSize: Int64
    let onOpen: () -> Void
    let onReveal: () -> Void

    @State private var isHovered = false

    private var sharePercent: String {
        let pct = Double(child.size) / Double(folderTotal) * 100
        if pct >= 1 {
            return String(format: "%.0f%%", pct)
        } else if pct > 0 {
            return "<1%"
        }
        return "0%"
    }

    private var barRatio: CGFloat {
        CGFloat(Double(child.size) / Double(maxChildSize))
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: child.isDir ? "folder.fill" : "doc.fill")
                .font(.system(size: 13.5))
                .foregroundStyle(child.isDir ? Color.primary.opacity(0.80) : .secondary)
                .frame(width: 22)

            Text(child.name)
                .font(AssistantTheme.Typography.body.weight(child.isDir ? .medium : .regular))
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 12)

            if isHovered {
                Button(action: onReveal) {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AssistantTheme.Colors.storageTrack(colorScheme))
                    Capsule()
                        .fill(
                            child.isDir
                                ? Color.accentColor.opacity(0.85)
                                : Color.secondary.opacity(0.55)
                        )
                        .frame(width: max(child.size > 0 ? 4 : 0, geo.size.width * barRatio))
                }
            }
            .frame(width: 96, height: 5)

            Text(sharePercent)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.tertiary)
                .frame(width: 36, alignment: .trailing)

            Text(child.sizeHuman)
                .font(AssistantTheme.Typography.monoValue)
                .foregroundStyle(.primary)
                .frame(width: 74, alignment: .trailing)

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
                .opacity(child.isDir ? 1 : 0)
                .frame(width: 12)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .fill(isHovered ? AssistantTheme.Colors.rowHoverFill(colorScheme) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            if child.isDir {
                onOpen()
            }
        }
    }
}
