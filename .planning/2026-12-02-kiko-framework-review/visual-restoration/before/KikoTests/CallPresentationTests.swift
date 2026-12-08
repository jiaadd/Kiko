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
        let screen = ChatViewController(service: service, conversation: page.conversation, loads: .init(messages: { _, _ in defer { loaded.fulfill() }; return page }, ownAvatar: { nil }))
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
        screen.onCall = { peer, video in XCTAssertEqual(peer.id, page.conversation.peer?.id); modes.append(video) }
        audio.sendActions(for: .touchUpInside); video.sendActions(for: .touchUpInside)
        XCTAssertEqual(modes, [false, true])
        screen.endCommunitySession()
        audio.sendActions(for: .touchUpInside); video.sendActions(for: .touchUpInside)
        XCTAssertEqual(modes, [false, true])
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
