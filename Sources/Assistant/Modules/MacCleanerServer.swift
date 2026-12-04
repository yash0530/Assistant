import Foundation
import Darwin
import Network

public final class MacCleanerServer: @unchecked Sendable {
    private let startQueue = DispatchQueue(label: "com.assistant.app.maccleaner.start")
    private let stateLock = NSLock()
    private var process: Process?
    private var activePort: UInt16 = 0
    private var lastError: String?

    private static let preferredPort: UInt16 = 47822
    private static let fallbackPortRange: ClosedRange<UInt16> = 47822...47832

    public init() {}

    public var currentError: String? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return lastError
    }

    /// Starts the local Mac Cleaner FastAPI server if not already running and returns its base URL.
    public func ensureRunning() -> URL? {
        return startQueue.sync {
            stateLock.lock()
            let existingProcess = process
            let existingPort = activePort
            stateLock.unlock()

            if let proc = existingProcess, proc.isRunning, existingPort > 0, isHealthy(port: existingPort) {
                setError(nil)
                return URL(string: "http://127.0.0.1:\(existingPort)/")
            }

            if existingProcess == nil, isHealthy(port: Self.preferredPort) {
                setError(nil)
                return URL(string: "http://127.0.0.1:\(Self.preferredPort)/")
            }

            // Clean up any stale owned process
            if let proc = existingProcess {
                if proc.isRunning {
                    proc.terminate()
                }
                stateLock.lock()
                process = nil
                activePort = 0
                stateLock.unlock()
            }

            guard let macCleanerDir = resolveMacCleanerDirectory() else {
                setError("Could not locate Modules/MacCleaner assets.")
                return nil
            }
            guard let pythonExec = resolvePythonExecutable(macCleanerDir: macCleanerDir) else {
                setError("Python environment with FastAPI/Uvicorn not found. Run `make setup` to initialize Modules/MacCleaner/.venv.")
                return nil
            }

            for candidatePort in Self.fallbackPortRange {
                if isHealthy(port: candidatePort) {
                    setError(nil)
                    return URL(string: "http://127.0.0.1:\(candidatePort)/")
                }
                guard isPortAvailable(candidatePort) else {
                    continue
                }

                if let url = launchServer(port: candidatePort, macCleanerDir: macCleanerDir, pythonExec: pythonExec) {
                    setError(nil)
                    return url
                }
            }

            setError("Failed to start Mac Cleaner backend server. Run `make setup` and retry.")
            return nil
        }
    }

    public func stop() {
        stateLock.lock()
        let current = process
        process = nil
        activePort = 0
        stateLock.unlock()

        guard let proc = current, proc.isRunning else { return }
        let pid = proc.processIdentifier
        proc.terminate()

        let deadline = Date().addingTimeInterval(0.5)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if proc.isRunning, pid > 0 {
            kill(pid, SIGKILL)
        }
    }

    // MARK: - Resolution & Process Management

    private func setError(_ message: String?) {
        stateLock.lock()
        lastError = message
        stateLock.unlock()
    }

    private func launchServer(port: UInt16, macCleanerDir: URL, pythonExec: String) -> URL? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonExec)
        proc.arguments = ["-m", "backend.main", "--no-browser"]
        proc.currentDirectoryURL = macCleanerDir

        var env = ProcessInfo.processInfo.environment
        env["MAC_CLEANER_HOST"] = "127.0.0.1"
        env["MAC_CLEANER_PORT"] = "\(port)"
        env["PYTHONPATH"] = macCleanerDir.path
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env

        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return nil
        }

        // Poll /api/health every 150ms for up to 6s
        for _ in 0..<40 {
            if !proc.isRunning {
                break
            }
            if isHealthy(port: port) {
                stateLock.lock()
                self.process = proc
                self.activePort = port
                stateLock.unlock()
                return URL(string: "http://127.0.0.1:\(port)/")
            }
            Thread.sleep(forTimeInterval: 0.15)
        }

        if proc.isRunning {
            let pid = proc.processIdentifier
            proc.terminate()
            Thread.sleep(forTimeInterval: 0.1)
            if proc.isRunning, pid > 0 {
                kill(pid, SIGKILL)
            }
        }
        return nil
    }

    private func resolveMacCleanerDirectory() -> URL? {
        let fm = FileManager.default

        let appSupportCandidate = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Assistant/MacCleaner", isDirectory: true)
        if isValidMacCleanerDirectory(appSupportCandidate, fm: fm) {
            return appSupportCandidate
        }

        if let bundleRes = Bundle.main.resourceURL?.appendingPathComponent("MacCleaner", isDirectory: true),
           isValidMacCleanerDirectory(bundleRes, fm: fm) {
            return bundleRes
        }

        let sourceRepoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Modules
            .deletingLastPathComponent() // Assistant
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // repo root
        let repoCandidate = sourceRepoRoot.appendingPathComponent("Modules/MacCleaner", isDirectory: true)
        if isValidMacCleanerDirectory(repoCandidate, fm: fm) {
            return repoCandidate
        }

        let bundleParentRoot = Bundle.main.bundleURL
            .deletingLastPathComponent() // build/
            .deletingLastPathComponent() // repo root
        let bundleRelativeCandidate = bundleParentRoot.appendingPathComponent("Modules/MacCleaner", isDirectory: true)
        if isValidMacCleanerDirectory(bundleRelativeCandidate, fm: fm) {
            return bundleRelativeCandidate
        }

        return nil
    }

    private func isValidMacCleanerDirectory(_ dir: URL, fm: FileManager) -> Bool {
        let backendMain = dir.appendingPathComponent("backend/main.py").path
        return fm.fileExists(atPath: backendMain)
    }

    private func resolvePythonExecutable(macCleanerDir: URL) -> String? {
        let fm = FileManager.default
        var fastVenvCandidates: [String] = []

        if let envPy = ProcessInfo.processInfo.environment["ASSISTANT_PYTHON"], !envPy.isEmpty {
            fastVenvCandidates.append(envPy)
        }

        let appSupportVenv = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Assistant/venv/bin/python")
            .path
        fastVenvCandidates.append(appSupportVenv)

        fastVenvCandidates.append(macCleanerDir.appendingPathComponent(".venv/bin/python").path)

        let sourceRepoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        fastVenvCandidates.append(sourceRepoRoot.appendingPathComponent("Modules/MacCleaner/.venv/bin/python").path)

        let bundleParentRoot = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        fastVenvCandidates.append(bundleParentRoot.appendingPathComponent("Modules/MacCleaner/.venv/bin/python").path)

        for path in fastVenvCandidates where fm.isExecutableFile(atPath: path) {
            return path
        }

        let systemFallbacks = [
            "/opt/homebrew/bin/python3",
            "/opt/homebrew/bin/python3.12",
            "/opt/homebrew/bin/python3.11",
            "/opt/homebrew/bin/python3.10",
            "/usr/local/bin/python3",
            "/usr/bin/python3"
        ]
        for path in systemFallbacks where fm.isExecutableFile(atPath: path) {
            if canImportServerDeps(pythonPath: path) {
                return path
            }
        }
        return nil
    }

    private func canImportServerDeps(pythonPath: String) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)
        proc.arguments = ["-c", "import fastapi, uvicorn, pydantic"]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func isHealthy(port: UInt16) -> Bool {
        guard let url = URL(string: "http://127.0.0.1:\(port)/api/health") else { return false }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 0.75

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 0.75
        config.timeoutIntervalForResource = 0.75
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let sem = DispatchSemaphore(value: 0)
        final class HealthBox: @unchecked Sendable {
            var healthy = false
        }
        let box = HealthBox()

        let task = session.dataTask(with: request) { data, response, error in
            defer { sem.signal() }
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  let data,
                  let body = String(data: data, encoding: .utf8),
                  body.contains("\"ok\"") else {
                return
            }
            box.healthy = true
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 1.0)
        return box.healthy
    }

    private func isPortAvailable(_ port: UInt16) -> Bool {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }
}
