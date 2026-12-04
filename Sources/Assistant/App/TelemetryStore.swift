import Foundation
import SwiftUI
import Combine

@MainActor
public final class TelemetryStore: ObservableObject {
    @Published public var telemetry: LLMOverallTelemetry
    @Published public var isRefreshing: Bool = false

    private let claudeCollector = ClaudeCollector()
    private let agyCollector = AGYCollector()
    private let kiroCollector = KiroCollector()

    private var timer: AnyCancellable?

    public init() {
        // Fast synchronous initial collect so telemetry is fully populated on load with zero glitch
        let claude = claudeCollector.collect(forceLive: false)
        // Headless query is skipped here (it can block ~3s); the refresh kicked off below handles stale caches.
        let agy = agyCollector.collect(forceLive: false, allowHeadless: false)
        let kiro = kiroCollector.collect()

        self.telemetry = LLMOverallTelemetry(
            claude: claude,
            agy: agy,
            kiro: kiro,
            lastUpdated: Date()
        )

        startTimer()
        refresh(force: false)
    }

    public func startTimer() {
        timer?.cancel()
        timer = Timer.publish(every: 4.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refresh(force: false)
            }
    }

    public func refresh(force: Bool = false) {
        guard !isRefreshing else { return }
        isRefreshing = true

        Task.detached(priority: .userInitiated) { [claudeCollector, agyCollector, kiroCollector] in
            let claude = claudeCollector.collect(forceLive: force)
            let agy = agyCollector.collect(forceLive: force)
            let kiro = kiroCollector.collect(forceLive: force)

            let updated = LLMOverallTelemetry(
                claude: claude,
                agy: agy,
                kiro: kiro,
                lastUpdated: Date()
            )

            await MainActor.run {
                self.telemetry = updated
                self.isRefreshing = false
            }
        }
    }
}
