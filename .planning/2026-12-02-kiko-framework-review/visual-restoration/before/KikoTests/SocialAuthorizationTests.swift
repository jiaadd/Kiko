import XCTest
@testable import Kiko

final class SocialAuthorizationTests: XCTestCase {
    func testAllAuthoritativeDenialStatusesRequireRedactionRegardlessOfErrorCode() {
        for status in [403, 404, 410] {
            for code in ["blocked", "not_found", "conversation_unavailable", "request_failed"] {
                XCTAssertTrue(SocialAuthorization.isDenied(AccountError.server(code: code, message: "Unavailable", status: status)))
            }
        }
    }
    func testUnavailableConversationResultUsesSameRedactionPolicyAsDeniedHTTP() {
        XCTAssertTrue(SocialAuthorization.isDenied(SocialAccessError.unavailable))
    }
    func testRetryableErrorsKeepDraftsAndPendingPayloads() {
        let errors: [Error] = [CancellationError(), URLError(.notConnectedToInternet), URLError(.timedOut), AccountError.validation("Photo unavailable"), AccountError.invalidResponse,
            AccountError.server(code: "rate_limited", message: "Retry later", status: 429),
            AccountError.server(code: "upstream", message: "Retry", status: 500)]
        for error in errors { XCTAssertFalse(SocialAuthorization.isDenied(error)) }
    }
    func testReadRequiresEveryVisibilityConditionAtRequestSubmission() {
        XCTAssertTrue(visibility().canSubmit)
        XCTAssertFalse(visibility(applicationActive: false).canSubmit)
        XCTAssertFalse(visibility(sceneActive: false).canSubmit)
        XCTAssertFalse(visibility(attached: false).canSubmit)
        XCTAssertFalse(visibility(selected: false).canSubmit)
        XCTAssertFalse(visibility(top: false).canSubmit)
        XCTAssertFalse(visibility(unobscured: false).canSubmit)
    }
    func testReturningAppDoesNotReadUntilItsSceneAndSelectedTabAreVisible() {
        XCTAssertFalse(visibility(applicationActive: false, sceneActive: false).canSubmit)
        XCTAssertFalse(visibility(applicationActive: true, sceneActive: false).canSubmit)
        XCTAssertFalse(visibility(applicationActive: true, sceneActive: true, selected: false).canSubmit)
        XCTAssertFalse(visibility(applicationActive: true, sceneActive: true, unobscured: false).canSubmit)
        XCTAssertTrue(visibility(applicationActive: true, sceneActive: true, selected: true, unobscured: true).canSubmit)
    }
    func testRedactingPreviouslyAvailableConversationRemovesActualIdentityAndPrivatePreview() throws {
        let json = #"{"id":"00000000-0000-4000-8000-000000000001","available":true,"peer":{"id":"00000000-0000-4000-8000-000000000002","display_name":"Peer","avatar_url":"https://example.com/private-avatar","bio":"Private bio","follower_count":1,"following_count":2,"is_following":true,"is_self":false},"last_message":{"id":"00000000-0000-4000-8000-000000000003","conversation_id":"00000000-0000-4000-8000-000000000001","sender_id":"00000000-0000-4000-8000-000000000002","body":"Private message","image_url":"https://example.com/private-photo","created_at":"2026-12-03T00:00:00Z","is_owner":false,"read_by_peer":false},"unread_count":1,"updated_at":"2026-12-03T00:00:00Z"}"#
        let available = try JSONDecoder().decode(SocialConversation.self, from: Data(json.utf8))
        XCTAssertNotNil(available.peer); XCTAssertNotNil(available.lastMessage)
        let denied = available.redacted()
        XCTAssertEqual(denied.id, available.id); XCTAssertFalse(denied.available)
        XCTAssertNil(denied.peer); XCTAssertNil(denied.lastMessage); XCTAssertEqual(denied.unreadCount, 0)
        XCTAssertEqual(denied.redacted(), denied)
    }
    @MainActor
    func testVisibleActivityEntryUsesOneBatchAndReportsReadOnlyAfterServerAcknowledgement() async throws {
        let service = activityService()
        var calls = 0, callbacks = 0
        var response: CheckedContinuation<SocialActivityReadResult, Error>?
        let submitted = expectation(description: "activity batch submitted")
        let screen = ActivityReadProbe(service: service, activityReader: { allow in
            XCTAssertTrue(allow()); calls += 1; submitted.fulfill()
            return try await withCheckedThrowingContinuation { response = $0 }
        })
        screen.visible = true; screen.onActivitiesRead = { callbacks += 1 }; screen.loadViewIfNeeded()
        screen.readActivitiesIfVisible(); await fulfillment(of: [submitted], timeout: 1)
        XCTAssertEqual(calls, 1); XCTAssertEqual(callbacks, 0); XCTAssertEqual(screen.completedRefreshes, 0)
        let operations = Array(screen.operations.values)
        response?.resume(returning: SocialActivityReadResult(ok: true, updatedCount: 40))
        for operation in operations { await operation.value }
        XCTAssertEqual(calls, 1); XCTAssertEqual(callbacks, 1); XCTAssertEqual(screen.completedRefreshes, 1)
        screen.endCommunitySession()
    }
    @MainActor
    func testHiddenActivityNeverReadsAndSubmissionRechecksVisibility() async {
        var calls = 0, callbacks = 0
        let screen = ActivityReadProbe(service: activityService(), activityReader: { allow in
            calls += 1; guard allow() else { throw CancellationError() }; return SocialActivityReadResult(ok: true, updatedCount: 0)
        })
        screen.loadViewIfNeeded(); screen.onActivitiesRead = { callbacks += 1 }
        screen.readActivitiesIfVisible(); XCTAssertEqual(calls, 0); XCTAssertTrue(screen.operations.isEmpty)
        screen.visible = true; screen.readActivitiesIfVisible(); screen.visible = false
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(calls, 1); XCTAssertEqual(callbacks, 0); XCTAssertNil(screen.table.tableFooterView)
        screen.endCommunitySession()
    }
    @MainActor
    func testActivityReadFailurePreservesUnreadUntilExplicitSuccessfulRetry() async {
        var calls = 0, callbacks = 0
        let screen = ActivityReadProbe(service: activityService(), activityReader: { _ in
            calls += 1; if calls == 1 { throw URLError(.notConnectedToInternet) }; return SocialActivityReadResult(ok: true, updatedCount: 3)
        })
        screen.loadViewIfNeeded(); screen.visible = true; screen.onActivitiesRead = { callbacks += 1 }
        screen.readActivitiesIfVisible(); for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(callbacks, 0); XCTAssertNotNil(screen.table.tableFooterView as? UIButton)
        screen.readActivitiesIfVisible(); for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(calls, 2); XCTAssertEqual(callbacks, 1); XCTAssertNil(screen.table.tableFooterView)
        screen.endCommunitySession()
    }
    @MainActor
    func testEndingSessionRejectsLateActivityReadAcknowledgement() async {
        var response: CheckedContinuation<SocialActivityReadResult, Error>?
        let submitted = expectation(description: "activity request pending")
        let screen = ActivityReadProbe(service: activityService(), activityReader: { _ in
            submitted.fulfill(); return try await withCheckedThrowingContinuation { response = $0 }
        })
        var callbacks = 0; screen.loadViewIfNeeded(); screen.visible = true; screen.onActivitiesRead = { callbacks += 1 }
        screen.readActivitiesIfVisible(); await fulfillment(of: [submitted], timeout: 1)
        let operations = Array(screen.operations.values); screen.endCommunitySession()
        response?.resume(returning: SocialActivityReadResult(ok: true, updatedCount: 8))
        for operation in operations { await operation.value }
        XCTAssertEqual(callbacks, 0); XCTAssertEqual(screen.completedRefreshes, 0)
    }
    @MainActor
    private func activityService() -> SocialService {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: ActivityReadCredentials())
        return SocialService(configuration: configuration, account: account, userID: UUID())
    }
    private func visibility(applicationActive: Bool = true, sceneActive: Bool = true, attached: Bool = true, selected: Bool = true, top: Bool = true, unobscured: Bool = true) -> SocialReadVisibility {
        SocialReadVisibility(applicationActive: applicationActive, sceneActive: sceneActive, attachedToWindow: attached, selectedTab: selected, navigationTop: top, unobscured: unobscured)
    }
}

@MainActor
private final class ActivityReadProbe: SocialActivityTableScreen {
    var visible = false
    var completedRefreshes = 0
    override var canMarkActivitiesRead: Bool { !ended && visible }
    override func activityReadDidComplete() { completedRefreshes += 1 }
}

@MainActor
private final class ActivityReadCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ credentials: SessionCredentials) throws {}
    func clear() throws {}
}
