import XCTest
@testable import Kiko

final class AccountStoreTests: XCTestCase {
    @MainActor
    func testEmailContinueSignsInExistingAccountWithoutRegistering() async throws {
        let api = StubAccountAPI()
        api.loginResult = .authenticated(Self.session)
        api.userResult = Self.session.user
        let profile = Profile(id: Self.session.user.id, displayName: "Climber", avatarURL: nil)
        api.profileResult = profile
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()

        // Existing passwords retain their original rules; the signup minimum is separate.
        try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "old"))

        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertEqual(storage.value?.userID, profile.id)
        XCTAssertEqual(api.loginInputs.count, 1)
        XCTAssertTrue(api.registrationInputs.isEmpty)
    }

    @MainActor
    func testEmailContinueRegistersConfirmedNewEmailWithEnteredPasswordAndTicket() async throws {
        let api = StubAccountAPI()
        api.loginResult = .registration(.init(email: "user@example.com", token: "signed-ticket"))
        api.registrationSession = Self.session
        api.userResult = Self.session.user
        let profile = Profile(id: Self.session.user.id, displayName: "Climber", avatarURL: nil)
        api.profileResult = profile
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        let input = try LoginInput(email: " User@EXAMPLE.com ", password: "  password  ")

        try await store.continueWithEmail(input)

        XCTAssertEqual(api.loginInputs, [input])
        XCTAssertEqual(api.registrationInputs.count, 1)
        let registration = try XCTUnwrap(api.registrationInputs.first)
        XCTAssertEqual(registration.login, input)
        XCTAssertEqual(registration.confirmation, input.password)
        XCTAssertEqual(registration.ticket, "signed-ticket")
        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertEqual(storage.value?.userID, profile.id)
    }

    @MainActor
    func testEmailContinueNeverRegistersAfterInvalidCredentials() async throws {
        let api = StubAccountAPI()
        let failure = AccountError.server(code: "invalid_credentials", message: "Email or password is incorrect.", status: 401)
        api.loginFailure = failure
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()

        do {
            try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "wrong-password"))
            XCTFail("A wrong password must remain a login error")
        } catch { XCTAssertEqual(error as? AccountError, failure) }

        XCTAssertTrue(api.registrationInputs.isEmpty)
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

    @MainActor
    func testEmailContinueRejectsShortNewPasswordBeforeRegistration() async throws {
        let api = StubAccountAPI()
        api.loginResult = .registration(.init(email: "user@example.com", token: "signed-ticket"))
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()

        do {
            try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "short"))
            XCTFail("New accounts still require at least eight characters")
        } catch { XCTAssertEqual(error as? AccountError, .validation("Use at least 8 characters for your password.")) }

        XCTAssertTrue(api.registrationInputs.isEmpty)
        XCTAssertNil(storage.value)
    }

    @MainActor
    func testEmailContinueRejectsChallengeForAnotherEmail() async throws {
        let api = StubAccountAPI()
        api.loginResult = .registration(.init(email: "other@example.com", token: "signed-ticket"))
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()

        do {
            try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "password"))
            XCTFail("Registration must use the email submitted by this attempt")
        } catch { XCTAssertEqual(error as? AccountError, .invalidResponse) }

        XCTAssertTrue(api.registrationInputs.isEmpty)
        XCTAssertNil(storage.value)
    }

    @MainActor
    func testEmailContinueCannotStartRegistrationAfterAuthenticationIsCancelled() async throws {
        let api = StubAccountAPI()
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        let started = expectation(description: "Email lookup started")
        api.onLogin = { started.fulfill() }
        let operation = Task { try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "password")) }
        await fulfillment(of: [started], timeout: 1)

        store.cancelPendingAuthentication()
        api.loginContinuation?.resume(returning: .registration(.init(email: "user@example.com", token: "signed-ticket")))

        do { try await operation.value; XCTFail("A cancelled login must not register") }
        catch { XCTAssertEqual(error as? AccountError, .superseded) }
        XCTAssertTrue(api.registrationInputs.isEmpty)
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

    @MainActor
    func testEmailContinueRejectsLateRegistrationAfterLogout() async throws {
        let api = StubAccountAPI()
        api.loginResult = .registration(.init(email: "user@example.com", token: "signed-ticket"))
        api.suspendRegistration = true
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        let started = expectation(description: "Registration started")
        api.onRegistration = { started.fulfill() }
        let operation = Task { try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "password")) }
        await fulfillment(of: [started], timeout: 1)

        try store.signOut()
        api.registrationContinuation?.resume(returning: Self.session)

        do { try await operation.value; XCTFail("An old registration must not restore the signed-out session") }
        catch { XCTAssertEqual(error as? AccountError, .superseded) }
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

    @MainActor
    func testEmailContinuePropagatesRegistrationFailureWithoutSavingCredentials() async throws {
        let api = StubAccountAPI()
        api.loginResult = .registration(.init(email: "user@example.com", token: "expired-ticket"))
        let failure = AccountError.server(code: "invalid_registration_token", message: "Please try again.", status: 400)
        api.registrationFailure = failure
        let storage = MemoryCredentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()

        do {
            try await store.continueWithEmail(LoginInput(email: "user@example.com", password: "password"))
            XCTFail("Failed registration must remain an error")
        } catch { XCTAssertEqual(error as? AccountError, failure) }

        XCTAssertEqual(api.registrationInputs.count, 1)
        XCTAssertNil(storage.value)
        XCTAssertEqual(store.state, .signedOut)
    }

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
    var loginResult: LoginOutcome?
    var loginFailure: Error?
    var loginInputs: [LoginInput] = []
    var registrationInputs: [RegistrationInput] = []
    var registrationSession: TokenSession?
    var registrationFailure: Error = AccountError.invalidResponse
    var suspendRegistration = false
    var onRegistration: (() -> Void)?
    var registrationContinuation: CheckedContinuation<TokenSession, Error>?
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
        loginInputs.append(input)
        if let loginFailure { throw loginFailure }
        if let loginResult { return loginResult }
        return try await withCheckedThrowingContinuation { continuation in
            loginContinuation = continuation
            onLogin?()
        }
    }
    func register(_ input: RegistrationInput) async throws -> TokenSession {
        registrationInputs.append(input)
        if suspendRegistration {
            return try await withCheckedThrowingContinuation { continuation in
                registrationContinuation = continuation
                onRegistration?()
            }
        }
        if let registrationSession { return registrationSession }
        throw registrationFailure
    }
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
