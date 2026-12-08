import Foundation

@MainActor
protocol AccountServing {
    func login(_ input: LoginInput) async throws -> LoginOutcome
    func register(_ input: RegistrationInput) async throws -> TokenSession
    func refresh(_ token: String) async throws -> TokenSession
    func user(accessToken: String) async throws -> AuthUser
    func profile(userID: UUID, accessToken: String) async throws -> Profile
    func deletionStatus(accessToken: String) async throws -> AccountDeletionReceipt
    func logout(accessToken: String) async throws
    func recover(email: String) async throws
    func updatePassword(_ password: String, accessToken: String) async throws
}

@MainActor
final class AccountAPI: AccountServing {
    private let transport: APITransport
    private let configuration: AppConfiguration

    init(configuration: AppConfiguration) {
        self.configuration = configuration
        transport = APITransport(configuration: configuration)
    }

    func login(_ input: LoginInput) async throws -> LoginOutcome {
        let result: LoginEnvelope = try await transport.request("functions/v1/account", body: ["action": "login", "email": input.email, "password": input.password])
        return try result.outcome()
    }

    func register(_ input: RegistrationInput) async throws -> TokenSession {
        let result: LoginEnvelope = try await transport.request("functions/v1/account", body: ["action": "register", "email": input.login.email, "password": input.login.password, "password_confirmation": input.confirmation, "registration_token": input.ticket])
        guard case .authenticated(let session) = try result.outcome() else { throw AccountError.invalidResponse }
        return session
    }

    func refresh(_ token: String) async throws -> TokenSession {
        try await transport.request("auth/v1/token", body: ["refresh_token": token], query: [URLQueryItem(name: "grant_type", value: "refresh_token")])
    }

    func user(accessToken: String) async throws -> AuthUser {
        try await transport.request("auth/v1/user", method: "GET", token: accessToken)
    }

    func profile(userID: UUID, accessToken: String) async throws -> Profile {
        let profiles: [Profile] = try await transport.request("rest/v1/profiles", method: "GET", token: accessToken, query: [
            URLQueryItem(name: "id", value: "eq." + userID.uuidString),
            URLQueryItem(name: "select", value: "id,display_name,avatar_url"), URLQueryItem(name: "limit", value: "1")])
        guard let profile = profiles.first, profile.id == userID else { throw AccountError.invalidResponse }
        return profile
    }

    func deletionStatus(accessToken: String) async throws -> AccountDeletionReceipt {
        try await transport.request("functions/v1/account-deletion", body: ["action": "status"], token: accessToken)
    }

    func logout(accessToken: String) async throws {
        try await transport.send("auth/v1/logout", token: accessToken, query: [URLQueryItem(name: "scope", value: "local")])
    }

    func recover(email: String) async throws {
        try await transport.send("auth/v1/recover", body: ["email": email], query: [URLQueryItem(name: "redirect_to", value: configuration.recoveryRedirect)])
    }

    func updatePassword(_ password: String, accessToken: String) async throws {
        try await transport.send("auth/v1/user", method: "PUT", body: ["password": password], token: accessToken)
    }
}
