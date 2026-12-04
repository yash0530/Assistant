import SwiftUI

private enum SafetyFilter: String, CaseIterable, Identifiable {
    case all
    case safe
    case review
    case locked

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .safe: "Safe"
        case .review: "Review"
        case .locked: "Locked"
        }
    }

    var tint: Color? {
        switch self {
        case .all: nil
        case .safe: AssistantTheme.Colors.positive
        case .review: AssistantTheme.Colors.warning
        case .locked: .secondary
        }
    }

    func matches(_ entry: FileEntry) -> Bool {
        switch self {
        case .all: true
        case .safe: entry.safety == .safe
        case .review: entry.safety == .review
        case .locked: entry.safety == .locked
        }
    }
}

private enum ScanSortOrder: String, CaseIterable, Identifiable {
    case largest
    case oldest
    case name

    var id: String { rawValue }

    var label: String {
        switch self {
        case .largest: "Largest"
        case .oldest: "Oldest"
        case .name: "Name"
        }
    }
}

public struct CleanerScanView: View {
    private static let rowCap = 150

    @ObservedObject private var store: MacCleanerStore
    private let scanType: ScanType

    @State private var safetyFilter: SafetyFilter = .all
    @State private var searchText: String = ""
    @State private var sortOrder: ScanSortOrder = .largest
    @State private var collapsedGroups: Set<String> = []
    @State private var expandedGroupLimits: [String: Int] = [:]

    public init(store: MacCleanerStore, scanType: ScanType) {
        self.store = store
        self.scanType = scanType
    }

    private var summary: ScanSummary? {
        store.summary(for: scanType)
    }

    private var result: ScanResult? {
        store.result(for: scanType)
    }

    private var selectedEntries: [FileEntry] {
        store.selectedEntries(for: scanType)
    }

    private var selectedBytes: Int64 {
        store.selectedBytes(for: scanType)
    }

    public var body: some View {
        Group {
            if scanType == .homeBreakdown {
                SpaceExplorerView(store: store)
            } else {
                actionableScanBody
            }
        }
        .onChange(of: scanType) { _, _ in
            safetyFilter = .all
            searchText = ""
            collapsedGroups = []
            expandedGroupLimits = [:]
        }
    }

    // MARK: - Actionable Scan Shell

    private var actionableScanBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
                headerSection

