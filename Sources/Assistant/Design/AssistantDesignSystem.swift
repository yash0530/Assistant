import AppKit
import Charts
import SwiftUI

// MARK: - 1. Appearance Mode (Light / System / Dark)

public enum AssistantAppearance: String, CaseIterable, Identifiable, Sendable {
    case light
    case system
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .light: "Light"
        case .system: "System"
        case .dark: "Dark"
        }
    }

    public var symbolName: String {
        switch self {
        case .light: "sun.max"
        case .system: "circle.lefthalf.filled"
        case .dark: "moon"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .system: nil
        case .dark: .dark
        }
    }

    @MainActor
    public func applyToAppKit() {
        switch self {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - 2. Theme Tokens (Apple macOS 26/27 Two-Layer Liquid Glass Discipline)

public enum AssistantTheme {

    public enum Layout {
        public static let sidebarMinWidth: CGFloat = 204
        public static let sidebarIdealWidth: CGFloat = 224
        public static let sidebarMaxWidth: CGFloat = 264

        public static let pagePadding: CGFloat = 24
        public static let pagePaddingVertical: CGFloat = 20
        public static let sectionSpacing: CGFloat = 18
        public static let gridSpacing: CGFloat = 12
        public static let cardPadding: CGFloat = 16
        public static let maxContentWidth: CGFloat = 1040

        public static let cardRadius: CGFloat = 12
        public static let heroCardRadius: CGFloat = 16
        public static let tileRadius: CGFloat = 10
        public static let innerRadius: CGFloat = 8
        public static let glassGroupSpacing: CGFloat = 8
    }

    public enum Colors {
        // Unified system accent for interactive states
        public static let accent = Color.accentColor

        // Semantic status colors (used strictly on indicators, badges & deltas — never giant card tints)
        public static let positive = Color(nsColor: .systemGreen)
        public static let warning = Color(nsColor: .systemOrange)
        public static let critical = Color(nsColor: .systemRed)
        public static let info = Color(nsColor: .systemBlue)

        // Restrained Data-Viz & Brand Accents
        public static let aiUsageAccent = Color(red: 0.37, green: 0.42, blue: 0.84)
        public static let macCleanerAccent = Color.accentColor
        public static let selectionGold = Color(red: 0.80, green: 0.64, blue: 0.24)
        public static let neutralAccent = Color.accentColor

        // Window Canvas (Layer 0)
        public static func canvasBackground(_ scheme: ColorScheme) -> Color {
            scheme == .dark
                ? Color(red: 0.063, green: 0.071, blue: 0.086) // #101216 deep obsidian
                : Color(nsColor: .underPageBackgroundColor)
        }

        // Quiet Content Card Surfaces (Layer 1 — ZERO .glassEffect)
        public static func cardFill(_ scheme: ColorScheme) -> Color {
            scheme == .dark
                ? Color(red: 0.098, green: 0.110, blue: 0.137) // #191C23 lifted obsidian slate
                : Color(nsColor: .controlBackgroundColor)
        }

        public static func cardBorder(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.08)
        }

        public static func cardShadow(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.clear : Color.black.opacity(0.045)
        }

        // Neutral Icon Wells, Row Hover, Inset Tracks
        public static func iconWellFill(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.045)
        }

        public static func rowHoverFill(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.038)
        }

        public static func subtleControlFill(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.05)
        }

        public static func hairline(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.08)
        }

        public static let hairline = Color(nsColor: .separatorColor).opacity(0.35)
        public static let subtleFill = Color(nsColor: .quaternaryLabelColor).opacity(0.14)

        // Popover HUD Surfaces (hosted inside native Liquid Glass NSPopover — NO glassEffect)
        public static func popoverCardFill(_ scheme: ColorScheme, isActive: Bool = false) -> Color {
            if scheme == .dark {
                return Color.white.opacity(isActive ? 0.08 : 0.05)
            } else {
                return Color.white.opacity(isActive ? 0.80 : 0.60)
            }
        }

        public static func popoverCardBorder(_ scheme: ColorScheme, isActive: Bool = false) -> Color {
            if scheme == .dark {
                return Color.white.opacity(isActive ? 0.14 : 0.085)
            } else {
                return Color.black.opacity(isActive ? 0.11 : 0.07)
            }
        }

        public static func popoverSecondaryText(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.76) : Color.black.opacity(0.68)
        }

        public static func popoverTertiaryText(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.62) : Color.black.opacity(0.56)
        }

        // Calibrated Mac Storage Bar Palette (System Settings -> Storage)
        public static func storageUsed(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.40) : Color.black.opacity(0.32)
        }

        public static let storageReclaimable = Color.accentColor

        public static func storagePurgeable(_ scheme: ColorScheme) -> Color {
            scheme == .dark
                ? Color(red: 0.42, green: 0.68, blue: 0.96).opacity(0.65)
                : Color(red: 0.22, green: 0.52, blue: 0.88).opacity(0.55)
        }

        public static let storageTrash = Color(nsColor: .systemOrange).opacity(0.75)

        public static func storageTrack(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.07)
        }

        // High-Contrast Categorical Data-Viz Palette
        public static let chartPalette: [Color] = [
            Color(red: 0.37, green: 0.42, blue: 0.84), // Slate Indigo
            Color(red: 0.06, green: 0.73, blue: 0.51), // Emerald
            Color(red: 0.23, green: 0.51, blue: 0.96), // Cobalt Blue
            Color(red: 0.96, green: 0.62, blue: 0.04), // Warm Amber
            Color(red: 0.93, green: 0.28, blue: 0.60), // Rose Pink
            Color(red: 0.08, green: 0.72, blue: 0.65), // Deep Teal
            Color(red: 0.58, green: 0.64, blue: 0.72), // Cool Slate
        ]

        public static func heatmapFill(level: Int, scheme: ColorScheme) -> Color {
            switch level {
            case 0:
                return scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.045)
            case 1:
                return aiUsageAccent.opacity(scheme == .dark ? 0.28 : 0.22)
            case 2:
                return aiUsageAccent.opacity(scheme == .dark ? 0.50 : 0.44)
            case 3:
                return aiUsageAccent.opacity(scheme == .dark ? 0.74 : 0.68)
            default:
                return aiUsageAccent.opacity(scheme == .dark ? 0.96 : 0.92)
            }
        }

        public static func specularStroke(for scheme: ColorScheme) -> LinearGradient {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color.white.opacity(0.14), Color.white.opacity(0.05)]
                    : [Color.black.opacity(0.06), Color.black.opacity(0.09)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    public enum Typography {
        public static let pageTitle: Font = .system(size: 22, weight: .semibold, design: .default)
        public static let sectionHeader: Font = .system(size: 13, weight: .semibold, design: .default)
        public static let cardTitle: Font = .system(size: 13.5, weight: .semibold, design: .default)
        public static let body: Font = .system(size: 13, weight: .regular, design: .default)
        public static let caption: Font = .system(size: 11.5, weight: .medium, design: .default)

        public static let heroMetric: Font = .system(size: 40, weight: .bold, design: .rounded).monospacedDigit()
        public static let heroUnit: Font = .system(size: 22, weight: .medium, design: .rounded)
        public static let tileMetric: Font = .system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()
        public static let compactMetric: Font = .system(size: 13.5, weight: .semibold, design: .default).monospacedDigit()

        public static let monoValue: Font = .system(size: 12, weight: .medium, design: .monospaced).monospacedDigit()
        public static let monoCaption: Font = .system(size: 11, weight: .regular, design: .monospaced).monospacedDigit()
    }
}

