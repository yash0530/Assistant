import SwiftUI

public struct LiquidGlassCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    private let isActive: Bool
    private let accentColor: Color
    private let cornerRadius: CGFloat
    private let content: Content

    public init(
        isActive: Bool = false,
        accentColor: Color = .clear,
        cornerRadius: CGFloat = 12,
        @ViewBuilder content: () -> Content
    ) {
        self.isActive = isActive
        self.accentColor = accentColor
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let inner = content
            .padding(.horizontal, 12)
            .padding(.vertical, 9.5)

        if #available(macOS 26.0, *) {
            let glass: Glass = {
                if isActive && accentColor != .clear {
                    return .regular.tint(accentColor.opacity(colorScheme == .dark ? 0.14 : 0.08))
                }
                return .regular
            }()
            inner
                .glassEffect(glass, in: shape)
                .overlay(shape.strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.5))
        } else {
            inner
                .background(
                    ZStack {
                        shape.fill(colorScheme == .dark
                            ? Color.white.opacity(isActive ? 0.075 : 0.055)
                            : Color.white.opacity(isActive ? 0.72 : 0.54))

                        if isActive && accentColor != .clear {
                            shape.fill(
                                LinearGradient(
                                    colors: [accentColor.opacity(colorScheme == .dark ? 0.06 : 0.05), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                )
                .overlay(shape.strokeBorder(AssistantTheme.Colors.specularStroke(for: colorScheme), lineWidth: 0.75))
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.05),
                    radius: colorScheme == .dark ? 3 : 2,
                    x: 0,
                    y: colorScheme == .dark ? 1.5 : 1
                )
        }
    }
}
