import XCTest
import UIKit
@testable import Kiko

final class SocialAuthorizationTests: XCTestCase {

    @MainActor
    func testReturningInboxKeepsRowsWithoutLoadingFooterOrRebuildingCells() async throws {
        let chat = try chatRefreshPage().conversation
        var count = 0
        var response: CheckedContinuation<SocialPage<SocialConversation>, Error>?
        let requested = expectation(description: "Return revalidation started")
        let screen = ConversationsViewController(service: activityService(), loads: .init(conversations: { _ in
            count += 1
            if count == 1 { return SocialPage(items: [chat], nextCursor: nil) }
            return try await withCheckedThrowingContinuation { response = $0; requested.fulfill() }
        }, notifications: { _ in SocialPage(items: [], nextCursor: nil) }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        screen.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844); screen.view.layoutIfNeeded(); screen.table.layoutIfNeeded()
        let row = IndexPath(row: 0, section: 0)
        let cell = try XCTUnwrap(screen.table.cellForRow(at: row))
        screen.beginAppearanceTransition(true, animated: false); screen.endAppearanceTransition()
        await fulfillment(of: [requested], timeout: 1)
        XCTAssertEqual(screen.table.numberOfRows(inSection: 0), 1)
        XCTAssertNil(screen.table.tableFooterView, "Returning to a populated inbox must not show a new loading animation")
        response?.resume(returning: SocialPage(items: [chat], nextCursor: nil))
        for operation in Array(screen.operations.values) { await operation.value }
        screen.table.layoutIfNeeded()
        XCTAssertTrue(screen.table.cellForRow(at: row) === cell, "An unchanged server response must preserve the existing row and avatar")
        screen.endCommunitySession()
    }

    @MainActor
    func testInboxRequestsConversationsAndNotificationsConcurrently() async throws {
        let started = expectation(description: "Notification request starts while conversation request is suspended")
        var response: CheckedContinuation<SocialPage<SocialConversation>, Error>?
        let screen = ConversationsViewController(service: activityService(), loads: .init(conversations: { _ in
            try await withCheckedThrowingContinuation { response = $0 }
        }, notifications: { _ in started.fulfill(); return SocialPage(items: [], nextCursor: nil) }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        await fulfillment(of: [started], timeout: 0.3)
        response?.resume(returning: SocialPage(items: [], nextCursor: nil))
        for operation in Array(screen.operations.values) { await operation.value }
        screen.endCommunitySession()
    }

    @MainActor
    func testMessageRevalidationKeepsAuthorizedHistoryDraftAndAvatarUntilResponse() async throws {
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let page = try chatRefreshPage()
        var count = 0, avatars = 0
        var response: CheckedContinuation<SocialMessagePage, Error>?
        let requested = expectation(description: "Background history requested")
        let screen = ChatViewController(service: activityService(), conversation: page.conversation, loads: .init(messages: { _, _ in
            count += 1; if count == 1 { return page }
            return try await withCheckedThrowingContinuation { response = $0; requested.fulfill() }
        }, ownAvatar: { avatars += 1; return nil }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        let composer = try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UITextView }.first)
        composer.text = "Keep this draft"
        screen.refreshMessages()
        XCTAssertEqual(screen.messages.count, 1, "Message events must not clear the current conversation")
        await fulfillment(of: [requested], timeout: 1)
        XCTAssertEqual(avatars, 1, "Unrelated message events must not reload profile artwork")
        response?.resume(returning: page)
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(screen.messages, page.items); XCTAssertEqual(composer.text, "Keep this draft")
        screen.endCommunitySession()
    }

    @MainActor
    func testMessageRevalidationStillRedactsAuthoritativeDenial() async throws {
        let page = try chatRefreshPage(); var count = 0
        let screen = ChatViewController(service: activityService(), conversation: page.conversation, loads: .init(messages: { _, _ in
            count += 1; if count == 1 { return page }; throw SocialAccessError.unavailable
        }, ownAvatar: { nil }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(screen.messages.count, 1)
        screen.refreshMessages()
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertTrue(screen.messages.isEmpty)
        screen.endCommunitySession()
    }

    @MainActor
    func testInboxCoalescesOverlappingReturnAndMessageEvents() async throws {
        let chat = try chatRefreshPage().conversation
        var count = 0
        var response: CheckedContinuation<SocialPage<SocialConversation>, Error>?
        let requested = expectation(description: "First inbox request started")
        let screen = ConversationsViewController(service: activityService(), loads: .init(conversations: { _ in
            count += 1
            if count > 1 { return SocialPage(items: [chat], nextCursor: nil) }
            return try await withCheckedThrowingContinuation { response = $0; requested.fulfill() }
        }, notifications: { _ in SocialPage(items: [], nextCursor: nil) }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        await fulfillment(of: [requested], timeout: 1)
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let chats = try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UIButton }.first { $0.title(for: .normal) == "Chats" })
        chats.sendActions(for: .touchUpInside)
        XCTAssertTrue(screen.loading, "Switching inbox filters must not release an in-flight request")
        screen.refreshCommunityScreen(); screen.refreshCommunityScreen(); screen.refreshCommunityScreen()
        XCTAssertEqual(count, 1)
        response?.resume(returning: SocialPage(items: [chat], nextCursor: nil))
        while !screen.operations.isEmpty { for operation in Array(screen.operations.values) { await operation.value } }
        XCTAssertEqual(count, 2, "Overlapping events require at most one trailing revalidation")
        XCTAssertEqual(screen.tableView(screen.table, numberOfRowsInSection: 0), 1)
        screen.endCommunitySession()
    }

    @MainActor
    func testInboxReturnRevalidatesPreviouslyLoadedPages() async throws {
        let a = try inboxConversation(1), b = try inboxConversation(2)
        let cursor = PageCursor(timestamp: "2026-12-08T00:00:00Z", id: a.id)
        var firstRequests = 0, olderRequests = 0
        let screen = ConversationsViewController(service: activityService(), loads: .init(conversations: { next in
            if next == nil { firstRequests += 1; return SocialPage(items: [a], nextCursor: cursor) }
            olderRequests += 1; return SocialPage(items: [b], nextCursor: nil)
        }, notifications: { _ in SocialPage(items: [], nextCursor: nil) }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        screen.tableView(screen.table, didSelectRowAt: IndexPath(row: 1, section: 0))
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(screen.tableView(screen.table, numberOfRowsInSection: 0), 2)
        screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        XCTAssertEqual(screen.tableView(screen.table, numberOfRowsInSection: 0), 2, "Return must not discard older loaded conversations")
        XCTAssertEqual(firstRequests, 2); XCTAssertEqual(olderRequests, 2)
        screen.endCommunitySession()
    }

    @MainActor
    func testInboxAccessChangeRedactsRowsAndRejectsStaleResponse() async throws {
        let chat = try chatRefreshPage().conversation
        var count = 0
        var response: CheckedContinuation<SocialPage<SocialConversation>, Error>?
        let requested = expectation(description: "Old inbox revalidation started")
        let screen = ConversationsViewController(service: activityService(), loads: .init(conversations: { _ in
            count += 1
            if count == 1 { return SocialPage(items: [chat], nextCursor: nil) }
            if count > 2 { throw SocialAccessError.unavailable }
            return try await withCheckedThrowingContinuation { response = $0; requested.fulfill() }
        }, notifications: { _ in SocialPage(items: [], nextCursor: nil) }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        for operation in Array(screen.operations.values) { await operation.value }
        screen.refreshCommunityScreen(); await fulfillment(of: [requested], timeout: 1)
        screen.refreshAfterAccessChange()
        XCTAssertEqual(screen.tableView(screen.table, numberOfRowsInSection: 0), 0)
        response?.resume(returning: SocialPage(items: [chat], nextCursor: nil))
        while !screen.operations.isEmpty { for operation in Array(screen.operations.values) { await operation.value } }
        XCTAssertEqual(screen.tableView(screen.table, numberOfRowsInSection: 0), 0)
        screen.endCommunitySession()
    }

    private func inboxConversation(_ index: Int) throws -> SocialConversation {
        let id = String(format: "00000000-0000-4000-8000-%012d", index)
        return try JSONDecoder().decode(SocialConversation.self, from: Data(("{\"id\":\"" + id + "\",\"available\":true,\"peer\":{\"id\":\"00000000-0000-4000-8000-000000000099\",\"display_name\":\"Peer\",\"bio\":\"\",\"follower_count\":0,\"following_count\":0,\"is_following\":false,\"is_self\":false},\"unread_count\":0,\"updated_at\":\"now\"}").utf8))
    }

    private func chatRefreshPage() throws -> SocialMessagePage {
        try JSONDecoder().decode(SocialMessagePage.self, from: Data(#"{"conversation":{"id":"00000000-0000-4000-8000-000000000001","available":true,"peer":{"id":"00000000-0000-4000-8000-000000000002","display_name":"Peer","bio":"","follower_count":0,"following_count":0,"is_following":false,"is_self":false},"unread_count":0,"updated_at":"now"},"items":[{"id":"00000000-0000-4000-8000-000000000003","conversation_id":"00000000-0000-4000-8000-000000000001","sender_id":"00000000-0000-4000-8000-000000000002","body":"Keep visible","created_at":"2026-12-08T00:00:00Z","is_owner":false,"read_by_peer":false}],"next_cursor":null}"#.utf8))
    }

    @MainActor
    func testChatRedactionToleratesAStaleRowRequestedDuringKeyboardLayout() async throws {
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let data = Data(#"{"conversation":{"id":"00000000-0000-4000-8000-000000000001","available":true,"peer":{"id":"00000000-0000-4000-8000-000000000002","display_name":"Peer","bio":"","follower_count":0,"following_count":0,"is_following":false,"is_self":false},"unread_count":0,"updated_at":"now"},"items":[{"id":"00000000-0000-4000-8000-000000000003","conversation_id":"00000000-0000-4000-8000-000000000001","sender_id":"00000000-0000-4000-8000-000000000002","body":"Private photo caption","image_url":"https://example.invalid/photo.jpg","created_at":"now","is_owner":false,"read_by_peer":false}],"next_cursor":null}"#.utf8)
        let page = try JSONDecoder().decode(SocialMessagePage.self, from: data)
        let loaded = expectation(description: "Initial history loaded")
        var loads = 0
        let screen = ChatViewController(service: activityService(), conversation: page.conversation, loads: .init(messages: { _, _ in
            loads += 1
            if loads == 1 { loaded.fulfill(); return page }
            throw URLError(.cancelled)
        }, ownAvatar: { nil }))
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1)
        for operation in Array(screen.operations.values) { await operation.value }
        let table = try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UITableView }.first)
        XCTAssertEqual(screen.tableView(table, numberOfRowsInSection: 0), 1)
        // iOS can request a formerly valid row synchronously while resigning the
        // composer during an authoritative refresh (native photo-send crash).
        screen.refreshCommunityScreen()
        XCTAssertEqual(screen.tableView(table, numberOfRowsInSection: 0), 0)
        let stale = screen.tableView(table, cellForRowAt: IndexPath(row: 0, section: 0))
        XCTAssertFalse(descendants(stale).compactMap { ($0 as? UILabel)?.text }.contains("Private photo caption"))
        screen.tableView(table, didSelectRowAt: IndexPath(row: 0, section: 0))
        XCTAssertNil(screen.tableView(table, contextMenuConfigurationForRowAt: IndexPath(row: 0, section: 0), point: .zero))
        screen.endCommunitySession()
    }

    @MainActor
    func testChatKeepsCustomHeaderWithoutDuplicateSystemNavigationBar() throws {
        let data = Data(#"{"id":"00000000-0000-4000-8000-000000000001","available":false,"peer":null,"last_message":null,"unread_count":0,"updated_at":"2026-12-07T00:00:00Z"}"#.utf8)
        let conversation = try JSONDecoder().decode(SocialConversation.self, from: data)
        let chat = ChatViewController(service: activityService(), conversation: conversation)
        let navigation = UINavigationController(rootViewController: chat)
        navigation.loadViewIfNeeded(); chat.loadViewIfNeeded(); chat.viewWillAppear(false)
        XCTAssertTrue(navigation.isNavigationBarHidden, "Chat must hide the system bar after SocialScreen's appearance hook")
        chat.viewWillDisappear(false)
        XCTAssertFalse(navigation.isNavigationBarHidden, "Following native screens need their normal title and back control")
        chat.endCommunitySession()
    }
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
