import AppKit
import Combine
import Foundation
import SwiftUI

/// Thread-safe registry so `deinit` (nonisolated) can cancel all structured tasks without actor warnings.
private final class CleanerTaskRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var pollTasks: [ScanType: Task<Void, Never>] = [:]
    private var spaceTask: Task<Void, Never>?
    private var toastTasks: [UUID: Task<Void, Never>] = [:]
    private var connectTask: Task<MacCleanerClient?, Never>?

    func setPollTask(_ task: Task<Void, Never>?, for type: ScanType) {
        lock.lock()
        let old = pollTasks[type]
        pollTasks[type] = task
        lock.unlock()
        old?.cancel()
    }

    func cancelPollTask(for type: ScanType) {
        setPollTask(nil, for: type)
    }

    func setSpaceTask(_ task: Task<Void, Never>?) {
        lock.lock()
        let old = spaceTask
        spaceTask = task
        lock.unlock()
        old?.cancel()
    }

    func setToastTask(_ task: Task<Void, Never>?, for id: UUID) {
        lock.lock()
        let old = toastTasks[id]
        toastTasks[id] = task
        lock.unlock()
        old?.cancel()
    }

    func cancelToastTask(for id: UUID) {
        setToastTask(nil, for: id)
    }

    func getConnectTask() -> Task<MacCleanerClient?, Never>? {
        lock.lock()
        defer { lock.unlock() }
        return connectTask
    }

    func setConnectTask(_ task: Task<MacCleanerClient?, Never>?) {
        lock.lock()
        connectTask = task
        lock.unlock()
    }

    func cancelAll() {
        lock.lock()
        let polls = Array(pollTasks.values)
        pollTasks.removeAll()
        let space = spaceTask
        spaceTask = nil
        let toasts = Array(toastTasks.values)
        toastTasks.removeAll()
        let connect = connectTask
        connectTask = nil
        lock.unlock()

        polls.forEach { $0.cancel() }
        space?.cancel()
        toasts.forEach { $0.cancel() }
        connect?.cancel()
    }
}

@MainActor
public final class MacCleanerStore: ObservableObject {
    @Published public private(set) var isConnecting: Bool = false
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var connectionError: String?

    @Published public private(set) var disk: DiskInfo?
    @Published public private(set) var system: SystemInfo?
    @Published public private(set) var trash: TrashInfo?

    @Published public private(set) var summaries: [ScanType: ScanSummary] = [:]
    @Published public private(set) var results: [ScanType: ScanResult] = [:]
    @Published public var largeFileThresholdMB: Int = 100
    @Published public private(set) var selections: [ScanType: Set<String>] = [:]

    @Published public private(set) var isMovingToTrash: Bool = false
    @Published public private(set) var isEmptyingTrash: Bool = false

    @Published public private(set) var spaceListing: SpaceListing?
    @Published public private(set) var currentSpacePath: String = ""
    @Published public private(set) var isLoadingSpace: Bool = false
    @Published public private(set) var spaceError: String?

    @Published public var activeSheet: CleanerSheet?
    @Published public private(set) var toasts: [CleanerToast] = []

    private let server: MacCleanerServer
    private var client: MacCleanerClient?
    private let tasks = CleanerTaskRegistry()

    // Mirrors of active tasks kept on MainActor for structured inspection
    private var pollTasks: [ScanType: Task<Void, Never>] = [:]
    private var spaceTask: Task<Void, Never>?
    private var toastTasks: [UUID: Task<Void, Never>] = [:]

    public init(server: MacCleanerServer) {
        self.server = server
    }

    deinit {
        tasks.cancelAll()
    }

    // MARK: - Computed Helpers

    public var homePath: String {
        system?.home ?? NSHomeDirectory()
    }

    public var anyScanRunning: Bool {
        summaries.values.contains { $0.status == .running }
    }

    public var totalReclaimableBytes: Int64 {
        let lists = ScanType.actionableCases.compactMap { type -> [FileEntry]? in
            guard let res = results[type], res.status == .completed else { return nil }
            return res.results
        }
        return MacCleanerFormat.uniqueRemovableBytes(from: lists)
    }

    public var maxActionableScanBytes: Int64 {
        ScanType.actionableCases
            .compactMap { summaries[$0]?.totalSize }
            .max() ?? 0
    }

