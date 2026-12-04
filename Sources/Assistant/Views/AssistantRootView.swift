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
            ToolbarItem(placement: .primaryAction) {
                toolbarActions
            }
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

    // MARK: - Unified Liquid Glass Sidebar

    private var sidebar: some View {
        List(selection: Binding<AssistantRoute?>(
            get: { navState.selectedRoute },
            set: { if let route = $0 { navState.selectedRoute = route } }
        )) {
            sidebarBrandHeader
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 10, trailing: 6))

            Section("AI Telemetry") {
                NavigationLink(value: AssistantRoute.usage) {
                    Label {
                        HStack {
                            Text("Usage & ROI")
                            Spacer()
                            if usageViewModel.report != nil {
                                Text(UsageFormatters.formatUSD(usageViewModel.kpis.metrics.valueUSD))
                                    .font(AssistantTheme.Typography.monoCaption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: "chart.bar.xaxis")
                            .foregroundStyle(AssistantTheme.Colors.aiUsageAccent)
                    }
                }
            }

            Section("Mac Cleaner") {
                NavigationLink(value: AssistantRoute.cleanerOverview) {
                    Label {
                        HStack {
                            Text("Disk Overview")
                            Spacer()
                            if let free = cleanerStore.disk?.freeHuman {
                                Text(free)
                                    .font(AssistantTheme.Typography.monoCaption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                            .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                    }
                }

                ForEach(ScanType.actionableCases) { scanType in
                    NavigationLink(value: AssistantRoute.cleanerScan(scanType)) {
                        Label {
                            HStack {
                                Text(scanType.title)
                                Spacer()
                                scanRowTrailing(for: scanType)
                            }
                        } icon: {
                            Image(systemName: scanType.symbolName)
                                .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                        }
                    }
                }
            }

            Section("Explore") {
                NavigationLink(value: AssistantRoute.cleanerScan(.homeBreakdown)) {
                    Label {
                        Text(ScanType.homeBreakdown.title)
                    } icon: {
                        Image(systemName: ScanType.homeBreakdown.symbolName)
                            .foregroundStyle(AssistantTheme.Colors.macCleanerAccent)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(
            min: AssistantTheme.Layout.sidebarMinWidth,
            ideal: AssistantTheme.Layout.sidebarIdealWidth,
            max: AssistantTheme.Layout.sidebarMaxWidth
        )
        .safeAreaInset(edge: .bottom, spacing: 8) {
            sidebarFooter
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .padding(.top, 4)
        }
    }

    private var sidebarBrandHeader: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.14, green: 0.29, blue: 0.72),
                                Color(red: 0.04, green: 0.34, blue: 0.82),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 30, height: 30)
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("Assistant")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(cleanerStore.system?.hostname ?? Host.current().localizedName ?? "macOS")
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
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
            trashFooterCard
            appearanceSwitcher
        }
    }

    @ViewBuilder
    private var trashFooterCard: some View {
        let trash = cleanerStore.trash
        let accessible = trash?.accessible ?? false
        let isEmpty = accessible && (trash?.items ?? 0) == 0
        let sizeText: String = {
            guard let trash else { return "Checking…" }
            if trash.accessible, let sizeHuman = trash.sizeHuman {
                return (trash.items ?? 0) == 0 ? "Empty" : sizeHuman
            }
            if trash.movedThisSession > 0 {
                return "\(trash.movedThisSessionHuman)+"
            }
            return "—"
        }()

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isEmpty ? "trash" : "trash.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isEmpty ? Color.secondary : AssistantTheme.Colors.macCleanerAccent)
                Text("Trash")
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Text(sizeText)
                    .font(AssistantTheme.Typography.monoCaption)
                    .foregroundStyle(.secondary)
            }

            if !isEmpty, trash != nil {
                Button {
                    cleanerStore.requestEmptyTrash()
                } label: {
                    Text("Empty Trash…")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .assistantGlassButton()
                .controlSize(.small)
                .disabled(cleanerStore.isEmptyingTrash)
            }
        }
        .glassCard(cornerRadius: 12, padding: 10)
    }

    private var appearanceSwitcher: some View {
        AssistantGlassContainer(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(AssistantAppearance.allCases) { mode in
                    let isSelected = navState.appearance == mode
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            navState.appearance = mode
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 10.5, weight: .medium))
                            Text(mode.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .glassPill(
                            tint: isSelected ? Color.accentColor : nil,
                            interactive: true,
                            horizontalPadding: 6,
                            verticalPadding: 5
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Detail Canvas & Contextual Toolbar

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

    @ViewBuilder
    private var toolbarActions: some View {
        switch navState.selectedRoute {
        case .usage:
            HStack(spacing: 8) {
                Button {
                    usageViewModel.isPricingSheetPresented = true
                } label: {
                    Label("Pricing & Plans", systemImage: "dollarsign.circle")
                }
                .assistantGlassButton()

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
                .assistantGlassButton(prominent: true)
                .disabled(usageViewModel.isLoading)
            }

        case .cleanerOverview:
            HStack(spacing: 8) {
                Button {
                    cleanerStore.connectIfNeeded(force: true)
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .assistantGlassButton()

                Button {
                    cleanerStore.runAllActionableScans()
                } label: {
                    Label(
                        cleanerStore.anyScanRunning ? "Scanning…" : "Scan Everything",
                        systemImage: "sparkle.magnifyingglass"
                    )
                }
                .assistantGlassButton(prominent: true)
                .disabled(!cleanerStore.isConnected || cleanerStore.anyScanRunning)
            }

        case .cleanerScan(let scanType):
            if scanType == .homeBreakdown {
                Button {
                    cleanerStore.navigateSpace(to: cleanerStore.currentSpacePath.isEmpty ? cleanerStore.homePath : cleanerStore.currentSpacePath)
                } label: {
                    Label("Refresh Folder", systemImage: "arrow.clockwise")
                }
                .assistantGlassButton()
            } else {
                let isRunning = cleanerStore.summary(for: scanType)?.status == .running
                if isRunning {
                    Button {
                        cleanerStore.cancelScan(scanType)
                    } label: {
                        Label("Stop Scan", systemImage: "stop.circle")
                    }
                    .assistantGlassButton()
                } else {
                    Button {
                        cleanerStore.runScan(scanType)
                    } label: {
                        Label(
                            cleanerStore.summary(for: scanType) == nil ? "Scan" : "Scan Again",
                            systemImage: "arrow.clockwise"
                        )
                    }
                    .assistantGlassButton(prominent: true)
                    .disabled(!cleanerStore.isConnected)
                }
            }
        }
    }
}
