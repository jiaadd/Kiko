import AVFoundation
import UIKit
import XCTest
@testable import Kiko

final class CallPermissionStepTests: XCTestCase {
    // Source first. This worker does not execute native tests or request system permission.
    func testVideoAsksForMicrophoneBeforeCamera() {
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .undetermined, camera: .notDetermined), .requestMicrophone)
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .granted, camera: .notDetermined), .requestCamera)
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .granted, camera: .authorized), .ready)
    }
    func testDeniedMicrophoneNeverStartsCameraEvenWhenCameraGranted() {
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .denied, camera: .authorized), .blocked)
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .denied, camera: .notDetermined), .blocked)
    }
    func testRestrictedAndDeniedCameraRemainBlocked() {
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .granted, camera: .restricted), .blocked)
        XCTAssertEqual(CallPermissionStep.next(video: true, microphone: .granted, camera: .denied), .blocked)
    }
    func testAudioCallDoesNotRequireOrRequestCamera() {
        XCTAssertEqual(CallPermissionStep.next(video: false, microphone: .granted, camera: .notDetermined), .ready)
        XCTAssertEqual(CallPermissionStep.next(video: false, microphone: .granted, camera: .denied), .ready)
        XCTAssertEqual(CallPermissionStep.next(video: false, microphone: .undetermined, camera: .authorized), .requestMicrophone)
    }
}

