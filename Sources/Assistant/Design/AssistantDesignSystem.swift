import AppKit
import Charts
import SwiftUI

// MARK: - 1. Appearance Mode (System / Light / Dark)

public enum AssistantAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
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

// MARK: - 2. Theme Tokens (Colors, Typography, Layout)

public enum AssistantTheme {

    public enum Layout {
        public static let sidebarMinWidth: CGFloat = 210
        public static let sidebarIdealWidth: CGFloat = 236
        public static let sidebarMaxWidth: CGFloat = 276

        public static let pagePadding: CGFloat = 24
        public static let sectionSpacing: CGFloat = 20
        public static let gridSpacing: CGFloat = 14
        public static let cardPadding: CGFloat = 16

        public static let cardRadius: CGFloat = 18
        public static let tileRadius: CGFloat = 14
        public static let innerRadius: CGFloat = 10
        public static let glassGroupSpacing: CGFloat = 10
    }

    public enum Colors {
        public static let positive = Color.green
        public static let warning = Color.orange
        public static let critical = Color.red
        public static let info = Color.blue

        public static let aiUsageAccent = Color.indigo
        public static let macCleanerAccent = Color.teal
        public static let selectionGold = Color(red: 0.80, green: 0.64, blue: 0.24)
        public static let neutralAccent = Color.accentColor

        public static let hairline = Color(nsColor: .separatorColor).opacity(0.45)
        public static let subtleFill = Color(nsColor: .quaternaryLabelColor).opacity(0.18)

        public static let chartPalette: [Color] = [
            .indigo, .teal, .blue, .orange, .purple, .mint, .pink
        ]

        public static func specularStroke(for scheme: ColorScheme) -> LinearGradient {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color.white.opacity(0.24), Color.white.opacity(0.06), Color.white.opacity(0.02)]
                    : [Color.white.opacity(0.85), Color.black.opacity(0.06), Color.black.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    public enum Typography {
        public static let pageTitle: Font = .system(size: 24, weight: .semibold, design: .default)
        public static let sectionHeader: Font = .system(size: 12, weight: .semibold, design: .default)
        public static let cardTitle: Font = .system(size: 15, weight: .semibold, design: .default)
        public static let body: Font = .system(size: 13, weight: .regular, design: .default)
        public static let caption: Font = .system(size: 11, weight: .medium, design: .default)

        public static let heroMetric: Font = .system(size: 42, weight: .bold, design: .rounded).monospacedDigit()
        public static let tileMetric: Font = .system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()
        public static let compactMetric: Font = .system(size: 15, weight: .semibold, design: .rounded).monospacedDigit()

        public static let monoValue: Font = .system(size: 12, weight: .medium, design: .monospaced).monospacedDigit()
        public static let monoCaption: Font = .system(size: 11, weight: .regular, design: .monospaced).monospacedDigit()
    }
}

// MARK: - 3. Glass Container Wrapper (macOS 26 GlassEffectContainer + Fallback)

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

// MARK: - 4. Reusable Liquid Glass Surface Modifiers

private struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let padding: CGFloat
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let padded = content.padding(padding)

        if #available(macOS 26.0, *) {
            let baseGlass: Glass = {
                var g: Glass = .regular
                if let tint { g = g.tint(tint.opacity(colorScheme == .dark ? 0.14 : 0.08)) }
                if interactive { g = g.interactive() }
                return g
            }()
            padded
                .glassEffect(baseGlass, in: shape)
                .overlay(shape.strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.5))
        } else {
            padded
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if let tint {
                                shape.fill(tint.opacity(colorScheme == .dark ? 0.08 : 0.05))
                            }
                        }
                }
                .overlay(shape.strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.75))
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07),
                    radius: 12, x: 0, y: 4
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
                .overlay(shape.strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.75))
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
    func glassCard(
        cornerRadius: CGFloat = AssistantTheme.Layout.cardRadius,
        padding: CGFloat = AssistantTheme.Layout.cardPadding,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding, tint: tint, interactive: interactive))
    }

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

// MARK: - 5. Reusable Components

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
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(title)
                        .font(AssistantTheme.Typography.sectionHeader)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .tracking(0.5)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(AssistantTheme.Typography.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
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
}

public struct StatusBadge: View {
    private let label: String
    private let tone: StatusTone
    private let systemImage: String?

    public init(_ label: String, tone: StatusTone = .neutral, systemImage: String? = nil) {
        self.label = label
        self.tone = tone
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            } else {
                Circle()
                    .fill(tone.color)
                    .frame(width: 6, height: 6)
            }
            Text(label)
                .font(AssistantTheme.Typography.caption.monospacedDigit())
        }
        .foregroundStyle(tone == .neutral ? Color.primary : tone.color)
        .glassPill(
            tint: tone == .neutral ? nil : tone.color,
            interactive: false,
            horizontalPadding: 9,
            verticalPadding: 4
        )
    }
}

public struct GlassMetricTile: View {
    private let title: String
    private let value: String
    private let numericValue: Double?
    private let subtitle: String?
    private let systemImage: String
    private let accent: Color
    private let badge: (label: String, tone: StatusTone)?
    private let interactive: Bool

    public init(
        title: String,
        value: String,
        numericValue: Double? = nil,
        subtitle: String? = nil,
        systemImage: String,
        accent: Color = .accentColor,
        badge: (label: String, tone: StatusTone)? = nil,
        interactive: Bool = false
    ) {
        self.title = title
        self.value = value
        self.numericValue = numericValue
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accent = accent
        self.badge = badge
        self.interactive = interactive
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text(title)
                    .font(AssistantTheme.Typography.caption)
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
                    .font(AssistantTheme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(
            cornerRadius: AssistantTheme.Layout.tileRadius,
            padding: 14,
            tint: accent,
            interactive: interactive
        )
    }
}

public extension View {
    static func glassSectionHeader(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil
    ) -> GlassSectionHeader<EmptyView> {
        GlassSectionHeader(title, subtitle: subtitle, systemImage: systemImage)
    }

    static func statusBadge(
        _ label: String,
        tone: StatusTone = .neutral,
        systemImage: String? = nil
    ) -> StatusBadge {
        StatusBadge(label, tone: tone, systemImage: systemImage)
    }
}

// MARK: - 6. Adaptive Canvas Backdrop

public struct AssistantCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    private let accent: Color

    public init(accent: Color = .accentColor) {
        self.accent = accent
    }

    public var body: some View {
        ZStack {
            Rectangle().fill(.windowBackground)

            RadialGradient(
                colors: [
                    accent.opacity(colorScheme == .dark ? 0.14 : 0.08),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 560
            )
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 7. Safe Window Configurator (Preserves macOS 26+ Native Chrome)

public struct AssistantWindowConfigurator: NSViewRepresentable {
    private let minSize: NSSize
    private let appearance: AssistantAppearance

    public init(minSize: NSSize = NSSize(width: 980, height: 660), appearance: AssistantAppearance = .system) {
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
    }
}

// MARK: - 8. Unified Chart Surface Modifier

public extension View {
    func assistantChartSurface(height: CGFloat = 240) -> some View {
        self
            .frame(height: height)
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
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
