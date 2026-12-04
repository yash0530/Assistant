import SwiftUI

@MainActor
public final class AssistantNavigationState: ObservableObject {
    private static let appearanceKey = "assistant.appearance"

    @Published public var selectedRoute: AssistantRoute
    @Published public var appearance: AssistantAppearance {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Self.appearanceKey)
            appearance.applyToAppKit()
        }
    }

    public init(initialRoute: AssistantRoute = .usage) {
        self.selectedRoute = initialRoute
        let saved = UserDefaults.standard.string(forKey: Self.appearanceKey)
        let resolved = saved.flatMap(AssistantAppearance.init(rawValue:)) ?? .system
        self.appearance = resolved
        resolved.applyToAppKit()
    }
}

public struct AssistantRootView: View {
    @ObservedObject public var navState: AssistantNavigationState
    @ObservedObject public var usageViewModel: UsageViewModel
    @ObservedObject public var cleanerStore: MacCleanerStore

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isHoveringTrashEmpty = false

    public init(
        navState: AssistantNavigationState,
        usageViewModel: UsageViewModel,
        cleanerStore: MacCleanerStore
    ) {
        self.navState = navState
        self.usageViewModel = usageViewModel
        self.cleanerStore = cleanerStore
    }

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
        } detail: {
            detailCanvas
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(navState.selectedRoute.title)
        .toolbar {
            toolbarContent
        }
        .sheet(item: $cleanerStore.activeSheet) { sheet in
            CleanerSheetHostView(store: cleanerStore, sheet: sheet)
        }
        .overlay(alignment: .topTrailing) {
            CleanerToastStack(store: cleanerStore)
        }
        .preferredColorScheme(navState.appearance.colorScheme)
        .background(AssistantWindowConfigurator(appearance: navState.appearance))
        .onChange(of: navState.selectedRoute) { _, newRoute in
            if newRoute.isCleanerRoute {
                cleanerStore.connectIfNeeded()
            }
        }
    }

    // MARK: - Native Floating Liquid Glass Sidebar

    private var sidebar: some View {
        List(selection: Binding<AssistantRoute?>(
            get: { navState.selectedRoute },
            set: { if let route = $0 { navState.selectedRoute = route } }
        )) {
            Section("AI Telemetry") {
                NavigationLink(value: AssistantRoute.usage) {
                    Label("Usage & ROI", systemImage: "chart.bar.xaxis")
                        .badge(usageBadgeText)
                }
            }

            Section("Mac Cleaner") {
                NavigationLink(value: AssistantRoute.cleanerOverview) {
                    Label("Disk Overview", systemImage: "internaldrive")
                        .badge(cleanerStore.disk?.freeHuman)
                }

                ForEach(ScanType.actionableCases) { scanType in
                    NavigationLink(value: AssistantRoute.cleanerScan(scanType)) {
                        Label {
                            HStack(spacing: 6) {
                                Text(scanType.title)
                                Spacer(minLength: 4)
                                scanRowTrailing(for: scanType)
                            }
                        } icon: {
                            Image(systemName: scanType.symbolName)
                        }
                    }
                }
            }

            Section("Explore") {
                NavigationLink(value: AssistantRoute.cleanerScan(.homeBreakdown)) {
                    Label(ScanType.homeBreakdown.title, systemImage: ScanType.homeBreakdown.symbolName)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(
            min: AssistantTheme.Layout.sidebarMinWidth,
            ideal: AssistantTheme.Layout.sidebarIdealWidth,
            max: AssistantTheme.Layout.sidebarMaxWidth
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
            sidebarFooter
        }
    }

    private var usageBadgeText: String? {
        guard usageViewModel.report != nil else { return nil }
        return UsageFormatters.formatUSD(usageViewModel.kpis.metrics.valueUSD)
    }

    @ViewBuilder
    private func scanRowTrailing(for scanType: ScanType) -> some View {
        let summary = cleanerStore.summary(for: scanType)
        if summary?.status == .running {
            ProgressView()
                .controlSize(.mini)
        } else if summary?.status == .completed, let sizeHuman = summary?.totalSizeHuman {
            Text(sizeHuman)
                .font(AssistantTheme.Typography.monoCaption)
                .foregroundStyle(.secondary)
        }
    }

    private var sidebarFooter: some View {
        VStack(spacing: 8) {
            Divider()
                .opacity(0.35)

            trashCompactBar
                .padding(.horizontal, 12)

            Picker("Appearance", selection: $navState.appearance) {
                ForEach(AssistantAppearance.allCases) { mode in
                    Image(systemName: mode.symbolName)
                        .accessibilityLabel("\(mode.title) Appearance")
                        .help("\(mode.title) Appearance")
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.regular)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder
    private var trashCompactBar: some View {
        let trash = cleanerStore.trash
        let accessible = trash?.accessible ?? false
        let itemCount = trash?.items ?? 0
        let sizeBytes = trash?.size ?? 0
        let sessionMoved = trash?.movedThisSession ?? 0
        let isDefinitelyEmpty = accessible && itemCount == 0 && sessionMoved == 0
        let hasKnownTrash = (accessible && (sizeBytes > 0 || itemCount > 0)) || sessionMoved > 0

        HStack(spacing: 6) {
            Image(systemName: isDefinitelyEmpty ? "trash" : "trash.fill")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)

            Text("Trash")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            if let trash {
                if isDefinitelyEmpty {
                    Text("Empty")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                } else {
                    if let sizeText = trashDisplaySize(trash) {
                        Text(sizeText)
                            .font(AssistantTheme.Typography.monoCaption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        cleanerStore.requestEmptyTrash()
                    } label: {
                        Text(hasKnownTrash ? "Empty" : "Empty…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isHoveringTrashEmpty ? AssistantTheme.Colors.critical : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isHoveringTrashEmpty ? AssistantTheme.Colors.critical.opacity(0.12) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringTrashEmpty = $0 }
                    .disabled(cleanerStore.isEmptyingTrash)
                    .help("Empty Trash")
                }
            } else {
                Text("—")
                    .font(AssistantTheme.Typography.monoCaption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(height: 24)
    }

    private func trashDisplaySize(_ trash: TrashInfo) -> String? {
        if trash.accessible, let sizeHuman = trash.sizeHuman {
            return (trash.items ?? 0) == 0 ? nil : sizeHuman
        }
        if trash.movedThisSession > 0 {
            return "\(trash.movedThisSessionHuman)+"
        }
        return nil
    }

    // MARK: - Detail Canvas

    @ViewBuilder
    private var detailCanvas: some View {
        ZStack {
            AssistantCanvasBackground(accent: navState.selectedRoute.accentColor)

            switch navState.selectedRoute {
            case .usage:
                UsageDashboardView(viewModel: usageViewModel)
            case .cleanerOverview:
                CleanerOverviewView(store: cleanerStore) { scanType in
                    navState.selectedRoute = .cleanerScan(scanType)
                }
            case .cleanerScan(let scanType):
                CleanerScanView(store: cleanerStore, scanType: scanType)
                    .id(scanType)
            }
        }
    }

    // MARK: - Native Separated Toolbar Items (Zero Duplication)

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        switch navState.selectedRoute {
        case .usage:
            ToolbarItem(placement: .automatic) {
                Button {
                    usageViewModel.isPricingSheetPresented = true
                } label: {
                    Label("Pricing & Plans", systemImage: "dollarsign.circle")
                }
                .help("Customize subscriptions and per-1M model API rates")
            }

            ToolbarItem(placement: .primaryAction) {
                Button {
                    usageViewModel.load(forceRefresh: true)
                } label: {
                    if usageViewModel.isReindexing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Re-index", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(usageViewModel.isLoading)
                .help("Re-index local telemetry files (⌘R)")
            }

        case .cleanerOverview:
            ToolbarItem(placement: .primaryAction) {
                Button {
                    cleanerStore.connectIfNeeded(force: true)
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(cleanerStore.isConnecting)
                .help("Refresh disk & Trash status (⌘R)")
            }

        case .cleanerScan(let scanType):
            if scanType == .homeBreakdown {
                if cleanerStore.canGoUpInSpaceExplorer {
                    ToolbarItem(placement: .automatic) {
                        Button {
                            cleanerStore.navigateUpInSpaceExplorer()
                        } label: {
                            Label("Up", systemImage: "chevron.up")
                        }
                        .disabled(cleanerStore.isLoadingSpace)
                        .help("Go to parent folder")
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        let target = cleanerStore.currentSpacePath.isEmpty ? cleanerStore.homePath : cleanerStore.currentSpacePath
                        cleanerStore.navigateSpace(to: target)
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(cleanerStore.isLoadingSpace)
                    .help("Refresh current folder (⌘R)")
                }
            } else {
                if scanType == .largeFiles {
                    ToolbarItem(placement: .automatic) {
                        Picker("Minimum Size", selection: $cleanerStore.largeFileThresholdMB) {
                            ForEach(ScanType.largeFileThresholdsMB, id: \.self) { mb in
                                Text(mb >= 1000 ? "Over 1 GB" : "Over \(mb) MB").tag(mb)
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(cleanerStore.summary(for: .largeFiles)?.status == .running)
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    let isRunning = cleanerStore.summary(for: scanType)?.status == .running
                    if isRunning {
                        Button {
                            cleanerStore.cancelScan(scanType)
                        } label: {
                            Label("Stop Scan", systemImage: "stop.circle")
                        }
                        .help("Cancel running scan")
                    } else {
                        Button {
                            cleanerStore.runScan(scanType)
                        } label: {
                            Label(
                                cleanerStore.summary(for: scanType) == nil ? "Scan" : "Rescan",
                                systemImage: "arrow.clockwise"
                            )
                        }
                        .disabled(!cleanerStore.isConnected)
                        .help("Scan \(scanType.title) (⌘R)")
                    }
                }
            }
        }
    }
}