// MARK: - 3. Glass Effect Container (Floating Controls Only)

public struct AssistantGlassContainer<Content: View>: View {
    private let spacing: CGFloat?
    private let content: Content

    public init(
        spacing: CGFloat? = AssistantTheme.Layout.glassGroupSpacing,
        @ViewBuilder content: () -> Content
    ) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

// MARK: - 4. Two-Layer Surface Modifiers

/// Calm Layer-1 content card surface (ZERO `.glassEffect()` — clean macOS card hierarchy).
private struct SurfaceCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let padding: CGFloat
    let tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                shape
                    .fill(AssistantTheme.Colors.cardFill(colorScheme))
                    .overlay {
                        if let tint {
                            shape.fill(tint.opacity(colorScheme == .dark ? 0.085 : 0.055))
                        }
                    }
            }
            .overlay {
                shape.strokeBorder(
                    tint?.opacity(colorScheme == .dark ? 0.28 : 0.22)
                        ?? AssistantTheme.Colors.cardBorder(colorScheme),
                    lineWidth: 0.5
                )
            }
            .shadow(
                color: AssistantTheme.Colors.cardShadow(colorScheme),
                radius: 5,
                x: 0,
                y: 1
            )
    }
}

/// True Layer-2 Liquid Glass strictly for floating HUD bars, toasts & popovers above content.
private struct FloatingGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let padding: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let padded = content.padding(padding)

        if #available(macOS 26.0, *) {
            padded
                .glassEffect(.regular, in: shape)
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.12),
                    radius: 16,
                    x: 0,
                    y: 6
                )
        } else {
            padded
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(AssistantTheme.Colors.cardBorder(colorScheme), lineWidth: 0.5))
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.12),
                    radius: 14,
                    x: 0,
                    y: 5
                )
        }
    }
}

