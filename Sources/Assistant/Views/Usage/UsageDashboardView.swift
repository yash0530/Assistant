import SwiftUI

public struct UsageDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var viewModel: UsageViewModel
    @ObservedObject public var telemetryStore: TelemetryStore
    @State private var isCustomRangePopoverPresented = false

    public init(viewModel: UsageViewModel, telemetryStore: TelemetryStore) {
        self.viewModel = viewModel
        self.telemetryStore = telemetryStore
    }

    private let splitColumns = [
        GridItem(.adaptive(minimum: 450), spacing: AssistantTheme.Layout.gridSpacing, alignment: .top)
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
                LiveQuotasStripView(store: telemetryStore)

                filterBar

                if let errorMessage = viewModel.errorMessage {
                    errorBanner(errorMessage)
                }

                UsageKPIStripView(
                    kpis: viewModel.kpis,
                    selectedDay: viewModel.selectedDay
                )

                LazyVGrid(columns: splitColumns, spacing: AssistantTheme.Layout.gridSpacing) {
                    UsageTrajectoryCard(
                        buckets: viewModel.trajectoryBuckets,
                        series: viewModel.trajectorySeries,
                        granularity: viewModel.trajectoryGranularity,
                        spanDays: viewModel.trajectorySpanDays,
                        selectedDay: viewModel.selectedDay,
                        chartMetric: $viewModel.chartMetric,
                        chartStack: $viewModel.chartStack,
                        onSelectBucket: { viewModel.selectTrajectoryBucket($0) }
                    )
                    .frame(maxHeight: .infinity, alignment: .top)

                    ModelShareCard(
                        entries: viewModel.modelShareEntries,
                        shareMetric: $viewModel.shareMetric,
                        familyFilter: viewModel.familyFilter,
                        onToggleFamily: { viewModel.toggleFamilyFilter($0) }
                    )
                    .frame(maxHeight: .infinity, alignment: .top)
                }

                LazyVGrid(columns: splitColumns, spacing: AssistantTheme.Layout.gridSpacing) {
                    TokenAnatomyCard(buckets: viewModel.tokenAnatomyBuckets)
                        .frame(maxHeight: .infinity, alignment: .top)

                    SubscriptionROICard(
                        rows: viewModel.subscriptionROIRows,
                        activeWindowDays: viewModel.kpis.activeWindowDays,
                        onEditPlans: { viewModel.isPricingSheetPresented = true }
                    )
                    .frame(maxHeight: .infinity, alignment: .top)
                }

                ActivityHeatmapCard(
                    heatmap: viewModel.heatmap,
                    selectedDay: viewModel.selectedDay,
                    scope: viewModel.scope,
                    onToggleDay: { viewModel.toggleHeatmapDay($0) }
                )

                ModelBreakdownTableCard(
                    rows: viewModel.tableRows,
                    totals: viewModel.tableTotals,
                    sortKey: viewModel.sortKey,
                    sortDirection: viewModel.sortDirection,
                    searchQuery: viewModel.searchQuery,
                    onSearchChange: { viewModel.updateSearchQuery($0) },
                    onToggleSort: { viewModel.toggleSort(key: $0) }
                )

                footerView
            }
            .padding(AssistantTheme.Layout.pagePadding)
        }
        .assistantScrollChrome()
        .sheet(isPresented: $viewModel.isPricingSheetPresented) {
            PricingEditorSheet(viewModel: viewModel)
        }
        .task {
            if viewModel.report == nil && !viewModel.isLoading {
                viewModel.load(forceRefresh: false)
            }
        }
    }

    // MARK: - Filter Bar

    private var periodBinding: Binding<UsagePeriodPreset> {
        Binding(
            get: { viewModel.period },
            set: { newValue in
                if newValue != viewModel.period {
                    viewModel.setPeriod(newValue)
                }
            }
        )
    }

    private var scopeBinding: Binding<UsageProviderScope> {
        Binding(
            get: { viewModel.scope },
            set: { newValue in
                if newValue != viewModel.scope {
                    viewModel.setScope(newValue)
                }
            }
        )
    }

    private var customButtonTitle: String {
        guard viewModel.period == .custom else { return "Custom" }
        let start = UsageViewModel.shortAxisDate(UsageViewModel.isoString(from: viewModel.customStartDate))
        let end = UsageViewModel.shortAxisDate(UsageViewModel.isoString(from: viewModel.customEndDate))
        return "\(start) – \(end)"
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    periodControls
                    Spacer(minLength: 8)
                    scopeControls
                }

                VStack(alignment: .leading, spacing: 8) {
                    periodControls
                    scopeControls
                }
            }

            if viewModel.selectedDay != nil || viewModel.familyFilter != nil {
                activeFilterChips
            }
        }
    }

    private var periodControls: some View {
        HStack(spacing: 8) {
            Picker("Period", selection: periodBinding) {
                ForEach(UsagePeriodPreset.selectableCases) { preset in
                    Text(preset.shortTitle).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.regular)
            .fixedSize()

            Button {
                isCustomRangePopoverPresented.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11.5, weight: .medium))
                    Text(customButtonTitle)
                        .font(.system(size: 12, weight: viewModel.period == .custom ? .semibold : .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(viewModel.period == .custom ? .primary : .secondary)
                .padding(.horizontal, 11)
                .frame(height: 28)
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .background {
                let shape = Capsule(style: .continuous)
                if viewModel.period == .custom {
                    shape.fill(AssistantTheme.Colors.aiUsageAccent.opacity(0.20))
                        .overlay(shape.strokeBorder(AssistantTheme.Colors.aiUsageAccent.opacity(0.45), lineWidth: 0.75))
                } else {
                    shape.fill(AssistantTheme.Colors.subtleControlFill(colorScheme))
                        .overlay(shape.strokeBorder(AssistantTheme.Colors.cardBorder(colorScheme), lineWidth: 0.5))
                }
            }
            .popover(isPresented: $isCustomRangePopoverPresented, arrowEdge: .bottom) {
                customRangePopover
            }
        }
    }

    private var customRangePopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom Date Range")
                .font(AssistantTheme.Typography.cardTitle)
                .foregroundStyle(.primary)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Start")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                    DatePicker(
                        "Start Date",
                        selection: Binding(
                            get: { viewModel.customStartDate },
                            set: { viewModel.setCustomStart($0) }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .controlSize(.regular)
                }

                GridRow {
                    Text("End")
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                    DatePicker(
                        "End Date",
                        selection: Binding(
                            get: { viewModel.customEndDate },
                            set: { viewModel.setCustomEnd($0) }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .controlSize(.regular)
                }
            }
        }
        .padding(14)
        .frame(minWidth: 210)
    }

    private var scopeControls: some View {
        Picker("Scope", selection: scopeBinding) {
            ForEach(UsageProviderScope.allCases) { item in
                Text(item.shortTitle).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.regular)
        .fixedSize()
    }

    private var activeFilterChips: some View {
        HStack(spacing: 8) {
            if let day = viewModel.selectedDay {
                Button {
                    viewModel.clearDayFilter()
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AssistantTheme.Colors.selectionGold)
                            .frame(width: 6, height: 6)
                        Text("Day: \(day)")
                            .font(AssistantTheme.Typography.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .glassPill(tint: AssistantTheme.Colors.selectionGold, interactive: true)
            }

            if let family = viewModel.familyFilter {
                Button {
                    viewModel.clearFamilyFilter()
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AssistantTheme.Colors.aiUsageAccent)
                            .frame(width: 6, height: 6)
                        Text("Family: \(family)")
                            .font(AssistantTheme.Typography.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .glassPill(tint: AssistantTheme.Colors.aiUsageAccent, interactive: true)
            }

            Spacer(minLength: 0)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(AssistantTheme.Colors.critical)
            Text(message)
                .font(AssistantTheme.Typography.body)
                .foregroundStyle(.primary)
            Spacer()
        }
        .surfaceCard(cornerRadius: AssistantTheme.Layout.innerRadius, padding: 12, tint: AssistantTheme.Colors.critical)
    }

    private var footerView: some View {
        HStack(spacing: 12) {
            Text("Reads local Claude Code, Antigravity, Gemini CLI, Kiro, and LM Studio telemetry only. Zero external network calls.")
                .lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(viewModel.isLoading ? AssistantTheme.Colors.info : AssistantTheme.Colors.positive)
                    .frame(width: 5, height: 5)
                Text(viewModel.indexStatsSummary)
                    .monospacedDigit()
            }
        }
        .font(AssistantTheme.Typography.caption)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }
}
