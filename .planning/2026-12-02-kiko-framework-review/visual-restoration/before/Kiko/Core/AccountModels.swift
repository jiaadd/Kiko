import Foundation

enum AccountError: LocalizedError, Equatable {
    case validation(String)
    case server(code: String, message: String, status: Int)
    case invalidResponse
    case superseded
    case secureStorage
    case sessionExpired

    var errorDescription: String? {
        switch self {
        case .validation(let message): return message
        case .server(_, let message, _): return message
        case .invalidResponse: return "We couldn't load your account. Please try again."
        case .superseded: return nil
        case .secureStorage: return "Your secure session couldn't be saved. Please try again."
        case .sessionExpired: return "Your session has expired. Please log in again."
        }
    }

    var confirmedInvalidRefresh: Bool {
        guard case .server(let code, _, let status) = self, [400, 401, 403].contains(status) else { return false }
        return ["refresh_token_not_found", "refresh_token_already_used", "session_not_found", "user_not_found", "user_banned"].contains(code)
    }
}

struct LoginInput: Equatable {
    let email: String
    let password: String

    init(email: String, password: String) throws {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard email.utf8.count <= 254, parts.count == 2,
              !parts[0].isEmpty, parts[1].contains("."),
              !email.contains(where: { $0.isWhitespace }) else {
            throw AccountError.validation("Enter a valid email address.")
        }
        guard !password.isEmpty, password.count <= 128 else {
            throw AccountError.validation("Enter your password (up to 128 characters).")
        }
        self.email = email
        self.password = password
    }
}

struct RegistrationInput {
    let login: LoginInput
    let confirmation: String
    let ticket: String

    init(email: String, password: String, confirmation: String, ticket: String) throws {
        login = try LoginInput(email: email, password: password)
        guard password.count >= 8 else { throw AccountError.validation("Use at least 8 characters for your password.") }
        guard password == confirmation else { throw AccountError.validation("Your passwords don't match.") }
        guard !ticket.isEmpty else { throw AccountError.invalidResponse }
        self.confirmation = confirmation
        self.ticket = ticket
    }
}

struct RegistrationChallenge: Equatable {
    let email: String
    let token: String
}

struct AuthUser: Codable, Equatable {
    let id: UUID
    let email: String?
}

struct TokenSession: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Double
    let user: AuthUser

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token", refreshToken = "refresh_token"
        case expiresIn = "expires_in", user
    }

    func credentials(now: Date = Date()) throws -> SessionCredentials {
        guard !accessToken.isEmpty, !refreshToken.isEmpty, expiresIn > 0, expiresIn.isFinite else {
            throw AccountError.invalidResponse
        }
        return SessionCredentials(accessToken: accessToken, refreshToken: refreshToken,
                                  expiresAt: now.addingTimeInterval(expiresIn), userID: user.id)
    }
}

struct SessionCredentials: Codable, Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userID: UUID
}

enum LoginOutcome {
    case authenticated(TokenSession)
    case registration(RegistrationChallenge)
}

struct LoginEnvelope: Decodable {
    let nextStep: String
    let session: TokenSession?
    let email: String?
    let registrationToken: String?

    enum CodingKeys: String, CodingKey {
        case nextStep = "next_step", session, email, registrationToken = "registration_token"
    }

    func outcome() throws -> LoginOutcome {
        switch nextStep {
        case "authenticated":
            guard let session else { throw AccountError.invalidResponse }
            _ = try session.credentials()
            return .authenticated(session)
        case "register":
            guard let email, let token = registrationToken, !email.isEmpty, !token.isEmpty else { throw AccountError.invalidResponse }
            return .registration(RegistrationChallenge(email: email, token: token))
        default: throw AccountError.invalidResponse
        }
    }
}

struct Profile: Decodable, Equatable {
    let id: UUID
    let displayName: String
    let avatarURL: String?

    enum CodingKeys: String, CodingKey {
        case id, displayName = "display_name", avatarURL = "avatar_url"
    }
}

struct RecoveryLink {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Double

    init(url: URL) throws {
        guard url.scheme == "kiko", url.host == "auth", url.path == "/callback",
              let fragment = URLComponents(url: url, resolvingAgainstBaseURL: false)?.fragment,
              let items = URLComponents(string: "?" + fragment)?.queryItems else {
            throw AccountError.validation("This password reset link isn't valid.")
        }
        let values = items.reduce(into: [String: String]()) { $0[$1.name] = $1.value }
        guard values["type"] == "recovery", values["token_type"] == "bearer",
              let access = values["access_token"], !access.isEmpty,
              let refresh = values["refresh_token"], !refresh.isEmpty,
              let expires = values["expires_in"].flatMap(Double.init), expires > 0, expires <= 86400 else {
            throw AccountError.validation("This password reset link has expired or isn't valid.")
        }
        accessToken = access
        refreshToken = refresh
        expiresIn = expires
    }
}