private struct GlassPillModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let tint: Color?
    let interactive: Bool
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    func body(content: Content) -> some View {
        let shape = Capsule(style: .continuous)
        let padded = content
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)

        if #available(macOS 26.0, *) {
            let baseGlass: Glass = {
                var g: Glass = .regular
                if let tint { g = g.tint(tint.opacity(colorScheme == .dark ? 0.22 : 0.14)) }
                if interactive { g = g.interactive() }
                return g
            }()
            padded.glassEffect(baseGlass, in: shape)
        } else {
            padded
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if let tint {
                                shape.fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.10))
                            }
                        }
                }
                .overlay(shape.strokeBorder(AssistantTheme.Colors.cardBorder(colorScheme), lineWidth: 0.5))
        }
    }
}

private struct AssistantGlassButtonModifier: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else {
            if prominent {
                content
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
            } else {
                content
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
    }
}

private struct AssistantScrollChromeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

public extension View {
    /// Quiet precision content container (Layer 1). Zero Liquid Glass.
    func surfaceCard(
        cornerRadius: CGFloat = AssistantTheme.Layout.cardRadius,
        padding: CGFloat = AssistantTheme.Layout.cardPadding,
        tint: Color? = nil
    ) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius, padding: padding, tint: tint))
    }

    /// Routed cleanly to `surfaceCard` so content cards never render murky glass slabs.
    func glassCard(
        cornerRadius: CGFloat = AssistantTheme.Layout.cardRadius,
        padding: CGFloat = AssistantTheme.Layout.cardPadding,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius, padding: padding, tint: nil))
    }

    /// True untinted Liquid Glass for floating bars, toasts & chart popovers above content.
    func floatingGlassSurface(
        cornerRadius: CGFloat = 18,
        padding: CGFloat = 14
    ) -> some View {
        modifier(FloatingGlassModifier(cornerRadius: cornerRadius, padding: padding))
    }

    /// Floating Liquid Glass pill strictly for standalone floating control bars.
    func glassPill(
        tint: Color? = nil,
        interactive: Bool = false,
        horizontalPadding: CGFloat = 10,
        verticalPadding: CGFloat = 5
    ) -> some View {
        modifier(GlassPillModifier(tint: tint, interactive: interactive, horizontalPadding: horizontalPadding, verticalPadding: verticalPadding))
    }

    func assistantGlassButton(prominent: Bool = false) -> some View {
        modifier(AssistantGlassButtonModifier(prominent: prominent))
    }

    func assistantScrollChrome() -> some View {
        modifier(AssistantScrollChromeModifier())
    }
}

// MARK: - 5. Reusable Content & Header Components

public struct CardHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let trailing: Trailing

    public init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AssistantTheme.Typography.cardTitle)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

public struct GlassSectionHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let trailing: Trailing

    public init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.trailing = trailing()
    }

    public var body: some View {
        CardHeader(title, subtitle: subtitle) {
            trailing
        }
    }
}

public enum StatusTone: Sendable {
    case neutral, positive, warning, critical, info

    public var color: Color {
        switch self {
        case .neutral: .secondary
        case .positive: AssistantTheme.Colors.positive
        case .warning: AssistantTheme.Colors.warning
        case .critical: AssistantTheme.Colors.critical
        case .info: AssistantTheme.Colors.info
        }
    }

