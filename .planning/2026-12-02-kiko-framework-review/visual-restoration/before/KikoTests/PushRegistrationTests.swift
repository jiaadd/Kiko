import XCTest
@testable import Kiko

// UNEXECUTED: explicit continuation handshakes; no clocks, sleeps or native I/O.
@MainActor
final class PushRegistrationTests: XCTestCase {
    final class Service: PushServing {
        var statusValue = PushStatus(configured: true, registered: false, registrationID: nil)
        var prepareEntered: (() -> Void)?
        var pending: CheckedContinuation<PushChallenge, Error>?
        var pausePrepare = false
        var registers: [PushAttempt] = []
        var registeredChallenges: [UUID] = []
        var prepareCount = 0
        var detaches: [String] = []
        var didDetach: (() -> Void)?
        var unregisters: [UUID] = []
        var failRegister = false
        let challenge = PushChallenge(challengeID: UUID(), expiresAt: "2099-01-01T00:00:00Z")
        func status(environment: PushEnvironment) async throws -> PushStatus { statusValue }
        func prepare(_ attempt: PushAttempt) async throws -> PushChallenge {
            prepareCount += 1
            if pausePrepare { return try await withCheckedThrowingContinuation { pending = $0; prepareEntered?() } }
            return challenge
        }
        func register(_ attempt: PushAttempt, challenge: PushChallenge, allowRequest: @escaping () -> Bool) async throws -> UUID {
            registers.append(attempt); registeredChallenges.append(challenge.challengeID)
            if failRegister { throw AccountError.invalidResponse }
            return UUID()
        }
        func unregister(_ id: UUID, allowRequest: @escaping () -> Bool) async throws { unregisters.append(id) }
        func detach(_ capability: String) async { detaches.append(capability); didDetach?() }
        func resolve(_ event: UUID) async throws -> PushTarget { PushTarget(kind: .profile, targetID: UUID()) }
    }
    func testOldPrepareAfterNewAccountDoesNotRegister() async {
        let old = Service(); old.pausePrepare = true
        let registration = PushRegistration()
        registration.attach(userID: UUID(), service: old)
        let entered = expectation(description: "old prepare entered")
        old.prepareEntered = { entered.fulfill() }
        let operation = Task { await registration.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox) }
        await fulfillment(of: [entered], timeout: 1)
        let newer = Service()
        registration.attach(userID: UUID(), service: newer)
        await registration.reconcile(permission: .allowed, token: Data([2]), environment: .sandbox)
        XCTAssertEqual(newer.registers.count, 1)
        old.pending?.resume(returning: old.challenge)
        await operation.value
        XCTAssertTrue(old.registers.isEmpty)
    }
    func testTokenRotationCancelsOldAttempt() async {
        let service = Service(); service.pausePrepare = true
        let registration = PushRegistration(); registration.attach(userID: UUID(), service: service)
        let entered = expectation(description: "prepare entered"); service.prepareEntered = { entered.fulfill() }
        let first = Task { await registration.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox) }
        await fulfillment(of: [entered], timeout: 1); let pending = service.pending
        service.pausePrepare = false
        await registration.reconcile(permission: .allowed, token: Data([2]), environment: .sandbox)
        pending?.resume(returning: service.challenge); await first.value
        XCTAssertEqual(service.registers.map(\.token), ["02"])
    }
    func testDeniedPermissionDetachesExactBinding() async {
        let service = Service(); let r = PushRegistration(); r.attach(userID: UUID(), service: service)
        await r.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox)
        let capability = service.registers.first!.detachToken
        let detached = expectation(description: "exact capability detached"); service.didDetach = { detached.fulfill() }
        await r.reconcile(permission: .denied, token: Data([1]), environment: .sandbox)
        await fulfillment(of: [detached], timeout: 1)
        XCTAssertTrue(service.detaches.contains(capability)); XCTAssertFalse(r.registered)
    }
    func testColdDeniedPermissionUnregistersOnlyStatusVersion() async {
        let service = Service(); let version = UUID()
        service.statusValue = PushStatus(configured: false, registered: true, registrationID: version)
        let r = PushRegistration(); r.attach(userID: UUID(), service: service)
        await r.reconcile(permission: .denied, token: nil, environment: .production)
        XCTAssertEqual(service.unregisters, [version]); XCTAssertTrue(service.registers.isEmpty)
    }
    func testRetryReusesImmutableChallengeAndCapability() async {
        let service = Service(); service.failRegister = true
        let r = PushRegistration(); r.attach(userID: UUID(), service: service)
        await r.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox)
        service.failRegister = false
        await r.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox)
        XCTAssertEqual(service.registers.count, 2); XCTAssertEqual(service.registers[0], service.registers[1])
        XCTAssertEqual(service.prepareCount, 1)
        XCTAssertEqual(service.registeredChallenges, [service.challenge.challengeID, service.challenge.challengeID])
        XCTAssertTrue(r.registered)
    }
    func testMissingSetupAndMalformedTokenNotRegistered() async {
        let service = Service(); service.statusValue = PushStatus(configured: false, registered: false, registrationID: nil)
        let r = PushRegistration(); r.attach(userID: UUID(), service: service)
        await r.reconcile(permission: .allowed, token: Data([1]), environment: .sandbox)
        XCTAssertFalse(r.registered); XCTAssertTrue(service.registers.isEmpty)
        service.statusValue = PushStatus(configured: true, registered: false, registrationID: nil)
        await r.reconcile(permission: .allowed, token: Data(), environment: .sandbox)
        XCTAssertFalse(r.registered); XCTAssertTrue(service.registers.isEmpty)
    }
}

