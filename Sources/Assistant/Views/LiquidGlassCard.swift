import SwiftUI

public struct LiquidGlassCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    private let isActive: Bool
    private let cornerRadius: CGFloat
    private let content: Content

    public init(
        isActive: Bool = false,
        accentColor: Color = .clear,
        cornerRadius: CGFloat = 12,
        @ViewBuilder content: () -> Content
    ) {
        self.isActive = isActive
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(shape.fill(AssistantTheme.Colors.popoverCardFill(colorScheme, isActive: isActive)))
            .overlay(shape.strokeBorder(AssistantTheme.Colors.popoverCardBorder(colorScheme, isActive: isActive), lineWidth: 0.5))
    }
}
