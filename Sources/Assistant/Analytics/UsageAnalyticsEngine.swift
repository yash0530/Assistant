import Darwin
import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

// MARK: - API Response Models

public struct UsageIndexStats: Codable, Sendable {
    public let indexedFiles: Int
    public let reparsedFiles: Int
    public let lastIndexedAt: String
    public let indexDurationMs: Int
}

public struct UsageRangeInfo: Codable, Sendable {
    public let start: String
    public let end: String
    public let days: Int
    public let availableMinDay: String
    public let availableMaxDay: String
}

public struct DailyModelUsageRow: Codable, Sendable {
    public let day: String
    public let provider: String
    public let providerLabel: String
    public let modelId: String
    public let displayName: String
    public let family: String
    public let inputTokens: Int64
    public let cacheReadTokens: Int64
    public let cacheWriteTokens: Int64
    public let cacheWrite1hTokens: Int64
    public let outputTokens: Int64
    public let thinkingTokens: Int64
    public let cachedOutputTokens: Int64
    public let totalTokens: Int64
    public let calls: Int64
    public let credits: Double
    public let valueUSD: Double
    public let cacheSavingsUSD: Double
    public let isEstimated: Bool
}

public struct ProviderFirstSeen: Codable, Sendable {
    public let provider: String
    public let firstDay: String
    public let lastDay: String
}

public struct HeatmapDayRow: Codable, Sendable {
    public let day: String
    public let totalTokens: Int64
    public let valueUSD: Double
    public let calls: Int64
    public let claudeTokens: Int64
    public let agyTokens: Int64
    public let neonTokens: Int64
    public let kiroTokens: Int64
}

public struct UsageReport: Codable, Sendable {
    public let range: UsageRangeInfo
    public let indexStats: UsageIndexStats
    public let dailyBreakdown: [DailyModelUsageRow]
    public let heatmapYear: [HeatmapDayRow]
    public let providerSpans: [ProviderFirstSeen]
    public let pricing: PricingConfiguration
}

// MARK: - Protobuf Wire Reader (Antigravity steps.metadata & gen_metadata.data)

private enum ProtoReader {
    static func readVarint(_ buf: UnsafeBufferPointer<UInt8>, _ pos: inout Int) -> UInt64? {
        var val: UInt64 = 0
        var shift: UInt64 = 0
        let count = buf.count
        while pos < count {
            let b = buf[pos]
            pos += 1
            val |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 {
                return val
            }
            shift += 7
            if shift >= 64 { return nil }
        }
        return nil
    }

    static func parseStepMetadata(_ data: Data) -> (timestampSec: Int64?, modelUsage: AGYProtoUsage?) {
        return data.withUnsafeBytes { rawBuf -> (Int64?, AGYProtoUsage?) in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return (nil, nil) }
            let buf = UnsafeBufferPointer(start: base, count: rawBuf.count)
            var pos = 0
            var ts: Int64?
            var usage: AGYProtoUsage?

            while pos < buf.count {
                guard let tag = readVarint(buf, &pos) else { break }
                let fieldNum = tag >> 3
                let wireType = tag & 0x07

                switch wireType {
                case 0:
                    guard readVarint(buf, &pos) != nil else { return (ts, usage) }
                case 1:
                    if pos + 8 > buf.count { return (ts, usage) }
                    pos += 8
                case 2:
                    guard let len64 = readVarint(buf, &pos) else { return (ts, usage) }
                    let len = Int(clamping: len64)
                    if len < 0 || pos + len > buf.count { return (ts, usage) }
                    let slice = UnsafeBufferPointer(start: base.advanced(by: pos), count: len)
                    pos += len
                    if fieldNum == 1, ts == nil {
                        ts = parseTimestampFirstField(slice)
                    } else if fieldNum == 9 {
                        usage = parseModelUsageStats(slice)
                    }
                case 5:
                    if pos + 4 > buf.count { return (ts, usage) }
                    pos += 4
                default:
                    return (ts, usage)
                }
            }
            return (ts, usage)
        }
    }

    /// Parses `gen_metadata.data` -> top-level field 1 -> field 4 (`ModelUsageStats`).
    static func parseGenMetadata(_ data: Data) -> AGYProtoUsage? {
        return data.withUnsafeBytes { rawBuf -> AGYProtoUsage? in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return nil }
            let buf = UnsafeBufferPointer(start: base, count: rawBuf.count)
            var pos = 0

            while pos < buf.count {
                guard let tag = readVarint(buf, &pos) else { return nil }
                let fn = tag >> 3
                let wt = tag & 0x07
                switch wt {
                case 0:
                    guard readVarint(buf, &pos) != nil else { return nil }
                case 1:
                    if pos + 8 > buf.count { return nil }
                    pos += 8
                case 2:
                    guard let len64 = readVarint(buf, &pos) else { return nil }
                    let len = Int(clamping: len64)
                    if len < 0 || pos + len > buf.count { return nil }
                    let slice = UnsafeBufferPointer(start: base.advanced(by: pos), count: len)
                    pos += len
                    if fn == 1 {
                        if let usage = parseGenMetadataInner(slice) {
                            return usage
                        }
                    }
                case 5:
                    if pos + 4 > buf.count { return nil }
                    pos += 4
                default:
                    return nil
                }
            }
            return nil
        }
    }

    private static func parseGenMetadataInner(_ buf: UnsafeBufferPointer<UInt8>) -> AGYProtoUsage? {
        var pos = 0
        while pos < buf.count {
            guard let tag = readVarint(buf, &pos) else { return nil }
            let fn = tag >> 3
            let wt = tag & 0x07
            switch wt {
            case 0:
                guard readVarint(buf, &pos) != nil else { return nil }
            case 1:
                if pos + 8 > buf.count { return nil }
                pos += 8
            case 2:
                guard let len64 = readVarint(buf, &pos) else { return nil }
                let len = Int(clamping: len64)
                if len < 0 || pos + len > buf.count { return nil }
                let slice = UnsafeBufferPointer(start: buf.baseAddress!.advanced(by: pos), count: len)
                pos += len
                if fn == 4 {
                    return parseModelUsageStats(slice)
                }
            case 5:
                if pos + 4 > buf.count { return nil }
                pos += 4
            default:
                return nil
            }
        }
        return nil
    }

    private static func parseTimestampFirstField(_ buf: UnsafeBufferPointer<UInt8>) -> Int64? {
        var pos = 0
        while pos < buf.count {
            guard let tag = readVarint(buf, &pos) else { return nil }
            let fn = tag >> 3
            let wt = tag & 0x07
            if wt == 0 {
                guard let v = readVarint(buf, &pos) else { return nil }
                if fn == 1 { return Int64(bitPattern: v) }
            } else if wt == 2 {
                guard let l = readVarint(buf, &pos) else { return nil }
                let len = Int(clamping: l)
                if pos + len > buf.count { return nil }
                pos += len
            } else if wt == 1 {
                if pos + 8 > buf.count { return nil }
                pos += 8
            } else if wt == 5 {
                if pos + 4 > buf.count { return nil }
                pos += 4
            } else {
                return nil
            }
        }
        return nil
    }

    private static func parseModelUsageStats(_ buf: UnsafeBufferPointer<UInt8>) -> AGYProtoUsage? {
        var pos = 0
        var stats = AGYProtoUsage()
        var hasModel = false

        while pos < buf.count {
            guard let tag = readVarint(buf, &pos) else { break }
            let fn = tag >> 3
            let wt = tag & 0x07
            switch wt {
            case 0:
                guard let v = readVarint(buf, &pos) else { return hasModel ? stats : nil }
                let iv = Int64(bitPattern: v)
                switch fn {
                case 1:
                    stats.modelEnumId = Int(clamping: iv)
                    hasModel = true
                case 2:
                    stats.inputTokens = max(0, iv)
                case 3:
                    stats.outputTokens = max(0, iv)
                case 4:
                    stats.cacheWriteTokens = max(0, iv)
                case 5:
                    stats.cacheReadTokens = max(0, iv)
                case 6:
                    stats.apiProvider = Int(clamping: iv)
                case 9:
                    // Field 9 in exa.codeium_common_pb.ModelUsageStats is thinking_output_tokens
                    stats.thinkingOutputTokens = max(0, iv)
                case 10:
                    // Field 10 in exa.codeium_common_pb.ModelUsageStats is response_output_tokens
                    stats.responseOutputTokens = max(0, iv)
                default:
                    break
                }
            case 2:
                guard let l = readVarint(buf, &pos) else { return hasModel ? stats : nil }
                let len = Int(clamping: l)
                if len < 0 || pos + len > buf.count { return hasModel ? stats : nil }
                if fn == 11, len > 0, let base = buf.baseAddress {
                    let s = String(bytes: UnsafeBufferPointer(start: base.advanced(by: pos), count: len), encoding: .utf8)
                    if let s, !s.isEmpty {
                        stats.responseId = s
                    }
                }
                pos += len
            case 1:
                if pos + 8 > buf.count { return hasModel ? stats : nil }
                pos += 8
            case 5:
                if pos + 4 > buf.count { return hasModel ? stats : nil }
                pos += 4
            default:
                return hasModel ? stats : nil
            }
        }
        return hasModel ? stats : nil
    }
}

private struct AGYProtoUsage {
    var modelEnumId: Int = 0
    var inputTokens: Int64 = 0
    var outputTokens: Int64 = 0
    var cacheWriteTokens: Int64 = 0
    var cacheReadTokens: Int64 = 0
    var apiProvider: Int = 0
    var thinkingOutputTokens: Int64 = 0
    var responseOutputTokens: Int64 = 0
    var responseId: String = ""
}

private struct UsageTupleKey: Hashable {
    let inputTokens: Int64
    let cacheReadTokens: Int64
    let outputTokens: Int64
}

// MARK: - Internal Indexing Types

private struct DailyBucketKey: Hashable {
    let day: String
    let provider: String
    let modelId: String
}

private struct DailyBucketAcc {
    var displayName: String
    var family: String
    var inputTokens: Int64 = 0
    var cacheReadTokens: Int64 = 0
    var cacheWriteTokens: Int64 = 0
    var cacheWrite1hTokens: Int64 = 0
    var outputTokens: Int64 = 0
    var thinkingTokens: Int64 = 0
    var cachedOutputTokens: Int64 = 0
    var calls: Int64 = 0
    var credits: Double = 0.0
    var isEstimated: Bool = false
}

private struct ClaudeTurn {
    let turnKey: String
    let day: String
    let provider: String
    let modelId: String
    let displayName: String
    let family: String
    let inputTokens: Int64
    let cacheReadTokens: Int64
    let cacheWriteTokens: Int64
    let cacheWrite1hTokens: Int64
    let outputTokens: Int64
    let thinkingTokens: Int64

    var totalWeight: Int64 { inputTokens + cacheReadTokens + cacheWriteTokens + outputTokens }
}

private struct ClaudeCostDeltaCandidate {
    let costKey: String
    let day: String
    let provider: String
    let modelId: String
    let displayName: String
    let family: String
    let inputTokens: Int64
    let cacheReadTokens: Int64
    let cacheWriteTokens: Int64
    let outputTokens: Int64
    let sessionId: String?
}

private struct LMStudioTurnRecord {
    let day: String
    let modelId: String
    let displayName: String
    let totalInput: Int64
    let cacheRead: Int64
    let outputTokens: Int64
}

private struct ParsedFileResult {
    let path: String
    let mtime: Double
    let size: Int64
    let provider: String
    let rows: [(key: DailyBucketKey, acc: DailyBucketAcc)]
    let claudeTurns: [ClaudeTurn]
    let claudeCostDeltas: [ClaudeCostDeltaCandidate]
    let lmStudioTurns: [LMStudioTurnRecord]
    let discoveredModels: [Int: String]
}

private struct FileCandidate {
    let path: String
    let url: URL
    let auxURL: URL?
    let mtime: Double
    let size: Int64
    let provider: String
}

// MARK: - Analytics Engine

public final class UsageAnalyticsEngine: @unchecked Sendable {
    public static let shared = UsageAnalyticsEngine()

    private let syncQueue = DispatchQueue(label: "com.assistant.app.analytics", qos: .userInitiated)
    private var lastIndexTime: Date = .distantPast
    private var lastIndexDurationMs: Int = 0
    private var lastIndexedFileCount: Int = 0

