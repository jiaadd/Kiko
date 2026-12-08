import XCTest
@testable import Kiko

final class AccountStoreTests: XCTestCase {
    @MainActor
    func testLogoutRejectsLateLoginAndNeverPersistsIt() async throws {
        let api = StubAccountAPI()
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        let started = expectation(description: "Login started")
        api.onLogin = { started.fulfill() }
        let operation = Task { try await store.login(LoginInput(email: "user@example.com", password: "password")) }
        await fulfillment(of: [started], timeout: 1)
        try store.signOut()
        api.loginContinuation?.resume(returning: .authenticated(Self.session))
        do { _ = try await operation.value; XCTFail("Late login must be rejected") }
        catch { XCTAssertEqual(error as? AccountError, .superseded) }
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

    @MainActor
    func testNetworkFailurePreservesSecureCredentialsForRetry() async throws {
        let api = StubAccountAPI()
        api.refreshFailure = URLError(.notConnectedToInternet)
        let storage = MemoryCredentials()
        let saved = try Self.session.credentials()
        storage.value = saved
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        XCTAssertEqual(storage.value, saved)
        guard case .unavailable = store.state else { return XCTFail("Expected retry state") }
    }

    @MainActor
    func testInvalidRefreshClearsRevokedSession() async throws {
        let api = StubAccountAPI()
        api.refreshFailure = AccountError.server(code: "refresh_token_not_found", message: "Expired", status: 400)
        let storage = MemoryCredentials()
        storage.value = try Self.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

    @MainActor
    func testProfile401DoesNotDeleteRefreshCredentials() async throws {
        let api = StubAccountAPI()
        api.refreshSession = Self.session
        api.userResult = Self.session.user
        api.profileFailure = AccountError.server(code: "bad_jwt", message: "Unauthorized", status: 401)
        let storage = MemoryCredentials()
        storage.value = try Self.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        XCTAssertEqual(storage.value?.refreshToken, Self.session.refreshToken)
        guard case .unavailable = store.state else { return XCTFail("A failed profile read should allow retry") }
    }

    @MainActor
    func testPasswordUpdateSuccessDoesNotDependOnTokenRefresh() async throws {
        let api = StubAccountAPI()
        api.userResult = Self.session.user
        let store = AccountStore(api: api, storage: MemoryCredentials())
        let link = URL(string: "kiko://auth/callback#type=recovery&access_token=access&refresh_token=refresh&expires_in=3600&token_type=bearer")!
        try await store.prepareRecovery(url: link)
        try await store.setRecoveredPassword("new-password", confirmation: "new-password")
        XCTAssertEqual(api.updatedPassword, "new-password")
        XCTAssertEqual(api.refreshCalls, 0)
    }

    @MainActor
    func testCancellingRecoveryDoesNotLeaveRestoreInLoadingState() async throws {
        let api = StubAccountAPI()
        api.suspendRefresh = true
        api.userResult = Self.session.user
        let profile = Profile(id: Self.session.user.id, displayName: "Traveler", avatarURL: nil)
        api.profileResult = profile
        let storage = MemoryCredentials()
        storage.value = try Self.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        let started = expectation(description: "Refresh started")
        api.onRefresh = { started.fulfill() }
        let restore = Task { await store.restore() }
        await fulfillment(of: [started], timeout: 1)
        let link = URL(string: "kiko://auth/callback#type=recovery&access_token=access&refresh_token=refresh&expires_in=3600&token_type=bearer")!
        try await store.prepareRecovery(url: link)
        store.cancelRecovery()
        api.refreshContinuation?.resume(returning: Self.session)
        await restore.value
        XCTAssertEqual(store.state, .signedIn(profile))
    }

    @MainActor
    func testAuthorizedRequestRetries401OnceWithRenewedToken() async throws {
        let api = StubAccountAPI()
        api.refreshSession = Self.session; api.userResult = Self.session.user
        api.profileResult = Profile(id: Self.session.user.id, displayName: "Traveler", avatarURL: nil)
        let storage = MemoryCredentials(); storage.value = try Self.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        let renewed = TokenSession(accessToken: "renewed", refreshToken: "renewed-refresh", expiresIn: 3600, user: Self.session.user)
        api.refreshSession = renewed
        var tokens: [String] = []
        let value: String = try await store.authorized { token in
            tokens.append(token)
            if tokens.count == 1 { throw AccountError.server(code: "invalid_session", message: "Expired", status: 401) }
            return "received"
        }
        XCTAssertEqual(value, "received"); XCTAssertEqual(tokens, ["access", "renewed"])
        XCTAssertEqual(storage.value?.refreshToken, "renewed-refresh")
    }

    @MainActor
    func testAuthorizedResponseIsDroppedAfterLogout() async throws {
        let api = StubAccountAPI()
        api.refreshSession = Self.session; api.userResult = Self.session.user
        api.profileResult = Profile(id: Self.session.user.id, displayName: "Traveler", avatarURL: nil)
        let storage = MemoryCredentials(); storage.value = try Self.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        let started = expectation(description: "Community request started")
        var completion: CheckedContinuation<String, Never>?
        let request = Task {
            try await store.authorized { _ in
                await withCheckedContinuation { continuation in completion = continuation; started.fulfill() }
            }
        }
        await fulfillment(of: [started], timeout: 1)
        try store.signOut(); completion?.resume(returning: "old account data")
        do { _ = try await request.value; XCTFail("An old session must not deliver business data") }
        catch { XCTAssertEqual(error as? AccountError, .superseded) }
        XCTAssertNil(storage.value)
    }

    private static let session = TokenSession(accessToken: "access", refreshToken: "refresh", expiresIn: 3600,
                                               user: AuthUser(id: UUID(), email: "user@example.com"))
}

@MainActor
private final class MemoryCredentials: CredentialStoring {
    var value: SessionCredentials?
    func read() throws -> SessionCredentials? { value }
    func save(_ credentials: SessionCredentials) throws { value = credentials }
    func clear() throws { value = nil }
}

@MainActor
private final class StubAccountAPI: AccountServing {
    var loginContinuation: CheckedContinuation<LoginOutcome, Error>?
    var onLogin: (() -> Void)?
    var refreshFailure: Error = URLError(.notConnectedToInternet)
    var refreshSession: TokenSession?
    var userResult: AuthUser?
    var profileFailure: Error = AccountError.invalidResponse
    var updatedPassword: String?
    var refreshCalls = 0
    var profileResult: Profile?
    var suspendRefresh = false
    var onRefresh: (() -> Void)?
    var refreshContinuation: CheckedContinuation<TokenSession, Error>?

    func login(_ input: LoginInput) async throws -> LoginOutcome {
        try await withCheckedThrowingContinuation { continuation in
            loginContinuation = continuation
            onLogin?()
        }
    }
    func register(_ input: RegistrationInput) async throws -> TokenSession { throw AccountError.invalidResponse }
    func refresh(_ token: String) async throws -> TokenSession {
        refreshCalls += 1
        if suspendRefresh {
            return try await withCheckedThrowingContinuation { continuation in
                refreshContinuation = continuation
                onRefresh?()
            }
        }
        if let refreshSession { return refreshSession }
        throw refreshFailure
    }
    func user(accessToken: String) async throws -> AuthUser {
        guard let userResult else { throw AccountError.invalidResponse }
        return userResult
    }
    func profile(userID: UUID, accessToken: String) async throws -> Profile {
        if let profileResult { return profileResult }
        throw profileFailure
    }
    func deletionStatus(accessToken: String) async throws -> AccountDeletionReceipt { .init(status: .none) }
    func logout(accessToken: String) async throws {}
    func recover(email: String) async throws {}
    func updatePassword(_ password: String, accessToken: String) async throws { updatedPassword = password }
}
