import SwiftUI

/// Unified navigation destinations across the single Assistant desktop window.
public enum AssistantRoute: Hashable, Sendable {
    case usage
    case cleanerOverview
    case cleanerScan(ScanType)

    public var title: String {
        switch self {
        case .usage: "Usage & ROI"
        case .cleanerOverview: "Disk Overview"
        case .cleanerScan(let type): type.title
        }
    }

    public var systemImage: String {
        switch self {
        case .usage: "chart.bar.xaxis"
        case .cleanerOverview: "gauge.with.dots.needle.bottom.50percent"
        case .cleanerScan(let type): type.symbolName
        }
    }

    public var accentColor: Color {
        switch self {
        case .usage: AssistantTheme.Colors.aiUsageAccent
        case .cleanerOverview, .cleanerScan: AssistantTheme.Colors.macCleanerAccent
        }
    }

    public var isCleanerRoute: Bool {
        switch self {
        case .usage: false
        case .cleanerOverview, .cleanerScan: true
        }
    }
}
