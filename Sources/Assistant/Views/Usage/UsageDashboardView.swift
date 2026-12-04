import SwiftUI

public struct UsageDashboardView: View {
    @ObservedObject public var viewModel: UsageViewModel

    public init(viewModel: UsageViewModel) {
        self.viewModel = viewModel
    }

    private let splitColumns = [
        GridItem(.adaptive(minimum: 450), spacing: AssistantTheme.Layout.gridSpacing, alignment: .top)
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AssistantTheme.Layout.sectionSpacing) {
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

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                StatusBadge(
                    viewModel.indexStatsSummary,
                    tone: viewModel.isLoading ? .info : .positive,
                    systemImage: viewModel.isLoading ? "arrow.triangle.2.circlepath" : "internaldrive"
                )

                Spacer(minLength: 8)

                Button {
                    viewModel.isPricingSheetPresented = true
                } label: {
                    Label("Pricing & Plans", systemImage: "dollarsign.circle")
                }
                .assistantGlassButton(prominent: false)

                Button {
                    viewModel.load(forceRefresh: true)
                } label: {
                    Label(viewModel.isReindexing ? "Indexing…" : "Re-index", systemImage: "arrow.clockwise")
                }
                .assistantGlassButton(prominent: true)
                .disabled(viewModel.isReindexing)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    periodControls
                    Spacer(minLength: 8)
                    scopeControls
                }

                VStack(alignment: .leading, spacing: 10) {
                    periodControls
                    scopeControls
                }
            }

            if viewModel.selectedDay != nil || viewModel.familyFilter != nil {
                activeFilterChips
            }
        }
        .glassCard(padding: 14)
    }

    private var periodControls: some View {
        HStack(spacing: 8) {
            Text("PERIOD")
                .font(AssistantTheme.Typography.sectionHeader)
                .foregroundStyle(.secondary)

            HStack(spacing: 2) {
                ForEach(UsagePeriodPreset.selectableCases) { preset in
                    let isSelected = viewModel.period == preset
                    Button(preset.title) {
                        viewModel.setPeriod(preset)
                    }
                    .buttonStyle(.plain)
                    .font(AssistantTheme.Typography.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(AssistantTheme.Colors.aiUsageAccent.opacity(0.18))
                        }
                    }
                }
            }
            .glassPill(horizontalPadding: 4, verticalPadding: 3)

            HStack(spacing: 4) {
                DatePicker(
                    "Start Date",
                    selection: Binding(
                        get: { viewModel.customStartDate },
                        set: { viewModel.setCustomStart($0) }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.field)
                .controlSize(.small)

                Text("→")
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.tertiary)

                DatePicker(
                    "End Date",
                    selection: Binding(
                        get: { viewModel.customEndDate },
                        set: { viewModel.setCustomEnd($0) }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.field)
                .controlSize(.small)
            }
        }
    }

    private var scopeControls: some View {
        HStack(spacing: 8) {
            Text("SCOPE")
                .font(AssistantTheme.Typography.sectionHeader)
                .foregroundStyle(.secondary)

            HStack(spacing: 2) {
                ForEach(UsageProviderScope.allCases) { item in
                    let isSelected = viewModel.scope == item
                    Button {
                        viewModel.setScope(item)
                    } label: {
                        HStack(spacing: 5) {
                            if item != .all {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 6, height: 6)
                            }
                            Text(item.title)
                        }
                        .font(AssistantTheme.Typography.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(item.color.opacity(0.18))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .glassPill(horizontalPadding: 4, verticalPadding: 3)
        }
    }

    private var activeFilterChips: some View {
        HStack(spacing: 8) {
            if let day = viewModel.selectedDay {
                HStack(spacing: 6) {
                    Text("Filtered to \(day)")
                        .font(AssistantTheme.Typography.caption.weight(.medium))
                        .foregroundStyle(.primary)
                    Button {
                        viewModel.clearDayFilter()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .glassPill(tint: AssistantTheme.Colors.selectionGold, interactive: true)
            }

            if let family = viewModel.familyFilter {
                HStack(spacing: 6) {
                    Text("Family: \(family)")
                        .font(AssistantTheme.Typography.caption.weight(.medium))
                        .foregroundStyle(.primary)
                    Button {
                        viewModel.clearFamilyFilter()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .glassPill(tint: AssistantTheme.Colors.aiUsageAccent, interactive: true)
            }

            Spacer()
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
        .glassCard(cornerRadius: AssistantTheme.Layout.innerRadius, padding: 12, tint: AssistantTheme.Colors.critical)
    }

    private var footerView: some View {
        HStack {
            Text("Reads local Claude Code, Antigravity, Gemini CLI, Kiro, and LM Studio telemetry only. Zero external network calls.")
            Spacer()
            Text("Cached output tokens are tracked separately and displayed whenever non-zero.")
        }
        .font(AssistantTheme.Typography.caption)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }
}