                if let disk = store.disk {
                    StorageStripView(
                        disk: disk,
                        reclaimableBytes: store.totalReclaimableBytes,
                        trashBytes: store.trash?.size,
                        compact: true
                    )
                    .glassCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 12)
                }

                scanStateContent
            }
            .padding(AssistantTheme.Layout.pagePadding)
            .padding(.bottom, selectedEntries.isEmpty ? 0 : 76)
        }
        .assistantScrollChrome()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !selectedEntries.isEmpty {
                floatingActionBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selectedEntries.isEmpty)
        .task {
            store.connectIfNeeded()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: scanType.symbolName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                .frame(width: 42, height: 42)
                .background(
                    AssistantTheme.Colors.macCleanerAccent.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(scanType.title)
                        .font(AssistantTheme.Typography.pageTitle)
                    if let result, result.status == .completed, summary?.status != .running {
                        StatusBadge(
                            result.totalSizeHuman,
                            tone: result.totalSize > 0 ? .info : .positive
                        )
                    }
                }
                Text(scanType.summary)
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            if scanType == .largeFiles {
                Picker("Minimum", selection: $store.largeFileThresholdMB) {
                    ForEach(ScanType.largeFileThresholdsMB, id: \.self) { mb in
                        Text(mb >= 1000 ? "\(mb / 1000) GB" : "\(mb) MB")
                            .tag(mb)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 118)
                .onChange(of: store.largeFileThresholdMB) { _, newValue in
                    if summary != nil && summary?.status != .running {
                        store.runScan(.largeFiles, thresholdMB: newValue)
                    }
                }
            }

            if summary?.status == .running {
                Button {
                    store.cancelScan(scanType)
                } label: {
                    Label("Cancel", systemImage: "xmark")
                }
                .assistantGlassButton(prominent: false)
            } else {
                Button {
                    store.runScan(scanType)
                } label: {
                    Label(summary == nil ? "Scan Now" : "Rescan", systemImage: "arrow.clockwise")
                }
                .assistantGlassButton(prominent: true)
            }
        }
    }

    // MARK: - Scan States

    @ViewBuilder
    private var scanStateContent: some View {
        if let summary, summary.status == .running {
            runningCard(summary)
        } else if let summary, summary.status == .failed {
            failedCard(summary)
        } else if let result, result.status == .completed {
            if result.results.isEmpty {
                emptyCompletedCard
            } else {
                completedResultsSection(result)
            }
        } else if let summary, summary.status == .cancelled {
            cancelledCard
        } else {
            notRunCard
        }
    }

    private var notRunCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What this scan inspects")
                .font(AssistantTheme.Typography.cardTitle)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(scanType.looksAt, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                            .padding(.top, 2)
                        Text(bullet)
                            .font(AssistantTheme.Typography.body)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider().opacity(0.35)

            HStack(spacing: 12) {
                Text(scanType.guidance)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    store.runScan(scanType)
                } label: {
                    Label("Start \(scanType.title) Scan", systemImage: "play.fill")
                }
                .assistantGlassButton(prominent: true)
            }
        }
        .glassCard()
    }

    private func runningCard(_ summary: ScanSummary) -> some View {
        HStack(spacing: 14) {
            ProgressView()
                .controlSize(.regular)

            VStack(alignment: .leading, spacing: 4) {
                Text(summary.progress.isEmpty ? "Scanning \(scanType.title)…" : summary.progress)
                    .font(AssistantTheme.Typography.cardTitle)
                HStack(spacing: 10) {
                    Text("\(summary.itemsExamined.formatted()) items examined")
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.secondary)
                    if summary.fileCount > 0 {
                        Text("• \(MacCleanerFormat.plural(summary.fileCount, "match")) (\(summary.totalSizeHuman))")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Button("Cancel Scan") {
                store.cancelScan(scanType)
            }
            .assistantGlassButton(prominent: false)
        }
        .glassCard(tint: AssistantTheme.Colors.macCleanerAccent)
    }

    private func failedCard(_ summary: ScanSummary) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(AssistantTheme.Colors.critical)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(scanType.title) scan failed")
                    .font(AssistantTheme.Typography.cardTitle)
                Text(summary.error ?? "An unexpected error occurred while scanning.")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Try Again") {
                store.runScan(scanType)
            }
            .assistantGlassButton(prominent: true)
        }
        .glassCard(tint: AssistantTheme.Colors.critical)
    }

    private var cancelledCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "stop.circle")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 3) {
                Text("Scan cancelled")
                    .font(AssistantTheme.Typography.cardTitle)
                Text("Run the scan again whenever you’re ready.")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Run Scan") {
                store.runScan(scanType)
            }
            .assistantGlassButton(prominent: true)
        }
        .glassCard()
    }

    private var emptyCompletedCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 22))
                .foregroundStyle(AssistantTheme.Colors.positive)

            VStack(alignment: .leading, spacing: 3) {
                Text("Nothing to clean up here")
                    .font(AssistantTheme.Typography.cardTitle)
                Text(scanType.guidance)
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Scan Again") {
                store.runScan(scanType)
            }
            .assistantGlassButton(prominent: false)
        }
        .glassCard(tint: AssistantTheme.Colors.positive)
    }

    // MARK: - Completed Results

    private func completedResultsSection(_ result: ScanResult) -> some View {
        let allEntries = result.results
        let hasLocked = allEntries.contains { $0.safety == .locked }
        let safeCount = allEntries.filter { $0.safety == .safe && $0.removable }.count

        let availableFilters: [SafetyFilter] = hasLocked
            ? [.all, .safe, .review, .locked]
            : [.all, .safe, .review]

        let filtered = filteredEntries(from: allEntries)
        let grouped = groupedEntries(from: filtered)

        return VStack(alignment: .leading, spacing: 14) {
            // Guidance & truncation notice
            HStack(spacing: 10) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                Text(scanType.guidance)
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if result.truncated {
                    StatusBadge("Results capped", tone: .warning)
                }
            }

            // Filter pills + Quick select + Search + Sort
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    AssistantGlassContainer(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(availableFilters) { filter in
                                let count = allEntries.filter { filter.matches($0) }.count
                                let active = safetyFilter == filter
                                Button {
                                    safetyFilter = filter
                                } label: {
                                    Text("\(filter.label) (\(count))")
                                        .font(AssistantTheme.Typography.caption.weight(active ? .semibold : .medium))
                                        .foregroundStyle(active ? .primary : .secondary)
                                }
                                .buttonStyle(.plain)
                                .glassPill(
                                    tint: active ? (filter.tint ?? AssistantTheme.Colors.macCleanerAccent) : nil,
                                    interactive: true,
                                    horizontalPadding: 11,
                                    verticalPadding: 5
                                )
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    if safeCount > 0 {
                        Button {
                            store.selectAllSafe(for: scanType)
                        } label: {
                            Label("Select Safe (\(safeCount))", systemImage: "checkmark.circle")
                                .font(AssistantTheme.Typography.caption.weight(.semibold))
                                .foregroundStyle(AssistantTheme.Colors.positive)
                        }
                        .buttonStyle(.plain)
                        .glassPill(
                            tint: AssistantTheme.Colors.positive,
                            interactive: true,
                            horizontalPadding: 10,
                            verticalPadding: 5
                        )
                    }

                    if !selectedEntries.isEmpty {
                        Button("Clear") {
                            store.clearSelection(for: scanType)
                        }
                        .buttonStyle(.plain)
                        .font(AssistantTheme.Typography.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .glassPill(interactive: true, horizontalPadding: 10, verticalPadding: 5)
                    }
                }

                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                        TextField("Filter by name, path, or type…", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(AssistantTheme.Typography.body)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .glassPill(interactive: false, horizontalPadding: 12, verticalPadding: 6)

                    Picker("Sort", selection: $sortOrder) {
                        ForEach(ScanSortOrder.allCases) { order in
                            Text(order.label).tag(order)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
            }

            if grouped.isEmpty {
                Text("No items match the current filter.")
                    .font(AssistantTheme.Typography.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard()
            } else {
                ForEach(grouped, id: \.group) { section in
                    groupSectionCard(group: section.group, entries: section.entries)
                }
            }
        }
    }

    private func groupSectionCard(group: String, entries: [FileEntry]) -> some View {
        let isCollapsed = collapsedGroups.contains(group)
        let cap = expandedGroupLimits[group] ?? Self.rowCap
        let visibleEntries = Array(entries.prefix(cap))
        let remaining = max(0, entries.count - visibleEntries.count)
        let groupBytes = entries.reduce(Int64(0)) { $0 + $1.size }

        let removablePaths = entries.filter(\.removable).map(\.path)
        let selectedInGroup = removablePaths.filter { store.isSelected($0, in: scanType) }.count
        let allSelected = !removablePaths.isEmpty && selectedInGroup == removablePaths.count
        let someSelected = selectedInGroup > 0 && !allSelected

        return VStack(spacing: 0) {
            // Group Header
            HStack(spacing: 10) {
                Button {
                    if !removablePaths.isEmpty {
                        store.selectGroup(type: scanType, paths: removablePaths, selected: !allSelected)
                    }
                } label: {
                    Image(
                        systemName: allSelected
                            ? "checkmark.square.fill"
                            : (someSelected ? "minus.square.fill" : "square")
                    )
                    .font(.system(size: 14))
                    .foregroundStyle(
                        (allSelected || someSelected)
                            ? AssistantTheme.Colors.macCleanerAccent
                            : (removablePaths.isEmpty ? Color.secondary.opacity(0.35) : Color.secondary)
                    )
                }
                .buttonStyle(.plain)
                .disabled(removablePaths.isEmpty)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if isCollapsed {
                            collapsedGroups.remove(group)
                        } else {
                            collapsedGroups.insert(group)
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 12)

                        Text(group)
                            .font(AssistantTheme.Typography.cardTitle)
                            .foregroundStyle(.primary)

                        Text("\(entries.count)")
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AssistantTheme.Colors.subtleFill, in: Capsule())

                        Spacer()

                        Text(MacCleanerFormat.formatDecimalBytes(groupBytes))
                            .font(AssistantTheme.Typography.compactMetric)
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            if !isCollapsed {
                Divider().opacity(0.35)

                LazyVStack(spacing: 0) {
                    ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { index, entry in
                        FileEntryRow(
                            entry: entry,
                            homePath: store.homePath,
                            isSelected: store.isSelected(entry.path, in: scanType),
                            onToggle: {
                                store.toggleSelection(type: scanType, path: entry.path)
                            },
                            onReveal: {
                                store.reveal(path: entry.path)
                            }
                        )

                        if index < visibleEntries.count - 1 || remaining > 0 {
                            Divider().opacity(0.3)
                        }
                    }

                    if remaining > 0 {
                        Button {
                            expandedGroupLimits[group] = cap + Self.rowCap
                        } label: {
                            HStack {
                                Spacer()
                                Text("Show \(min(remaining, Self.rowCap)) more (\(remaining) remaining)")
                                    .font(AssistantTheme.Typography.caption.weight(.semibold))
                                    .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                                Spacer()
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
            }
        }
        .glassCard(padding: 0)
    }

    // MARK: - Floating Liquid Glass Action Bar

    private var floatingActionBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(MacCleanerFormat.plural(selectedEntries.count, "item")) selected")
                    .font(AssistantTheme.Typography.cardTitle)
                Text("Total \(MacCleanerFormat.formatDecimalBytes(selectedBytes))")
                    .font(AssistantTheme.Typography.monoCaption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Clear") {
                store.clearSelection(for: scanType)
            }
            .assistantGlassButton(prominent: false)

            Button {
                store.requestMoveToTrash(type: scanType, entries: selectedEntries)
            } label: {
                Label(
                    "Move \(MacCleanerFormat.plural(selectedEntries.count, "item")) (\(MacCleanerFormat.formatDecimalBytes(selectedBytes))) to Trash",
                    systemImage: "trash"
                )
            }
            .assistantGlassButton(prominent: true)
        }
        .glassCard(
            cornerRadius: 20,
            padding: 14,
            tint: AssistantTheme.Colors.macCleanerAccent
        )
        .padding(.horizontal, AssistantTheme.Layout.pagePadding)
        .padding(.bottom, 14)
    }

    // MARK: - Filtering, Sorting & Grouping

    private func filteredEntries(from entries: [FileEntry]) -> [FileEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = entries.filter { entry in
            guard safetyFilter.matches(entry) else { return false }
            if query.isEmpty { return true }
            if entry.name.lowercased().contains(query) { return true }
            if entry.path.lowercased().contains(query) { return true }
            if entry.kind.lowercased().contains(query) { return true }
            if entry.group.lowercased().contains(query) { return true }
            return false
        }

        return filtered.sorted { lhs, rhs in
            switch sortOrder {
            case .largest:
                if lhs.size != rhs.size { return lhs.size > rhs.size }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .oldest:
                let la = lhs.ageDays ?? -1
                let ra = rhs.ageDays ?? -1
                if la != ra { return la > ra }
                return lhs.size > rhs.size
            case .name:
                let cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.size > rhs.size
            }
        }
    }

    private func groupedEntries(from entries: [FileEntry]) -> [(group: String, entries: [FileEntry])] {
        let dict = Dictionary(grouping: entries, by: \.group)
        let preferred = scanType.preferredGroupOrder ?? []
        let orderIndex = Dictionary(uniqueKeysWithValues: preferred.enumerated().map { ($1, $0) })

        return dict.keys.sorted { a, b in
            switch (orderIndex[a], orderIndex[b]) {
            case let (ia?, ib?):
                return ia < ib
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                let sizeA = dict[a]?.reduce(Int64(0)) { $0 + $1.size } ?? 0
                let sizeB = dict[b]?.reduce(Int64(0)) { $0 + $1.size } ?? 0
                if sizeA != sizeB { return sizeA > sizeB }
                return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        }.map { key in
            (group: key, entries: dict[key] ?? [])
        }
    }
}

// MARK: - File Entry Row

private struct FileEntryRow: View {
    let entry: FileEntry
    let homePath: String
    let isSelected: Bool
    let onToggle: () -> Void
    let onReveal: () -> Void

    @State private var isHovered = false

    private var safetyTone: StatusTone {
        switch entry.safety {
        case .safe: .positive
        case .review: .warning
        case .locked: .neutral
        }
    }

    private var safetyLabel: String {
        switch entry.safety {
        case .safe: "Safe"
        case .review: "Review"
        case .locked: "Locked"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(
                systemName: entry.removable
                    ? (isSelected ? "checkmark.circle.fill" : "circle")
                    : "lock.fill"
            )
            .font(.system(size: entry.removable ? 15 : 12))
            .foregroundStyle(
                entry.removable
                    ? (isSelected ? AssistantTheme.Colors.macCleanerAccent : Color.secondary.opacity(0.6))
                    : Color.secondary.opacity(0.5)
            )
            .frame(width: 20)

            Image(systemName: entry.isDir ? "folder.fill" : "doc.fill")
                .font(.system(size: 13))
                .foregroundStyle(entry.isDir ? AssistantTheme.Colors.macCleanerAccent.opacity(0.85) : .secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(AssistantTheme.Typography.body.weight(.medium))
                        .foregroundStyle(entry.removable ? .primary : .secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if !entry.kind.isEmpty {
                        Text(entry.kind)
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    if entry.needsAdmin {
                        StatusBadge("Admin", tone: .warning)
                    }
                }

                HStack(spacing: 6) {
                    Text(MacCleanerFormat.parentFolder(of: entry.path, home: homePath))
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let note = entry.note, !note.isEmpty {
                        Text("• \(note)")
                            .font(AssistantTheme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            if isHovered {
                Button(action: onReveal) {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
            }

            Text(MacCleanerFormat.formatAge(entry.ageDays))
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.tertiary)
                .frame(width: 66, alignment: .trailing)

            StatusBadge(
                safetyLabel,
                tone: safetyTone,
                systemImage: entry.safety == .locked ? "lock.fill" : nil
            )

            Text(entry.sizeHuman)
                .font(AssistantTheme.Typography.monoValue)
                .foregroundStyle(entry.removable ? .primary : .secondary)
                .frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                .fill(
                    isSelected
                        ? AssistantTheme.Colors.macCleanerAccent.opacity(0.10)
                        : (isHovered ? AssistantTheme.Colors.subtleFill : Color.clear)
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            if entry.removable {
                onToggle()
            }
        }
    }
}
