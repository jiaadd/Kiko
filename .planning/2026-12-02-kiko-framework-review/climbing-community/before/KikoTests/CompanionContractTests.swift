import XCTest
import UIKit
@testable import Kiko

final class CompanionContractTests: XCTestCase {
    @MainActor
    func testGuideArtworkKeepsCardsReadable() throws {
        let screen = CompanionGuideViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)); window.rootViewController = UINavigationController(rootViewController: screen)
        window.isHidden = false; window.layoutIfNeeded(); screen.view.layoutIfNeeded()
        defer { screen.endCommunitySession(); window.isHidden = true; window.rootViewController = nil }
        let cards = Array(screen.content.arrangedSubviews.prefix(3))
        XCTAssertEqual(cards.count, 3)
        for card in cards { XCTAssertLessThan(card.bounds.height, 500, "Artwork must not stretch a help card past its readable text") }
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder(); decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: Data(json.utf8))
    }
    func testNewSettingsRequireAgeConsentAndRole() throws {
        let value = try decode(CompanionSettings.self, #"{"age_state":null,"consent_version":null,"role_id":null,"display_name":"","time_zone":"UTC","appearance":"system","personality":{},"memory_enabled":false,"context_version":1,"memory_version":1}"#)
        XCTAssertFalse(value.canChat); XCTAssertFalse(value.memoryEnabled)
    }
    func testSignedMediaKeysDecodeWithoutExposingStoragePaths() throws {
        let value = try decode(CompanionEntry.self, #"{"id":"10000000-0000-4000-8000-000000000001","conversation_id":"20000000-0000-4000-8000-000000000001","kind":"reply","role_id":"luna","created_at":"2026-12-07T01:00:00Z","question":"Hello","answer":"Hi!","audio_url":"https://example.supabase.co/storage/v1/object/sign/companion-audio/voice.m4a?token=x","audio_duration":3.4,"photo":null}"#)
        XCTAssertEqual(value.audioDuration, 3.4); XCTAssertEqual(value.audioUrl?.host, "example.supabase.co"); XCTAssertEqual(value.roleId, "luna")
    }
    func testOfferCarriesActualPhotosAndQuotedPrice() throws {
        let value = try decode(CompanionOffer.self, #"{"id":"10000000-0000-4000-8000-000000000001","count":2,"price":18,"expires_at":"2026-12-07T01:05:00Z","photos":[{"id":"20000000-0000-4000-8000-000000000001","role_id":"luna","title":"Morning","preview_asset":"companion_preview_luna_1","tags":{"where":"Bookshop"},"unlocked":false,"url":null}]}"#)
        XCTAssertEqual(value.price, 18); XCTAssertEqual(value.photos.first?.previewAsset, "companion_preview_luna_1"); XCTAssertEqual(value.photos.first?.tagLine, "Bookshop")
    }
    func testVoiceSubmissionRetainsRequestIdentityAndPayload() {
        let request = CompanionSubmission(id: UUID(), conversationID: UUID(), question: "Hello", audioPath: "owner/request.m4a", audioDuration: 4)
        XCTAssertEqual(request.fields["request_id"] as? String, request.id.uuidString)
        XCTAssertEqual(request.fields["question"] as? String, "Hello"); XCTAssertEqual(request.fields["audio_duration"] as? Double, 4)
    }
    func testConsentRecoveryRoutesFromAccountWhenChatRootIsMissing() {
        XCTAssertTrue(CompanionNavigationDecision.requiresEntryRouting(initial: false, hasRole: true, hasChatRoot: false))
        XCTAssertFalse(CompanionNavigationDecision.requiresEntryRouting(initial: false, hasRole: true, hasChatRoot: true))
        XCTAssertTrue(CompanionNavigationDecision.requiresEntryRouting(initial: false, hasRole: false, hasChatRoot: true))
    }
    func testPhotoRetryKeepsTheOriginalConversationAndRequest() {
        var store = CompanionPhotoPurchaseStore(); let photoID = UUID(), originalChat = UUID(), nextChat = UUID()
        let first = store.request(photoID: photoID, conversationID: originalChat)
        let retry = store.request(photoID: photoID, conversationID: nextChat)
        XCTAssertEqual(first.id, retry.id)
        XCTAssertEqual(retry.fields["conversation_id"] as? String, originalChat.uuidString)
        store.remove(photoID: photoID)
        XCTAssertNotEqual(store.request(photoID: photoID, conversationID: nextChat).id, first.id)
    }
    func testConversationContinuationAndDirectOpeningDecode() throws {
        let page = try decode(CompanionConversationPage.self, #"{"items":[],"next_before":"10000000-0000-4000-8000-000000000001"}"#)
        XCTAssertNotNil(page.nextBefore)
        let history = try decode(CompanionHistoryPage.self, #"{"items":[],"conversation":{"id":"10000000-0000-4000-8000-000000000001","title":"Older chat","created_at":"2026-12-01T01:00:00Z"}}"#)
        XCTAssertEqual(history.conversation.title, "Older chat")
    }
    func testFreshAudioLinkEnvelopeDecodes() throws {
        let audio = try decode(CompanionAudioPlayback.self, #"{"audio_url":"https://example.supabase.co/storage/v1/object/sign/companion-audio/a.m4a?token=fresh","audio_duration":1}"#)
        XCTAssertEqual(audio.audioUrl?.query, "token=fresh"); XCTAssertEqual(audio.audioDuration, 1)
    }

    @MainActor
    func testSharingDisclosureIsReadableStaticText() {
        let screen = CompanionConsentViewController(); screen.loadViewIfNeeded()
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let disclosure = descendants(screen.view).compactMap { $0 as? UILabel }.first { $0.accessibilityIdentifier == "companionSharingDisclosure" }
        XCTAssertTrue(disclosure?.text?.contains("third-party AI service") == true)
        XCTAssertFalse(disclosure?.text?.contains("SiliconFlow") == true)
        XCTAssertFalse(disclosure?.text?.contains("Supabase") == true)
        XCTAssertEqual(disclosure?.numberOfLines, 0)
        XCTAssertFalse(disclosure?.superview is UIButton)
        screen.endCommunitySession()
    }

    @MainActor
    func testAdultEntryKeepsBothPolicyLinksAndAgeDecisionsReachable() throws {
        let screen = CompanionAgeViewController(); screen.loadViewIfNeeded()
        var terms = 0, privacy = 0, decisions: [Bool] = []
        screen.onTerms = { terms += 1 }; screen.onPrivacy = { privacy += 1 }
        screen.onDecision = { decisions.append($0) }
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let buttons = descendants(screen.view).compactMap { $0 as? UIButton }
        for identifier in ["companionTerms", "companionPrivacy", "companionAdult", "companionUnderage"] {
            let button = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == identifier })
            button.sendActions(for: .touchUpInside)
        }
        XCTAssertEqual(terms, 1); XCTAssertEqual(privacy, 1); XCTAssertEqual(decisions, [true, false])
        XCTAssertEqual(screen.overrideUserInterfaceStyle, .dark)
        screen.endCommunitySession()
    }

    @MainActor
    func testLooksPageRoutesFaceAndMannerIndependently() throws {
        let state = fixtureState(); let screen = CompanionLooksViewController(state: state)
        var face = 0, manner = 0
        screen.onFace = { face += 1 }; screen.onManner = { manner += 1 }; screen.loadViewIfNeeded()
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let buttons = descendants(screen.view).compactMap { $0 as? UIButton }
        try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Her face" }).sendActions(for: .touchUpInside)
        try XCTUnwrap(buttons.first { $0.accessibilityLabel == "Her manner" }).sendActions(for: .touchUpInside)
        XCTAssertEqual(face, 1); XCTAssertEqual(manner, 1)
        screen.endCommunitySession(); state.shutdown()
    }

    @MainActor
    func testProfileSaveStaysOutsideScrollingFormOnSmallScreen() throws {
        let state = fixtureState(); let screen = CompanionProfileViewController(state: state)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 568)); window.rootViewController = UINavigationController(rootViewController: screen)
        window.isHidden = false; window.layoutIfNeeded(); screen.view.layoutIfNeeded()
        defer { screen.endCommunitySession(); state.shutdown(); window.isHidden = true; window.rootViewController = nil }
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(screen.view)
        let save = try XCTUnwrap(views.compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Save" })
        let form = try XCTUnwrap(views.compactMap { $0 as? UIScrollView }.first)
        XCTAssertFalse(save.isDescendant(of: form))
        XCTAssertGreaterThanOrEqual(save.frame.minY, form.frame.maxY)
        XCTAssertLessThanOrEqual(save.frame.maxY, screen.view.bounds.height)
        let name = try XCTUnwrap(views.compactMap { $0 as? UITextField }.first)
        XCTAssertEqual(name.keyboardType, .default)
        let zone = try XCTUnwrap(views.compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Your time zone" })
        XCTAssertTrue(zone.showsMenuAsPrimaryAction); XCTAssertFalse(zone.menu?.children.isEmpty ?? true)
    }

    @MainActor
    private func fixtureState() -> CompanionState {
        let config = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: config), storage: KeychainCredentialStore())
        let state = CompanionState(service: CompanionService(configuration: config, account: account, userID: UUID()))
        state.accept(CompanionBootstrap(settings: CompanionSettings(ageState: true, consentVersion: "companion-v1", roleId: "luna", displayName: "Alex", timeZone: "UTC", appearance: "dark", personality: [:], memoryEnabled: false, contextVersion: 1, memoryVersion: 1), roles: [CompanionRole(id: "luna", name: "Luna", description: "A fictional adult companion.", heroAsset: "companion_luna", age: 25, tags: ["Warm", "Curious", "Thoughtful"])], wallet: CompanionBalance(available: 100, reserved: 0, refundDebt: 0), pending: nil, ready: true))
        return state
    }

    @MainActor
    func testChatNavigationStaysAboveScrollableMessages() throws {
        let config = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: config), storage: KeychainCredentialStore())
        let state = CompanionState(service: CompanionService(configuration: config, account: account, userID: UUID()))
        let screen = CompanionChatViewController(state: state)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)); window.rootViewController = screen
        window.isHidden = false; window.layoutIfNeeded(); screen.view.layoutIfNeeded()
        defer { screen.endCommunitySession(); window.isHidden = true; window.rootViewController = nil }
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(screen.view)
        XCTAssertEqual(screen.overrideUserInterfaceStyle, .unspecified, "Chat must follow the account's appearance selection")
        let table = try XCTUnwrap(views.compactMap { $0 as? UITableView }.first)
        for identifier in ["companionHistory", "companionNewChat", "companionAccount", "companionRole"] {
            let action = try XCTUnwrap(views.first { $0.accessibilityIdentifier == identifier })
            XCTAssertFalse(action.isDescendant(of: table))
            XCTAssertLessThanOrEqual(action.convert(action.bounds, to: screen.view).maxY, table.frame.minY)
        }
        XCTAssertNil(table.tableHeaderView, "Empty conversations must not offer earlier messages")
    }

    @MainActor
    func testPrimaryActionDrawsItsWhiteTitleAboveTheGradient() throws {
        let button = CompanionUI.button("Continue") {}; button.frame = CGRect(x: 20, y: 20, width: 300, height: 56)
        let host = UIViewController(); host.view.backgroundColor = .black; host.view.addSubview(button)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 340, height: 100)); window.rootViewController = host; window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        window.layoutIfNeeded(); button.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(bounds: button.bounds)
        let picture = renderer.image { _ in button.drawHierarchy(in: button.bounds, afterScreenUpdates: true) }
        let source = try XCTUnwrap(picture.cgImage)
        var pixels = [UInt8](repeating: 0, count: source.width * source.height * 4)
        let count = pixels.withUnsafeMutableBytes { bytes -> Int in
            guard let context = CGContext(data: bytes.baseAddress, width: source.width, height: source.height, bitsPerComponent: 8, bytesPerRow: source.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
            context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
            return stride(from: 0, to: bytes.count, by: 4).filter { bytes[$0] > 235 && bytes[$0+1] > 235 && bytes[$0+2] > 235 }.count
        }
        XCTAssertGreaterThan(count, 20, "The gradient must not cover the white action title")
    }

    @MainActor
    func testVoiceReviewUsesEditedTranscriptAndSendsOnlyOnce() throws {
        let file = URL(fileURLWithPath: "/tmp/kiko-voice-unit-fixture.m4a")
        let screen = CompanionVoiceReviewViewController(text: "Original transcript", file: file, duration: 4.5)
        screen.loadViewIfNeeded()
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(screen.view)
        let input = try XCTUnwrap(views.compactMap { $0 as? UITextView }.first)
        input.text = "  Edited before sending  "
        var submissions = 0
        screen.onSend = { text, actualFile, duration in
            submissions += 1; XCTAssertEqual(text, "Edited before sending"); XCTAssertEqual(actualFile, file); XCTAssertEqual(duration, 4.5)
        }
        let send = try XCTUnwrap(views.compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Send · 5 Diamonds" })
        send.sendActions(for: .touchUpInside); send.sendActions(for: .touchUpInside)
        XCTAssertEqual(submissions, 1)
        screen.endCommunitySession(); XCTAssertTrue(input.text.isEmpty); XCTAssertNil(screen.onSend)
    }

}
