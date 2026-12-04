import SwiftUI

public struct PricingEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @ObservedObject public var viewModel: UsageViewModel

    @State private var draft: PricingConfiguration
    @State private var isSaving: Bool = false
    @State private var statusMessage: String?
    @State private var statusIsError: Bool = false
    @State private var resetArmed: Bool = false
    @State private var resetTask: Task<Void, Never>?

    public init(viewModel: UsageViewModel) {
        self.viewModel = viewModel
        self._draft = State(initialValue: viewModel.pricing)
    }

    private var orderedRateItems: [(key: String, label: String)] {
        var items: [(key: String, label: String)] = UsageRateMeta.orderedKeys.compactMap { meta in
            guard draft.rates[meta.id] != nil else { return nil }
            return (meta.id, meta.label)
        }
        let known = Set(UsageRateMeta.orderedKeys.map(\.id))
        for key in draft.rates.keys.sorted() where !known.contains(key) {
            items.append((key, key))
        }
        return items
    }

    private static let decimalFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 4
        return f
    }()

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    presetsSection
                    subscriptionsSection
                    ratesSection
                }
                .padding(20)
            }
            .assistantScrollChrome()

            Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(width: 680, height: 680)
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Subscriptions & API Rates")
                .font(AssistantTheme.Typography.pageTitle)
            Text("Customize your monthly plans and per-1M USD token rates")
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader("Quick Plan Presets")

            HStack(spacing: 10) {
                ForEach(UsagePricingPreset.allPresets) { preset in
                    let isSelected = preset.matches(draft.subscriptions)
                    Button {
                        draft.subscriptions = preset.subscriptions
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(AssistantTheme.Typography.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(preset.subtitle)
                                .font(AssistantTheme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                                .fill(isSelected
                                      ? AssistantTheme.Colors.aiUsageAccent.opacity(0.14)
                                      : AssistantTheme.Colors.subtleControlFill(colorScheme))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AssistantTheme.Layout.innerRadius, style: .continuous)
                                .strokeBorder(
                                    isSelected ? AssistantTheme.Colors.aiUsageAccent.opacity(0.65) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .surfaceCard()
    }

    private var subscriptionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Monthly Subscriptions ($ USD / mo)")

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                numberField(
                    title: "Claude Code Plan ($/mo)",
                    value: nonNegativeBinding(
                        get: { draft.subscriptions.claudeMonthlyUSD },
                        set: { draft.subscriptions.claudeMonthlyUSD = $0 }
                    )
                )
                numberField(
                    title: "Antigravity Plan ($/mo)",
                    value: nonNegativeBinding(
                        get: { draft.subscriptions.antigravityMonthlyUSD },
                        set: { draft.subscriptions.antigravityMonthlyUSD = $0 }
                    )
                )
                numberField(
                    title: "Kiro CLI Plan ($/mo)",
                    value: nonNegativeBinding(
                        get: { draft.subscriptions.kiroMonthlyUSD },
                        set: { draft.subscriptions.kiroMonthlyUSD = $0 }
                    )
                )
                numberField(
                    title: "Kiro Credit Rate ($/cr)",
                    caption: "$0.04 add-on · $0.02 plan",
                    value: nonNegativeBinding(
                        get: { draft.kiroCreditRateUSD },
                        set: { draft.kiroCreditRateUSD = $0 }
                    )
                )
            }
        }
        .surfaceCard()
    }

    private var ratesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader("Model API Rates", subtitle: "Per 1M tokens in USD")

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("Model")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Input")
                        .frame(width: 72, alignment: .trailing)
                    Text("Cache Hit")
                        .frame(width: 72, alignment: .trailing)
                    Text("Cache Write")
                        .frame(width: 76, alignment: .trailing)
                    Text("Output")
                        .frame(width: 72, alignment: .trailing)
                }
                .font(AssistantTheme.Typography.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(AssistantTheme.Colors.subtleControlFill(colorScheme).opacity(0.6))

                Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))

                ForEach(Array(orderedRateItems.enumerated()), id: \.element.key) { idx, item in
                    rateRow(key: item.key, label: item.label)
                    if idx < orderedRateItems.count - 1 {
                        Divider().overlay(AssistantTheme.Colors.hairline(colorScheme))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AssistantTheme.Layout.cardRadius, style: .continuous))
            .surfaceCard(padding: 0)
        }
    }

    @ViewBuilder
    private func rateRow(key: String, label: String) -> some View {
        let rate = draft.rates[key] ?? ModelPricing(inputPerMillion: 0, cacheReadPerMillion: 0, cacheWritePerMillion: 0, outputPerMillion: 0)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(AssistantTheme.Typography.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if key.hasPrefix("claude-") {
                    let eff1h = ((rate.cacheWritePerMillion * 1.6) * 10_000.0).rounded() / 10_000.0
                    Text("1h write: $\(String(format: "%.2f", rate.cacheWrite1hPerMillion ?? eff1h))/M")
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            rateTextField(
                value: rateFieldBinding(key: key) { $0.inputPerMillion } set: { $0.inputPerMillion = $1 }
            )
            .frame(width: 72)

            rateTextField(
                value: rateFieldBinding(key: key) { $0.cacheReadPerMillion } set: { $0.cacheReadPerMillion = $1 }
            )
            .frame(width: 72)

            rateTextField(
                value: rateFieldBinding(key: key) { $0.cacheWritePerMillion } set: { $0.cacheWritePerMillion = $1 }
            )
            .frame(width: 76)

            rateTextField(
                value: rateFieldBinding(key: key) { $0.outputPerMillion } set: { $0.outputPerMillion = $1 }
            )
            .frame(width: 72)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func rateTextField(value: Binding<Double>) -> some View {
        TextField("", value: value, formatter: Self.decimalFormatter)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .font(AssistantTheme.Typography.monoValue)
            .controlSize(.small)
    }

    private func numberField(title: String, caption: String? = nil, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AssistantTheme.Typography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            TextField("", value: value, formatter: Self.decimalFormatter)
                .textFieldStyle(.roundedBorder)
                .font(AssistantTheme.Typography.monoValue)
            if let caption {
                Text(caption)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(resetArmed ? "Confirm Reset?" : "Reset Defaults") {
                if !resetArmed {
                    armReset()
                } else {
                    performReset()
                }
            }
            .assistantGlassButton(prominent: false)
            .foregroundStyle(resetArmed ? AssistantTheme.Colors.critical : .primary)
            .disabled(isSaving)

            Spacer()

            if let statusMessage {
                Text(statusMessage)
                    .font(AssistantTheme.Typography.caption.weight(.medium))
                    .foregroundStyle(statusIsError ? AssistantTheme.Colors.critical : AssistantTheme.Colors.positive)
            }

            Button("Cancel") {
                dismiss()
            }
            .assistantGlassButton(prominent: false)
            .keyboardShortcut(.cancelAction)
            .disabled(isSaving)

            Button {
                performSave()
            } label: {
                if isSaving {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("Save & Recalculate")
                }
            }
            .assistantGlassButton(prominent: true)
            .disabled(isSaving)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func nonNegativeBinding(get: @escaping () -> Double, set: @escaping (Double) -> Void) -> Binding<Double> {
        Binding(
            get: { get() },
            set: { newVal in
                set(newVal.isFinite && newVal >= 0 ? newVal : 0)
            }
        )
    }

    private func rateFieldBinding(
        key: String,
        get: @escaping (ModelPricing) -> Double,
        set: @escaping (inout ModelPricing, Double) -> Void
    ) -> Binding<Double> {
        Binding(
            get: {
                let r = draft.rates[key] ?? ModelPricing(inputPerMillion: 0, cacheReadPerMillion: 0, cacheWritePerMillion: 0, outputPerMillion: 0)
                return get(r)
            },
            set: { newVal in
                var r = draft.rates[key] ?? ModelPricing(inputPerMillion: 0, cacheReadPerMillion: 0, cacheWritePerMillion: 0, outputPerMillion: 0)
                set(&r, newVal.isFinite && newVal >= 0 ? newVal : 0)
                draft.rates[key] = r
            }
        )
    }

    private func armReset() {
        resetTask?.cancel()
        resetArmed = true
        resetTask = Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled {
                resetArmed = false
            }
        }
    }

    private func performReset() {
        resetTask?.cancel()
        resetArmed = false
        isSaving = true
        statusIsError = false
        statusMessage = "Resetting…"
        Task {
            do {
                try await viewModel.resetPricingToDefaults()
                draft = viewModel.pricing
                statusMessage = "Reset to defaults ✓"
            } catch {
                statusIsError = true
                statusMessage = "Error: \(error.localizedDescription)"
            }
            isSaving = false
        }
    }

    private func performSave() {
        resetTask?.cancel()
        resetArmed = false
        isSaving = true
        statusIsError = false
        statusMessage = "Saving…"
        Task {
            do {
                try await viewModel.savePricing(draft)
                draft = viewModel.pricing
                statusMessage = "Saved ✓"
                try? await Task.sleep(nanoseconds: 450_000_000)
                dismiss()
            } catch {
                statusIsError = true
                statusMessage = "Error: \(error.localizedDescription)"
            }
            isSaving = false
        }
    }
}
