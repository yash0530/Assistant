import SwiftUI

public struct PrecisionProgressBar: View {
    @Environment(\.colorScheme) private var colorScheme

    public let label: String
    public let remainingPercent: Double
    /// False when usage is unknown (e.g. window reset but no fresh data yet): renders "—" and an empty bar.
    public let isKnown: Bool
    public let resetText: String?
    public let baseTint: Color
    public let trailingTint: Color?

    private static let lowGradientStart = Color(red: 0.96, green: 0.50, blue: 0.14)
    private static let lowGradientEnd = Color(red: 1.00, green: 0.70, blue: 0.24)

    public init(
        label: String,
        remainingPercent: Double?,
        resetText: String? = nil,
        baseTint: Color = .blue,
        trailingTint: Color? = nil
    ) {
        self.label = label
        self.isKnown = remainingPercent != nil
        self.remainingPercent = max(0, min(100, remainingPercent ?? 0))
        self.resetText = resetText
        self.baseTint = baseTint
        self.trailingTint = trailingTint
    }

    private var isExhausted: Bool {
        isKnown && remainingPercent <= 0.001
    }

    private var isLow: Bool {
        isKnown && !isExhausted && remainingPercent < 20.0
    }

    private var exhaustedColor: Color {
        colorScheme == .dark
            ? Color(red: 1.00, green: 0.43, blue: 0.40)
            : Color(red: 0.80, green: 0.14, blue: 0.14)
    }

    private var lowTextColor: Color {
        colorScheme == .dark
            ? Color(red: 1.00, green: 0.70, blue: 0.26)
            : Color(red: 0.74, green: 0.40, blue: 0.00)
    }

    private var percentTextColor: Color {
        if !isKnown {
            return AssistantTheme.Colors.popoverTertiaryText(colorScheme)
        }
        if isExhausted {
            return exhaustedColor
        } else if isLow {
            return lowTextColor
        }
        return .primary
    }

    private var trackFill: Color {
        if isExhausted {
            return exhaustedColor.opacity(colorScheme == .dark ? 0.24 : 0.14)
        }
        return colorScheme == .dark ? Color.white.opacity(0.13) : Color.black.opacity(0.095)
    }

    private var trackStroke: Color {
        if isExhausted {
            return exhaustedColor.opacity(0.45)
        }
        return Color.primary.opacity(0.06)
    }

    private var trackStrokeWidth: CGFloat {
        isExhausted ? 0.75 : 0.5
    }

    private var barGradient: LinearGradient {
        if isLow {
            return LinearGradient(
                colors: [Self.lowGradientStart, Self.lowGradientEnd],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        return LinearGradient(
            colors: [baseTint, trailingTint ?? baseTint],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var glowColor: Color {
        isLow ? Self.lowGradientEnd : (trailingTint ?? baseTint)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4.5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(AssistantTheme.Colors.popoverSecondaryText(colorScheme))

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    Text(isKnown ? String(format: "%.0f%% left", remainingPercent) : "— left")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(percentTextColor)

                    if let reset = resetText, !reset.isEmpty {
                        Text("·")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.32) : Color.black.opacity(0.28))

                        Text(reset)
                            .font(.system(size: 11, weight: .regular).monospacedDigit())
                            .foregroundStyle(AssistantTheme.Colors.popoverTertiaryText(colorScheme))
                            .lineLimit(1)
                    }
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(trackFill)
                        .overlay(
                            Capsule()
                                .strokeBorder(trackStroke, lineWidth: trackStrokeWidth)
                        )
                        .frame(height: 6)

                    if isKnown && remainingPercent > 0.001 {
                        Capsule()
                            .fill(barGradient)
                            .shadow(
                                color: colorScheme == .dark ? glowColor.opacity(0.22) : .clear,
                                radius: 2,
                                x: 0,
                                y: 0
                            )
                            .frame(width: max(6, geo.size.width * CGFloat(remainingPercent / 100.0)), height: 6)
                            .animation(.easeInOut(duration: 0.35), value: remainingPercent)
                    }
                }
            }
            .frame(height: 6)
        }
    }
}
