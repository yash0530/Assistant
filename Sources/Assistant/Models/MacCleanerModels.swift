import Foundation

public enum ScanType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case caches = "caches"
    case projectClutter = "project_clutter"
    case largeFiles = "large_files"
    case appLeftovers = "app_leftovers"
    case applications = "applications"
    case downloads = "downloads"
    case homeBreakdown = "home_breakdown"

    public var id: String { rawValue }
    public var isActionable: Bool { self != .homeBreakdown }
    public static var actionableCases: [ScanType] { allCases.filter(\.isActionable) }
    public static let largeFileThresholdsMB: [Int] = [50, 100, 250, 500, 1000]

    public var title: String {
        switch self {
        case .caches: "Caches"
        case .projectClutter: "Project Clutter"
        case .largeFiles: "Large Files"
        case .appLeftovers: "App Leftovers"
        case .applications: "Applications"
        case .downloads: "Downloads"
        case .homeBreakdown: "Space Explorer"
        }
    }

    public var symbolName: String {
        switch self {
        case .caches: "square.stack.3d.up"
        case .projectClutter: "shippingbox"
        case .largeFiles: "doc.zipper"
        case .appLeftovers: "sparkles.rectangle.stack"
        case .applications: "macwindow"
        case .downloads: "arrow.down.circle"
        case .homeBreakdown: "map"
        }
    }

    public var summary: String {
        switch self {
        case .caches: "App caches, logs and developer build data"
        case .projectClutter: "node_modules, virtualenvs and build output in your code"
        case .largeFiles: "Big files and downloaded AI models in your home folder"
        case .appLeftovers: "Data left behind by apps you’ve removed"
        case .applications: "Installed apps by size and when you last opened them"
        case .downloads: "What’s piling up in ~/Downloads, by age"
        case .homeBreakdown: "Where the space in your home folder goes"
        }
    }

    public var looksAt: [String] {
        switch self {
        case .caches: [
            "Each app’s folder in ~/Library/Caches and ~/Library/Logs",
            "Xcode DerivedData, device support files and simulator caches",
            "npm, pnpm, Yarn, pip, uv, Gradle, Cargo and CocoaPods caches"
        ]
        case .projectClutter: [
            "node_modules, .venv and venv folders inside your projects",
            "Build output such as .next, Rust target and Swift .build",
            "Never your source code — only folders one command recreates"
        ]
        case .largeFiles: [
            "Every file over the size you choose, outside ~/Library",
            "Disk images, videos, archives and virtual machines",
            "Downloaded models in LM Studio and Ollama, one model at a time"
        ]
        case .appLeftovers: [
            "Application Support, Containers, Preferences and saved state",
            "Matched against every installed app, including Apple’s",
            "Anything modified in the last week is assumed to be in use"
        ]
        case .applications: [
            "Apps in /Applications and ~/Applications",
            "Last-opened dates from Spotlight",
            "Apps installed by an admin are shown but can’t be removed here"
        ]
        case .downloads: [
            "Everything over 1 MB at the top level of ~/Downloads",
            "Folders are measured as a whole",
            "Grouped by how long ago each item arrived"
        ]
        case .homeBreakdown: [
            "The size of every folder at the top of your home folder",
            "The same for ~/Library, where apps keep their data"
        ]
        }
    }

    public var guidance: String {
        switch self {
        case .caches: "Items marked Safe are rebuilt automatically the next time they’re needed. Quit an app before clearing its cache."
        case .projectClutter: "Projects untouched for a month are marked Safe. For anything you’re working on, you’ll need to reinstall dependencies before the next run."
        case .largeFiles: "These are your own files, so nothing here is marked Safe. Sort by age to find what you’ve forgotten about."
        case .appLeftovers: "Each item matches no installed app, but some belong to command-line tools. If a name doesn’t ring a bell, reveal it in Finder first."
        case .applications: "Removing an app leaves its settings behind. Run App Leftovers afterwards to clear them too."
        case .downloads: "Installers (.dmg, .pkg) are usually safe to remove once the app is installed."
        case .homeBreakdown: "An overview to point you in the right direction. Click any folder to drill in or reveal it in Finder."
        }
    }

    public var preferredGroupOrder: [String]? {
        switch self {
        case .downloads:
            ["Over a year old", "6–12 months old", "3–6 months old", "1–3 months old", "Added in the last month"]
        case .applications:
            ["Not opened in over a year", "Not opened in 6–12 months", "Not opened in 1–6 months", "No record of being opened", "Opened in the last month"]
        case .projectClutter:
            ["Projects idle for 6+ months", "Projects idle for 1–6 months", "Projects you're working on"]
        default:
            nil
        }
    }
}