    public func foreground(for scheme: ColorScheme) -> Color {
        switch self {
        case .neutral: .secondary
        case .positive: scheme == .dark ? Color(red: 0.35, green: 0.86, blue: 0.56) : Color(red: 0.08, green: 0.50, blue: 0.24)
        case .warning: scheme == .dark ? Color(red: 1.00, green: 0.72, blue: 0.30) : Color(red: 0.68, green: 0.38, blue: 0.02)
        case .critical: scheme == .dark ? Color(red: 1.00, green: 0.48, blue: 0.44) : Color(red: 0.74, green: 0.14, blue: 0.14)
        case .info: scheme == .dark ? Color(red: 0.45, green: 0.72, blue: 1.00) : Color(red: 0.08, green: 0.40, blue: 0.82)
        }
    }
}

/// Lightweight inline status tag (zero `.glassEffect`, renders smoothly even inside 150-row lists).
public struct StatusBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    private let label: String
    private let tone: StatusTone
    private let systemImage: String?

    public init(_ label: String, tone: StatusTone = .neutral, systemImage: String? = nil) {
        self.label = label
        self.tone = tone
        self.systemImage = systemImage
    }

    public var body: some View {
        let shape = Capsule(style: .continuous)
        let fillOpacity: Double = tone == .neutral
            ? (colorScheme == .dark ? 0.10 : 0.06)
            : (colorScheme == .dark ? 0.16 : 0.10)
        let strokeOpacity: Double = tone == .neutral
            ? (colorScheme == .dark ? 0.14 : 0.10)
            : (colorScheme == .dark ? 0.26 : 0.20)

        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
            } else if tone != .neutral {
                Circle()
                    .fill(tone.foreground(for: colorScheme))
                    .frame(width: 5, height: 5)
            }
            Text(label)
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(tone.foreground(for: colorScheme))
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(shape.fill(tone.color.opacity(fillOpacity)))
        .overlay(shape.strokeBorder(tone.color.opacity(strokeOpacity), lineWidth: 0.5))
    }
}

public struct GlassMetricTile: View {
    private let title: String
    private let value: String
    private let numericValue: Double?
    private let subtitle: String?
    private let badge: (label: String, tone: StatusTone)?

    public init(
        title: String,
        value: String,
        numericValue: Double? = nil,
        subtitle: String? = nil,
        systemImage: String = "",
        accent: Color = .accentColor,
        badge: (label: String, tone: StatusTone)? = nil,
        interactive: Bool = false
    ) {
        self.title = title
        self.value = value
        self.numericValue = numericValue
        self.subtitle = subtitle
        self.badge = badge
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badge {
                    StatusBadge(badge.label, tone: badge.tone)
                }
            }

            Text(value)
                .font(AssistantTheme.Typography.tileMetric)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(numericValue.map { .numericText(value: $0) } ?? .numericText())

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: AssistantTheme.Layout.tileRadius, padding: 14)
    }
}

// MARK: - 6. Neutral Window Canvas Backdrop

public struct AssistantCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init(accent: Color = .accentColor) {}

    public var body: some View {
        AssistantTheme.Colors.canvasBackground(colorScheme)
            .ignoresSafeArea()
    }
}

// MARK: - 7. Window Configurator (Preserves Native macOS 26+ Chrome)

public struct AssistantWindowConfigurator: NSViewRepresentable {
    private let minSize: NSSize
    private let appearance: AssistantAppearance

    public init(minSize: NSSize = NSSize(width: 940, height: 640), appearance: AssistantAppearance = .system) {
        self.minSize = minSize
        self.appearance = appearance
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        Task { @MainActor in
            configureWindow(view.window)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        Task { @MainActor in
            configureWindow(nsView.window)
        }
    }

    @MainActor
    private func configureWindow(_ window: NSWindow?) {
        appearance.applyToAppKit()
        guard let window else { return }
        window.minSize = minSize
        window.tabbingMode = .disallowed
        let effective = (window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        window.backgroundColor = effective
            ? NSColor(calibratedRed: 0.063, green: 0.071, blue: 0.086, alpha: 1.0)
            : NSColor.underPageBackgroundColor
    }
}

// MARK: - 8. Unified Chart Surface Modifier

public extension View {
    func assistantChartSurface(height: CGFloat = 240) -> some View {
        self
            .frame(height: height)
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AssistantTheme.Colors.hairline)
                    AxisValueLabel()
                        .font(AssistantTheme.Typography.monoCaption)
                        .foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .chartForegroundStyleScale(range: AssistantTheme.Colors.chartPalette)
    }
}
