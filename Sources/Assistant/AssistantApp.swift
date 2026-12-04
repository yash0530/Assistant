import Cocoa
import Foundation
import SwiftUI

@main
struct AssistantApp {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--dump") || CommandLine.arguments.contains("--test") {
            let claude = ClaudeCollector().collect()
            let agy = AGYCollector().collect()
            let kiro = KiroCollector().collect()

            print("=== ASSISTANT TELEMETRY ===")
            print("Claude: running=\(claude.process.isRunning), pid=\(claude.process.pid ?? 0), model=\(claude.model), 5h=\(claude.fiveHourRemainingPct ?? 0)% rem (\(claude.isExhausted ? "EXHAUSTED" : "OK")), resets=\(claude.resetsInString ?? "none"), 7d=\(claude.sevenDayRemainingPct ?? 0)% rem (\(claude.sevenDayResetsInString ?? "")), credits=$\(claude.remainingDollars ?? 0), asOf=\(claude.dataAsOf.map { "\($0)" } ?? "none"), error=\(claude.fetchError ?? "none"), stale=\(claude.staleLabel ?? "no")")
            print("AGY: running=\(agy.process.isRunning), model=\(agy.model), plan=\(agy.planTier), geminiWeekly=\(agy.geminiWeeklyRemainingPct)% rem (\(agy.geminiWeeklyResetString)), gemini5h=\(agy.geminiFiveHourRemainingPct)% rem (\(agy.geminiFiveHourResetString)), claudeGptWeekly=\(agy.claudeGptWeeklyRemainingPct)% rem")
            print("Kiro: running=\(kiro.process.isRunning), pid=\(kiro.process.pid ?? 0), model=\(kiro.model), plan=\(kiro.planTier), credits=\(kiro.creditsUsed)/\(kiro.creditsTotal) (\(kiro.creditsRemainingPct)% rem, \(kiro.isExhausted ? "EXHAUSTED" : "OK")), resets=\(kiro.resetsOnString)")
            print("===========================")
            exit(0)
        }

        if CommandLine.arguments.contains("--usage-summary") {
            let report = UsageAnalyticsEngine.shared.query(start: nil, end: nil, forceRefresh: true)
            var byProv: [String: (inTok: Int64, cacheR: Int64, cacheW: Int64, outTok: Int64, thinkTok: Int64, calls: Int64, credits: Double, val: Double)] = [:]
            for r in report.dailyBreakdown {
                var cur = byProv[r.provider] ?? (0, 0, 0, 0, 0, 0, 0, 0)
                cur.inTok += r.inputTokens
                cur.cacheR += r.cacheReadTokens
                cur.cacheW += r.cacheWriteTokens
                cur.outTok += r.outputTokens
                cur.thinkTok += r.thinkingTokens
                cur.calls += r.calls
                cur.credits += r.credits
                cur.val += r.valueUSD
                byProv[r.provider] = cur
            }
            print("=== USAGE SUMMARY (\(report.range.start) .. \(report.range.end)) ===")
            print("Indexed files=\(report.indexStats.indexedFiles), reparsed=\(report.indexStats.reparsedFiles), time=\(report.indexStats.indexDurationMs)ms")
            print("Available span: \(report.range.availableMinDay) .. \(report.range.availableMaxDay)")
            for k in byProv.keys.sorted() {
                let v = byProv[k]!
                let totalM = Double(v.inTok + v.cacheR + v.cacheW + v.outTok) / 1e6
                print(String(format: "  %-12s calls=%6d in=%.2fM cacheR=%.2fM cacheW=%.2fM out=%.2fM (think=%.2fM) total=%.2fM credits=%.2f val=$%.2f", (k as NSString).utf8String ?? "", v.calls, Double(v.inTok)/1e6, Double(v.cacheR)/1e6, Double(v.cacheW)/1e6, Double(v.outTok)/1e6, Double(v.thinkTok)/1e6, totalM, v.credits, v.val))
            }
            exit(0)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