    public func summary(for type: ScanType) -> ScanSummary? {
        summaries[type]
    }

    public func result(for type: ScanType) -> ScanResult? {
        results[type]
    }

    public func isSelected(_ path: String, in type: ScanType) -> Bool {
        selections[type]?.contains(path) ?? false
    }

    public func selectedEntries(for type: ScanType) -> [FileEntry] {
        guard let selected = selections[type], !selected.isEmpty,
              let entries = results[type]?.results else {
            return []
        }
        return entries.filter { $0.removable && selected.contains($0.path) }
    }

    public func selectedBytes(for type: ScanType) -> Int64 {
        selectedEntries(for: type).reduce(0) { $0 + $1.size }
    }

    // MARK: - Connection & Initial Sync

    public func connectIfNeeded(force: Bool = false) {
        if !force, client != nil, isConnected {
            return
        }
        Task {
            _ = await ensureClient(force: force)
        }
    }

    private func ensureClient(force: Bool = false) async -> MacCleanerClient? {
        if !force, let existing = client, isConnected {
            return existing
        }

        if !force, let inFlight = tasks.getConnectTask() {
            return await inFlight.value
        }

        if force {
            tasks.getConnectTask()?.cancel()
            tasks.setConnectTask(nil)
            client = nil
            isConnected = false
        }

        isConnecting = true
        connectionError = nil

        let serverRef = server
        let connectTask = Task<MacCleanerClient?, Never> { [weak self] in
            let baseURL: URL? = await Task.detached(priority: .userInitiated) {
                serverRef.ensureRunning()
            }.value

            guard let self else { return nil }
            defer {
                self.isConnecting = false
                self.tasks.setConnectTask(nil)
            }

            if Task.isCancelled { return nil }

            guard let baseURL else {
                self.client = nil
                self.isConnected = false
                self.connectionError = serverRef.currentError ?? "Failed to start Mac Cleaner backend."
                return nil
            }

            let newClient = MacCleanerClient(baseURL: baseURL)
            self.client = newClient
            self.isConnected = true
            self.connectionError = nil

            await self.bootstrapData(using: newClient)
            return newClient
        }

        tasks.setConnectTask(connectTask)
        return await connectTask.value
    }

    private func bootstrapData(using activeClient: MacCleanerClient) async {
        async let diskTask = try? activeClient.getDisk()
        async let systemTask = try? activeClient.getSystem()
        async let trashTask = try? activeClient.getTrash()
        async let scansTask = try? activeClient.listScans()

        let (fetchedDisk, fetchedSystem, fetchedTrash, fetchedScans) = await (
            diskTask, systemTask, trashTask, scansTask
        )

        if let fetchedDisk { self.disk = fetchedDisk }
        if let fetchedSystem {
            self.system = fetchedSystem
            if self.currentSpacePath.isEmpty {
                self.currentSpacePath = fetchedSystem.home
            }
        }
        if let fetchedTrash { self.trash = fetchedTrash }

        guard let fetchedScans else { return }

        var completedToFetch: [ScanSummary] = []
        for summary in fetchedScans {
            self.summaries[summary.scanType] = summary
            switch summary.status {
            case .running:
                startPolling(scanType: summary.scanType, scanId: summary.scanId, client: activeClient)
            case .completed:
                if summary.scanType.isActionable,
                   self.results[summary.scanType]?.scanId != summary.scanId {
                    completedToFetch.append(summary)
                }
            case .failed, .cancelled:
                break
            }
        }

        if !completedToFetch.isEmpty {
            await withTaskGroup(of: (ScanType, ScanResult?).self) { group in
                for summary in completedToFetch {
                    group.addTask {
                        let result = try? await activeClient.getScanResult(id: summary.scanId)
                        return (summary.scanType, result)
                    }
                }
                for await (type, res) in group {
                    if let res {
                        self.results[type] = res
                    }
                }
            }
        }
    }

    public func refreshDiskAndTrash() {
        Task {
            guard let activeClient = await ensureClient() else { return }
            async let diskFetch = activeClient.getDisk()
            async let trashFetch = activeClient.getTrash()
            if let fetchedDisk = try? await diskFetch {
                self.disk = fetchedDisk
            }
            if let fetchedTrash = try? await trashFetch {
                self.trash = fetchedTrash
            }
        }
    }

    // MARK: - Scanning

