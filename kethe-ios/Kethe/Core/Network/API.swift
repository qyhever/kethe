import Foundation

enum APIError: LocalizedError, Equatable {
    case configuration, invalidResponse, storage, expired
    case server(Int, String)

    var errorDescription: String? {
        switch self {
        case .configuration: "请配置可访问的 HTTPS API 地址。"
        case .invalidResponse: "服务返回的数据格式异常，请稍后重试。"
        case .storage: "无法访问钥匙串，请解锁设备后重试。"
        case .expired: "登录已失效，请重新登录。"
        case .server(let status, let message):
            message.isEmpty ? "请求失败（HTTP \(status)）" : message
        }
    }
}

private struct Envelope<Value: Decodable>: Decodable {
    let success: Bool
    let data: Value?
    let message: String
}

struct EmptyResponse: Decodable {}

struct CSVDownload: Decodable {
    let bytes: Data

    init(bytes: Data) throws {
        guard bytes.starts(with: Data("\u{feff}流水ID,类型,金额最小单位,币种,".utf8)),
              bytes.suffix(2) == Data("\r\n".utf8) else { throw APIError.invalidResponse }
        self.bytes = bytes
    }
}

protocol Transport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, Int)
    func download(_ request: URLRequest) async throws -> (URL, Int, String?)
}

extension Transport {
    func download(_ request: URLRequest) async throws -> (URL, Int, String?) {
        let (data, status) = try await send(request)
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try data.write(to: file)
        let mime = data.first == 123 ? "application/json" : ExportFormat(rawValue: request.url?.pathExtension ?? "")?.mime
        return (file, status, mime)
    }
}

struct HTTPTransport: Transport {
    private let session = URLSession(configuration: .ephemeral)

    func download(_ request: URLRequest) async throws -> (URL, Int, String?) {
        let (url, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (url, http.statusCode, http.mimeType)
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http.statusCode)
    }
}

struct API: Sendable {
    let baseURL: URL
    let transport: any Transport

    init(baseURL: URL, transport: any Transport = HTTPTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    func request<Value: Decodable & Sendable>(
        _ path: String, token: String? = nil, ledgerID: String? = nil,
        body: Data? = nil, method: String? = nil, query: [URLQueryItem] = [],
        contentType: String = "application/json", deviceModel: String? = nil,
        as type: Value.Type = Value.self
    ) async throws -> Value {
        guard baseURL.scheme == "https", let host = baseURL.host,
              !host.hasSuffix(".invalid") else { throw APIError.configuration }

        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        if let ledgerID {
            url.append(queryItems: [URLQueryItem(name: "ledgerId", value: ledgerID)])
        }
        // Form-style query parsers interpret a literal plus as a space.
        if var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let encoded = parts.percentEncodedQuery, encoded.contains("+") {
            parts.percentEncodedQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
            guard let escaped = parts.url else { throw APIError.configuration }
            url = escaped
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        if let deviceModel {
            request.setValue(deviceModel, forHTTPHeaderField: "X-Device-Model")
        }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpMethod = method ?? (body == nil ? "GET" : "POST")
        if let body {
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }

        if type == ExportFile.self, let format = ExportFormat(rawValue: url.pathExtension) {
            request.timeoutInterval = 120
            let (source, status, mime) = try await transport.download(request)
            defer { try? FileManager.default.removeItem(at: source) }
            // Validation failures may arrive as a JSON envelope with HTTP 200.
            guard status == 200, mime != "application/json" else {
                let error = try? JSONDecoder().decode(Envelope<EmptyResponse>.self, from: Data(contentsOf: source))
                throw APIError.server(status, error?.message ?? "")
            }
            guard let file = try ExportFile(source: source, format: format, mime: mime) as? Value else {
                throw APIError.invalidResponse
            }
            return file
        }
        let (bytes, status) = try await transport.send(request)
        if type == CSVDownload.self, status == 200, bytes.starts(with: Data("\u{feff}".utf8)),
           let download = try CSVDownload(bytes: bytes) as? Value { return download }
        let envelope = try? JSONDecoder().decode(Envelope<Value>.self, from: bytes)
        guard (200..<300).contains(status) else {
            throw APIError.server(status, envelope?.message ?? "")
        }
        guard let envelope else { throw APIError.invalidResponse }
        guard envelope.success else { throw APIError.server(status, envelope.message) }
        if let value = envelope.data { return value }
        if let empty = EmptyResponse() as? Value { return empty }
        throw APIError.invalidResponse
    }
}
