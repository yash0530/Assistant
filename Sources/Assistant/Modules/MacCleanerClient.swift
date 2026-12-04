import Foundation

public enum MacCleanerClientError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpError(statusCode: Int, detail: String)
    case decodingError(Error)
    case networkError(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let path):
            return "Invalid Mac Cleaner API URL for path: \(path)"
        case .httpError(let statusCode, let detail):
            return detail.isEmpty ? "Request failed with status \(statusCode)" : detail
        case .decodingError(let error):
            return "Failed to decode server response: \(error.localizedDescription)"
        case .networkError(let error):
            return "Mac Cleaner connection error: \(error.localizedDescription)"
        }
    }
}

public actor MacCleanerClient {
    public let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public init(baseURL: URL, session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 120
            self.session = URLSession(configuration: config)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)

            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: string) {
                return date
            }

            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: string) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO-8601 date string: \(string)"
            )
        }
        self.decoder = decoder

        let encoder = JSONEncoder()
        self.encoder = encoder
    }

    // MARK: - System, Disk & Trash

    public func getDisk() async throws -> DiskInfo {
        try await request(path: "api/disk", method: "GET")
    }

    public func getSystem() async throws -> SystemInfo {
        try await request(path: "api/system", method: "GET")
    }

    public func getTrash() async throws -> TrashInfo {
        try await request(path: "api/trash", method: "GET")
    }

    public func emptyTrash() async throws -> TrashInfo {
        try await request(path: "api/trash/empty", method: "POST")
    }

    // MARK: - Scans

    public func listScans() async throws -> [ScanSummary] {
        try await request(path: "api/scans", method: "GET")
    }

    public func startScan(type: ScanType, thresholdMB: Int? = nil) async throws -> ScanSummary {
        let body = ScanRequest(scanType: type, thresholdMb: thresholdMB)
        return try await request(path: "api/scans", method: "POST", body: body)
    }

    public func getScanSummary(id: String) async throws -> ScanSummary {
        try await request(
            path: "api/scans/\(id)",
            queryItems: [URLQueryItem(name: "include_results", value: "false")],
            method: "GET"
        )
    }

    public func getScanResult(id: String) async throws -> ScanResult {
        try await request(
            path: "api/scans/\(id)",
            queryItems: [URLQueryItem(name: "include_results", value: "true")],
            method: "GET"
        )
    }

    public func cancelScan(id: String) async throws -> CancelScanResponse {
        try await request(path: "api/scans/\(id)/cancel", method: "POST")
    }

    // MARK: - Files & Space Explorer

    public func moveToTrash(scanId: String, paths: [String]) async throws -> TrashResponse {
        let body = TrashRequest(scanId: scanId, paths: paths)
        return try await request(path: "api/files/trash", method: "POST", body: body)
    }

    public func revealInFinder(path: String) async throws -> RevealResponse {
        let body = RevealRequest(path: path)
        return try await request(path: "api/files/reveal", method: "POST", body: body)
    }

    public func getSpace(path: String) async throws -> SpaceListing {
        try await request(
            path: "api/space",
            queryItems: [URLQueryItem(name: "path", value: path)],
            method: "GET"
        )
    }

    // MARK: - Request Plumbing

    private func request<Response: Decodable>(
        path: String,
        queryItems: [URLQueryItem]? = nil,
        method: String
    ) async throws -> Response {
        try await performRequest(path: path, queryItems: queryItems, method: method, bodyData: nil)
    }

    private func request<Body: Encodable, Response: Decodable>(
        path: String,
        queryItems: [URLQueryItem]? = nil,
        method: String,
        body: Body
    ) async throws -> Response {
        let data = try encoder.encode(body)
        return try await performRequest(path: path, queryItems: queryItems, method: method, bodyData: data)
    }

    private func performRequest<Response: Decodable>(
        path: String,
        queryItems: [URLQueryItem]?,
        method: String,
        bodyData: Data?
    ) async throws -> Response {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw MacCleanerClientError.invalidURL(path)
        }
        if let queryItems, !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw MacCleanerClientError.invalidURL(path)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.setValue("1", forHTTPHeaderField: "X-Mac-Cleaner")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bodyData {
            urlRequest.httpBody = bodyData
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw MacCleanerClientError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw MacCleanerClientError.httpError(statusCode: 0, detail: "Invalid response from Mac Cleaner backend.")
        }

        guard (200...299).contains(http.statusCode) else {
            let apiDetail = (try? decoder.decode(APIErrorDetail.self, from: data))?.detail
            let fallback = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let detail = (apiDetail?.isEmpty == false ? apiDetail! : fallback)
            throw MacCleanerClientError.httpError(statusCode: http.statusCode, detail: detail)
        }

        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw MacCleanerClientError.decodingError(error)
        }
    }
}