    public func runScan(_ type: ScanType, thresholdMB: Int? = nil) {
        if type == .homeBreakdown {
            let target = currentSpacePath.isEmpty ? homePath : currentSpacePath
            navigateSpace(to: target)
            return
        }

        Task {
            guard let activeClient = await ensureClient() else { return }
            let threshold = type == .largeFiles ? (thresholdMB ?? largeFileThresholdMB) : nil

            cancelPolling(for: type)
            selections[type] = nil

            do {
                let summary = try await activeClient.startScan(type: type, thresholdMB: threshold)
                self.summaries[type] = summary
                startPolling(scanType: type, scanId: summary.scanId, client: activeClient)
            } catch {
                self.showToast(
                    "Couldn’t start \(type.title) scan",
                    detail: error.localizedDescription,
                    tone: .critical
                )
            }
        }
    }

    public func runAllActionableScans() {
        for type in ScanType.actionableCases {
            if summaries[type]?.status == .running { continue }
            runScan(type)
        }
    }

    public func cancelScan(_ type: ScanType) {
        guard let scanId = summaries[type]?.scanId else { return }
        cancelPolling(for: type)

        Task {
            guard let activeClient = await ensureClient() else { return }
            do {
                _ = try await activeClient.cancelScan(id: scanId)
                if let updatedSummary = try? await activeClient.getScanSummary(id: scanId) {
                    self.summaries[type] = updatedSummary
                }
                self.showToast("Cancelled \(type.title) scan", tone: .neutral)
            } catch {
                self.showToast(
                    "Couldn’t cancel \(type.title) scan",
                    detail: error.localizedDescription,
                    tone: .warning
                )
            }
        }
    }

    private func cancelPolling(for type: ScanType) {
        pollTasks[type]?.cancel()
        pollTasks[type] = nil
        tasks.cancelPollTask(for: type)
    }

    private func startPolling(scanType: ScanType, scanId: String, client activeClient: MacCleanerClient) {
        cancelPolling(for: scanType)

        let task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if Task.isCancelled { break }
                guard let self else { break }

                do {
                    let summary = try await activeClient.getScanSummary(id: scanId)
                    if Task.isCancelled { break }
                    self.summaries[scanType] = summary

                    if summary.status != .running {
                        if summary.status == .completed {
                            let fullResult = try await activeClient.getScanResult(id: scanId)
                            if !Task.isCancelled {
                                self.results[scanType] = fullResult
                                self.refreshDiskAndTrash()
                            }
                        } else if summary.status == .failed {
                            self.showToast(
                                "\(scanType.title) scan failed",
                                detail: summary.error,
                                tone: .critical
                            )
                        }
                        break
                    }
                } catch {
                    if Task.isCancelled { break }
                    // Retry a couple of times or stop on 404
                    if case MacCleanerClientError.httpError(let code, let detail) = error, code == 404 {
                        self.showToast("\(scanType.title) scan expired", detail: detail, tone: .warning)
                        break
                    }
                }
            }