public enum ScanStatus: String, Codable, Sendable {
    case running, completed, failed, cancelled
}

public enum Safety: String, Codable, CaseIterable, Sendable {
    case safe, review, locked
}

public struct DiskInfo: Codable, Equatable, Sendable {
    public let total: Int64
    public let used: Int64
    public let free: Int64
    public let usePercent: Double
    public let totalHuman: String
    public let usedHuman: String
    public let freeHuman: String
    public let purgeable: Int64
    public let purgeableHuman: String

    enum CodingKeys: String, CodingKey {
        case total, used, free, purgeable
        case usePercent = "use_percent"
        case totalHuman = "total_human"
        case usedHuman = "used_human"
        case freeHuman = "free_human"
        case purgeableHuman = "purgeable_human"
    }
}

public struct SystemInfo: Codable, Equatable, Sendable {
    public let hostname: String
    public let username: String
    public let macosVersion: String
    public let machine: String
    public let home: String
    public let sandboxed: Bool

    enum CodingKeys: String, CodingKey {
        case hostname, username, machine, home, sandboxed
        case macosVersion = "macos_version"
    }
}

public struct TrashInfo: Codable, Equatable, Sendable {
    public let accessible: Bool
    public let size: Int64?
    public let sizeHuman: String?
    public let items: Int?
    public let movedThisSession: Int64
    public let movedThisSessionHuman: String
    public let putBackAvailable: Bool
    public let freed: Int64?
    public let freedHuman: String?

    enum CodingKeys: String, CodingKey {
        case accessible, size, items, freed
        case sizeHuman = "size_human"
        case movedThisSession = "moved_this_session"
        case movedThisSessionHuman = "moved_this_session_human"
        case putBackAvailable = "put_back_available"
        case freedHuman = "freed_human"
    }
}

public struct FileEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let size: Int64
    public let sizeHuman: String
    public let isDir: Bool
    public let group: String
    public let kind: String
    public let safety: Safety
    public let note: String?
    public let ageDays: Double?
    public let removable: Bool
    public let needsAdmin: Bool

    enum CodingKeys: String, CodingKey {
        case path, name, size, group, kind, safety, note, removable
        case sizeHuman = "size_human"
        case isDir = "is_dir"
        case ageDays = "age_days"
        case needsAdmin = "needs_admin"
    }
}

public struct ScanSummary: Codable, Equatable, Sendable {
    public let scanId: String
    public let scanType: ScanType
    public let status: ScanStatus
    public let startedAt: Date
    public let completedAt: Date?
    public let error: String?
    public let progress: String
    public let itemsExamined: Int
    public let truncated: Bool
    public var totalSize: Int64
    public var totalSizeHuman: String
    public var fileCount: Int
    public let durationSeconds: Double?

    enum CodingKeys: String, CodingKey {
        case status, error, progress, truncated
        case scanId = "scan_id"
        case scanType = "scan_type"
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case itemsExamined = "items_examined"
        case totalSize = "total_size"
        case totalSizeHuman = "total_size_human"
        case fileCount = "file_count"
        case durationSeconds = "duration_seconds"
    }
}

public struct ScanResult: Codable, Equatable, Sendable {
    public let scanId: String
    public let scanType: ScanType
    public let status: ScanStatus
    public let startedAt: Date
    public let completedAt: Date?
    public let error: String?
    public let progress: String
    public let itemsExamined: Int
    public let truncated: Bool
    public var totalSize: Int64
    public var totalSizeHuman: String
    public var fileCount: Int
    public let durationSeconds: Double?
    public var results: [FileEntry]

    enum CodingKeys: String, CodingKey {
        case status, error, progress, truncated, results
        case scanId = "scan_id"
        case scanType = "scan_type"
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case itemsExamined = "items_examined"
        case totalSize = "total_size"
        case totalSizeHuman = "total_size_human"
        case fileCount = "file_count"
        case durationSeconds = "duration_seconds"
    }
}

public struct ScanRequest: Encodable, Sendable {
    public let scanType: ScanType
    public let thresholdMb: Int?
    enum CodingKeys: String, CodingKey {
        case scanType = "scan_type"
        case thresholdMb = "threshold_mb"
    }
}

public struct CancelScanResponse: Codable, Sendable {
    public let cancelled: Bool
}

public struct TrashRequest: Encodable, Sendable {
    public let scanId: String
    public let paths: [String]
    enum CodingKeys: String, CodingKey {
        case scanId = "scan_id"
        case paths
    }
}

public struct TrashItemResult: Codable, Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let success: Bool
    public let size: Int64
    public let error: String?
    public let needsAdmin: Bool
    enum CodingKeys: String, CodingKey {
        case path, success, size, error
        case needsAdmin = "needs_admin"
    }
}

