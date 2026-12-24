import AuthenticationServices
import SwiftUI

enum Passkeys: LocalizedError {
    case unavailable

    var errorDescription: String? { "通行密钥不可用，请使用邮箱密码登录或检查关联域名。" }

    static var domain: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "PasskeyRPID") as? String,
              !value.isEmpty, !value.hasSuffix(".invalid") else { return nil }
        return value
    }

    static func decode(_ string: String) throws -> Data {
        let base = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - base.count % 4) % 4)
        guard let bytes = Data(base64Encoded: base + padding), !bytes.isEmpty,
              encode(bytes) == string else { throw APIError.invalidResponse }
        return bytes
    }

    static func encode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func payload(challenge: String, id: Data, response: [String: Data]) throws -> Data {
        let raw = encode(id)
        let credential: [String: Any] = [
            "id": raw, "rawId": raw, "type": "public-key",
            "response": response.mapValues(encode), "clientExtensionResults": [String: String]()
        ]
        return try JSONSerialization.data(withJSONObject: ["challenge": challenge, "credential": credential])
    }

    @MainActor
    static func perform(_ request: ASAuthorizationRequest, _ controller: AuthorizationController) async throws -> ASAuthorizationResult {
        do { return try await controller.performRequest(request, options: []) }
        catch let error as ASAuthorizationError where error.code == .canceled { throw CancellationError() }
        catch { throw Passkeys.unavailable }
    }
}

struct PasskeyList: Decodable {
    struct Key: Identifiable, Decodable { let id, name: String }
    let items: [Key]
    let origin: String?
    let requiresPassword: Bool

    var available: Bool {
        guard let domain = Passkeys.domain else { return false }
        return origin == "https://" + domain
    }
}

extension Repository {
    func passkeyLogin(_ controller: AuthorizationController) async throws {
        struct Options: Decodable { let rpId, challenge: String }
        let options: Options
        do {
            options = try await api.request("auth/passkeys/login/options", body: Data("{}".utf8))
        } catch APIError.invalidResponse { throw Passkeys.unavailable }
        guard options.rpId == Passkeys.domain else { throw Passkeys.unavailable }
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: options.rpId)
        let request = provider.createCredentialAssertionRequest(challenge: try Passkeys.decode(options.challenge))
        request.userVerificationPreference = .required
        guard case .passkeyAssertion(let key) = try await Passkeys.perform(request, controller) else {
            throw APIError.invalidResponse
        }
        let body = try Passkeys.payload(challenge: options.challenge, id: key.credentialID, response: [
            "authenticatorData": key.rawAuthenticatorData, "signature": key.signature,
            "clientDataJSON": key.rawClientDataJSON, "userHandle": key.userID
        ])
        try await authenticate("auth/passkeys/login", body: body)
    }

    func registerKey(_ controller: AuthorizationController, password: String) async throws {
        struct Options: Decodable {
            struct Party: Decodable { let id: String }
            struct User: Decodable { let id, name: String }
            let rp: Party
            let excludeCredentials: [Party]?
            let user: User
            let challenge: String
        }
        let origin = session
        let body = try JSONEncoder().encode(password.isEmpty ? [:] : ["password": password])
        let options: Options = try await authorized("auth/passkeys/register/options", body: body)
        guard options.rp.id == Passkeys.domain else { throw Passkeys.unavailable }
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: options.rp.id)
        let request = provider.createCredentialRegistrationRequest(
            challenge: try Passkeys.decode(options.challenge), name: options.user.name,
            userID: try Passkeys.decode(options.user.id))
        if #available(iOS 17.4, *) {
            request.excludedCredentials = try options.excludeCredentials?.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: try Passkeys.decode($0.id))
            }
        }
        request.userVerificationPreference = .required
        guard case .passkeyRegistration(let key) = try await Passkeys.perform(request, controller),
              let attestation = key.rawAttestationObject else { throw APIError.invalidResponse }
        guard origin == session else { throw CancellationError() }
        let result = try Passkeys.payload(challenge: options.challenge, id: key.credentialID, response: [
            "clientDataJSON": key.rawClientDataJSON, "attestationObject": attestation
        ])
        let _: EmptyResponse = try await authorized("auth/passkeys/register", body: result)
    }
}