            if let self {
                self.pollTasks[scanType] = nil
                self.tasks.setPollTask(nil, for: scanType)
            }
        }

        pollTasks[scanType] = task
        tasks.setPollTask(task, for: scanType)
    }

    // MARK: - Selection

    public func toggleSelection(type: ScanType, path: String) {
        if let entry = results[type]?.results.first(where: { $0.path == path }), !entry.removable {
            return
        }
        var current = selections[type] ?? []
        if current.contains(path) {
            current.remove(path)
        } else {
            current.insert(path)
        }
        selections[type] = current.isEmpty ? nil : current
    }

    public func selectGroup(type: ScanType, paths: [String], selected: Bool) {
        let removableSet: Set<String>
        if let entries = results[type]?.results {
            removableSet = Set(entries.filter(\.removable).map(\.path))
        } else {
            removableSet = Set(paths)
        }

        var current = selections[type] ?? []
        if selected {
            for path in paths where removableSet.contains(path) {
                current.insert(path)
            }
        } else {
            for path in paths {
                current.remove(path)
            }
        }
        selections[type] = current.isEmpty ? nil : current
    }

    public func selectAllSafe(for type: ScanType) {
        guard let entries = results[type]?.results else { return }
        let safePaths = entries
            .filter { $0.safety == .safe && $0.removable }
            .map(\.path)
        guard !safePaths.isEmpty else { return }
        var current = selections[type] ?? []
        current.formUnion(safePaths)
        selections[type] = current
    }

    public func clearSelection(for type: ScanType) {
        selections[type] = nil
    }

    // MARK: - Trash & Finder Actions

    public func requestMoveToTrash(type: ScanType, entries: [FileEntry]) {
        let removable = entries.filter(\.removable)
        guard !removable.isEmpty,
              let scanId = results[type]?.scanId ?? summaries[type]?.scanId else {
            return
        }

        activeSheet = .confirmTrash(
            ConfirmTrashPayload(
                scanType: type,
                scanId: scanId,
                entries: removable,
                putBackAvailable: trash?.putBackAvailable ?? true
            )
        )
    }

    public func executeMoveToTrash() {
        guard case .confirmTrash(let payload) = activeSheet else { return }
        guard !isMovingToTrash else { return }
        isMovingToTrash = true

        Task {
            defer { self.isMovingToTrash = false }
            guard let activeClient = await ensureClient() else { return }

            do {
                let response = try await activeClient.moveToTrash(
                    scanId: payload.scanId,
                    paths: payload.entries.map(\.path)
                )

                let movedPaths = Set(response.details.filter(\.success).map(\.path))
                if !movedPaths.isEmpty {
                    pruneMovedEntries(movedPaths, in: payload.scanType)
                }

                self.activeSheet = nil
                self.refreshDiskAndTrash()

                if response.moved > 0 {
                    let countLabel = MacCleanerFormat.plural(response.moved, "item")
                    let detail = response.putBackAvailable
                        ? "Moved \(countLabel) to Finder Trash."
                        : "Moved \(countLabel) to ~/.Trash."
                    self.showToast(
                        "Reclaimed \(response.bytesMovedHuman)",
                        detail: detail,
                        tone: .positive
                    )
                }

                if response.failed > 0 {
                    let firstError = response.details.first(where: { !$0.success && !$0.needsAdmin })?.error
                    self.showToast(
                        "\(MacCleanerFormat.plural(response.failed, "item")) couldn’t be moved",
                        detail: firstError,
                        tone: .warning
                    )
                }

                if response.needsAdmin > 0, let adminCmd = response.adminCommand, !adminCmd.isEmpty {
                    self.activeSheet = .adminCommand(
                        AdminCommandPayload(
                            count: response.needsAdmin,
                            bytesHuman: response.adminBytesHuman,
                            command: adminCmd
                        )
                    )
                }
            } catch {
                self.showToast(
                    "Couldn’t move items to Trash",
                    detail: error.localizedDescription,
                    tone: .critical
                )
            }
        }
    }

    private func pruneMovedEntries(_ movedPaths: Set<String>, in type: ScanType) {
        if var selection = selections[type] {
            selection.subtract(movedPaths)
            selections[type] = selection.isEmpty ? nil : selection
        }

        if var existingResult = results[type] {
            existingResult.results.removeAll { movedPaths.contains($0.path) }
            let newTotal = existingResult.results.reduce(Int64(0)) { $0 + $1.size }
            existingResult.totalSize = newTotal
            existingResult.totalSizeHuman = MacCleanerFormat.formatDecimalBytes(newTotal)
            existingResult.fileCount = existingResult.results.count
            results[type] = existingResult

            if var existingSummary = summaries[type] {
                existingSummary.totalSize = newTotal
                existingSummary.totalSizeHuman = existingResult.totalSizeHuman
                existingSummary.fileCount = existingResult.fileCount
                summaries[type] = existingSummary
            }
        }
    }

    public func requestEmptyTrash() {
        activeSheet = .confirmEmptyTrash(ConfirmEmptyTrashPayload(trash: trash))
    }

    public func executeEmptyTrash() {
        guard !isEmptyingTrash else { return }
        isEmptyingTrash = true

        Task {
            defer { self.isEmptyingTrash = false }
            guard let activeClient = await ensureClient() else { return }

            do {
                let updatedTrash = try await activeClient.emptyTrash()
                self.trash = updatedTrash
                self.activeSheet = nil
                self.refreshDiskAndTrash()

                if let freed = updatedTrash.freed, freed > 0,
                   let freedHuman = updatedTrash.freedHuman {
                    self.showToast("Trash emptied", detail: "Freed \(freedHuman) on disk.", tone: .positive)
                } else {
                    self.showToast("Trash emptied", tone: .positive)
                }
            } catch {
                self.showToast(
                    "Couldn’t empty Trash",
                    detail: error.localizedDescription,
                    tone: .critical
                )
            }
        }
    }

    public func reveal(path: String) {
        Task {
            guard let activeClient = await ensureClient() else { return }
            do {
                _ = try await activeClient.revealInFinder(path: path)
            } catch {
                self.showToast(
                    "Couldn’t reveal in Finder",
                    detail: error.localizedDescription,
                    tone: .warning
                )
            }
        }
    }

    // MARK: - Space Explorer

    public func navigateSpace(to path: String) {
        let targetPath = path.isEmpty ? homePath : path
        currentSpacePath = targetPath
        isLoadingSpace = true
        spaceError = nil

        spaceTask?.cancel()
        tasks.setSpaceTask(nil)

        let task = Task { [weak self] in
            guard let self else { return }
            guard let activeClient = await self.ensureClient() else {
                self.isLoadingSpace = false
                self.spaceError = self.connectionError ?? "Mac Cleaner backend is unavailable."
                return
            }

            do {
                let listing = try await activeClient.getSpace(path: targetPath)
                if Task.isCancelled { return }
                self.spaceListing = listing
                self.currentSpacePath = listing.path
                self.isLoadingSpace = false
                self.spaceError = nil
            } catch {
                if Task.isCancelled { return }
                self.isLoadingSpace = false
                self.spaceError = error.localizedDescription
            }

            self.spaceTask = nil
            self.tasks.setSpaceTask(nil)
        }

        spaceTask = task
        tasks.setSpaceTask(task)
    }

    public var activeSpacePath: String {
        spaceListing?.path ?? (currentSpacePath.isEmpty ? homePath : currentSpacePath)
    }

    public var canGoUpInSpaceExplorer: Bool {
        spaceBreadcrumbs(for: activeSpacePath).count > 1
    }

    public func navigateUpInSpaceExplorer() {
        let crumbs = spaceBreadcrumbs(for: activeSpacePath)
        guard crumbs.count > 1 else { return }
        navigateSpace(to: crumbs[crumbs.count - 2].path)
    }

    public func spaceBreadcrumbs(for path: String) -> [(name: String, path: String)] {
        let standardizedHome = URL(fileURLWithPath: homePath).standardizedFileURL.path
        let target = path.isEmpty ? standardizedHome : URL(fileURLWithPath: path).standardizedFileURL.path

        var crumbs: [(name: String, path: String)] = [("~", standardizedHome)]
        guard target != standardizedHome else { return crumbs }

        let homePrefix = standardizedHome.hasSuffix("/") ? standardizedHome : standardizedHome + "/"
        guard target.hasPrefix(homePrefix) else {
            return crumbs
        }

        let relative = String(target.dropFirst(homePrefix.count))
        let components = relative.split(separator: "/").map(String.init)
        var running = standardizedHome
        for component in components {
            running = (running as NSString).appendingPathComponent(component)
            crumbs.append((component, running))
        }
        return crumbs
    }

    // MARK: - Clipboard & Toasts

    public func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        showToast("Copied command to clipboard", tone: .positive, duration: 3.0)
    }

    public func showToast(
        _ title: String,
        detail: String? = nil,
        tone: StatusTone = .info,
        duration: TimeInterval = 4.5
    ) {
        let toast = CleanerToast(title: title, detail: detail, tone: tone)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toasts.append(toast)
            if toasts.count > 4 {
                let removed = toasts.removeFirst()
                toastTasks[removed.id]?.cancel()
                toastTasks[removed.id] = nil
                tasks.cancelToastTask(for: removed.id)
            }
        }

        let dismissTask = Task { [weak self] in
            let nanos = UInt64(max(1.0, duration) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled, let self else { return }
            self.dismissToast(toast.id)
        }
        toastTasks[toast.id] = dismissTask
        tasks.setToastTask(dismissTask, for: toast.id)
    }

    public func dismissToast(_ id: UUID) {
        toastTasks[id]?.cancel()
        toastTasks[id] = nil
        tasks.cancelToastTask(for: id)
        withAnimation(.easeOut(duration: 0.2)) {
            toasts.removeAll { $0.id == id }
        }
    }
}
