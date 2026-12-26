import Foundation

struct LoginSessions: Decodable {
    struct Device: Identifiable, Decodable {
        let id, deviceLabel, lastActiveAt: String
    }
    let currentSessionId: String?
    let sessions: [Device]
}

extension Repository {
    enum ProfileField: String { case username, nickname }

    func updateProfile(_ field: ProfileField, value: String) async throws -> CurrentUser {
        let body = try JSONEncoder().encode([field.rawValue: value])
        return try await authorized("user/me", body: body, method: "PATCH")
    }

    func uploadAvatar(_ jpeg: Data) async throws -> CurrentUser {
        guard !jpeg.isEmpty, jpeg.count <= 5 * 1024 * 1024 else {
            throw APIError.server(400, "头像大小不能超过 5 MiB。")
        }
        let boundary = UUID().uuidString
        var body = Data("--\(boundary)\r\n".utf8)
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"avatar.jpg\"\r\n".utf8))
        body.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return try await authorized("user/me/avatar", body: body,
                                    contentType: "multipart/form-data; boundary=\(boundary)")
    }

    func revoke(_ device: LoginSessions.Device) async throws {
        let _: EmptyResponse = try await authorized("auth/sessions/" + device.id, method: "DELETE")
    }

    func feedback(_ content: String) async throws {
        let _: EmptyResponse = try await authorized("feedbacks", body: JSONEncoder().encode(["content": content]))
    }
}

extension API {
    func avatarURL(_ path: String?) -> URL? {
        guard let path = path?.trimmed, !path.isEmpty,
              let url = URL(string: path, relativeTo: baseURL),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty else { return nil }
        if scheme == "http" {
            parts.scheme = "https"
            if parts.port == 80 { parts.port = nil }
        }
        return parts.url
    }
}