@MainActor
final class CallPresentationTests: XCTestCase {
    func testChatCallActionsStayAtTopAndDispatchCorrectModeOnlyWhileLive() async throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: CallTestCredentials())
        let service = SocialService(configuration: configuration, account: account, userID: UUID())
        let page = try JSONDecoder().decode(SocialMessagePage.self, from: Data("""
        {"conversation":{"id":"00000000-0000-4000-8000-000000000002","available":true,"peer":{"id":"00000000-0000-4000-8000-000000000001","display_name":"Traveler","remark":"Trip buddy","bio":"","follower_count":0,"following_count":0,"is_following":true,"is_friend":true,"is_self":false},"unread_count":0,"updated_at":"now"},"items":[]}
        """.utf8))
        let loaded = expectation(description: "chat message response returned")
        let screen = ChatViewController(service: service, conversation: page.conversation, loads: .init(messages: { _, _ in defer { loaded.fulfill() }; return page }, ownAvatar: { nil }, startCall: { id, cid, _ in
            SocialMessage(id: id, conversationID: cid, senderID: service.userID, body: "Outgoing call", imageURL: nil, createdAt: "2026-12-08T00:00:00Z", isOwner: true, readByPeer: false)
        }, finishCall: { id, cid in
            SocialMessage(id: id, conversationID: cid, senderID: service.userID, body: "Canceled call", imageURL: nil, createdAt: "2026-12-08T00:00:00Z", isOwner: true, readByPeer: false)
        }), callPermissions: .init(isActive: { true }, step: { _ in .ready }, request: { _, _ in XCTFail("Granted permission must not prompt") }))
        screen.loadViewIfNeeded(); screen.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield()
        screen.view.setNeedsLayout(); screen.view.layoutIfNeeded()
        let buttons = descendants(screen.view).compactMap { $0 as? UIButton }
        let audio = try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Audio call" })
        let video = try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Video call" })
        XCTAssertLessThan(audio.convert(audio.bounds, to: screen.view).maxY, 100)
        XCTAssertLessThan(video.convert(video.bounds, to: screen.view).maxY, 100)
        XCTAssertTrue(buttons.contains { $0.title(for: .normal) == "Trip buddy" })
        var modes: [Bool] = []
        let audioRouted = expectation(description: "Persisted audio routed")
        let videoRouted = expectation(description: "Persisted video routed")
        screen.onCall = { peer, video in XCTAssertEqual(peer.id, page.conversation.peer?.id); modes.append(video); (video ? videoRouted : audioRouted).fulfill() }
        audio.sendActions(for: .touchUpInside)
        await fulfillment(of: [audioRouted], timeout: 1)
        XCTAssertNotNil(screen.activeCallID); XCTAssertEqual(screen.messages.count, 1)
        video.sendActions(for: .touchUpInside); XCTAssertEqual(modes, [false], "An active call prevents another attempt")
        screen.finishCall(); await Task.yield()
        video.sendActions(for: .touchUpInside)
        await fulfillment(of: [videoRouted], timeout: 1)
        XCTAssertEqual(modes, [false, true])
        XCTAssertEqual(screen.messages.count, 2, "Finishing updates a message instead of appending a duplicate")
        XCTAssertTrue(screen.messages.contains { $0.body == "Canceled call" })
        screen.endCommunitySession()
        audio.sendActions(for: .touchUpInside); video.sendActions(for: .touchUpInside)
        XCTAssertEqual(modes, [false, true])
    }
    func testCallEntryRequestsPermissionsInOrderAndDropsLateCompletionAfterExit() async throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: KeychainCredentialStore())
        let service = SocialService(configuration: configuration, account: account, userID: UUID())
        let page = try JSONDecoder().decode(SocialMessagePage.self, from: Data("""
        {"conversation":{"id":"00000000-0000-4000-8000-000000000002","available":true,"peer":{"id":"00000000-0000-4000-8000-000000000001","display_name":"Climber","bio":"","follower_count":0,"following_count":0,"is_following":true,"is_friend":true,"is_self":false},"unread_count":0,"updated_at":"now"},"items":[]}
        """.utf8))
        let loaded = expectation(description: "Chat loaded")
        let cameraRequested = expectation(description: "Camera requested after microphone")
        let refreshStarted = expectation(description: "Foreground refresh suspended")
        var messageLoads = 0
        var refreshCompletion: CheckedContinuation<SocialMessagePage, Error>?
        let routed = expectation(description: "Only authorized call enters")
        var step = CallPermissionStep.requestMicrophone
        var requests: [CallPermissionStep] = []
        var callbacks: [() -> Void] = []
        let access = CallPermissionAccess(isActive: { true }, step: { _ in step }, request: { requested, completed in
            requests.append(requested); callbacks.append(completed)
            if requested == .requestCamera { cameraRequested.fulfill() }
        })
        let screen = ChatViewController(service: service, conversation: page.conversation,
            loads: .init(messages: { _, _ in
                messageLoads += 1
                if messageLoads == 1 { loaded.fulfill(); return page }
                return try await withCheckedThrowingContinuation { refreshCompletion = $0; refreshStarted.fulfill() }
            }, ownAvatar: { nil }, startCall: { id, cid, _ in
                SocialMessage(id: id, conversationID: cid, senderID: service.userID, body: "Outgoing video call", imageURL: nil, createdAt: "2026-12-08T00:00:00Z", isOwner: true, readByPeer: false)
            }), callPermissions: access)
        screen.loadViewIfNeeded(); screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield()
        let buttons = descendants(screen.view).compactMap { $0 as? UIButton }
        let video = try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Video call" })
        let audio = try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Audio call" })
        var modes: [Bool] = []
        screen.onCall = { _, mode in modes.append(mode); routed.fulfill() }
        video.sendActions(for: .touchUpInside); video.sendActions(for: .touchUpInside)
        XCTAssertEqual(requests, [.requestMicrophone]); XCTAssertTrue(modes.isEmpty)
        screen.refreshCommunityScreen()
        await fulfillment(of: [refreshStarted], timeout: 1)
        step = .requestCamera; callbacks[0]()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
        XCTAssertEqual(requests, [.requestMicrophone], "Wait for current peer authorization during reload")
        refreshCompletion?.resume(returning: page)
        await fulfillment(of: [cameraRequested], timeout: 1)
        XCTAssertEqual(requests, [.requestMicrophone, .requestCamera]); XCTAssertTrue(modes.isEmpty)
        step = .ready; callbacks[1]()
        await fulfillment(of: [routed], timeout: 1); XCTAssertEqual(modes, [true])
        screen.finishCall()
        step = .requestMicrophone; audio.sendActions(for: .touchUpInside)
        XCTAssertEqual(requests.last, .requestMicrophone)
        screen.endCommunitySession(); step = .ready; callbacks.last?()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
        XCTAssertEqual(modes, [true], "A late permission completion cannot reopen an ended chat")
    }

    func testEndedCallErasesPeerIdentityAndCannotRestoreItsPreview() throws {
        let peer = try JSONDecoder().decode(SocialPerson.self, from: Data("""
        {"id":"00000000-0000-4000-8000-000000000001","display_name":"Traveler","bio":"","follower_count":0,"following_count":0,"is_following":false,"is_self":false}
        """.utf8))
        let screen = CallViewController(peer: peer, video: true)
        screen.loadViewIfNeeded()
        screen.endCommunitySession()
        screen.refreshCommunityScreen()
        let texts = descendants(screen.view).compactMap { ($0 as? UILabel)?.text }
        XCTAssertFalse(texts.contains("Traveler"))
        XCTAssertFalse(texts.contains("Camera unavailable"))
        let preview = descendants(screen.view).compactMap { $0.layer as? AVCaptureVideoPreviewLayer }.first
        XCTAssertNil(preview?.session)
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
}

private final class CallTestCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ credentials: SessionCredentials) throws {}
    func clear() throws {}
}