    private static var indexDBURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("llm-track", isDirectory: true)
            .appendingPathComponent("usage_index.sqlite3")
    }

    public init() {}

    public func query(start: String?, end: String?, forceRefresh: Bool = false) -> UsageReport {
        return syncQueue.sync {
            let pricing = PricingStore.shared.load()
            let reparsed = self.refreshIndexIfNeededLocked(forceRefresh: forceRefresh)

            let db = self.openIndexDB()
            defer { if let db { sqlite3_close(db) } }

            let today = Self.dayString(from: Date())
            let (minDay, maxDay) = db.flatMap { self.queryMinMaxDays(db: $0) } ?? (today, today)
            let isAll = (start == "all" || end == "all")
            let resolvedEnd = isAll ? max(maxDay, today) : (end?.isEmpty == false ? end! : today)
            var resolvedStart = isAll ? minDay : (start?.isEmpty == false ? start! : Self.addDays(-29, to: resolvedEnd))
            if resolvedStart > resolvedEnd {
                resolvedStart = resolvedEnd
            }
            let totalDays = max(1, Self.daysBetween(resolvedStart, resolvedEnd) + 1)

            let rawRows = db.map { self.queryDailyRows(db: $0, start: resolvedStart, end: resolvedEnd) } ?? []
            var pricedRows: [DailyModelUsageRow] = []
            pricedRows.reserveCapacity(rawRows.count)

            for row in rawRows {
                let cost = pricing.estimateCostUSD(
                    provider: row.provider,
                    modelId: row.modelId,
                    family: row.family,
                    inputTokens: row.inputTokens,
                    cacheReadTokens: row.cacheReadTokens,
                    cacheWriteTokens: row.cacheWriteTokens,
                    cacheWrite1hTokens: row.cacheWrite1hTokens,
                    outputTokens: row.outputTokens,
                    credits: row.credits
                )
                let totalTok = row.inputTokens + row.cacheReadTokens + row.cacheWriteTokens + row.outputTokens
                pricedRows.append(DailyModelUsageRow(
                    day: row.day,
                    provider: row.provider,
                    providerLabel: Self.providerLabel(row.provider),
                    modelId: row.modelId,
                    displayName: row.displayName,
                    family: row.family,
                    inputTokens: row.inputTokens,
                    cacheReadTokens: row.cacheReadTokens,
                    cacheWriteTokens: row.cacheWriteTokens,
                    cacheWrite1hTokens: row.cacheWrite1hTokens,
                    outputTokens: row.outputTokens,
                    thinkingTokens: row.thinkingTokens,
                    cachedOutputTokens: row.cachedOutputTokens,
                    totalTokens: totalTok,
                    calls: row.calls,
                    credits: row.credits,
                    valueUSD: cost.valueUSD,
                    cacheSavingsUSD: cost.cacheSavingsUSD,
                    isEstimated: row.isEstimated
                ))
            }

            // Build 365-day heatmap ending at today (or maxDay if newer)
            let heatEnd = max(today, maxDay)
            let heatStart = Self.addDays(-364, to: heatEnd)
            let heatRaw = db.map { self.queryDailyRows(db: $0, start: heatStart, end: heatEnd) } ?? []
            var heatMap: [String: (tokens: Int64, value: Double, calls: Int64, claude: Int64, agy: Int64, neon: Int64, kiro: Int64)] = [:]
            for r in heatRaw {
                let cost = pricing.estimateCostUSD(
                    provider: r.provider,
                    modelId: r.modelId,
                    family: r.family,
                    inputTokens: r.inputTokens,
                    cacheReadTokens: r.cacheReadTokens,
                    cacheWriteTokens: r.cacheWriteTokens,
                    cacheWrite1hTokens: r.cacheWrite1hTokens,
                    outputTokens: r.outputTokens,
                    credits: r.credits
                )
                let tot = r.inputTokens + r.cacheReadTokens + r.cacheWriteTokens + r.outputTokens
                var entry = heatMap[r.day] ?? (0, 0.0, 0, 0, 0, 0, 0)
                entry.tokens += tot
                entry.value += cost.valueUSD
                entry.calls += r.calls
                if r.provider == "claude" { entry.claude += tot }
                else if r.provider == "antigravity" {
                    entry.agy += tot
                    if r.family == "Neon" || r.modelId.lowercased().contains("neon") || r.displayName.lowercased().contains("neon") {
                        entry.neon += tot
                    }
                } else if r.provider == "kiro" { entry.kiro += tot }
                heatMap[r.day] = entry
            }

            let heatmapYear = heatMap.keys.sorted().map { day -> HeatmapDayRow in
                let v = heatMap[day]!
                return HeatmapDayRow(
                    day: day,
                    totalTokens: v.tokens,
                    valueUSD: v.value,
                    calls: v.calls,
                    claudeTokens: v.claude,
                    agyTokens: v.agy,
                    neonTokens: v.neon,
                    kiroTokens: v.kiro
                )
            }

            let spans = db.map { self.queryProviderSpans(db: $0) } ?? []

            let isoFormatter = ISO8601DateFormatter()
            return UsageReport(
                range: UsageRangeInfo(
                    start: resolvedStart,
                    end: resolvedEnd,
                    days: totalDays,
                    availableMinDay: minDay,
                    availableMaxDay: maxDay
                ),
                indexStats: UsageIndexStats(
                    indexedFiles: lastIndexedFileCount,
                    reparsedFiles: reparsed,
                    lastIndexedAt: isoFormatter.string(from: lastIndexTime),
                    indexDurationMs: lastIndexDurationMs
                ),
                dailyBreakdown: pricedRows,
                heatmapYear: heatmapYear,
                providerSpans: spans,
                pricing: pricing
            )
        }
    }

    // MARK: - SQLite Index Store (Schema v3)

    private func openIndexDB() -> OpaquePointer? {
        let url = Self.indexDBURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        guard sqlite3_open_v2(url.path, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }

        sqlite3_busy_timeout(db, 3000)

        var currentVersion: Int32 = 0
        var verStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "PRAGMA user_version;", -1, &verStmt, nil) == SQLITE_OK {
            if sqlite3_step(verStmt) == SQLITE_ROW {
                currentVersion = sqlite3_column_int(verStmt, 0)
            }
            sqlite3_finalize(verStmt)
        }

        if currentVersion != 5 {
            let resetSQL = """
            DROP TABLE IF EXISTS daily_usage;
            DROP TABLE IF EXISTS indexed_files;
            DROP TABLE IF EXISTS ag_model_map;
            DROP TABLE IF EXISTS claude_seen_turns;
            DROP TABLE IF EXISTS claude_cost_deltas;
            DROP TABLE IF EXISTS lmstudio_turns;
            PRAGMA user_version = 5;
            """
            sqlite3_exec(db, resetSQL, nil, nil, nil)
        }

        let schemaSQL = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        CREATE TABLE IF NOT EXISTS indexed_files (
            path TEXT PRIMARY KEY,
            mtime REAL NOT NULL,
            size INTEGER NOT NULL,
            provider TEXT NOT NULL,
            archived INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS daily_usage (
            file_path TEXT NOT NULL,
            day TEXT NOT NULL,
            provider TEXT NOT NULL,
            model_id TEXT NOT NULL,
            display_name TEXT NOT NULL,
            family TEXT NOT NULL,
            input_tokens INTEGER NOT NULL,
            cache_read_tokens INTEGER NOT NULL,
            cache_write_tokens INTEGER NOT NULL,
            cache_write_1h_tokens INTEGER NOT NULL DEFAULT 0,
            output_tokens INTEGER NOT NULL,
            thinking_tokens INTEGER NOT NULL,
            cached_output_tokens INTEGER NOT NULL,
            calls INTEGER NOT NULL,
            credits REAL NOT NULL,
            is_estimated INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS claude_seen_turns (
            turn_key TEXT PRIMARY KEY,
            file_path TEXT NOT NULL,
            day TEXT NOT NULL,
            provider TEXT NOT NULL,
            model_id TEXT NOT NULL,
            display_name TEXT NOT NULL,
            family TEXT NOT NULL,
            input_tokens INTEGER NOT NULL,
            cache_read_tokens INTEGER NOT NULL,
            cache_write_tokens INTEGER NOT NULL,
            cache_write_1h_tokens INTEGER NOT NULL DEFAULT 0,
            output_tokens INTEGER NOT NULL,
            thinking_tokens INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS claude_cost_deltas (
            cost_key TEXT PRIMARY KEY,
            day TEXT NOT NULL,
            provider TEXT NOT NULL,
            model_id TEXT NOT NULL,
            display_name TEXT NOT NULL,
            family TEXT NOT NULL,
            input_tokens INTEGER NOT NULL,
            cache_read_tokens INTEGER NOT NULL,
            cache_write_tokens INTEGER NOT NULL,
            output_tokens INTEGER NOT NULL,
            calls INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS lmstudio_turns (
            file_path TEXT NOT NULL,
            day TEXT NOT NULL,
            model_id TEXT NOT NULL,
            display_name TEXT NOT NULL,
            total_input INTEGER NOT NULL,
            cache_read INTEGER NOT NULL,
            output_tokens INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS ag_model_map (
            model_enum INTEGER PRIMARY KEY,
            model_name TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_daily_day ON daily_usage(day);
        CREATE INDEX IF NOT EXISTS idx_daily_file ON daily_usage(file_path);
        CREATE INDEX IF NOT EXISTS idx_claude_day ON claude_seen_turns(day);
        CREATE INDEX IF NOT EXISTS idx_claude_file_model ON claude_seen_turns(file_path, model_id);
        CREATE INDEX IF NOT EXISTS idx_claude_provider_day ON claude_seen_turns(provider, day);
        CREATE INDEX IF NOT EXISTS idx_lms_day ON lmstudio_turns(day);
        CREATE INDEX IF NOT EXISTS idx_lms_file ON lmstudio_turns(file_path);
        """
        sqlite3_exec(db, schemaSQL, nil, nil, nil)
        return db
    }

    private func refreshIndexIfNeededLocked(forceRefresh: Bool) -> Int {
        if !forceRefresh && Date().timeIntervalSince(lastIndexTime) < 15.0 && lastIndexedFileCount > 0 {
            return 0
        }

        let startClock = DispatchTime.now()
        guard let db = openIndexDB() else { return 0 }
        defer { sqlite3_close(db) }

        // 1. Load existing indexed metadata & discovered AGY enum->name map
        var existingFiles: [String: (mtime: Double, size: Int64, provider: String, archived: Int)] = [:]
        var fStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT path, mtime, size, provider, archived FROM indexed_files;", -1, &fStmt, nil) == SQLITE_OK {
            while sqlite3_step(fStmt) == SQLITE_ROW {
                if let cPath = sqlite3_column_text(fStmt, 0),
                   let cProv = sqlite3_column_text(fStmt, 3) {
                    let path = String(cString: cPath)
                    let mtime = sqlite3_column_double(fStmt, 1)
                    let size = sqlite3_column_int64(fStmt, 2)
                    let prov = String(cString: cProv)
                    let archived = Int(sqlite3_column_int(fStmt, 4))
                    existingFiles[path] = (mtime, size, prov, archived)
                }
            }
            sqlite3_finalize(fStmt)
        }

        var agModelMap: [Int: String] = [:]
        var mStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT model_enum, model_name FROM ag_model_map;", -1, &mStmt, nil) == SQLITE_OK {
            while sqlite3_step(mStmt) == SQLITE_ROW {
                let eid = Int(sqlite3_column_int64(mStmt, 0))
                if let cName = sqlite3_column_text(mStmt, 1) {
                    agModelMap[eid] = String(cString: cName)
                }
            }
            sqlite3_finalize(mStmt)
        }

        // 2. Discover candidate files across all providers
        let candidates = discoverAllCandidates()
        var currentPaths = Set<String>()
        currentPaths.reserveCapacity(candidates.count)
        var dirty: [FileCandidate] = []
        var hasDirtyAGY = false

        for cand in candidates {
            currentPaths.insert(cand.path)
            if let prev = existingFiles[cand.path],
               prev.archived == 0,
               abs(prev.mtime - cand.mtime) < 0.001,
               prev.size == cand.size,
               !forceRefresh {
                continue
            }
            dirty.append(cand)
            if cand.provider == "antigravity" {
                hasDirtyAGY = true
            }
        }

        var deletedNonClaudePaths: [String] = []
        var prunedClaudePaths: [String] = []
        for (path, info) in existingFiles where !currentPaths.contains(path) {
            if info.provider == "claude" {
                if info.archived == 0 {
                    prunedClaudePaths.append(path)
                }
            } else {
                deletedNonClaudePaths.append(path)
            }
        }

        // If any Antigravity DBs need parsing (or map empty), enrich agModelMap from transcript.jsonl files
        if hasDirtyAGY || (agModelMap.isEmpty && candidates.contains { $0.provider == "antigravity" }) {
            let prevMap = agModelMap
            let transcriptEnumHints = scanAntigravityTranscriptHints(existingMap: agModelMap)
            var newlyDiscoveredIds: [Int] = []
            for (k, v) in transcriptEnumHints {
                if prevMap[k] == nil {
                    newlyDiscoveredIds.append(k)
                }
                agModelMap[k] = v
            }
            if !newlyDiscoveredIds.isEmpty {
                var legacyModelIds: [String] = []
                for eid in newlyDiscoveredIds {
                    legacyModelIds.append("agy-gemini-\(eid)")
                    legacyModelIds.append("agy-claude-\(eid)")
                }
                let placeholders = legacyModelIds.map { _ in "?" }.joined(separator: ",")
                var dirtyPaths = Set(dirty.map { $0.path })
                var upgStmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT DISTINCT file_path FROM daily_usage WHERE model_id IN (\(placeholders));", -1, &upgStmt, nil) == SQLITE_OK, let upgStmt {
                    for (idx, mid) in legacyModelIds.enumerated() {
                        sqlite3_bind_text(upgStmt, Int32(idx + 1), mid, -1, sqliteTransient)
                    }
                    while sqlite3_step(upgStmt) == SQLITE_ROW {
                        if let cP = sqlite3_column_text(upgStmt, 0) {
                            let path = String(cString: cP)
                            if !dirtyPaths.contains(path), let cand = candidates.first(where: { $0.path == path }) {
                                dirty.append(cand)
                                dirtyPaths.insert(path)
                            }
                        }
                    }
                    sqlite3_finalize(upgStmt)
                }
            }
        }

        // 3. Parse dirty files concurrently
        var parsedSlots = [ParsedFileResult?](repeating: nil, count: dirty.count)
        let capturedModelMap = agModelMap
        let slotsLock = NSLock()

        if !dirty.isEmpty {
            DispatchQueue.concurrentPerform(iterations: dirty.count) { idx in
                let cand = dirty[idx]
                let parsed = Self.parseCandidate(cand, agModelMap: capturedModelMap)
                if let parsed {
                    slotsLock.lock()
                    parsedSlots[idx] = parsed
                    slotsLock.unlock()
                }
            }
        }

        // 4. Commit additions/updates/archival in a single SQLite transaction
        if !dirty.isEmpty || !deletedNonClaudePaths.isEmpty || !prunedClaudePaths.isEmpty {
            sqlite3_exec(db, "BEGIN IMMEDIATE;", nil, nil, nil)

            var delDailyStmt: OpaquePointer?
            var delLmsStmt: OpaquePointer?
            var delFileStmt: OpaquePointer?
            var markArchivedStmt: OpaquePointer?
            var insFileStmt: OpaquePointer?
            var insDailyStmt: OpaquePointer?
            var upsertClaudeStmt: OpaquePointer?
            var insLmsStmt: OpaquePointer?

            sqlite3_prepare_v2(db, "DELETE FROM daily_usage WHERE file_path = ?;", -1, &delDailyStmt, nil)
            sqlite3_prepare_v2(db, "DELETE FROM lmstudio_turns WHERE file_path = ?;", -1, &delLmsStmt, nil)
            sqlite3_prepare_v2(db, "DELETE FROM indexed_files WHERE path = ?;", -1, &delFileStmt, nil)
            sqlite3_prepare_v2(db, "UPDATE indexed_files SET archived = 1 WHERE path = ?;", -1, &markArchivedStmt, nil)
            sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO indexed_files(path, mtime, size, provider, archived) VALUES(?, ?, ?, ?, 0);", -1, &insFileStmt, nil)
            sqlite3_prepare_v2(db, """
                INSERT INTO daily_usage(
                    file_path, day, provider, model_id, display_name, family,
                    input_tokens, cache_read_tokens, cache_write_tokens, cache_write_1h_tokens,
                    output_tokens, thinking_tokens, cached_output_tokens,
                    calls, credits, is_estimated
                ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, -1, &insDailyStmt, nil)

            sqlite3_prepare_v2(db, """
                INSERT INTO claude_seen_turns(
                    turn_key, file_path, day, provider, model_id, display_name, family,
                    input_tokens, cache_read_tokens, cache_write_tokens, cache_write_1h_tokens,
                    output_tokens, thinking_tokens
                ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(turn_key) DO UPDATE SET
                    file_path = excluded.file_path,
                    day = excluded.day,
                    provider = excluded.provider,
                    model_id = excluded.model_id,
                    display_name = excluded.display_name,
                    family = excluded.family,
                    input_tokens = excluded.input_tokens,
                    cache_read_tokens = excluded.cache_read_tokens,
                    cache_write_tokens = excluded.cache_write_tokens,
                    cache_write_1h_tokens = excluded.cache_write_1h_tokens,
                    output_tokens = excluded.output_tokens,
                    thinking_tokens = excluded.thinking_tokens
                WHERE excluded.output_tokens > claude_seen_turns.output_tokens
                   OR (excluded.output_tokens = claude_seen_turns.output_tokens
                       AND (excluded.input_tokens + excluded.cache_read_tokens + excluded.cache_write_tokens + excluded.output_tokens)
                           > (claude_seen_turns.input_tokens + claude_seen_turns.cache_read_tokens + claude_seen_turns.cache_write_tokens + claude_seen_turns.output_tokens));
            """, -1, &upsertClaudeStmt, nil)

            sqlite3_prepare_v2(db, """
                INSERT INTO lmstudio_turns(file_path, day, model_id, display_name, total_input, cache_read, output_tokens)
                VALUES(?, ?, ?, ?, ?, ?, ?);
            """, -1, &insLmsStmt, nil)

            // Non-Claude deleted files: remove rows normally
            for path in deletedNonClaudePaths {
                if let delDailyStmt {
                    sqlite3_reset(delDailyStmt)
                    sqlite3_bind_text(delDailyStmt, 1, path, -1, sqliteTransient)
                    sqlite3_step(delDailyStmt)
                }
                if let delLmsStmt {
                    sqlite3_reset(delLmsStmt)
                    sqlite3_bind_text(delLmsStmt, 1, path, -1, sqliteTransient)
                    sqlite3_step(delLmsStmt)
                }
                if let delFileStmt {
                    sqlite3_reset(delFileStmt)
                    sqlite3_bind_text(delFileStmt, 1, path, -1, sqliteTransient)
                    sqlite3_step(delFileStmt)
                }
            }

            // CRITICAL: Pruned Claude files keep all rows in claude_seen_turns & claude_cost_deltas permanently!
            for path in prunedClaudePaths {
                if let markArchivedStmt {
                    sqlite3_reset(markArchivedStmt)
                    sqlite3_bind_text(markArchivedStmt, 1, path, -1, sqliteTransient)
                    sqlite3_step(markArchivedStmt)
                }
            }

            var pendingCostDeltas: [(filePath: String, delta: ClaudeCostDeltaCandidate)] = []
            var discoveredMapUpdates: [Int: String] = [:]

            for case let res? in parsedSlots {
                for (k, v) in res.discoveredModels {
                    discoveredMapUpdates[k] = v
                }

                if res.provider != "claude" {
                    if let delDailyStmt {
                        sqlite3_reset(delDailyStmt)
                        sqlite3_bind_text(delDailyStmt, 1, res.path, -1, sqliteTransient)
                        sqlite3_step(delDailyStmt)
                    }
                    if let delLmsStmt {
                        sqlite3_reset(delLmsStmt)
                        sqlite3_bind_text(delLmsStmt, 1, res.path, -1, sqliteTransient)
                        sqlite3_step(delLmsStmt)
                    }
                }

                if let insFileStmt {
                    sqlite3_reset(insFileStmt)
                    sqlite3_bind_text(insFileStmt, 1, res.path, -1, sqliteTransient)
                    sqlite3_bind_double(insFileStmt, 2, res.mtime)
                    sqlite3_bind_int64(insFileStmt, 3, res.size)
                    sqlite3_bind_text(insFileStmt, 4, res.provider, -1, sqliteTransient)
                    sqlite3_step(insFileStmt)
                }

                if let insDailyStmt {
                    for item in res.rows {
                        sqlite3_reset(insDailyStmt)
                        sqlite3_bind_text(insDailyStmt, 1, res.path, -1, sqliteTransient)
                        sqlite3_bind_text(insDailyStmt, 2, item.key.day, -1, sqliteTransient)
                        sqlite3_bind_text(insDailyStmt, 3, item.key.provider, -1, sqliteTransient)
                        sqlite3_bind_text(insDailyStmt, 4, item.key.modelId, -1, sqliteTransient)
                        sqlite3_bind_text(insDailyStmt, 5, item.acc.displayName, -1, sqliteTransient)
                        sqlite3_bind_text(insDailyStmt, 6, item.acc.family, -1, sqliteTransient)
                        sqlite3_bind_int64(insDailyStmt, 7, item.acc.inputTokens)
                        sqlite3_bind_int64(insDailyStmt, 8, item.acc.cacheReadTokens)
                        sqlite3_bind_int64(insDailyStmt, 9, item.acc.cacheWriteTokens)
                        sqlite3_bind_int64(insDailyStmt, 10, item.acc.cacheWrite1hTokens)
                        sqlite3_bind_int64(insDailyStmt, 11, item.acc.outputTokens)
                        sqlite3_bind_int64(insDailyStmt, 12, item.acc.thinkingTokens)
                        sqlite3_bind_int64(insDailyStmt, 13, item.acc.cachedOutputTokens)
                        sqlite3_bind_int64(insDailyStmt, 14, item.acc.calls)
                        sqlite3_bind_double(insDailyStmt, 15, item.acc.credits)
                        sqlite3_bind_int(insDailyStmt, 16, item.acc.isEstimated ? 1 : 0)
                        sqlite3_step(insDailyStmt)
                    }
                }

                if let upsertClaudeStmt {
                    for t in res.claudeTurns {
                        sqlite3_reset(upsertClaudeStmt)
                        sqlite3_bind_text(upsertClaudeStmt, 1, t.turnKey, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 2, res.path, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 3, t.day, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 4, t.provider, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 5, t.modelId, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 6, t.displayName, -1, sqliteTransient)
                        sqlite3_bind_text(upsertClaudeStmt, 7, t.family, -1, sqliteTransient)
                        sqlite3_bind_int64(upsertClaudeStmt, 8, t.inputTokens)
                        sqlite3_bind_int64(upsertClaudeStmt, 9, t.cacheReadTokens)
                        sqlite3_bind_int64(upsertClaudeStmt, 10, t.cacheWriteTokens)
                        sqlite3_bind_int64(upsertClaudeStmt, 11, t.cacheWrite1hTokens)
                        sqlite3_bind_int64(upsertClaudeStmt, 12, t.outputTokens)
                        sqlite3_bind_int64(upsertClaudeStmt, 13, t.thinkingTokens)
                        sqlite3_step(upsertClaudeStmt)
                    }
                }

                for cd in res.claudeCostDeltas {
                    pendingCostDeltas.append((res.path, cd))
                }

                if let insLmsStmt {
                    for lt in res.lmStudioTurns {
                        sqlite3_reset(insLmsStmt)
                        sqlite3_bind_text(insLmsStmt, 1, res.path, -1, sqliteTransient)
                        sqlite3_bind_text(insLmsStmt, 2, lt.day, -1, sqliteTransient)
                        sqlite3_bind_text(insLmsStmt, 3, lt.modelId, -1, sqliteTransient)
                        sqlite3_bind_text(insLmsStmt, 4, lt.displayName, -1, sqliteTransient)
                        sqlite3_bind_int64(insLmsStmt, 5, lt.totalInput)
                        sqlite3_bind_int64(insLmsStmt, 6, lt.cacheRead)
                        sqlite3_bind_int64(insLmsStmt, 7, lt.outputTokens)
                        sqlite3_step(insLmsStmt)
                    }
                }
            }

            // Reconcile unlogged internal Claude calls (e.g., internal Haiku WebFetch/classifier) from cost-state
            if !pendingCostDeltas.isEmpty {
                var checkTurnStmt: OpaquePointer?
                var upsertCostDeltaStmt: OpaquePointer?
                sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM claude_seen_turns WHERE model_id = ? AND (file_path = ? OR file_path LIKE ?);", -1, &checkTurnStmt, nil)
                sqlite3_prepare_v2(db, """
                    INSERT INTO claude_cost_deltas(
                        cost_key, day, provider, model_id, display_name, family,
                        input_tokens, cache_read_tokens, cache_write_tokens, output_tokens, calls
                    ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(cost_key) DO UPDATE SET
                        day = excluded.day,
                        input_tokens = excluded.input_tokens,
                        cache_read_tokens = excluded.cache_read_tokens,
                        cache_write_tokens = excluded.cache_write_tokens,
                        output_tokens = excluded.output_tokens
                    WHERE (excluded.input_tokens + excluded.cache_read_tokens + excluded.cache_write_tokens + excluded.output_tokens)
                        > (claude_cost_deltas.input_tokens + claude_cost_deltas.cache_read_tokens + claude_cost_deltas.cache_write_tokens + claude_cost_deltas.output_tokens);
                """, -1, &upsertCostDeltaStmt, nil)

                for (filePath, cd) in pendingCostDeltas {
                    var seenCount: Int64 = 0
                    if let checkTurnStmt {
                        let parentDir = (filePath as NSString).deletingLastPathComponent
                        let sid = cd.sessionId ?? ((filePath as NSString).lastPathComponent as NSString).deletingPathExtension
                        let subPattern = "\(parentDir)/\(sid)/subagents/%"
                        sqlite3_reset(checkTurnStmt)
                        sqlite3_bind_text(checkTurnStmt, 1, cd.modelId, -1, sqliteTransient)
                        sqlite3_bind_text(checkTurnStmt, 2, filePath, -1, sqliteTransient)
                        sqlite3_bind_text(checkTurnStmt, 3, subPattern, -1, sqliteTransient)
                        if sqlite3_step(checkTurnStmt) == SQLITE_ROW {
                            seenCount = sqlite3_column_int64(checkTurnStmt, 0)
                        }
                    }
                    // Only commit if NEITHER the file NOR any sibling subagents logged assistant turns for this model
                    if seenCount == 0, let upsertCostDeltaStmt {
                        sqlite3_reset(upsertCostDeltaStmt)
                        sqlite3_bind_text(upsertCostDeltaStmt, 1, cd.costKey, -1, sqliteTransient)
                        sqlite3_bind_text(upsertCostDeltaStmt, 2, cd.day, -1, sqliteTransient)
                        sqlite3_bind_text(upsertCostDeltaStmt, 3, cd.provider, -1, sqliteTransient)
                        sqlite3_bind_text(upsertCostDeltaStmt, 4, cd.modelId, -1, sqliteTransient)
                        sqlite3_bind_text(upsertCostDeltaStmt, 5, cd.displayName, -1, sqliteTransient)
                        sqlite3_bind_text(upsertCostDeltaStmt, 6, cd.family, -1, sqliteTransient)
                        sqlite3_bind_int64(upsertCostDeltaStmt, 7, cd.inputTokens)
                        sqlite3_bind_int64(upsertCostDeltaStmt, 8, cd.cacheReadTokens)
                        sqlite3_bind_int64(upsertCostDeltaStmt, 9, cd.cacheWriteTokens)
                        sqlite3_bind_int64(upsertCostDeltaStmt, 10, cd.outputTokens)
                        sqlite3_bind_int64(upsertCostDeltaStmt, 11, 1)
                        sqlite3_step(upsertCostDeltaStmt)
                    }
                }

                if let checkTurnStmt { sqlite3_finalize(checkTurnStmt) }
                if let upsertCostDeltaStmt { sqlite3_finalize(upsertCostDeltaStmt) }
            }

            for (eid, name) in agModelMap {
                discoveredMapUpdates[eid] = name
            }
            if !discoveredMapUpdates.isEmpty {
                var insMapStmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO ag_model_map(model_enum, model_name) VALUES(?, ?);", -1, &insMapStmt, nil) == SQLITE_OK {
                    for (eid, name) in discoveredMapUpdates {
                        sqlite3_reset(insMapStmt)
                        sqlite3_bind_int64(insMapStmt, 1, Int64(eid))
                        sqlite3_bind_text(insMapStmt, 2, name, -1, sqliteTransient)
                        sqlite3_step(insMapStmt)
                    }
                    sqlite3_finalize(insMapStmt)
                }
            }

            Self.reconcileClaudeStatsCacheBackfill(db: db)

            if let delDailyStmt { sqlite3_finalize(delDailyStmt) }
            if let delLmsStmt { sqlite3_finalize(delLmsStmt) }
            if let delFileStmt { sqlite3_finalize(delFileStmt) }
            if let markArchivedStmt { sqlite3_finalize(markArchivedStmt) }
            if let insFileStmt { sqlite3_finalize(insFileStmt) }
            if let insDailyStmt { sqlite3_finalize(insDailyStmt) }
            if let upsertClaudeStmt { sqlite3_finalize(upsertClaudeStmt) }
            if let insLmsStmt { sqlite3_finalize(insLmsStmt) }

            sqlite3_exec(db, "COMMIT;", nil, nil, nil)
        }

        let elapsedMs = Int((DispatchTime.now().uptimeNanoseconds - startClock.uptimeNanoseconds) / 1_000_000)
        lastIndexTime = Date()
        lastIndexDurationMs = elapsedMs
        lastIndexedFileCount = candidates.count
        return parsedSlots.compactMap { $0 }.count
    }

    // MARK: - Queries (Unified across daily_usage + claude_seen_turns + claude_cost_deltas + cross-deduped lmstudio_turns)

    private struct RawAggregatedRow {
        let day: String
        let provider: String
        let modelId: String
        let displayName: String
        let family: String
        var inputTokens: Int64
        var cacheReadTokens: Int64
        var cacheWriteTokens: Int64
        var cacheWrite1hTokens: Int64
        var outputTokens: Int64
        var thinkingTokens: Int64
        var cachedOutputTokens: Int64
        var calls: Int64
        var credits: Double
        var isEstimated: Bool
    }

    private func queryMinMaxDays(db: OpaquePointer) -> (String, String)? {
        var stmt: OpaquePointer?
        let sql = """
            SELECT MIN(day), MAX(day) FROM (
                SELECT day FROM daily_usage
                UNION ALL SELECT day FROM claude_seen_turns
                UNION ALL SELECT day FROM claude_cost_deltas
                UNION ALL SELECT day FROM lmstudio_turns
            );
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW,
           let cMin = sqlite3_column_text(stmt, 0),
           let cMax = sqlite3_column_text(stmt, 1) {
            return (String(cString: cMin), String(cString: cMax))
        }
        return nil
    }

    private func queryProviderSpans(db: OpaquePointer) -> [ProviderFirstSeen] {
        var stmt: OpaquePointer?
        let sql = """
            SELECT provider, MIN(day), MAX(day) FROM (
                SELECT provider, day FROM daily_usage
                UNION ALL SELECT provider, day FROM claude_seen_turns
                UNION ALL SELECT provider, day FROM claude_cost_deltas
                UNION ALL SELECT 'local' AS provider, day FROM lmstudio_turns
            )
            GROUP BY provider;
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        var out: [ProviderFirstSeen] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let cProv = sqlite3_column_text(stmt, 0),
               let cMin = sqlite3_column_text(stmt, 1),
               let cMax = sqlite3_column_text(stmt, 2) {
                out.append(ProviderFirstSeen(
                    provider: String(cString: cProv),
                    firstDay: String(cString: cMin),
                    lastDay: String(cString: cMax)
                ))
            }
        }
        return out
    }

    private func queryDailyRows(db: OpaquePointer, start: String, end: String) -> [RawAggregatedRow] {
        var buckets: [DailyBucketKey: RawAggregatedRow] = [:]

        // 1. Base union: daily_usage + claude_seen_turns + claude_cost_deltas
        let baseSQL = """
            SELECT day, provider, model_id, MAX(display_name), MAX(family),
                   SUM(input_tokens), SUM(cache_read_tokens), SUM(cache_write_tokens), SUM(cache_write_1h_tokens),
                   SUM(output_tokens), SUM(thinking_tokens), SUM(cached_output_tokens),
                   SUM(calls), SUM(credits), MAX(is_estimated)
            FROM (
                SELECT day, provider, model_id, display_name, family,
                       input_tokens, cache_read_tokens, cache_write_tokens, cache_write_1h_tokens,
                       output_tokens, thinking_tokens, cached_output_tokens,
                       calls, credits, is_estimated
                FROM daily_usage
                WHERE day >= ? AND day <= ?
                UNION ALL
                SELECT day, provider, model_id, display_name, family,
                       input_tokens, cache_read_tokens, cache_write_tokens, cache_write_1h_tokens,
                       output_tokens, thinking_tokens, 0 AS cached_output_tokens,
                       1 AS calls, 0.0 AS credits, 0 AS is_estimated
                FROM claude_seen_turns
                WHERE day >= ? AND day <= ?
                UNION ALL
                SELECT day, provider, model_id, display_name, family,
                       input_tokens, cache_read_tokens, cache_write_tokens, 0 AS cache_write_1h_tokens,
                       output_tokens, 0 AS thinking_tokens, 0 AS cached_output_tokens,
                       calls, 0.0 AS credits, 0 AS is_estimated
                FROM claude_cost_deltas
                WHERE day >= ? AND day <= ?
            )
            GROUP BY day, provider, model_id
            ORDER BY day ASC;
        """

        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, baseSQL, -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, start, -1, sqliteTransient)
            sqlite3_bind_text(stmt, 2, end, -1, sqliteTransient)
            sqlite3_bind_text(stmt, 3, start, -1, sqliteTransient)
            sqlite3_bind_text(stmt, 4, end, -1, sqliteTransient)
            sqlite3_bind_text(stmt, 5, start, -1, sqliteTransient)
            sqlite3_bind_text(stmt, 6, end, -1, sqliteTransient)

            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let cDay = sqlite3_column_text(stmt, 0),
                      let cProv = sqlite3_column_text(stmt, 1),
                      let cModel = sqlite3_column_text(stmt, 2),
                      let cDisp = sqlite3_column_text(stmt, 3),
                      let cFam = sqlite3_column_text(stmt, 4) else { continue }
                let key = DailyBucketKey(day: String(cString: cDay), provider: String(cString: cProv), modelId: String(cString: cModel))
                buckets[key] = RawAggregatedRow(
                    day: key.day,
                    provider: key.provider,
                    modelId: key.modelId,
                    displayName: String(cString: cDisp),
                    family: String(cString: cFam),
                    inputTokens: sqlite3_column_int64(stmt, 5),
                    cacheReadTokens: sqlite3_column_int64(stmt, 6),
                    cacheWriteTokens: sqlite3_column_int64(stmt, 7),
                    cacheWrite1hTokens: sqlite3_column_int64(stmt, 8),
                    outputTokens: sqlite3_column_int64(stmt, 9),
                    thinkingTokens: sqlite3_column_int64(stmt, 10),
                    cachedOutputTokens: sqlite3_column_int64(stmt, 11),
                    calls: sqlite3_column_int64(stmt, 12),
                    credits: sqlite3_column_double(stmt, 13),
                    isEstimated: sqlite3_column_int(stmt, 14) != 0
                )
            }
        }

        // 2. Cross-deduplicated LM Studio turns:
        //    When a Claude 'local' turn matches an LM Studio turn by (day, totalInput, outputTokens),
        //    move its KV cache_read tokens from inputTokens -> cacheReadTokens without double-counting the call.
        //    Otherwise add the LM Studio turn as a standalone local call.
        struct LocalMatchKey: Hashable {
            let day: String
            let totalInput: Int64
            let outputTokens: Int64
        }
        var claudeLocalMultiset: [LocalMatchKey: [String]] = [:]
        var clStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT day, model_id, input_tokens + cache_read_tokens, output_tokens FROM claude_seen_turns WHERE provider = 'local' AND day >= ? AND day <= ?;", -1, &clStmt, nil) == SQLITE_OK, let clStmt {
            defer { sqlite3_finalize(clStmt) }
            sqlite3_bind_text(clStmt, 1, start, -1, sqliteTransient)
            sqlite3_bind_text(clStmt, 2, end, -1, sqliteTransient)
            while sqlite3_step(clStmt) == SQLITE_ROW {
                guard let cDay = sqlite3_column_text(clStmt, 0),
                      let cMid = sqlite3_column_text(clStmt, 1) else { continue }
                let k = LocalMatchKey(
                    day: String(cString: cDay),
                    totalInput: sqlite3_column_int64(clStmt, 2),
                    outputTokens: sqlite3_column_int64(clStmt, 3)
                )
                claudeLocalMultiset[k, default: []].append(String(cString: cMid))
            }
        }

        var lmsStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT day, model_id, display_name, total_input, cache_read, output_tokens FROM lmstudio_turns WHERE day >= ? AND day <= ?;", -1, &lmsStmt, nil) == SQLITE_OK, let lmsStmt {
            defer { sqlite3_finalize(lmsStmt) }
            sqlite3_bind_text(lmsStmt, 1, start, -1, sqliteTransient)
            sqlite3_bind_text(lmsStmt, 2, end, -1, sqliteTransient)
            while sqlite3_step(lmsStmt) == SQLITE_ROW {
                guard let cDay = sqlite3_column_text(lmsStmt, 0),
                      let cMid = sqlite3_column_text(lmsStmt, 1),
                      let cDisp = sqlite3_column_text(lmsStmt, 2) else { continue }
                let day = String(cString: cDay)
                let modelId = String(cString: cMid)
                let disp = String(cString: cDisp)
                let totalInput = sqlite3_column_int64(lmsStmt, 3)
                let cacheRead = min(totalInput, sqlite3_column_int64(lmsStmt, 4))
                let outputTokens = sqlite3_column_int64(lmsStmt, 5)

                let mk = LocalMatchKey(day: day, totalInput: totalInput, outputTokens: outputTokens)
                if var list = claudeLocalMultiset[mk], !list.isEmpty {
                    let matchedClaudeModelId = list.removeLast()
                    claudeLocalMultiset[mk] = list
                    let bKey = DailyBucketKey(day: day, provider: "local", modelId: matchedClaudeModelId)
                    if var row = buckets[bKey], cacheRead > 0 {
                        let shift = min(row.inputTokens, cacheRead)
                        row.inputTokens -= shift
                        row.cacheReadTokens += shift
                        buckets[bKey] = row
                    }
                } else {
                    let uncachedInput = max(0, totalInput - cacheRead)
                    let bKey = DailyBucketKey(day: day, provider: "local", modelId: modelId)
                    var row = buckets[bKey] ?? RawAggregatedRow(
                        day: day,
                        provider: "local",
                        modelId: modelId,
                        displayName: disp,
                        family: "Local",
                        inputTokens: 0,
                        cacheReadTokens: 0,
                        cacheWriteTokens: 0,
                        cacheWrite1hTokens: 0,
                        outputTokens: 0,
                        thinkingTokens: 0,
                        cachedOutputTokens: 0,
                        calls: 0,
                        credits: 0.0,
                        isEstimated: false
                    )
                    row.inputTokens += uncachedInput
                    row.cacheReadTokens += cacheRead
                    row.outputTokens += outputTokens
                    row.calls += 1
                    buckets[bKey] = row
                }
            }
        }

        return buckets.values.sorted {
            if $0.day != $1.day { return $0.day < $1.day }
            if $0.provider != $1.provider { return $0.provider < $1.provider }
            return $0.modelId < $1.modelId
        }
    }

    // MARK: - File Discovery

    private func discoverAllCandidates() -> [FileCandidate] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var list: [FileCandidate] = []

        // 1. Claude Code JSONL transcripts: chronological backup directories first, then live ~/.claude/projects
        var claudeRoots: [URL] = []
        if let homeEntries = try? fm.contentsOfDirectory(
            at: home,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) {
            let backups = homeEntries
                .filter { $0.lastPathComponent.hasPrefix(".claude_backup_") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for b in backups {
                let proj = b.appendingPathComponent("projects", isDirectory: true)
                if fm.fileExists(atPath: proj.path) {
                    claudeRoots.append(proj)
                }
            }
        }
        claudeRoots.append(home.appendingPathComponent(".claude/projects", isDirectory: true))

        for root in claudeRoots {
            if let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    guard url.pathExtension == "jsonl",
                          let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                          vals.isRegularFile == true,
                          let size = vals.fileSize, size > 0 else { continue }
                    let mtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                    list.append(FileCandidate(path: url.path, url: url, auxURL: nil, mtime: mtime, size: Int64(size), provider: "claude"))
                }
            }
        }

        // 2. Antigravity conversation DBs across antigravity, antigravity-cli, antigravity-ide
        // CRITICAL: Never touch antigravity-llmtrack. Deduplicate by conversation filename, preferring newest effective mtime (DB + WAL + transcript).
        var agyByBasename: [String: FileCandidate] = [:]
        var seenAgyBrainTranscripts = Set<String>()
        for sub in ["antigravity", "antigravity-cli", "antigravity-ide"] {
            let convDir = home.appendingPathComponent(".gemini/\(sub)/conversations", isDirectory: true)
            guard let files = try? fm.contentsOfDirectory(
                at: convDir,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for url in files where url.pathExtension == "db" {
                guard let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                      vals.isRegularFile == true,
                      let size = vals.fileSize, size > 0 else { continue }

                var effMtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                var effSize = Int64(size)

                // Include -wal mtime/size so active WAL sessions invalidate cache cleanly
                let walURL = URL(fileURLWithPath: url.path + "-wal")
                if let walVals = try? walURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                   let walSize = walVals.fileSize, walSize > 0 {
                    effSize += Int64(walSize)
                    effMtime = max(effMtime, walVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
                }

                // Include sibling brain/<cid>/.system_generated/logs/transcript.jsonl
                let cid = url.deletingPathExtension().lastPathComponent
                let transcriptURL = home.appendingPathComponent(".gemini/\(sub)/brain/\(cid)/.system_generated/logs/transcript.jsonl")
                var auxTranscript: URL?
                if fm.fileExists(atPath: transcriptURL.path),
                   let tVals = try? transcriptURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                   let tSize = tVals.fileSize, tSize > 0 {
                    auxTranscript = transcriptURL
                    seenAgyBrainTranscripts.insert(transcriptURL.path)
                    effSize += Int64(tSize)
                    effMtime = max(effMtime, tVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
                }

                let base = url.lastPathComponent
                if let prev = agyByBasename[base], prev.mtime >= effMtime { continue }
                agyByBasename[base] = FileCandidate(path: url.path, url: url, auxURL: auxTranscript, mtime: effMtime, size: effSize, provider: "antigravity")
            }
        }
        list.append(contentsOf: agyByBasename.values)

        // 2b. Standalone Antigravity transcript.jsonl conversations that have no sibling .db (deduplicated by CID)
        var standaloneByCid: [String: FileCandidate] = [:]
        for sub in ["antigravity", "antigravity-cli", "antigravity-ide"] {
            let brainDir = home.appendingPathComponent(".gemini/\(sub)/brain", isDirectory: true)
            guard let convDirs = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for cd in convDirs {
                let cid = cd.lastPathComponent
                let tf = cd.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                if fm.fileExists(atPath: tf.path),
                   !seenAgyBrainTranscripts.contains(tf.path),
                   !agyByBasename.keys.contains("\(cid).db"),
                   let tVals = try? tf.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                   tVals.isRegularFile == true,
                   let tSize = tVals.fileSize, tSize > 0 {
                    let mtime = tVals.contentModificationDate?.timeIntervalSince1970 ?? 0
                    if let prev = standaloneByCid[cid], prev.mtime >= mtime { continue }
                    standaloneByCid[cid] = FileCandidate(path: tf.path, url: tf, auxURL: nil, mtime: mtime, size: Int64(tSize), provider: "antigravity-transcript")
                }
            }
        }
        list.append(contentsOf: standaloneByCid.values)

        // 3. Gemini CLI transcripts (~/.gemini/tmp/*/chats/session-*.{json,jsonl})
        let geminiTmp = home.appendingPathComponent(".gemini/tmp", isDirectory: true)
        if let enumerator = fm.enumerator(
            at: geminiTmp,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                let name = url.lastPathComponent
                let parentName = url.deletingLastPathComponent().lastPathComponent
                guard parentName == "chats",
                      name.hasPrefix("session-"),
                      (url.pathExtension == "json" || url.pathExtension == "jsonl"),
                      let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                      vals.isRegularFile == true,
                      let size = vals.fileSize, size > 0 else { continue }
                let mtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                list.append(FileCandidate(path: url.path, url: url, auxURL: nil, mtime: mtime, size: Int64(size), provider: "gemini-cli"))
            }
        }

        // 4. Kiro v3 (sessions/*/sess_*/messages.jsonl) & Kiro v2 (sessions/cli/*.json + sibling *.jsonl)
        let kiroSessions = home.appendingPathComponent(".kiro/sessions", isDirectory: true)
        if let enumerator = fm.enumerator(
            at: kiroSessions,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                let name = url.lastPathComponent
                let parentName = url.deletingLastPathComponent().lastPathComponent
                let isKiroV3 = name == "messages.jsonl" && parentName.hasPrefix("sess_")
                let isKiroV2 = url.pathExtension == "json" && parentName == "cli"
                guard isKiroV3 || isKiroV2,
                      let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                      vals.isRegularFile == true,
                      let size = vals.fileSize, size > 0 else { continue }

                var effMtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                var effSize = Int64(size)
                var siblingAux: URL?

                if isKiroV2 {
                    let jsonlURL = url.deletingPathExtension().appendingPathExtension("jsonl")
                    if let jVals = try? jsonlURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                       jVals.isRegularFile == true,
                       let jSize = jVals.fileSize, jSize > 0 {
                        siblingAux = jsonlURL
                        effSize += Int64(jSize)
                        effMtime = max(effMtime, jVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
                    }
                } else {
                    let sjson = url.deletingLastPathComponent().appendingPathComponent("session.json")
                    if let sVals = try? sjson.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                       let sSize = sVals.fileSize {
                        siblingAux = sjson
                        effSize += Int64(sSize)
                        effMtime = max(effMtime, sVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
                    }
                }

                list.append(FileCandidate(path: url.path, url: url, auxURL: siblingAux, mtime: effMtime, size: effSize, provider: "kiro"))
            }
        }

        // 5. Kiro CLI Gen 1 SQLite (~/Library/Application Support/kiro-cli/data.sqlite3)
        let kiroSQLiteURL = home.appendingPathComponent("Library/Application Support/kiro-cli/data.sqlite3")
        if let vals = try? kiroSQLiteURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
           vals.isRegularFile == true, let size = vals.fileSize, size > 0 {
            var effMtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
            var effSize = Int64(size)
            let walURL = URL(fileURLWithPath: kiroSQLiteURL.path + "-wal")
            if let walVals = try? walURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
               let walSize = walVals.fileSize, walSize > 0 {
                effSize += Int64(walSize)
                effMtime = max(effMtime, walVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
            }
            list.append(FileCandidate(path: kiroSQLiteURL.path, url: kiroSQLiteURL, auxURL: nil, mtime: effMtime, size: effSize, provider: "kiro-sqlite"))
        }

        // 6. Kiro IDE Gen 0 (~/Library/Application Support/Kiro/User/globalStorage/kiro.kiroagent/)
        let kiroIDEBase = home.appendingPathComponent("Library/Application Support/Kiro/User/globalStorage/kiro.kiroagent", isDirectory: true)
        if fm.fileExists(atPath: kiroIDEBase.path) {
            var maxMtime = 0.0
            var totalSize: Int64 = 0
            var execCount = 0
            if let enumerator = fm.enumerator(
                at: kiroIDEBase,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    let p = url.path
                    guard p.contains("/414d1636299d2b9e4ce7e17fb11f63e9/") || p.contains("/workspace-sessions/"),
                          let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                          vals.isRegularFile == true, let size = vals.fileSize, size > 0 else { continue }
                    execCount += 1
                    totalSize += Int64(size)
                    maxMtime = max(maxMtime, vals.contentModificationDate?.timeIntervalSince1970 ?? 0)
                }
            }
            if execCount > 0 {
                list.append(FileCandidate(path: "kiro-ide::globalStorage", url: kiroIDEBase, auxURL: nil, mtime: maxMtime, size: totalSize, provider: "kiro-ide"))
            }
        }

        // 7. LM Studio server logs (~/.lmstudio/server-logs/**/*.log)
        let lmsLogs = home.appendingPathComponent(".lmstudio/server-logs", isDirectory: true)
        if let enumerator = fm.enumerator(
            at: lmsLogs,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                guard url.pathExtension == "log",
                      let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                      vals.isRegularFile == true,
                      let size = vals.fileSize, size > 0 else { continue }
                let mtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                list.append(FileCandidate(path: url.path, url: url, auxURL: nil, mtime: mtime, size: Int64(size), provider: "lmstudio"))
            }
        }

        // 8. Evicted antigravity-cli metadata summaries (~/.gemini/antigravity-cli/conversation_summaries.db)
        let agySummariesURL = home.appendingPathComponent(".gemini/antigravity-cli/conversation_summaries.db")
        if let vals = try? agySummariesURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
           vals.isRegularFile == true, let size = vals.fileSize, size > 0 {
            var effMtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
            var effSize = Int64(size)
            let walURL = URL(fileURLWithPath: agySummariesURL.path + "-wal")
            if let walVals = try? walURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
               let walSize = walVals.fileSize, walSize > 0 {
                effSize += Int64(walSize)
                effMtime = max(effMtime, walVals.contentModificationDate?.timeIntervalSince1970 ?? 0)
            }
            list.append(FileCandidate(path: agySummariesURL.path, url: agySummariesURL, auxURL: nil, mtime: effMtime, size: effSize, provider: "agy-cli-summaries"))
        }

        // 9. Local MLX / oMLX server logs (~/.local/state/local-llm/**/server.log*)
        let localLLMRoot = home.appendingPathComponent(".local/state/local-llm", isDirectory: true)
        if let enumerator = fm.enumerator(
            at: localLLMRoot,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                guard url.lastPathComponent.hasPrefix("server.log"),
                      let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]),
                      vals.isRegularFile == true,
                      let size = vals.fileSize, size > 0 else { continue }
                let mtime = vals.contentModificationDate?.timeIntervalSince1970 ?? 0
                list.append(FileCandidate(path: url.path, url: url, auxURL: nil, mtime: mtime, size: Int64(size), provider: "local-llm-log"))
            }
        }

        return list
    }

    // MARK: - Safe Read-Only SQLite Opening (WAL-Aware Temp Copy Fallback)

    private static func withSafeReadOnlySQLite<T>(path: String, _ body: (OpaquePointer) -> T?) -> T? {
        let fm = FileManager.default
        let walPath = path + "-wal"
        let shmPath = path + "-shm"
        let walAttrs = try? fm.attributesOfItem(atPath: walPath)
        let walSize = (walAttrs?[.size] as? NSNumber)?.int64Value ?? 0

        if walSize > 0 {
            // Active WAL frames exist: copy db + wal (+ shm if present) into a private temp directory
            // and open READWRITE there so SQLite safely reads all WAL frames without mutating the source!
            let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("llmtrack-ro-\(UUID().uuidString)", isDirectory: true)
            do {
                try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
                defer { try? fm.removeItem(at: tmpDir) }

                let tmpDB = tmpDir.appendingPathComponent("db.sqlite")
                try fm.copyItem(at: URL(fileURLWithPath: path), to: tmpDB)
                if fm.fileExists(atPath: walPath) {
                    try fm.copyItem(at: URL(fileURLWithPath: walPath), to: URL(fileURLWithPath: tmpDB.path + "-wal"))
                }
                if fm.fileExists(atPath: shmPath) {
                    try fm.copyItem(at: URL(fileURLWithPath: shmPath), to: URL(fileURLWithPath: tmpDB.path + "-shm"))
                }

                var db: OpaquePointer?
                if sqlite3_open_v2(tmpDB.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db {
                    defer { sqlite3_close(db) }
                    return body(db)
                } else if let db {
                    sqlite3_close(db)
                }
            } catch {
                // Fall back to immutable below if temp copy fails
            }
        }

        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "?#%")
        let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
        let uri = "file:\(encoded)?mode=ro&immutable=1"
        var db: OpaquePointer?
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }
        return body(db)
    }

    // MARK: - Antigravity Transcript Model Correlation

    private func scanAntigravityTranscriptHints(existingMap: [Int: String]) -> [Int: String] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var transcripts: [(sub: String, cid: String, url: URL)] = []

        for sub in ["antigravity", "antigravity-cli", "antigravity-ide"] {
            let brainDir = home.appendingPathComponent(".gemini/\(sub)/brain", isDirectory: true)
            guard let convDirs = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for cd in convDirs {
                let tf = cd.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                if fm.fileExists(atPath: tf.path) {
                    transcripts.append((sub, cd.lastPathComponent, tf))
                }
            }
        }

        var perConvStepModel: [String: (sub: String, steps: [Int: String])] = [:]
        let lock = NSLock()
        let needle = Array("\"input_tokens\"".utf8)

        DispatchQueue.concurrentPerform(iterations: transcripts.count) { idx in
            let item = transcripts[idx]
            guard let data = try? Data(contentsOf: item.url, options: .mappedIfSafe), !data.isEmpty else { return }
            var foundSteps: [Int: String] = [:]

            data.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
                let total = rawBuf.count
                var lineStart = 0
                while lineStart < total {
                    var lineEnd = lineStart
                    if let nlPtr = memchr(base.advanced(by: lineStart), 0x0A, total - lineStart) {
                        lineEnd = base.distance(to: nlPtr.assumingMemoryBound(to: UInt8.self))
                    } else {
                        lineEnd = total
                    }
                    let lineLen = lineEnd - lineStart
                    if lineLen > 20 && memmem(base.advanced(by: lineStart), lineLen, needle, needle.count) != nil {
                        let slice = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base.advanced(by: lineStart)), count: lineLen, deallocator: .none)
                        if let obj = try? JSONSerialization.jsonObject(with: slice) as? [String: Any],
                           let si = (obj["step_index"] as? NSNumber)?.intValue,
                           let m = obj["model"] as? String, !m.isEmpty {
                            foundSteps[si] = m
                        }
                    }
                    lineStart = lineEnd + 1
                }
            }

            if !foundSteps.isEmpty {
                lock.lock()
                perConvStepModel[item.cid] = (item.sub, foundSteps)
                lock.unlock()
            }
        }

        var discovered: [Int: String] = existingMap
        for (cid, entry) in perConvStepModel {
            let dbPath = home.appendingPathComponent(".gemini/\(entry.sub)/conversations/\(cid).db").path
            guard fm.fileExists(atPath: dbPath) else { continue }
            Self.withSafeReadOnlySQLite(path: dbPath) { db in
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT idx, metadata FROM steps WHERE metadata IS NOT NULL;", -1, &stmt, nil) == SQLITE_OK {
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        let sidx = Int(sqlite3_column_int64(stmt, 0))
                        guard let modelStr = entry.steps[sidx],
                              let blobPtr = sqlite3_column_blob(stmt, 1) else { continue }
                        let blobLen = Int(sqlite3_column_bytes(stmt, 1))
                        let metaData = Data(bytes: blobPtr, count: blobLen)
                        let (_, usage) = ProtoReader.parseStepMetadata(metaData)
                        if let eid = usage?.modelEnumId, eid > 0 {
                            discovered[eid] = modelStr
                        }
                    }
                    sqlite3_finalize(stmt)
                }
            }
        }
        return discovered
    }

    // MARK: - Candidate Dispatcher

    private static func parseCandidate(_ cand: FileCandidate, agModelMap: [Int: String]) -> ParsedFileResult? {
        switch cand.provider {
        case "claude":
            return parseClaudeJSONL(cand)
        case "antigravity":
            return parseAntigravityDB(cand, agModelMap: agModelMap)
        case "antigravity-transcript":
            return parseStandaloneAGYTranscript(cand)
        case "gemini-cli":
            return parseGeminiCLISession(cand)
        case "kiro":
            if cand.url.lastPathComponent == "messages.jsonl" {
                return parseKiroV3Messages(cand)
            } else {
                return parseKiroV2SessionJSON(cand)
            }
        case "kiro-sqlite":
            return parseKiroSQLite(cand)
        case "kiro-ide":
            return parseKiroIDE(cand)
        case "lmstudio":
            return parseLMStudioLog(cand)
        case "agy-cli-summaries":
            return parseAntigravityEvictedSummaries(cand)
        case "local-llm-log":
            return parseLocalLLMLog(cand)
        default:
            return nil
        }
    }

    // MARK: - Claude JSONL Parser (Global Dedup + 5m/1h Cache Write + cost-state Deltas)

    private static func parseClaudeJSONL(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe) else { return nil }
        if data.isEmpty {
            return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "claude", rows: [], claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
        }

        let usageNeedle = Array("\"usage\"".utf8)
        let costNeedle = Array("\"cost-state\"".utf8)
        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))
        var dedupedTurns: [String: ClaudeTurn] = [:]
        var lineIndex = 0

        var latestCostStateObj: [String: Any]?

        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            let total = rawBuf.count
            var lineStart = 0

            while lineStart < total {
                var lineEnd = lineStart
                if let nlPtr = memchr(base.advanced(by: lineStart), 0x0A, total - lineStart) {
                    lineEnd = base.distance(to: nlPtr.assumingMemoryBound(to: UInt8.self))
                } else {
                    lineEnd = total
                }

                let lineLen = lineEnd - lineStart
                let linePtr = base.advanced(by: lineStart)
                if lineLen > 24 {
                    let hasUsage = memmem(linePtr, lineLen, usageNeedle, usageNeedle.count) != nil
                    let hasCost = !hasUsage && memmem(linePtr, lineLen, costNeedle, costNeedle.count) != nil
                    if hasUsage || hasCost {
                        let slice = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: linePtr), count: lineLen, deallocator: .none)
                        if let obj = try? JSONSerialization.jsonObject(with: slice) as? [String: Any] {
                            let objType = obj["type"] as? String
                            if objType == "assistant",
                               let msg = obj["message"] as? [String: Any],
                               let usage = msg["usage"] as? [String: Any],
                               let rawModel = msg["model"] as? String,
                               !rawModel.isEmpty,
                               rawModel != "<synthetic>" {

                                let msgId = msg["id"] as? String
                                let reqId = obj["requestId"] as? String
                                let key: String
                                if let msgId, !msgId.isEmpty {
                                    key = msgId
                                } else if let reqId, !reqId.isEmpty {
                                    key = reqId
                                } else {
                                    key = "f:\(cand.path)#\(lineIndex)"
                                }

                                let day: String
                                if let ts = obj["timestamp"] as? String, let d = dayStringFromISO(ts) {
                                    day = d
                                } else {
                                    day = fallbackDay
                                }

                                let inTok = max(0, (usage["input_tokens"] as? NSNumber)?.int64Value ?? 0)
                                let cacheRead = max(0, (usage["cache_read_input_tokens"] as? NSNumber)?.int64Value ?? 0)
                                let topCacheWrite = max(0, (usage["cache_creation_input_tokens"] as? NSNumber)?.int64Value ?? 0)

                                var e5m: Int64 = 0
                                var e1h: Int64 = 0
                                if let cc = usage["cache_creation"] as? [String: Any] {
                                    e5m = max(0, (cc["ephemeral_5m_input_tokens"] as? NSNumber)?.int64Value ?? 0)
                                    e1h = max(0, (cc["ephemeral_1h_input_tokens"] as? NSNumber)?.int64Value ?? 0)
                                }
                                let cacheWrite = max(topCacheWrite, e5m + e1h)
                                let outTok = max(0, (usage["output_tokens"] as? NSNumber)?.int64Value ?? 0)
                                var thinkTok: Int64 = 0
                                if let details = usage["output_tokens_details"] as? [String: Any] {
                                    thinkTok = max(0, (details["thinking_tokens"] as? NSNumber)?.int64Value ?? 0)
                                }

                                let normModelId = stripModelBrackets(rawModel)
                                let meta = normalizeClaudeModel(rawModel)
                                let candidateTurn = ClaudeTurn(
                                    turnKey: key,
                                    day: day,
                                    provider: meta.provider,
                                    modelId: normModelId,
                                    displayName: meta.displayName,
                                    family: meta.family,
                                    inputTokens: inTok,
                                    cacheReadTokens: cacheRead,
                                    cacheWriteTokens: cacheWrite,
                                    cacheWrite1hTokens: min(cacheWrite, e1h),
                                    outputTokens: outTok,
                                    thinkingTokens: min(outTok, thinkTok)
                                )

                                if let prev = dedupedTurns[key] {
                                    if candidateTurn.outputTokens > prev.outputTokens ||
                                       (candidateTurn.outputTokens == prev.outputTokens && candidateTurn.totalWeight > prev.totalWeight) {
                                        dedupedTurns[key] = candidateTurn
                                    }
                                } else {
                                    dedupedTurns[key] = candidateTurn
                                }
                            } else if objType == "cost-state" {
                                latestCostStateObj = obj
                            }
                        }
                    }
                }

                lineIndex += 1
                lineStart = lineEnd + 1
            }
        }

        // Extract unlogged internal Haiku candidates from latest cost-state (resolved globally against siblings in commit step)
        var costDeltas: [ClaudeCostDeltaCandidate] = []
        if let cs = latestCostStateObj,
           let modelUsage = cs["modelUsage"] as? [String: Any],
           let startTimeMs = (cs["startTime"] as? NSNumber)?.int64Value {
            let sid = cs["sessionId"] as? String
            let csDay: String
            if let ts = cs["timestamp"] as? String, let d = dayStringFromISO(ts) {
                csDay = d
            } else {
                csDay = dayStringFromEpoch(startTimeMs / 1000)
            }
            for (rawModel, rawVal) in modelUsage {
                guard rawModel.lowercased().contains("haiku"),
                      let dict = rawVal as? [String: Any] else { continue }
                let inTok = max(0, (dict["inputTokens"] as? NSNumber)?.int64Value ?? 0)
                let outTok = max(0, (dict["outputTokens"] as? NSNumber)?.int64Value ?? 0)
                let crTok = max(0, (dict["cacheReadInputTokens"] as? NSNumber)?.int64Value ?? 0)
                let cwTok = max(0, (dict["cacheCreationInputTokens"] as? NSNumber)?.int64Value ?? 0)
                guard inTok + outTok + crTok + cwTok > 0 else { continue }

                let normModelId = stripModelBrackets(rawModel)
                let meta = normalizeClaudeModel(rawModel)
                costDeltas.append(ClaudeCostDeltaCandidate(
                    costKey: "\(startTimeMs)::\(normModelId)",
                    day: csDay,
                    provider: meta.provider,
                    modelId: normModelId,
                    displayName: meta.displayName,
                    family: meta.family,
                    inputTokens: inTok,
                    cacheReadTokens: crTok,
                    cacheWriteTokens: cwTok,
                    outputTokens: outTok,
                    sessionId: sid
                ))
            }
        }

        return ParsedFileResult(
            path: cand.path,
            mtime: cand.mtime,
            size: cand.size,
            provider: "claude",
            rows: [],
            claudeTurns: Array(dedupedTurns.values),
            claudeCostDeltas: costDeltas,
            lmStudioTurns: [],
            discoveredModels: [:]
        )
    }

    // MARK: - Antigravity DB + gen_metadata + transcript.jsonl Fallback Parser

    private static func parseAntigravityDB(_ cand: FileCandidate, agModelMap: [Int: String]) -> ParsedFileResult? {
        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))
        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        var seenResponseIds = Set<String>()
        var seenTuples: [UsageTupleKey: Int] = [:]
        var stepDayByResponseId: [String: String] = [:]
        var stepIndicesWithUsage = Set<Int>()
        var lastKnownStepDay = fallbackDay

        let dbOpened = withSafeReadOnlySQLite(path: cand.path) { db -> Bool in
            // 1. Primary source: steps.metadata
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT idx, metadata FROM steps WHERE metadata IS NOT NULL ORDER BY idx ASC;", -1, &stmt, nil) == SQLITE_OK, let stmt {
                defer { sqlite3_finalize(stmt) }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let sidx = Int(sqlite3_column_int64(stmt, 0))
                    guard let blobPtr = sqlite3_column_blob(stmt, 1) else { continue }
                    let blobLen = Int(sqlite3_column_bytes(stmt, 1))
                    if blobLen <= 0 { continue }
                    let metaData = Data(bytes: blobPtr, count: blobLen)
                    let (tsSec, usageOpt) = ProtoReader.parseStepMetadata(metaData)

                    let day: String
                    if let ts = tsSec, ts > 1_700_000_000 {
                        day = dayStringFromEpoch(ts)
                        lastKnownStepDay = day
                    } else {
                        day = lastKnownStepDay
                    }

                    guard let usage = usageOpt, usage.modelEnumId > 0 else { continue }

                    stepIndicesWithUsage.insert(sidx)
                    let norm = normalizeAntigravityModel(enumId: usage.modelEnumId, apiProvider: usage.apiProvider, dynamicMap: agModelMap)
                    let totalOut = max(usage.outputTokens, usage.responseOutputTokens + usage.thinkingOutputTokens)

                    if !usage.responseId.isEmpty {
                        seenResponseIds.insert(usage.responseId)
                        stepDayByResponseId[usage.responseId] = day
                    }
                    let tup = UsageTupleKey(inputTokens: usage.inputTokens, cacheReadTokens: usage.cacheReadTokens, outputTokens: totalOut)
                    seenTuples[tup, default: 0] += 1

                    let bKey = DailyBucketKey(day: day, provider: "antigravity", modelId: norm.modelId)
                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family)
                    acc.inputTokens += usage.inputTokens
                    acc.cacheReadTokens += usage.cacheReadTokens
                    acc.cacheWriteTokens += usage.cacheWriteTokens
                    acc.outputTokens += totalOut
                    acc.thinkingTokens += min(totalOut, usage.thinkingOutputTokens)
                    acc.calls += 1
                    buckets[bKey] = acc
                }
            }

            // 2. Secondary source: gen_metadata (recovers retried/compacted calls omitted from steps.metadata)
            var lastMatchedDay = lastKnownStepDay
            var genStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "SELECT idx, data FROM gen_metadata WHERE data IS NOT NULL ORDER BY idx ASC;", -1, &genStmt, nil) == SQLITE_OK, let genStmt {
                defer { sqlite3_finalize(genStmt) }
                while sqlite3_step(genStmt) == SQLITE_ROW {
                    _ = sqlite3_column_int64(genStmt, 0)
                    guard let blobPtr = sqlite3_column_blob(genStmt, 1) else { continue }
                    let blobLen = Int(sqlite3_column_bytes(genStmt, 1))
                    if blobLen <= 0 { continue }
                    let genData = Data(bytes: blobPtr, count: blobLen)
                    guard let usage = ProtoReader.parseGenMetadata(genData), usage.modelEnumId > 0 else { continue }

                    if !usage.responseId.isEmpty, let matchedDay = stepDayByResponseId[usage.responseId] {
                        lastMatchedDay = matchedDay
                    }

                    let totalOut = max(usage.outputTokens, usage.responseOutputTokens + usage.thinkingOutputTokens)
                    let tup = UsageTupleKey(inputTokens: usage.inputTokens, cacheReadTokens: usage.cacheReadTokens, outputTokens: totalOut)
                    if !usage.responseId.isEmpty && seenResponseIds.contains(usage.responseId) {
                        continue
                    }
                    if let cnt = seenTuples[tup], cnt > 0 {
                        continue
                    }

                    if !usage.responseId.isEmpty { seenResponseIds.insert(usage.responseId) }
                    seenTuples[tup, default: 0] += 1

                    let day = lastMatchedDay
                    let norm = normalizeAntigravityModel(enumId: usage.modelEnumId, apiProvider: usage.apiProvider, dynamicMap: agModelMap)
                    let bKey = DailyBucketKey(day: day, provider: "antigravity", modelId: norm.modelId)
                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family)
                    acc.inputTokens += usage.inputTokens
                    acc.cacheReadTokens += usage.cacheReadTokens
                    acc.cacheWriteTokens += usage.cacheWriteTokens
                    acc.outputTokens += totalOut
                    acc.thinkingTokens += min(totalOut, usage.thinkingOutputTokens)
                    acc.calls += 1
                    buckets[bKey] = acc
                }
            }
            return true
        } ?? false

        if !dbOpened { return nil }

        // 3. Tertiary fallback: sibling brain/<cid>/.system_generated/logs/transcript.jsonl for calls missing in DB
        if let transcriptURL = cand.auxURL {
            appendMissingTranscriptCalls(
                transcriptURL: transcriptURL,
                fallbackDay: lastKnownStepDay,
                stepIndicesWithUsage: stepIndicesWithUsage,
                remainingDBTuples: &seenTuples,
                buckets: &buckets
            )
        }

        let rows = buckets.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "antigravity", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    private static func parseStandaloneAGYTranscript(_ cand: FileCandidate) -> ParsedFileResult? {
        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))
        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        var emptyTuples: [UsageTupleKey: Int] = [:]
        appendMissingTranscriptCalls(
            transcriptURL: cand.url,
            fallbackDay: fallbackDay,
            stepIndicesWithUsage: [],
            remainingDBTuples: &emptyTuples,
            buckets: &buckets
        )
        let rows = buckets.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "antigravity", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    private static func appendMissingTranscriptCalls(
        transcriptURL: URL,
        fallbackDay: String,
        stepIndicesWithUsage: Set<Int>,
        remainingDBTuples: inout [UsageTupleKey: Int],
        buckets: inout [DailyBucketKey: DailyBucketAcc]
    ) {
        guard let data = try? Data(contentsOf: transcriptURL, options: .mappedIfSafe), !data.isEmpty else { return }
        let needle = Array("\"input_tokens\"".utf8)

        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            let total = rawBuf.count
            var lineStart = 0
            while lineStart < total {
                var lineEnd = lineStart
                if let nlPtr = memchr(base.advanced(by: lineStart), 0x0A, total - lineStart) {
                    lineEnd = base.distance(to: nlPtr.assumingMemoryBound(to: UInt8.self))
                } else {
                    lineEnd = total
                }
                let lineLen = lineEnd - lineStart
                if lineLen > 20 && memmem(base.advanced(by: lineStart), lineLen, needle, needle.count) != nil {
                    let slice = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base.advanced(by: lineStart)), count: lineLen, deallocator: .none)
                    if let obj = try? JSONSerialization.jsonObject(with: slice) as? [String: Any],
                       let inNum = obj["input_tokens"] as? NSNumber {
                        let inTok = max(0, inNum.int64Value)
                        let crTok = max(0, (obj["cache_read_tokens"] as? NSNumber)?.int64Value ?? 0)
                        let outTok = max(0, (obj["output_tokens"] as? NSNumber)?.int64Value ?? 0)
                        if inTok == 0 && crTok == 0 && outTok == 0 {
                            lineStart = lineEnd + 1
                            continue
                        }

                        let tup = UsageTupleKey(inputTokens: inTok, cacheReadTokens: crTok, outputTokens: outTok)
                        if let cnt = remainingDBTuples[tup], cnt > 0 {
                            remainingDBTuples[tup] = cnt - 1
                            lineStart = lineEnd + 1
                            continue
                        }
                        if let stepIdx = (obj["step_index"] as? NSNumber)?.intValue,
                           stepIndicesWithUsage.contains(stepIdx) {
                            lineStart = lineEnd + 1
                            continue
                        }

                        let tsStr = (obj["created_at"] as? String) ?? (obj["timestamp"] as? String)
                        let day = tsStr.flatMap(dayStringFromISO) ?? fallbackDay
                        let rawModel = (obj["model"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "gemini-legacy-transcript"
                        let norm = normalizeAntigravityModelString(rawModel)

                        let bKey = DailyBucketKey(day: day, provider: "antigravity", modelId: norm.modelId)
                        var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family)
                        acc.inputTokens += inTok
                        acc.cacheReadTokens += crTok
                        acc.outputTokens += outTok
                        acc.calls += 1
                        buckets[bKey] = acc
                    }
                }
                lineStart = lineEnd + 1
            }
        }
    }

    // MARK: - Gemini CLI Parser (~/.gemini/tmp/*/chats/session-*.{json,jsonl})

    private static func parseGeminiCLISession(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe), !data.isEmpty else { return nil }
        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))

        struct GeminiTurn {
            let day: String
            let model: String
            let uncachedInput: Int64
            let cacheRead: Int64
            let outputTotal: Int64
            let thinking: Int64
            let totalWeight: Int64
        }

        var dedupedById: [String: GeminiTurn] = [:]
        var idx = 0

        func ingestMessageObj(_ obj: [String: Any]) {
            guard let tokens = obj["tokens"] as? [String: Any],
                  let rawIn = (tokens["input"] as? NSNumber)?.int64Value else { return }
            let cached = max(0, (tokens["cached"] as? NSNumber)?.int64Value ?? 0)
            let outResp = max(0, (tokens["output"] as? NSNumber)?.int64Value ?? 0)
            let thoughts = max(0, (tokens["thoughts"] as? NSNumber)?.int64Value ?? 0)
            let toolTok = max(0, (tokens["tool"] as? NSNumber)?.int64Value ?? 0)
            let totalWeight = max(0, (tokens["total"] as? NSNumber)?.int64Value ?? (rawIn + outResp + thoughts + toolTok))

            let uncachedIn = max(0, rawIn - cached)
            let totalOut = outResp + thoughts
            if uncachedIn == 0 && cached == 0 && totalOut == 0 { return }

            let model = (obj["model"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "gemini-cli"
            let tsStr = obj["timestamp"] as? String
            let day = tsStr.flatMap(dayStringFromISO) ?? fallbackDay
            let mid = (obj["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "g:\(cand.path)#\(idx)"

            let candTurn = GeminiTurn(
                day: day,
                model: model,
                uncachedInput: uncachedIn,
                cacheRead: cached,
                outputTotal: totalOut,
                thinking: thoughts,
                totalWeight: totalWeight
            )
            if let prev = dedupedById[mid] {
                if candTurn.totalWeight >= prev.totalWeight {
                    dedupedById[mid] = candTurn
                }
            } else {
                dedupedById[mid] = candTurn
            }
            idx += 1
        }

        if cand.url.pathExtension == "jsonl" {
            if let text = String(data: data, encoding: .utf8) {
                for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                    guard line.contains("\"tokens\""),
                          let lineData = line.data(using: .utf8),
                          let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else { continue }
                    ingestMessageObj(obj)
                }
            }
        } else {
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let messages = root["messages"] as? [[String: Any]] {
                for m in messages {
                    ingestMessageObj(m)
                }
            }
        }

        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        for t in dedupedById.values {
            let norm = normalizeAntigravityModelString(t.model)
            let bKey = DailyBucketKey(day: t.day, provider: "antigravity", modelId: t.model)
            var acc = buckets[bKey] ?? DailyBucketAcc(displayName: "\(norm.displayName) (CLI)", family: norm.family)
            acc.inputTokens += t.uncachedInput
            acc.cacheReadTokens += t.cacheRead
            acc.outputTokens += t.outputTotal
            acc.thinkingTokens += t.thinking
            acc.calls += 1
            buckets[bKey] = acc
        }

        let rows = buckets.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "gemini-cli", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - Kiro Gen 3 Parser (sessions/*/sess_*/messages.jsonl)

    private static func parseKiroV3Messages(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe) else { return nil }

        var sessionModel = "kiro-default"
        var fallbackDay = dayStringFromEpoch(Int64(cand.mtime))
        let sessionJSONURL = cand.url.deletingLastPathComponent().appendingPathComponent("session.json")
        if let sData = try? Data(contentsOf: sessionJSONURL),
           let sObj = try? JSONSerialization.jsonObject(with: sData) as? [String: Any] {
            if let m = sObj["modelId"] as? String, !m.isEmpty {
                sessionModel = m
            }
            if let created = sObj["createdAt"] as? String, let d = dayStringFromISO(created) {
                fallbackDay = d
            }
        }

        var currentModel = sessionModel
        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]

        // Hold user/session_start prompts pending until turn succeeds (credits > 0 or assistant reply exists),
        // preventing phantom tokens on UsageLimitReachedError failed turns!
        var pendingUserTokens: Int64 = 0
        var pendingUserDay: String = fallbackDay
        var pendingSessionStartTokens: Int64 = 0
        var pendingSessionStartDay: String = fallbackDay
        var turnCommitted = false
        var sessionCommitted = false

        func commitPendingIfNeeded() {
            if pendingSessionStartTokens > 0 {
                let norm = normalizeKiroModel(currentModel)
                let bKey = DailyBucketKey(day: pendingSessionStartDay, provider: "kiro", modelId: currentModel)
                var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                acc.inputTokens += pendingSessionStartTokens
                buckets[bKey] = acc
                pendingSessionStartTokens = 0
            }
            if pendingUserTokens > 0 {
                let norm = normalizeKiroModel(currentModel)
                let bKey = DailyBucketKey(day: pendingUserDay, provider: "kiro", modelId: currentModel)
                var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                acc.inputTokens += pendingUserTokens
                buckets[bKey] = acc
                pendingUserTokens = 0
            }
            turnCommitted = true
            sessionCommitted = true
        }

        let payloadNeedle = Array("\"payload\"".utf8)

        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            let total = rawBuf.count
            var lineStart = 0

            while lineStart < total {
                var lineEnd = lineStart
                if let nlPtr = memchr(base.advanced(by: lineStart), 0x0A, total - lineStart) {
                    lineEnd = base.distance(to: nlPtr.assumingMemoryBound(to: UInt8.self))
                } else {
                    lineEnd = total
                }

                let lineLen = lineEnd - lineStart
                if lineLen > 20 {
                    let linePtr = base.advanced(by: lineStart)
                    if memmem(linePtr, lineLen, payloadNeedle, payloadNeedle.count) != nil {
                        let slice = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: linePtr), count: lineLen, deallocator: .none)
                        if let obj = try? JSONSerialization.jsonObject(with: slice) as? [String: Any],
                           let payload = obj["payload"] as? [String: Any],
                           let pType = payload["type"] as? String {

                            let day: String
                            if let ts = obj["timestamp"] as? String, let d = dayStringFromISO(ts) {
                                day = d
                            } else {
                                day = fallbackDay
                            }

                            switch pType {
                            case "session_metadata":
                                if (payload["key"] as? String) == "modelFallback",
                                   let val = payload["value"] as? [String: Any],
                                   let toModel = val["to"] as? String, !toModel.isEmpty {
                                    currentModel = toModel
                                }
                            case "session_start":
                                let tok = Int64(max(1, utf8ContentBytes(payload["content"]) / 4))
                                if sessionCommitted {
                                    let norm = normalizeKiroModel(currentModel)
                                    let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: currentModel)
                                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                                    acc.inputTokens += tok
                                    buckets[bKey] = acc
                                } else {
                                    pendingSessionStartTokens += tok
                                    pendingSessionStartDay = day
                                }
                            case "user":
                                // New turn starts: replace any uncommitted failed previous user prompt
                                let bytes = utf8ContentBytes(payload["content"])
                                pendingUserTokens = Int64(max(1, (bytes > 0 ? bytes : lineLen) / 4))
                                pendingUserDay = day
                                turnCommitted = false
                            case "tool_result":
                                let bytes = utf8ContentBytes(payload["content"])
                                let tok = Int64(max(1, (bytes > 0 ? bytes : lineLen) / 4))
                                commitPendingIfNeeded()
                                let norm = normalizeKiroModel(currentModel)
                                let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: currentModel)
                                var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                                acc.inputTokens += tok
                                buckets[bKey] = acc
                            case "assistant":
                                if let rm = payload["reasoningModelId"] as? String, !rm.isEmpty {
                                    currentModel = rm.hasPrefix("qdev::") ? String(rm.dropFirst(6)) : rm
                                }
                                let bytes = utf8ContentBytes(payload["content"])
                                let tok = Int64(bytes / 4)
                                if tok > 0 {
                                    commitPendingIfNeeded()
                                    let norm = normalizeKiroModel(currentModel)
                                    let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: currentModel)
                                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                                    acc.outputTokens += tok
                                    if (payload["operationType"] as? String) == "Reasoning" {
                                        acc.thinkingTokens += tok
                                    }
                                    buckets[bKey] = acc
                                }
                            case "tool_call":
                                let nameLen = (payload["toolName"] as? String)?.utf8.count ?? 0
                                let argsLen = serializedUTF8Bytes(payload["args"])
                                let tok = Int64(max(1, (nameLen + argsLen) / 4))
                                commitPendingIfNeeded()
                                let norm = normalizeKiroModel(currentModel)
                                let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: currentModel)
                                var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                                acc.outputTokens += tok
                                buckets[bKey] = acc
                            case "usage_summary":
                                var turnCredits = 0.0
                                if let summaries = payload["promptTurnSummaries"] as? [[String: Any]] {
                                    for pts in summaries {
                                        if let u = (pts["usage"] as? NSNumber)?.doubleValue {
                                            turnCredits += max(0.0, u)
                                        }
                                    }
                                }
                                let status = payload["status"] as? String
                                if turnCredits > 0 || (status == "success" && turnCommitted) {
                                    commitPendingIfNeeded()
                                    let norm = normalizeKiroModel(currentModel)
                                    let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: currentModel)
                                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                                    acc.credits += turnCredits
                                    let reqCount = (payload["requestIds"] as? [Any])?.count ?? 0
                                    acc.calls += Int64(max(1, reqCount))
                                    buckets[bKey] = acc
                                } else {
                                    // Failed/quota-exhausted turn: discard pending failed user prompt tokens
                                    pendingUserTokens = 0
                                    turnCommitted = false
                                }
                            default:
                                break
                            }
                        }
                    }
                }
                lineStart = lineEnd + 1
            }
        }

        let rows = buckets.filter { $0.value.credits > 0 || $0.value.inputTokens > 0 || $0.value.outputTokens > 0 || $0.value.calls > 0 }.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "kiro", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - Kiro Gen 2 Parser (sessions/cli/<uuid>.json + sibling <uuid>.jsonl)

    private static func parseKiroV2SessionJSON(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))
        let ss = obj["session_state"] as? [String: Any]
        let rts = ss?["rts_model_state"] as? [String: Any]
        let modelInfo = rts?["model_info"] as? [String: Any]
        let defaultModelId = (modelInfo?["model_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (modelInfo?["model_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? "kiro-default"

        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        var msgIdMeta: [String: (day: String, model: String)] = [:]
        var hasUTM = false

        func findTurnMetadatas(_ dict: [String: Any]) -> [[String: Any]]? {
            if let utm = dict["user_turn_metadatas"] as? [[String: Any]] {
                return utm
            }
            for v in dict.values {
                if let sub = v as? [String: Any], let found = findTurnMetadatas(sub) {
                    return found
                }
            }
            return nil
        }

        let turns = findTurnMetadatas(obj) ?? []
        for turn in turns {
            hasUTM = true
            let turnModel = (turn["model"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? defaultModelId
            let norm = normalizeKiroModel(turnModel)
            let day = (turn["end_timestamp"] as? String).flatMap(dayStringFromISO) ?? fallbackDay

            if let mids = turn["message_ids"] as? [String] {
                for mid in mids {
                    msgIdMeta[mid] = (day, turnModel)
                }
            }

            var turnCredits = 0.0
            var muCount = 0
            if let mu = turn["metering_usage"] as? [[String: Any]] {
                muCount = mu.count
                for item in mu {
                    let u = (item["value"] as? NSNumber)?.doubleValue ?? (item["usage"] as? NSNumber)?.doubleValue ?? 0.0
                    turnCredits += max(0.0, u)
                }
            }
            let reqCount = (turn["total_request_count"] as? NSNumber)?.int64Value ?? Int64(max(1, muCount))

            let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: turnModel)
            var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
            acc.credits += turnCredits
            acc.calls += max(1, reqCount)

            // If no sibling JSONL exists, fallback to result.Ok.content blocks in JSON
            if cand.auxURL == nil {
                var outChars = 0
                var thinkChars = 0
                if let res = turn["result"] as? [String: Any],
                   let ok = res["Ok"] as? [String: Any],
                   let content = ok["content"] as? [[String: Any]] {
                    for blk in content {
                        let kind = blk["kind"] as? String
                        if let txt = blk["data"] as? String {
                            outChars += txt.utf8.count
                        } else if let d = blk["data"] as? [String: Any] {
                            let sz = utf8ContentBytes(d["text"] ?? d)
                            outChars += sz
                            if kind == "thinking" { thinkChars += sz }
                        } else if let txt = blk["text"] as? String {
                            outChars += txt.utf8.count
                        }
                    }
                }
                let inTok = (turn["input_token_count"] as? NSNumber)?.int64Value ?? 0
                let outTok = (turn["output_token_count"] as? NSNumber)?.int64Value ?? 0
                acc.inputTokens += inTok
                acc.outputTokens += (outTok > 0 ? outTok : Int64(outChars / 4))
                acc.thinkingTokens += Int64(thinkChars / 4)
            }

            buckets[bKey] = acc
        }

        // Parse sibling <uuid>.jsonl (contains full Prompts, ToolResults, AssistantMessages across multi-cycle turns + rewind/subagent sessions)
        if let jsonlURL = cand.auxURL,
           let jData = try? Data(contentsOf: jsonlURL, options: .mappedIfSafe),
           !jData.isEmpty {
            var lastEpochDay = (turns.first?["end_timestamp"] as? String).flatMap(dayStringFromISO) ?? fallbackDay
            jData.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
                let total = rawBuf.count
                var lineStart = 0
                while lineStart < total {
                    var lineEnd = lineStart
                    if let nlPtr = memchr(base.advanced(by: lineStart), 0x0A, total - lineStart) {
                        lineEnd = base.distance(to: nlPtr.assumingMemoryBound(to: UInt8.self))
                    } else {
                        lineEnd = total
                    }
                    let lineLen = lineEnd - lineStart
                    if lineLen > 10 {
                        let slice = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base.advanced(by: lineStart)), count: lineLen, deallocator: .none)
                        if let lineObj = try? JSONSerialization.jsonObject(with: slice) as? [String: Any],
                           let kind = lineObj["kind"] as? String,
                           let dObj = lineObj["data"] as? [String: Any] {

                            if let meta = dObj["meta"] as? [String: Any],
                               let tsSec = (meta["timestamp"] as? NSNumber)?.int64Value, tsSec > 1_700_000_000 {
                                lastEpochDay = dayStringFromEpoch(tsSec)
                            }
                            let mid = dObj["message_id"] as? String
                            let mapped = mid.flatMap { msgIdMeta[$0] }
                            let day = mapped?.day ?? lastEpochDay
                            let model = mapped?.model ?? defaultModelId
                            let norm = normalizeKiroModel(model)

                            let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: model)
                            var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)

                            if kind == "Prompt" || kind == "ToolResults" {
                                let bytes = utf8ContentBytes(dObj["content"]) + utf8ContentBytes(dObj["results"])
                                acc.inputTokens += Int64(bytes / 4)
                                buckets[bKey] = acc
                            } else if kind == "AssistantMessage" {
                                var outBytes = 0
                                var thinkBytes = 0
                                if let blocks = dObj["content"] as? [[String: Any]] {
                                    for blk in blocks {
                                        let blkKind = blk["kind"] as? String
                                        let bsz = utf8ContentBytes(blk["data"] ?? blk)
                                        outBytes += bsz
                                        if blkKind == "thinking" { thinkBytes += bsz }
                                    }
                                } else {
                                    outBytes = utf8ContentBytes(dObj["content"])
                                }
                                acc.outputTokens += Int64(outBytes / 4)
                                acc.thinkingTokens += Int64(thinkBytes / 4)
                                if !hasUTM {
                                    acc.calls += 1
                                }
                                buckets[bKey] = acc
                            }
                        }
                    }
                    lineStart = lineEnd + 1
                }
            }
        }

        let rows = buckets.filter { $0.value.credits > 0 || $0.value.calls > 0 || $0.value.inputTokens > 0 || $0.value.outputTokens > 0 }.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "kiro", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - Kiro Gen 1 SQLite Parser (kiro-cli/data.sqlite3 conversations_v2)

    private static func parseKiroSQLite(_ cand: FileCandidate) -> ParsedFileResult? {
        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        let ok = withSafeReadOnlySQLite(path: cand.path) { db -> Bool in
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT updated_at, value FROM conversations_v2;", -1, &stmt, nil) == SQLITE_OK, let stmt else {
                return false
            }
            defer { sqlite3_finalize(stmt) }

            while sqlite3_step(stmt) == SQLITE_ROW {
                let updatedAtMs = sqlite3_column_int64(stmt, 0)
                let convFallbackDay = updatedAtMs > 1_700_000_000_000
                    ? dayStringFromEpoch(updatedAtMs / 1000)
                    : dayStringFromEpoch(updatedAtMs > 1_700_000_000 ? updatedAtMs : Int64(cand.mtime))

                guard let cVal = sqlite3_column_text(stmt, 1) else { continue }
                let valStr = String(cString: cVal)
                guard let valData = valStr.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: valData) as? [String: Any] else { continue }

                let modelInfo = obj["model_info"] as? [String: Any]
                let defaultModel = (modelInfo?["model_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? (modelInfo?["model_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? "kiro-default"

                let history = obj["history"] as? [[String: Any]] ?? []
                var itemMeta: [(day: String, model: String)] = []
                itemMeta.reserveCapacity(history.count)

                for h in history {
                    let reqMeta = h["request_metadata"] as? [String: Any]
                    let model = (reqMeta?["model_id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? defaultModel
                    let tsMs = (reqMeta?["request_start_timestamp_ms"] as? NSNumber)?.int64Value
                        ?? (reqMeta?["stream_end_timestamp_ms"] as? NSNumber)?.int64Value
                    let day = tsMs.map { dayStringFromEpoch($0 > 1_700_000_000_000 ? $0 / 1000 : $0) } ?? convFallbackDay
                    itemMeta.append((day, model))

                    let userObj = h["user"] as? [String: Any]
                    let inBytes = utf8ContentBytes(userObj?["content"]) + utf8ContentBytes(userObj?["additional_context"])

                    var outBytes = 0
                    if let asst = h["assistant"] as? [String: Any] {
                        if let resp = asst["Response"] as? [String: Any] {
                            outBytes += utf8ContentBytes(resp["content"])
                        } else if let tu = asst["ToolUse"] as? [String: Any] {
                            outBytes += utf8ContentBytes(tu["content"]) + utf8ContentBytes(tu["tool_uses"])
                        } else {
                            outBytes += utf8ContentBytes(asst)
                        }
                    }

                    let norm = normalizeKiroModel(model)
                    let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: model)
                    var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                    acc.inputTokens += Int64(inBytes / 4)
                    acc.outputTokens += Int64(outBytes / 4)
                    acc.calls += 1
                    buckets[bKey] = acc
                }

                if let utm = obj["user_turn_metadata"] as? [String: Any],
                   let usageInfo = utm["usage_info"] as? [[String: Any]], !usageInfo.isEmpty {
                    let oneToOne = usageInfo.count == itemMeta.count
                    for (idx, u) in usageInfo.enumerated() {
                        let cr = max(0.0, (u["value"] as? NSNumber)?.doubleValue ?? (u["usage"] as? NSNumber)?.doubleValue ?? 0.0)
                        if cr <= 0 { continue }
                        let target = oneToOne ? itemMeta[idx] : (itemMeta.last ?? (convFallbackDay, defaultModel))
                        let norm = normalizeKiroModel(target.model)
                        let bKey = DailyBucketKey(day: target.day, provider: "kiro", modelId: target.model)
                        var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)
                        acc.credits += cr
                        buckets[bKey] = acc
                    }
                }
            }
            return true
        } ?? false

        if !ok { return nil }
        let rows = buckets.filter { $0.value.credits > 0 || $0.value.calls > 0 }.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "kiro", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - Kiro Gen 0 IDE Parser (Kiro/User/globalStorage/kiro.kiroagent)

    private static func parseKiroIDE(_ cand: FileCandidate) -> ParsedFileResult? {
        let fm = FileManager.default
        let baseURL = cand.url

        // 1. Map chatSessionId -> selectedModel from workspace-sessions/*/*.json
        var sessionModels: [String: String] = [:]
        let wsRoot = baseURL.appendingPathComponent("workspace-sessions", isDirectory: true)
        if let enumerator = fm.enumerator(at: wsRoot, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let url as URL in enumerator {
                guard url.pathExtension == "json", url.lastPathComponent != "sessions.json",
                      let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let sid = obj["sessionId"] as? String,
                      let model = obj["selectedModel"] as? String, !model.isEmpty else { continue }
                sessionModels[sid] = model
            }
        }

        // 2. Collect all execution files sorted deterministically
        var execURLs: [URL] = []
        if let topDirs = try? fm.contentsOfDirectory(at: baseURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for dir in topDirs {
                let execDir = dir.appendingPathComponent("414d1636299d2b9e4ce7e17fb11f63e9", isDirectory: true)
                if let files = try? fm.contentsOfDirectory(at: execDir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
                    execURLs.append(contentsOf: files)
                }
            }
        }
        execURLs.sort { $0.path < $1.path }

        var seenMessageIds = Set<String>()
        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]

        for url in execURLs {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            let tsMs = (obj["startTime"] as? NSNumber)?.int64Value ?? (obj["endTime"] as? NSNumber)?.int64Value
            let day: String
            if let tsMs, tsMs > 1_700_000_000_000 {
                day = dayStringFromEpoch(tsMs / 1000)
            } else {
                let mtime = ((try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970) ?? cand.mtime
                day = dayStringFromEpoch(Int64(mtime))
            }

            let sid = obj["chatSessionId"] as? String
            var model = sid.flatMap { sessionModels[$0] } ?? "kiro-default"
            if model == "kiro-default", let actions = obj["actions"] as? [[String: Any]] {
                for a in actions {
                    if let out = a["output"] as? [String: Any],
                       let rm = out["reasoningModelId"] as? String, !rm.isEmpty {
                        model = rm.hasPrefix("qdev::") ? String(rm.dropFirst(6)) : rm
                        break
                    }
                }
            }

            let norm = normalizeKiroModel(model)
            let bKey = DailyBucketKey(day: day, provider: "kiro", modelId: model)
            var acc = buckets[bKey] ?? DailyBucketAcc(displayName: norm.displayName, family: norm.family, isEstimated: true)

            if let usageList = obj["usageSummary"] as? [[String: Any]] {
                for u in usageList {
                    let cr = max(0.0, (u["usage"] as? NSNumber)?.doubleValue ?? 0.0)
                    acc.credits += cr
                    acc.calls += 1
                }
            }

            if let ctxObj = obj["context"] as? [String: Any],
               let msgs = ctxObj["messages"] as? [[String: Any]] {
                for m in msgs {
                    if let mid = m["messageId"] as? String, !mid.isEmpty {
                        if seenMessageIds.contains(mid) { continue }
                        seenMessageIds.insert(mid)
                    }
                    let role = (m["role"] as? String ?? "").lowercased()
                    var totalBytes = 0
                    var thinkBytes = 0
                    if let entries = m["entries"] as? [[String: Any]] {
                        for e in entries {
                            let eType = (e["type"] as? String ?? "").lowercased()
                            let bsz = utf8ContentBytes(e["text"] ?? e["message"] ?? e["content"] ?? e["document"] ?? e["args"] ?? e)
                            totalBytes += bsz
                            if eType.contains("reasoning") || eType.contains("thinking") {
                                thinkBytes += bsz
                            }
                        }
                    }
                    let tok = Int64(totalBytes / 4)
                    if role == "bot" || role == "assistant" {
                        acc.outputTokens += tok
                        acc.thinkingTokens += Int64(thinkBytes / 4)
                    } else {
                        acc.inputTokens += tok
                    }
                }
            }

            if acc.credits > 0 || acc.calls > 0 || acc.inputTokens > 0 || acc.outputTokens > 0 {
                buckets[bKey] = acc
            }
        }

        let rows = buckets.filter { $0.value.credits > 0 || $0.value.calls > 0 }.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "kiro-ide", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - LM Studio Server Log Parser (~/.lmstudio/server-logs/**/*.log)

    private static func parseLMStudioLog(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe),
              let content = String(data: data, encoding: .utf8), !content.isEmpty else { return nil }

        var activeModel = "incoai/Qwen3.8-27B-Splash"
        var activeDisplay = "Qwen3.8-27B-Splash (LM Studio)"
        var turns: [LMStudioTurnRecord] = []

        for sub in content.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(sub)
            if let loadRange = line.range(of: "Loading · ") {
                let tail = line[loadRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty {
                    activeModel = tail
                    let short = tail.split(separator: "/").last.map(String.init) ?? tail
                    activeDisplay = "\(short) (LM Studio)"
                }
                continue
            }

            guard line.contains("Done · input "),
                  let inputRange = line.range(of: "Done · input "),
                  let cachedRange = line.range(of: " · cached ", range: inputRange.upperBound..<line.endIndex),
                  let outputRange = line.range(of: " · output ", range: cachedRange.upperBound..<line.endIndex) else {
                continue
            }

            // Date prefix: [YYYY-MM-DD HH:MM:SS]
            var day = dayStringFromEpoch(Int64(cand.mtime))
            if line.hasPrefix("["), line.count >= 12 {
                let startIdx = line.index(after: line.startIndex)
                let endIdx = line.index(startIdx, offsetBy: 10)
                let dStr = String(line[startIdx..<endIdx])
                if dStr.count == 10 && dStr[dStr.index(dStr.startIndex, offsetBy: 4)] == "-" {
                    day = dStr
                }
            }

            let inStr = line[inputRange.upperBound..<cachedRange.lowerBound].replacingOccurrences(of: ",", with: "")
            let crStr = line[cachedRange.upperBound..<outputRange.lowerBound].replacingOccurrences(of: ",", with: "")
            let afterOutput = line[outputRange.upperBound...]
            let outDigits = afterOutput.prefix { ($0 >= "0" && $0 <= "9") || $0 == "," }.replacingOccurrences(of: ",", with: "")

            guard let totalInput = Int64(inStr),
                  let cacheRead = Int64(crStr),
                  let outTokens = Int64(outDigits) else { continue }

            turns.append(LMStudioTurnRecord(
                day: day,
                modelId: activeModel,
                displayName: activeDisplay,
                totalInput: max(0, totalInput),
                cacheRead: max(0, cacheRead),
                outputTokens: max(0, outTokens)
            ))
        }

        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "lmstudio", rows: [], claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: turns, discoveredModels: [:])
    }

    // MARK: - Evicted Antigravity CLI Summaries Backfill

    private static func parseAntigravityEvictedSummaries(_ cand: FileCandidate) -> ParsedFileResult? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var survivingCids = Set<String>()
        for sub in ["antigravity", "antigravity-cli", "antigravity-ide"] {
            let convDir = home.appendingPathComponent(".gemini/\(sub)/conversations", isDirectory: true)
            if let files = try? fm.contentsOfDirectory(at: convDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for u in files where u.pathExtension == "db" {
                    survivingCids.insert(u.deletingPathExtension().lastPathComponent)
                }
            }
        }

        var buckets: [DailyBucketKey: DailyBucketAcc] = [:]
        let ok = withSafeReadOnlySQLite(path: cand.path) { db -> Bool in
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT conversation_id, last_modified_time, step_count FROM conversation_summaries WHERE step_count > 0;", -1, &stmt, nil) == SQLITE_OK, let stmt else {
                return false
            }
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let cCid = sqlite3_column_text(stmt, 0),
                      let cTime = sqlite3_column_text(stmt, 1) else { continue }
                let cid = String(cString: cCid)
                if survivingCids.contains(cid) { continue }
                let stepCount = sqlite3_column_int64(stmt, 2)
                if stepCount <= 0 { continue }

                let timeStr = String(cString: cTime)
                guard let day = dayStringFromISO(timeStr), day >= "2025-01-01" else { continue }

                let bKey = DailyBucketKey(day: day, provider: "antigravity", modelId: "agy-cli-archived")
                var acc = buckets[bKey] ?? DailyBucketAcc(displayName: "Antigravity CLI (Archived)", family: "Flash", isEstimated: true)
                acc.inputTokens += stepCount * 3_050
                acc.cacheReadTokens += stepCount * 38_700
                acc.outputTokens += stepCount * 370
                acc.thinkingTokens += stepCount * 190
                acc.calls += max(1, Int64((Double(stepCount) * 0.58).rounded()))
                buckets[bKey] = acc
            }
            return true
        } ?? false

        if !ok { return nil }
        let rows = buckets.map { ($0.key, $0.value) }
        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "agy-cli-summaries", rows: rows, claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: [], discoveredModels: [:])
    }

    // MARK: - Local MLX / oMLX Server Log Parser (~/.local/state/local-llm/**/server.log*)

    private static func parseLocalLLMLog(_ cand: FileCandidate) -> ParsedFileResult? {
        guard let data = try? Data(contentsOf: cand.url, options: .mappedIfSafe),
              let content = String(data: data, encoding: .utf8), !content.isEmpty else { return nil }

        var activeModel = "qwen3.8-27b-mlx"
        var activeDisplay = "\(activeModel) (MLX)"
        var prefillByReq: [String: (day: String, prompt: Int64, cached: Int64)] = [:]
        var turns: [LMStudioTurnRecord] = []
        let fallbackDay = dayStringFromEpoch(Int64(cand.mtime))

        func extractDayPrefix(_ line: String) -> String {
            if line.count >= 10 {
                let prefix = String(line.prefix(10))
                let utf8 = Array(prefix.utf8)
                if utf8.count == 10 && utf8[4] == 45 && utf8[7] == 45 && utf8[0] == 50 && utf8[1] == 48 {
                    return prefix
                }
            }
            return fallbackDay
        }

        func extractTokenParam(_ line: String, key: String) -> String? {
            guard let r = line.range(of: key) else { return nil }
            let tail = line[r.upperBound...]
            let token = tail.prefix { !$0.isWhitespace }
            return token.isEmpty ? nil : String(token)
        }

        for sub in content.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(sub)
            if let loadR = line.range(of: "Loading model: ") {
                let rawPath = line[loadR.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !rawPath.isEmpty {
                    let base = URL(fileURLWithPath: rawPath).lastPathComponent
                    activeModel = base.isEmpty ? rawPath : base
                    activeDisplay = "\(activeModel) (MLX)"
                }
                continue
            }

            if line.contains("Prefill completed: request=") {
                if let reqId = extractTokenParam(line, key: "request="),
                   let pStr = extractTokenParam(line, key: "prompt_tokens="),
                   let pTok = Int64(pStr) {
                    let cTok = extractTokenParam(line, key: "cached_tokens=").flatMap(Int64.init) ?? 0
                    prefillByReq[reqId] = (extractDayPrefix(line), max(0, pTok), max(0, cTok))
                }
            } else if line.contains("Decode completed: request=") {
                if let reqId = extractTokenParam(line, key: "request="),
                   let gStr = extractTokenParam(line, key: "generated_tokens="),
                   let gTok = Int64(gStr) {
                    let pre = prefillByReq.removeValue(forKey: reqId)
                    let day = pre?.day ?? extractDayPrefix(line)
                    let prompt = pre?.prompt ?? 0
                    let cached = pre?.cached ?? 0
                    turns.append(LMStudioTurnRecord(
                        day: day,
                        modelId: activeModel,
                        displayName: activeDisplay,
                        totalInput: prompt,
                        cacheRead: cached,
                        outputTokens: max(0, gTok)
                    ))
                }
            }
        }

        return ParsedFileResult(path: cand.path, mtime: cand.mtime, size: cand.size, provider: "local-llm-log", rows: [], claudeTurns: [], claudeCostDeltas: [], lmStudioTurns: turns, discoveredModels: [:])
    }

    // MARK: - Pruned Claude Code stats-cache.json Backfill

    private static func reconcileClaudeStatsCacheBackfill(db: OpaquePointer) {
        let sentinelPath = "claude::stats-cache-backfill"
        var delStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM daily_usage WHERE file_path = ?;", -1, &delStmt, nil) == SQLITE_OK, let delStmt {
            sqlite3_bind_text(delStmt, 1, sentinelPath, -1, sqliteTransient)
            sqlite3_step(delStmt)
            sqlite3_finalize(delStmt)
        }

        let statsURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude", isDirectory: true)
            .appendingPathComponent("stats-cache.json")
        guard let data = try? Data(contentsOf: statsURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dailyList = root["dailyModelTokens"] as? [[String: Any]] else {
            return
        }

        var checkStmt: OpaquePointer?
        var insStmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COALESCE(SUM(input_tokens + cache_read_tokens + cache_write_tokens + output_tokens), 0) FROM claude_seen_turns WHERE model_id = ? AND day IN (?, ?);", -1, &checkStmt, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, """
                  INSERT INTO daily_usage(
                      file_path, day, provider, model_id, display_name, family,
                      input_tokens, cache_read_tokens, cache_write_tokens, cache_write_1h_tokens,
                      output_tokens, thinking_tokens, cached_output_tokens,
                      calls, credits, is_estimated
                  ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, 0, 0, ?, 0.0, 1);
              """, -1, &insStmt, nil) == SQLITE_OK,
              let checkStmt, let insStmt else {
            if let checkStmt { sqlite3_finalize(checkStmt) }
            if let insStmt { sqlite3_finalize(insStmt) }
            return
        }
        defer {
            sqlite3_finalize(checkStmt)
            sqlite3_finalize(insStmt)
        }

        for entry in dailyList {
            guard let utcDay = entry["date"] as? String,
                  let tokensByModel = entry["tokensByModel"] as? [String: Any] else { continue }
            let prevDay = addDays(-1, to: utcDay)

            for (rawModel, rawVal) in tokensByModel {
                guard let rawTok = (rawVal as? NSNumber)?.int64Value, rawTok > 0 else { continue }
                let meta = normalizeClaudeModel(rawModel)
                guard meta.provider == "claude" else { continue }
                let normModelId = stripModelBrackets(rawModel)

                let estTotal = Int64((Double(rawTok) / 2.15).rounded())
                guard estTotal > 0 else { continue }

                sqlite3_reset(checkStmt)
                sqlite3_bind_text(checkStmt, 1, normModelId, -1, sqliteTransient)
                sqlite3_bind_text(checkStmt, 2, utcDay, -1, sqliteTransient)
                sqlite3_bind_text(checkStmt, 3, prevDay, -1, sqliteTransient)
                var existingSum: Int64 = 0
                if sqlite3_step(checkStmt) == SQLITE_ROW {
                    existingSum = sqlite3_column_int64(checkStmt, 0)
                }

                // Guard: only backfill days where surviving JSONLs have < 15% of stats-cache estimate (pruned history)
                if existingSum >= Int64(Double(estTotal) * 0.15) {
                    continue
                }

                let inTok = estTotal / 100
                let crTok = (estTotal * 92) / 100
                let cwTok = (estTotal * 5) / 100
                let outTok = max(0, estTotal - inTok - crTok - cwTok)
                let calls = max(1, estTotal / 150_000)

                sqlite3_reset(insStmt)
                sqlite3_bind_text(insStmt, 1, sentinelPath, -1, sqliteTransient)
                sqlite3_bind_text(insStmt, 2, utcDay, -1, sqliteTransient)
                sqlite3_bind_text(insStmt, 3, "claude", -1, sqliteTransient)
                sqlite3_bind_text(insStmt, 4, normModelId, -1, sqliteTransient)
                sqlite3_bind_text(insStmt, 5, meta.displayName, -1, sqliteTransient)
                sqlite3_bind_text(insStmt, 6, meta.family, -1, sqliteTransient)
                sqlite3_bind_int64(insStmt, 7, inTok)
                sqlite3_bind_int64(insStmt, 8, crTok)
                sqlite3_bind_int64(insStmt, 9, cwTok)
                sqlite3_bind_int64(insStmt, 10, outTok)
                sqlite3_bind_int64(insStmt, 11, calls)
                sqlite3_step(insStmt)
            }
        }
    }

    // MARK: - Byte Estimation Helpers

    private static func utf8ContentBytes(_ val: Any?) -> Int {
        guard let val else { return 0 }
        if let s = val as? String { return s.utf8.count }
        if let arr = val as? [Any] {
            var sum = 0
            for el in arr { sum += utf8ContentBytes(el) }
            return sum
        }
        if let dict = val as? [String: Any] {
            if let t = dict["text"] as? String { return t.utf8.count }
            if let d = dict["data"] as? String { return d.utf8.count }
            if let c = dict["content"] { return utf8ContentBytes(c) }
            return serializedUTF8Bytes(dict)
        }
        return serializedUTF8Bytes(val)
    }

    private static func serializedUTF8Bytes(_ val: Any?) -> Int {
        guard let val else { return 0 }
        if let s = val as? String { return s.utf8.count }
        guard JSONSerialization.isValidJSONObject(val),
              let d = try? JSONSerialization.data(withJSONObject: val) else {
            return String(describing: val).utf8.count
        }
        return d.count
    }

    // MARK: - Model Normalization

    private static func stripModelBrackets(_ raw: String) -> String {
        if let r = raw.range(of: "[") {
            return String(raw[..<r.lowerBound])
        }
        return raw
    }

    private static func normalizeClaudeModel(_ raw: String) -> (provider: String, displayName: String, family: String) {
        let low = stripModelBrackets(raw).lowercased()
        if low.contains("qwen") {
            let disp: String
            if low.contains("3.6") || low.contains("36") {
                disp = "Qwen 3.6 27B (Local)"
            } else if low.contains("3.8") || low.contains("38") {
                disp = "Qwen 3.8 27B (Local)"
            } else {
                disp = "Qwen (Local)"
            }
            return ("local", disp, "Local")
        }
        if low == "stealth/ox-alpha" || low.contains("stealth") {
            return ("claude", "Stealth / Ox-Alpha", "Stealth")
        }

        let family: String
        if low.contains("opus") { family = "Opus" }
        else if low.contains("sonnet") { family = "Sonnet" }
        else if low.contains("haiku") { family = "Haiku" }
        else if low.contains("fable") { family = "Fable" }
        else { family = "Other" }

        let display: String
        switch low {
        case "claude-opus-5-5": display = "Claude Opus 5.5"
        case "claude-opus-5": display = "Claude Opus 5"
        case "claude-opus-4-8": display = "Claude Opus 4.8"
        case "claude-opus-4-7": display = "Claude Opus 4.7"
        case "claude-sonnet-5-5": display = "Claude Sonnet 5.5"
        case "claude-sonnet-5": display = "Claude Sonnet 5"
        case "claude-sonnet-4-6": display = "Claude Sonnet 4.6"
        case "claude-haiku-5-5": display = "Claude Haiku 5.5"
        case "claude-haiku-4-5-20251001": display = "Claude Haiku 4.5"
        case "claude-fable-5-2": display = "Claude Fable 5.2"
        case "claude-fable-5": display = "Claude Fable 5"
        default:
            display = stripModelBrackets(raw)
                .replacingOccurrences(of: "claude-", with: "Claude ")
                .replacingOccurrences(of: "-", with: " ")
                .capitalized
        }
        return ("claude", display, family)
    }

    private static func stripThinkingTierSuffix(_ raw: String) -> String {
        let lower = raw.lowercased()
        let suffixes = [
            "-tiered-xhigh", "-tiered-high", "-tiered-medium", "-tiered-low",
            "-xhigh", "-high", "-medium", "-low", "-minimal", "-thinking"
        ]
        for s in suffixes where lower.hasSuffix(s) {
            return String(raw.prefix(raw.count - s.count))
        }
        return raw
    }

    private static func normalizeAntigravityModelString(_ raw: String) -> (modelId: String, displayName: String, family: String) {
        let stripped = stripThinkingTierSuffix(raw)
        let low = stripped.lowercased()
        switch low {
        case "gemini-4-neon": return ("gemini-4-neon", "Gemini 4 Neon", "Neon")
        case "gemini-pro-orchestrator-neon": return ("gemini-pro-orchestrator-neon", "Orchestrator (Neon)", "Neon")
        case "gemini-4-hydrogen": return ("gemini-4-hydrogen", "Gemini 4 Hydrogen", "Hydrogen")
        case "gemini-4-carbon": return ("gemini-4-carbon", "Gemini 4 Carbon", "Carbon")
        case "gemini-3.8-flash": return ("gemini-3.8-flash", "Gemini 3.8 Flash", "Flash")
        case "gemini-flash-worker-agy": return ("gemini-flash-worker-agy", "Gemini Flash Worker", "Flash")
        case "gemini-flash-worker-v1": return ("gemini-flash-worker-v1", "Gemini Flash Worker (v1)", "Flash")
        default: break
        }
        let family: String
        if low.contains("neon") { family = "Neon" }
        else if low.contains("hydrogen") || low.contains("3.1-pro") { family = "Hydrogen" }
        else if low.contains("carbon") { family = "Carbon" }
        else if low.contains("flash") { family = "Flash" }
        else if low.contains("claude") { family = "Claude (AGY)" }
        else { family = "Gemini" }
        let pretty = stripped.replacingOccurrences(of: "-", with: " ").capitalized
        return (stripped, pretty, family)
    }

    private static func normalizeAntigravityModel(
        enumId: Int,
        apiProvider: Int,
        dynamicMap: [Int: String]
    ) -> (modelId: String, displayName: String, family: String) {
        let rawName = dynamicMap[enumId]

        switch enumId {
        case 1532, 1535:
            return ("gemini-4-neon", "Gemini 4 Neon", "Neon")
        case 1537:
            return ("gemini-pro-orchestrator-neon", "Orchestrator (Neon)", "Neon")
        case 1525, 1528, 1530, 1531:
            return ("gemini-4-hydrogen", "Gemini 4 Hydrogen", "Hydrogen")
        case 1437:
            return ("gemini-4-carbon", "Gemini 4 Carbon", "Carbon")
        case 1669:
            return ("gemini-flash-worker-agy", "Gemini Flash Worker", "Flash")
        case 1667:
            return ("gemini-flash-worker-v1", "Gemini Flash Worker (v1)", "Flash")
        case 1318:
            return ("gemini-3.8-flash", "Gemini 3.8 Flash", "Flash")
        default:
            break
        }

        if let raw = rawName, !raw.isEmpty {
            return normalizeAntigravityModelString(raw)
        }

        let shortId = enumId >= 1000 ? "M\(enumId - 1000)" : "M\(enumId)"
        if apiProvider == 26 {
            return ("agy-claude-\(enumId)", "Claude via AGY (\(shortId))", "Claude (AGY)")
        }
        return ("agy-gemini-\(enumId)", "Gemini Legacy (\(shortId))", "Gemini Legacy")
    }

    private static func normalizeKiroModel(_ raw: String) -> (displayName: String, family: String) {
        let low = raw.lowercased()
        if low == "kiro-default" || low == "unknown" || low == "auto" {
            return (low == "auto" ? "Kiro Auto" : "Kiro Default", "Kiro")
        }
        if low.contains("opus") {
            let ver = raw.replacingOccurrences(of: "claude-opus-", with: "").replacingOccurrences(of: "-", with: ".")
            return ("Kiro · Opus \(ver)", "Opus")
        }
        if low.contains("sonnet") {
            let ver = raw.replacingOccurrences(of: "claude-sonnet-", with: "").replacingOccurrences(of: "-", with: ".")
            return ("Kiro · Sonnet \(ver)", "Sonnet")
        }
        if low.contains("haiku") {
            let ver = raw.replacingOccurrences(of: "claude-haiku-", with: "").replacingOccurrences(of: "-", with: ".")
            return ("Kiro · Haiku \(ver)", "Haiku")
        }
        if low.contains("gpt") {
            return ("Kiro · \(raw)", "GPT")
        }
        if low.contains("qwen") {
            return ("Kiro · \(raw)", "Qwen")
        }
        return ("Kiro · \(raw)", "Kiro")
    }

    private static func providerLabel(_ provider: String) -> String {
        switch provider {
        case "claude": return "Claude Code"
        case "antigravity": return "Antigravity"
        case "kiro": return "Kiro CLI"
        case "local": return "Local (Qwen)"
        default: return provider.capitalized
        }
    }

    // MARK: - Fast Thread-Safe Date Utilities

    private static func dayStringFromEpoch(_ epochSec: Int64) -> String {
        var t = time_t(epochSec)
        var tmVal = tm()
        localtime_r(&t, &tmVal)
        return String(format: "%04d-%02d-%02d", Int(tmVal.tm_year) + 1900, Int(tmVal.tm_mon) + 1, Int(tmVal.tm_mday))
    }

    private static func dayString(from date: Date) -> String {
        return dayStringFromEpoch(Int64(date.timeIntervalSince1970))
    }

    /// Fast ISO-8601 (`YYYY-MM-DDTHH:MM:SS...Z` or `±HH:MM` / `±HHMM`) parser converted to local `YYYY-MM-DD`.
    private static func dayStringFromISO(_ str: String) -> String? {
        let utf8 = Array(str.utf8)
        guard utf8.count >= 19,
              utf8[4] == 45, utf8[7] == 45,
              (utf8[10] == 84 || utf8[10] == 116 || utf8[10] == 32),
              utf8[13] == 58, utf8[16] == 58 else {
            return nil
        }

        func digit2(_ idx: Int) -> Int32? {
            let a = Int32(utf8[idx]) - 48
            let b = Int32(utf8[idx + 1]) - 48
            guard a >= 0 && a <= 9 && b >= 0 && b <= 9 else { return nil }
            return a * 10 + b
        }

        guard let yHi = digit2(0), let yLo = digit2(2),
              let mon = digit2(5), let mday = digit2(8),
              let hour = digit2(11), let minVal = digit2(14), let sec = digit2(17) else {
            return nil
        }

        let year = yHi * 100 + yLo
        var utcTM = tm()
        utcTM.tm_year = year - 1900
        utcTM.tm_mon = mon - 1
        utcTM.tm_mday = mday
        utcTM.tm_hour = hour
        utcTM.tm_min = minVal
        utcTM.tm_sec = sec
        utcTM.tm_isdst = 0

        var epoch = timegm(&utcTM)
        guard epoch > 0 else { return nil }

        // Handle explicit trailing ±HH:MM or ±HHMM offset (skip past Z or fractional seconds)
        var pos = 19
        if pos < utf8.count && utf8[pos] == 46 { // '.' fractional seconds
            pos += 1
            while pos < utf8.count && utf8[pos] >= 48 && utf8[pos] <= 57 {
                pos += 1
            }
        }
        if pos < utf8.count && (utf8[pos] == 43 || utf8[pos] == 45) { // '+' or '-'
            let sign: Int64 = utf8[pos] == 43 ? 1 : -1
            let rem = utf8.count - (pos + 1)
            if rem >= 5, utf8[pos + 3] == 58, let oh = digit2(pos + 1), let om = digit2(pos + 4) {
                epoch -= Int(sign * (Int64(oh) * 3600 + Int64(om) * 60))
            } else if rem >= 4, let oh = digit2(pos + 1), let om = digit2(pos + 3) {
                epoch -= Int(sign * (Int64(oh) * 3600 + Int64(om) * 60))
            }
        }

        return dayStringFromEpoch(Int64(epoch))
    }

    private static func parseDayToUTCMidnightEpoch(_ day: String) -> Int64? {
        let utf8 = Array(day.utf8)
        guard utf8.count == 10, utf8[4] == 45, utf8[7] == 45 else { return nil }
        func d2(_ idx: Int) -> Int32? {
            let a = Int32(utf8[idx]) - 48
            let b = Int32(utf8[idx + 1]) - 48
            guard a >= 0 && a <= 9 && b >= 0 && b <= 9 else { return nil }
            return a * 10 + b
        }
        guard let yHi = d2(0), let yLo = d2(2), let mon = d2(5), let mday = d2(8) else { return nil }
        var tmVal = tm()
        tmVal.tm_year = yHi * 100 + yLo - 1900
        tmVal.tm_mon = mon - 1
        tmVal.tm_mday = mday
        tmVal.tm_hour = 0
        tmVal.tm_min = 0
        tmVal.tm_sec = 0
        tmVal.tm_isdst = 0
        return Int64(timegm(&tmVal))
    }

    private static func addDays(_ delta: Int, to day: String) -> String {
        guard let epoch = parseDayToUTCMidnightEpoch(day) else { return day }
        var t = time_t(epoch + Int64(delta) * 86400)
        var tmVal = tm()
        gmtime_r(&t, &tmVal)
        return String(format: "%04d-%02d-%02d", Int(tmVal.tm_year) + 1900, Int(tmVal.tm_mon) + 1, Int(tmVal.tm_mday))
    }

    private static func daysBetween(_ start: String, _ end: String) -> Int {
        guard let e1 = parseDayToUTCMidnightEpoch(start), let e2 = parseDayToUTCMidnightEpoch(end) else { return 0 }
        return Int((e2 - e1) / 86400)
    }
}