public struct TrashResponse: Codable, Sendable {
    public let moved: Int
    public let failed: Int
    public let bytesMoved: Int64
    public let bytesMovedHuman: String
    public let putBackAvailable: Bool
    public let details: [TrashItemResult]
    public let needsAdmin: Int
    public let adminBytes: Int64
    public let adminBytesHuman: String
    public let adminCommand: String?

    enum CodingKeys: String, CodingKey {
        case moved, failed, details
        case bytesMoved = "bytes_moved"
        case bytesMovedHuman = "bytes_moved_human"
        case putBackAvailable = "put_back_available"
        case needsAdmin = "needs_admin"
        case adminBytes = "admin_bytes"
        case adminBytesHuman = "admin_bytes_human"
        case adminCommand = "admin_command"
    }
}

public struct RevealRequest: Encodable, Sendable {
    public let path: String
}

public struct RevealResponse: Codable, Sendable {
    public let revealed: Bool
}

public struct SpaceChild: Codable, Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let size: Int64
    public let sizeHuman: String
    public let isDir: Bool

    enum CodingKeys: String, CodingKey {
        case path, name, size
        case sizeHuman = "size_human"
        case isDir = "is_dir"
    }
}

public struct SpaceListing: Codable, Equatable, Sendable {
    public let path: String
    public let total: Int64
    public let totalHuman: String
    public let truncated: Bool
    public let children: [SpaceChild]

    enum CodingKeys: String, CodingKey {
        case path, total, truncated, children
        case totalHuman = "total_human"
    }
}

public struct APIErrorDetail: Decodable, Sendable {
    public let detail: String?
}

// MARK: - Formatting & Deduplication Helpers

public enum MacCleanerFormat {
    private static let decimalUnits: [(threshold: Double, unit: String)] = [
        (1_000_000_000_000, "TB"),
        (1_000_000_000, "GB"),
        (1_000_000, "MB"),
        (1_000, "KB"),
    ]

    public static func splitDecimalBytes(_ bytes: Int64) -> (value: String, unit: String) {
        let absVal = Double(max(0, bytes))
        for item in decimalUnits where absVal >= item.threshold {
            let scaled = absVal / item.threshold
            let formatted = scaled >= 100 ? String(format: "%.0f", scaled) : String(format: "%.1f", scaled)
            return (formatted, item.unit)
        }
        return ("\(max(0, bytes))", "B")
    }

    public static func formatDecimalBytes(_ bytes: Int64) -> String {
        let parts = splitDecimalBytes(bytes)
        return "\(parts.value) \(parts.unit)"
    }

    public static func formatAge(_ days: Double?) -> String {
        guard let days else { return "—" }
        if days < 1 { return "Today" }
        if days < 2 { return "Yesterday" }
        if days < 30 { return "\(Int(days)) days" }
        if days < 365 {
            let m = max(1, Int(days / 30))
            return m == 1 ? "1 month" : "\(m) months"
        }
        let y = max(1, Int(days / 365))
        return y == 1 ? "1 year" : "\(y) years"
    }

    public static func plural(_ count: Int, _ singular: String, _ pluralForm: String? = nil) -> String {
        let formatted = count.formatted(.number)
        if count == 1 { return "\(formatted) \(singular)" }
        return "\(formatted) \(pluralForm ?? (singular + "s"))"
    }

    public static func tildify(_ path: String, home: String) -> String {
        if path == home { return "~" }
        let prefix = home.hasSuffix("/") ? home : home + "/"
        if path.hasPrefix(prefix) {
            return "~/" + String(path.dropFirst(prefix.count))
        }
        return path
    }

    public static func parentFolder(of path: String, home: String) -> String {
        let tilde = tildify(path, home: home)
        guard let idx = tilde.lastIndex(of: "/") else { return tilde }
        let parent = String(tilde[..<idx])
        return parent.isEmpty ? "/" : parent
    }

    /// Deduplicates nested folders & files across scan results so reclaimable totals count each byte once.
    public static func uniqueRemovableBytes(from lists: [[FileEntry]]) -> Int64 {
        let sorted = lists
            .flatMap { $0 }
            .filter(\.removable)
            .sorted { ($0.path + "/") < ($1.path + "/") }

        var total: Int64 = 0
        var lastKeptPrefix = ""
        for entry in sorted {
            let entryPrefix = entry.path + "/"
            if !lastKeptPrefix.isEmpty, entryPrefix.hasPrefix(lastKeptPrefix) {
                continue
            }
            total += entry.size
            lastKeptPrefix = entryPrefix
        }
        return total
    }
}