// UNEXECUTED: real PushService + AccountStore.authorized; only network submission is injected.
// Removing the inside-authorized allowRequest guard must produce an unwanted renewed submission.
@MainActor
final class PushServiceFenceTests: XCTestCase {
    func testRegisterFenceInvalidatedWhileActualAuthorizationRefreshAwaits() async throws {
        try await assertRefreshFence(register: true)
    }
    func testUnregisterFenceInvalidatedWhileActualAuthorizationRefreshAwaits() async throws {
        try await assertRefreshFence(register: false)
    }
    private func assertRefreshFence(register: Bool) async throws {
        let api = PushFenceAPI(); let account = AccountStore(api: api, storage: PushFenceCredentials())
        _ = try await account.login(LoginInput(email: "push@example.com", password: "password"))
        let refreshing = expectation(description: "actual AccountStore refresh awaits")
        api.onRefresh = { refreshing.fulfill() }
        var allowed = true
        var initialActions: [String] = []; var lateActions: [String] = []
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let service = PushService(configuration: configuration, account: account, userID: api.session.user.id, submit: { body, token in
            let action = body["action"] as! String
            if token == "access" {
                initialActions.append(action)
                throw AccountError.server(code: "invalid_session", message: "Expired", status: 401)
            }
            lateActions.append(action)
            return Data("{\"registration_id\":\"00000000-0000-0000-0000-000000000001\",\"unregistered\":true}".utf8)
        })
        let operation = Task {
            if register {
                let attempt = PushAttempt(requestID: UUID(), token: "01", environment: .sandbox, detachToken: String(repeating: "a", count: 64))
                _ = try await service.register(attempt, challenge: PushChallenge(challengeID: UUID(), expiresAt: "2099-01-01T00:00:00Z"), allowRequest: { allowed })
            } else { try await service.unregister(UUID(), allowRequest: { allowed }) }
        }
        await fulfillment(of: [refreshing], timeout: 1)
        allowed = false // Registration generation/token fence changed; identity remains signed in.
        let continuation = try XCTUnwrap(api.pending)
        continuation.resume(returning: TokenSession(accessToken: "renewed", refreshToken: "renewed-refresh", expiresIn: 3600, user: api.session.user))
        do { try await operation.value; XCTFail("Invalidated fence must reject the retry") }
        catch { XCTAssertEqual(error as? AccountError, .superseded) }
        XCTAssertEqual(initialActions, [register ? "register" : "unregister"])
        XCTAssertTrue(lateActions.isEmpty, "No register OR unregister submission after refresh")
    }
}
@MainActor
private final class PushFenceCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ value: SessionCredentials) throws {}
    func clear() throws {}
}
@MainActor
private final class PushFenceAPI: AccountServing {
    let session = TokenSession(accessToken: "access", refreshToken: "refresh", expiresIn: 3600, user: AuthUser(id: UUID(), email: "push@example.com"))
    var onRefresh: (() -> Void)?
    var pending: CheckedContinuation<TokenSession, Error>?
    func login(_ input: LoginInput) async throws -> LoginOutcome { .authenticated(session) }
    func register(_ input: RegistrationInput) async throws -> TokenSession { throw AccountError.invalidResponse }
    func refresh(_ token: String) async throws -> TokenSession {
        try await withCheckedThrowingContinuation { pending = $0; onRefresh?() }
    }
    func user(accessToken: String) async throws -> AuthUser { session.user }
    func profile(userID: UUID, accessToken: String) async throws -> Profile { Profile(id: session.user.id, displayName: "Push", avatarURL: nil) }
    func deletionStatus(accessToken: String) async throws -> AccountDeletionReceipt { .init(status: .none) }
    func logout(accessToken: String) async throws {}
    func recover(email: String) async throws {}
    func updatePassword(_ password: String, accessToken: String) async throws {}
}
