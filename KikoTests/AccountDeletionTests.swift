import XCTest
import UIKit
@testable import Kiko

// SOURCE ONLY — continuation/event regressions; never executed in Module7.
@MainActor
final class AccountDeletionTests: XCTestCase {
    private func harness() async throws -> (AccountStore, DeletionCredentials, DeletionAPI) {
        let api = DeletionAPI(), storage = DeletionCredentials()
        storage.value = try api.session.credentials()
        let store = AccountStore(api: api, storage: storage)
        await store.restore()
        return (store, storage, api)
    }
    private func receipt(_ id: UUID = UUID()) -> AccountDeletionReceipt {
        .init(status: .accepted, requestID: id, requestedAt: "2026-12-03T00:00:00.123456+00:00")
    }
    func testPendingCanonicalReceiptAndStableRetry() async throws {
        let (store, _, api) = try await harness()
        var ids: [String] = [], calls = 0
        let canonical = receipt()
        let service = AccountDeletionService(account: store, userID: api.session.user.id) { body, _ in
            calls += 1; ids.append(body["request_id"] as! String)
            if calls == 1 { throw URLError(.networkConnectionLost) }
            return canonical
        }
        do { _ = try await service.submit(); XCTFail("Lost result must remain unresolved") } catch {}
        XCTAssertNotNil(service.attemptID)
        let resolved = try await service.submit(); XCTAssertEqual(resolved, canonical)
        XCTAssertEqual(ids.count, 2); XCTAssertEqual(ids[0], ids[1])
        XCTAssertNotEqual(UUID(uuidString: ids[0]), canonical.requestID)
    }
    func testOldAccountCompletionCannotClearNewLogin() async throws {
        let (store, storage, api) = try await harness()
        let started = expectation(description: "request suspended")
        var pending: CheckedContinuation<AccountDeletionReceipt, Error>?
        let service = AccountDeletionService(account: store, userID: api.session.user.id) { _, _ in
            try await withCheckedThrowingContinuation { pending = $0; started.fulfill() }
        }
        let request = Task { try await service.submit() }
        await fulfillment(of: [started], timeout: 1)
        try store.signOut(); api.session = DeletionAPI.newSession(); storage.value = try api.session.credentials(); await store.restore()
        pending?.resume(returning: receipt())
        do { _ = try await request.value; XCTFail("Old identity must be rejected") } catch {}
        XCTAssertEqual(storage.value?.userID, api.session.user.id)
        XCTAssertEqual(store.state, .signedIn(api.profileValue))
    }
    func testLostResultDoesNotClaimDeleted() async throws {
        let (store, _, api) = try await harness()
        let service = AccountDeletionService(account: store, userID: api.session.user.id) { _, _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await service.submit(); XCTFail("No authoritative receipt") } catch {}
        XCTAssertNotNil(service.attemptID); XCTAssertNil(service.receipt)
        XCTAssertEqual(store.state, .signedIn(api.profileValue))
    }
    func testAcceptanceUsesActualRootAndKeychainFailureIsNotHidden() async throws {
        for failure in [false, true] {
            let (store, storage, api) = try await harness()
            let window = UIWindow(); let old = UIViewController(); window.rootViewController = old
            let coordinator = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
            storage.failClear = failure
            coordinator.finishAccountDeletion(userID: api.session.user.id, receipt: receipt())
            XCTAssertFalse(window.rootViewController === old)
            if failure {
                guard case .unavailable = store.state else { return XCTFail("Secure-clear failure must stay locked") }
                XCTAssertNotNil(storage.value)
                XCTAssertNil(coordinator.accountDeletionNotice)
            } else {
                XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
                XCTAssertEqual(coordinator.accountDeletionNotice, .requested)
                let navigation = try XCTUnwrap(window.rootViewController as? UINavigationController)
                let welcome = try XCTUnwrap(navigation.topViewController as? ClimbWelcomeViewController)
                let label = deletionNoticeLabel(in: welcome.view)
                XCTAssertTrue(label?.text?.contains("Account deletion requested") == true)
            }
        }
    }
    func testSessionExpiryUsesCoordinatorNeutralRootAfterAuthorizedTeardown() async throws {
        let (store, storage, api) = try await harness()
        let window = UIWindow(); let old = UIViewController(); window.rootViewController = old
        let coordinator = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
        coordinator.trackAccountDeletion(userID: api.session.user.id, active: true)
        api.expiredRefresh = true
        let service = AccountDeletionService(account: store, userID: api.session.user.id) { _, _ in
            throw AccountError.server(code: "invalid_session", message: "expired", status: 401)
        }
        do { _ = try await service.submit(); XCTFail("No acceptance receipt") } catch {}
        XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
        XCTAssertFalse(window.rootViewController === old)
        XCTAssertEqual(coordinator.accountDeletionNotice, .unknown)
        XCTAssertNil(service.receipt)
    }
    func testBackgroundCancelsWithoutAutomaticRequest() async throws {
        let (store, _, api) = try await harness()
        var calls = 0; var pending: CheckedContinuation<AccountDeletionReceipt, Error>?
        let started = expectation(description: "submission installed")
        let service = AccountDeletionService(account: store, userID: api.session.user.id) { _, _ in
            calls += 1; return try await withCheckedThrowingContinuation { pending = $0; started.fulfill() }
        }
        XCTAssertEqual(calls, 0)
        let operation = Task { try await service.submit() }; await fulfillment(of: [started], timeout: 1)
        let id = service.attemptID; service.suspend(); operation.cancel()
        pending?.resume(returning: receipt())
        do { _ = try await operation.value; XCTFail("Background result must be fenced") } catch {}
        XCTAssertNil(service.receipt); XCTAssertEqual(service.attemptID, id); XCTAssertEqual(calls, 1)
        service.end(); XCTAssertNil(service.attemptID)
    }
    // F1: real Store/root, only the remote adapter is suspended. UNEXECUTED.
    func testProfileDenialAfterNoneWaitsForCanonicalStatusBeforeRootTeardown() async throws {
        let (store, storage, api) = try await harness()
        let window = UIWindow(), old = UIViewController(); window.rootViewController = old
        let root = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
        root.trackAccountDeletion(userID: api.session.user.id, active: true)
        let started = expectation(description: "fallback status")
        var result: CheckedContinuation<AccountDeletionReceipt, Error>?
        var count = 0
        api.statusHandler = { _ in
            count += 1
            if count == 1 { return .init(status: .none) }
            return try await withCheckedThrowingContinuation { result = $0; started.fulfill() }
        }
        api.profileDenied = true
        let reload = Task { await store.reloadProfile() }
        await fulfillment(of: [started], timeout: 1)
        XCTAssertTrue(window.rootViewController === old)
        XCTAssertNotNil(storage.value)
        result?.resume(returning: receipt())
        await reload.value
        XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
        XCTAssertEqual(root.accountDeletionNotice, .requested)
    }
    func testColdPendingRestoreWithoutProfileUsesRootAndShowsSecureClearFailure() async throws {
        for failClear in [false, true] {
            let api = DeletionAPI(), storage = DeletionCredentials()
            storage.value = try api.session.credentials(); storage.failClear = failClear
            api.profileDenied = true; let canonical = receipt()
            api.statusHandler = { token in XCTAssertEqual(token, "access"); return canonical }
            let store = AccountStore(api: api, storage: storage)
            let root = AppCoordinator(window: UIWindow(), store: store, configuration: Self.configuration, usesLocalEntry: false)
            var recovered: AccountDeletionReceipt?
            let render = store.onStateChange
            store.onStateChange = { state in
                if case .deletionRecovery(_, let receipt) = state { recovered = receipt }
                render?(state)
            }
            await store.restore()
            XCTAssertEqual(recovered, canonical)
            XCTAssertEqual(api.profileCalls, 0)
            if failClear {
                guard case .unavailable(let message) = store.state else { return XCTFail("Must stay locked") }
                XCTAssertTrue(message.contains("secure session")); XCTAssertNotNil(storage.value)
                XCTAssertNil(root.accountDeletionNotice)
            } else {
                XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
                XCTAssertEqual(root.accountDeletionNotice, .requested)
            }
        }
    }
    func testDelayedRecoveryStatusCannotClearNewIdentity() async throws {
        let (store, storage, api) = try await harness()
        let root = AppCoordinator(window: UIWindow(), store: store, configuration: Self.configuration, usesLocalEntry: false)
        let started = expectation(description: "old status")
        var pending: CheckedContinuation<AccountDeletionReceipt, Error>?
        api.statusHandler = { _ in try await withCheckedThrowingContinuation { pending = $0; started.fulfill() } }
        let reload = Task { await store.reloadProfile() }
        await fulfillment(of: [started], timeout: 1)
        try store.signOut(); api.statusHandler = nil; api.session = DeletionAPI.newSession()
        storage.value = try api.session.credentials(); await store.restore()
        pending?.resume(returning: receipt()); await reload.value
        XCTAssertEqual(store.state, .signedIn(api.profileValue)); XCTAssertEqual(storage.value?.userID, api.session.user.id)
        XCTAssertNil(root.accountDeletionNotice)
    }
    func testEndedStatusOnRestoreIsNeutralAndNeverClaimsAcceptance() async throws {
        let api = DeletionAPI(), storage = DeletionCredentials()
        storage.value = try api.session.credentials()
        api.statusHandler = { _ in throw AccountError.server(code: "invalid_session", message: "ended", status: 401) }
        let store = AccountStore(api: api, storage: storage)
        let root = AppCoordinator(window: UIWindow(), store: store, configuration: Self.configuration, usesLocalEntry: false)
        await store.restore()
        XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
        XCTAssertEqual(root.accountDeletionNotice, .unknown); XCTAssertEqual(api.profileCalls, 0)
    }
    func testColdInvalidRefreshShowsNeutralSessionNoticeInActualRoot() async throws {
        let api = DeletionAPI(), storage = DeletionCredentials()
        storage.value = try api.session.credentials(now: Date().addingTimeInterval(-7200)); api.expiredRefresh = true
        let store = AccountStore(api: api, storage: storage)
        let window = UIWindow()
        let root = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
        await store.restore()
        XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
        XCTAssertEqual(root.accountDeletionNotice?.title, "Session ended")
        let navigation = try XCTUnwrap(window.rootViewController as? UINavigationController)
        let welcome = try XCTUnwrap(navigation.topViewController as? ClimbWelcomeViewController)
        let label = deletionNoticeLabel(in: welcome.view)
        XCTAssertEqual(label?.text, "Session ended\nYour session has expired. Please log in again. We can't determine account deletion status from an expired session.")
        XCTAssertEqual(api.profileCalls, 0)
    }
    func testOrdinaryAuthorizedExpiryShowsSameNeutralRootNotice() async throws {
        let (store, storage, api) = try await harness()
        let window = UIWindow()
        let root = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
        api.expiredRefresh = true
        do {
            let _: String = try await store.authorized { _ in throw AccountError.server(code: "invalid_session", message: "ended", status: 401) }
            XCTFail("Expired request must fail")
        } catch { XCTAssertEqual(error as? AccountError, .sessionExpired) }
        XCTAssertEqual(store.state, .signedOut); XCTAssertNil(storage.value)
        XCTAssertEqual(root.accountDeletionNotice?.title, "Session ended")
        XCTAssertTrue((window.rootViewController as? UINavigationController)?.topViewController is ClimbWelcomeViewController)
    }
    func testColdInvalidRefreshCannotHideSecureClearFailure() async throws {
        let api = DeletionAPI(), storage = DeletionCredentials()
        storage.value = try api.session.credentials(now: Date().addingTimeInterval(-7200)); storage.failClear = true; api.expiredRefresh = true
        let store = AccountStore(api: api, storage: storage)
        let window = UIWindow()
        let root = AppCoordinator(window: window, store: store, configuration: Self.configuration, usesLocalEntry: false)
        await store.restore()
        guard case .unavailable = store.state else { return XCTFail("Secure clear failure must remain locked") }
        XCTAssertNotNil(storage.value); XCTAssertNil(root.accountDeletionNotice)
        XCTAssertFalse((window.rootViewController as? UINavigationController)?.topViewController is ClimbWelcomeViewController)
    }
    func testLateInvalidColdRefreshCannotEndNewIdentityOrShowExpiredNotice() async throws {
        let api = DeletionAPI(), storage = DeletionCredentials()
        storage.value = try api.session.credentials(now: Date().addingTimeInterval(-7200))
        let store = AccountStore(api: api, storage: storage)
        let root = AppCoordinator(window: UIWindow(), store: store, configuration: Self.configuration, usesLocalEntry: false)
        let started = expectation(description: "cold refresh suspended")
        var pending: CheckedContinuation<TokenSession, Error>?
        api.refreshHandler = { try await withCheckedThrowingContinuation { pending = $0; started.fulfill() } }
        let oldRestore = Task { await store.restore() }
        await fulfillment(of: [started], timeout: 1)
        try store.signOut(); api.refreshHandler = nil; api.session = DeletionAPI.newSession()
        storage.value = try api.session.credentials(); await store.restore()
        pending?.resume(throwing: AccountError.server(code: "refresh_token_not_found", message: "expired", status: 400))
        await oldRestore.value
        XCTAssertEqual(store.state, .signedIn(api.profileValue))
        XCTAssertEqual(storage.value?.userID, api.session.user.id)
        XCTAssertNil(root.accountDeletionNotice)
    }
    static let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
}
@MainActor
private final class DeletionCredentials: CredentialStoring {
    var value: SessionCredentials?; var failClear = false
    func read() throws -> SessionCredentials? { value }
    func save(_ value: SessionCredentials) throws { self.value = value }
    func clear() throws { if failClear { throw AccountError.invalidResponse }; value = nil }
}
@MainActor
private final class DeletionAPI: AccountServing {
    static func newSession() -> TokenSession { .init(accessToken: "access", refreshToken: "refresh", expiresIn: 3600, user: .init(id: UUID(), email: "user@example.com")) }
    var session = DeletionAPI.newSession()
    var expiredRefresh = false
    var refreshHandler: (() async throws -> TokenSession)?
    var profileDenied = false, profileCalls = 0
    var statusHandler: ((String) async throws -> AccountDeletionReceipt)?
    func deletionStatus(accessToken: String) async throws -> AccountDeletionReceipt {
        if let statusHandler { return try await statusHandler(accessToken) }
        return .init(status: .none)
    }
    var profileValue: Profile { .init(id: session.user.id, displayName: "Traveler", avatarURL: nil) }
    func refresh(_ token: String) async throws -> TokenSession {
        if let refreshHandler { return try await refreshHandler() }
        if expiredRefresh { throw AccountError.server(code: "refresh_token_not_found", message: "expired", status: 400) }
        return session
    }
    func user(accessToken: String) async throws -> AuthUser { session.user }
    func profile(userID: UUID, accessToken: String) async throws -> Profile {
        profileCalls += 1
        if profileDenied { throw AccountError.invalidResponse }
        return profileValue
    }
    func login(_ input: LoginInput) async throws -> LoginOutcome { .authenticated(session) }
    func register(_ input: RegistrationInput) async throws -> TokenSession { session }
    func logout(accessToken: String) async throws {}
    func recover(email: String) async throws {}
    func updatePassword(_ password: String, accessToken: String) async throws {}
}

@MainActor
private func deletionNoticeLabel(in view: UIView) -> UILabel? {
    if let label = view as? UILabel, label.accessibilityIdentifier == "accountDeletionNotice" { return label }
    return view.subviews.compactMap { deletionNoticeLabel(in: $0) }.first
}
