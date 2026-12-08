import XCTest
import UIKit
@testable import Kiko

@MainActor
final class PushNavigationTests: XCTestCase {
    func testColdTapWaitsForActualLogin() async {
        var resolved = 0; var routed = 0
        let n = PushNavigation(resolve: { _ in resolved += 1; return PushTarget(kind: .profile, targetID: UUID()) }, route: { _, _ in routed += 1 }, safe: { true }, unavailable: {})
        n.receive(UUID()); await n.openPending(); XCTAssertEqual(resolved, 0)
        n.attach(UUID()); await n.openPending(); XCTAssertEqual(resolved, 1); XCTAssertEqual(routed, 1)
    }
    func testLogoutOrNewAccountFencesLateResolution() async {
        let entered = expectation(description: "resolve entered")
        var pending: CheckedContinuation<PushTarget, Error>?
        var routed = 0
        let n = PushNavigation(resolve: { _ in try await withCheckedThrowingContinuation { pending = $0; entered.fulfill() } }, route: { _, _ in routed += 1 }, safe: { true }, unavailable: {})
        n.attach(UUID()); n.receive(UUID()); let operation = Task { await n.openPending() }
        await fulfillment(of: [entered], timeout: 1); n.attach(UUID())
        pending?.resume(returning: PushTarget(kind: .video, targetID: UUID())); await operation.value
        XCTAssertEqual(routed, 0)
    }
    func testModalOrRecoveryNeverForceDismisses() async {
        let underlying = UIViewController(); let modal = UIViewController()
        let navigation = UINavigationController(rootViewController: underlying)
        let window = UIWindow(); window.rootViewController = navigation; window.makeKeyAndVisible()
        await withCheckedContinuation { continuation in
            navigation.present(modal, animated: false) { continuation.resume() }
        }
        var recovery = false; var resolved = 0; var routed = 0
        let n = PushNavigation(resolve: { _ in resolved += 1; return PushTarget(kind: .profile, targetID: UUID()) }, route: { _, _ in routed += 1 }, safe: { !recovery && navigation.presentedViewController == nil }, unavailable: {})
        n.attach(UUID()); n.receive(UUID()); await n.openPending()
        XCTAssertTrue(navigation.presentedViewController === modal)
        XCTAssertTrue(navigation.topViewController === underlying)
        navigation.dismiss(animated: false); await n.openPending()
        recovery = true; n.receive(UUID()); await n.openPending(); recovery = false; await n.openPending()
        XCTAssertEqual(resolved, 0); XCTAssertEqual(routed, 0)
        XCTAssertEqual(navigation.viewControllers.count, 1)
        window.isHidden = true
    }
    func testCurrentTargetRoutesViaActualNavigationEntry() async throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: EmptyCredentials())
        let support = SupportService(configuration: configuration, account: account, userID: UUID())
        let social = SocialService(configuration: configuration, account: account, userID: UUID())
        let community = CommunityService(configuration: configuration, account: account, support: support)
        let router = SocialRouter(social: social, community: community, account: account)
        let draft = UIViewController(); let navigation = UINavigationController(rootViewController: draft)
        let n = PushNavigation(resolve: { _ in PushTarget(kind: .profile, targetID: UUID()) }, route: { target, allowed in
            try await PushNavigation.route(target, navigation: navigation, router: router,
                conversation: { _ in XCTFail("Profile target must not fetch conversation"); throw AccountError.invalidResponse }, allowRoute: allowed)
        }, safe: { true }, unavailable: { XCTFail("Current target is available") })
        n.attach(UUID()); n.receive(UUID()); await n.openPending()
        XCTAssertEqual(navigation.viewControllers.count, 2)
        XCTAssertTrue(navigation.viewControllers.first === draft)
        XCTAssertTrue(navigation.topViewController is SocialProfileViewController)
        router.end()
    }
    func testNewIntentFencesOlderResolutionAndDuplicateTapDoesNotResolveTwice() async {
        let entered = expectation(description: "first resolve entered")
        var pending: CheckedContinuation<PushTarget, Error>?
        var calls = 0; var targets: [UUID] = []
        let fresh = UUID()
        let n = PushNavigation(resolve: { _ in
            calls += 1
            if calls == 1 { return try await withCheckedThrowingContinuation { pending = $0; entered.fulfill() } }
            return PushTarget(kind: .video, targetID: fresh)
        }, route: { target, _ in targets.append(target.targetID) }, safe: { true }, unavailable: {})
        n.attach(UUID()); let event = UUID(); n.receive(event)
        let first = Task { await n.openPending() }; await fulfillment(of: [entered], timeout: 1)
        n.receive(event); await n.openPending(); XCTAssertEqual(calls, 1)
        n.receive(UUID()); await n.openPending()
        pending?.resume(returning: PushTarget(kind: .profile, targetID: UUID())); await first.value
        XCTAssertEqual(targets, [fresh])
    }
    func testColdIntentExpiresWithoutResolution() async {
        var date = Date(); var calls = 0
        let n = PushNavigation(resolve: { _ in calls += 1; return PushTarget(kind: .profile, targetID: UUID()) }, route: { _, _ in XCTFail("Expired intent") }, safe: { true }, unavailable: {}, now: { date })
        n.receive(UUID()); date = date.addingTimeInterval(61); n.attach(UUID()); await n.openPending()
        XCTAssertEqual(calls, 0)
    }
    // No foreground callback; removing notice observation/drain loses this fallback.
    func testBlockedTapDrainsOnlyNoticeAfterModalDismissalWhileRemainingActive() async {
        let draft = UIViewController(); let modal = UIViewController()
        let navigation = UINavigationController(rootViewController: draft)
        let window = UIWindow(); window.rootViewController = navigation; window.makeKeyAndVisible()
        await withCheckedContinuation { continuation in
            navigation.present(modal, animated: false) { continuation.resume() }
        }
        var tick: (() -> Void)?; var cancellations = 0; var notices = 0; var resolved = 0; var routed = 0
        let notice = PushNeutralNotice(safe: { navigation.presentedViewController == nil }, show: { notices += 1 }, observe: { callback in
            tick = callback
            return { cancellations += 1 }
        })
        let n = PushNavigation(resolve: { _ in resolved += 1; return PushTarget(kind: .profile, targetID: UUID()) }, route: { _, _ in routed += 1 }, safe: { navigation.presentedViewController == nil }, unavailable: {}, blocked: { notice.request() })
        n.attach(UUID()); n.receive(UUID()); await n.openPending()
        tick?(); XCTAssertEqual(notices, 0)
        XCTAssertTrue(navigation.presentedViewController === modal)
        await withCheckedContinuation { continuation in
            navigation.dismiss(animated: false) { continuation.resume() }
        }
        XCTAssertNil(navigation.presentedViewController)
        tick?(); tick?(); await n.openPending()
        XCTAssertEqual(notices, 1); XCTAssertEqual(cancellations, 1)
        XCTAssertEqual(resolved, 0); XCTAssertEqual(routed, 0)
        XCTAssertTrue(navigation.topViewController === draft)
        window.isHidden = true
    }
    // Removing clear from the logout boundary would allow the old notice into a new root.
    func testLogoutClearsNoticeAndCancelsLifecycleObservation() {
        var safe = false; var tick: (() -> Void)?; var notices = 0; var cancellations = 0
        let notice = PushNeutralNotice(safe: { safe }, show: { notices += 1 }, observe: { callback in
            tick = callback; return { cancellations += 1 }
        })
        notice.request(); notice.request() // Coalesce repeated blocked taps.
        notice.clear() // Same teardown called by AppCoordinator.stopPush on logout/identity/recovery.
        safe = true; tick?()
        XCTAssertEqual(notices, 0); XCTAssertEqual(cancellations, 1)
    }
    private final class EmptyCredentials: CredentialStoring {
        func read() throws -> SessionCredentials? { nil }
        func save(_ value: SessionCredentials) throws {}
        func clear() throws {}
    }
}
