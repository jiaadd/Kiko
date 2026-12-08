import XCTest
import UIKit
@testable import Kiko

// Runtime regressions for the owner's conversation, recovery and reader viewport.
@MainActor
final class AIConversationTests: XCTestCase {
    func testChatViewportKeepsOlderReaderAcrossResizeUntilLatestTapped() async throws {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        api.historyPage = .init(items: (0..<24).map { _ in .fixture(conversation: conversation.id, status: .completed) }, nextCursor: nil)
        // Wait on operation completion without replacing the screen's onChange
        // renderer. settled(state) is for state-only tests and owns that callback.
        let done = expectation(description: "history rendered and operation finished")
        var delivered = false
        state.onOperationFinished = { if !delivered { delivered = true; done.fulfill() } }
        let screen = TravelAssistantViewController(state: state)
        // Host the controller so UIKit delivers its actual layout/scroll lifecycle.
        // A detached view can keep offsets unchanged without updating its controls.
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else { window = UIWindow(frame: .zero) }
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = screen; window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        window.layoutIfNeeded(); screen.view.layoutIfNeeded()
        state.refresh(); await fulfillment(of: [done], timeout: 1)
        screen.view.layoutIfNeeded()
        XCTAssertEqual(state.requests.count, 24)
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let scroll = try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UIScrollView }.first { !($0 is UITextView) })
        let latest = try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Latest" })
        let actions = try ["History", "New chat", "Data sharing"].map { title in
            try XCTUnwrap(descendants(screen.view).compactMap { $0 as? UIButton }.first { $0.configuration?.title == title })
        }
        func assertActionsReachable(file: StaticString = #filePath, line: UInt = #line) {
            for button in actions {
                let frame = button.convert(button.bounds, to: screen.view)
                XCTAssertTrue(screen.view.safeAreaLayoutGuide.layoutFrame.contains(frame), "Conversation actions must stay inside the visible safe area", file: file, line: line)
                XCTAssertLessThanOrEqual(frame.maxY, scroll.frame.minY + 1, "Actions must remain above the transcript while reading long replies", file: file, line: line)
                XCTAssertGreaterThanOrEqual(button.bounds.height, 44, file: file, line: line)
                XCTAssertTrue(button.isEnabled, file: file, line: line)
                let target = screen.view.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil)
                XCTAssertTrue(target === button || target?.isDescendant(of: button) == true, "An action must receive taps without scrolling to the top", file: file, line: line)
            }
        }
        let renderedQuestions = descendants(screen.view).compactMap { $0 as? UILabel }.filter { $0.accessibilityLabel?.hasPrefix("You: ") == true }
        XCTAssertEqual(renderedQuestions.count, 24, "All saved turns must reach the real message views")
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height * 2)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
        screen.view.layoutIfNeeded(); assertActionsReachable()
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height * 0.4), animated: false)
        screen.view.layoutIfNeeded()
        assertActionsReachable()
        let readingOffset = scroll.contentOffset.y
        XCTAssertFalse(latest.isHidden, "An older reader needs Latest before resizing too")
        window.frame.size.height = 700; window.setNeedsLayout(); window.layoutIfNeeded()
        screen.view.setNeedsLayout(); screen.view.layoutIfNeeded()
        assertActionsReachable()
        XCTAssertEqual(scroll.contentOffset.y, readingOffset, accuracy: 2)
        XCTAssertFalse(latest.isHidden)
        XCTAssertGreaterThanOrEqual(latest.bounds.height, 44)
        XCTAssertTrue(latest.isEnabled)
        latest.sendActions(for: .touchUpInside); screen.view.layoutIfNeeded()
        let bottom = max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        XCTAssertEqual(scroll.contentOffset.y, bottom, accuracy: 2)
        XCTAssertTrue(latest.isHidden)
        state.end()
    }

    func testEmptyBootstrapDoesNotOfferAReplyAndLatestRequiresContent() {
        let empty = AIChatScrollSnapshot(conversationID: UUID(), turns: [], pending: [], recovery: "AI is unavailable")
        let initial = AIChatScrollSnapshot(conversationID: nil, turns: [], pending: [], recovery: nil)
        XCTAssertEqual(empty.action(after: initial, atLatest: false), .revealLatest)
        XCTAssertFalse(empty.shouldShowLatest(awayFromLatest: true, hasNewContent: true))
        let reply = AIChatScrollSnapshot(conversationID: empty.conversationID, turns: [.init(id: UUID(), status: .completed)], pending: [], recovery: nil)
        XCTAssertTrue(reply.shouldShowLatest(awayFromLatest: true, hasNewContent: false))
        XCTAssertFalse(reply.shouldShowLatest(awayFromLatest: false, hasNewContent: false))
        XCTAssertTrue(reply.shouldShowLatest(awayFromLatest: false, hasNewContent: true))
    }
    func testScrollPolicyFollowsSubmitAndCompletionButPreservesOlderReader() {
        let chat = UUID(), turn = UUID()
        let empty = AIChatScrollSnapshot(conversationID: chat, turns: [], pending: [], recovery: nil)
        let sending = AIChatScrollSnapshot(conversationID: chat, turns: [], pending: [turn], recovery: nil)
        let pending = AIChatScrollSnapshot(conversationID: chat, turns: [.init(id: turn, status: .pending)], pending: [turn], recovery: nil)
        let completed = AIChatScrollSnapshot(conversationID: chat, turns: [.init(id: turn, status: .completed)], pending: [], recovery: nil)
        XCTAssertEqual(sending.action(after: empty, atLatest: false), .revealLatest)
        XCTAssertEqual(pending.action(after: sending, atLatest: true), .revealLatest)
        XCTAssertEqual(completed.action(after: pending, atLatest: true), .revealLatest)
        XCTAssertEqual(completed.action(after: pending, atLatest: false), .offerLatest)
        // Balance/busy renders do not carry content events and must preserve the viewport.
        XCTAssertEqual(completed.action(after: completed, atLatest: true), .preserve)
        XCTAssertEqual(completed.action(after: completed, atLatest: false), .preserve)
    }
    func testScrollPolicyPreservesPrependingHistoryAndOffersNewRecovery() {
        let chat = UUID(), turn = UUID(), older = UUID()
        let current = AIChatScrollSnapshot(conversationID: chat, turns: [.init(id: turn, status: .completed)], pending: [], recovery: nil)
        let prepended = AIChatScrollSnapshot(conversationID: chat, turns: [.init(id: older, status: .completed), .init(id: turn, status: .completed)], pending: [], recovery: nil)
        XCTAssertEqual(prepended.action(after: current, atLatest: false), .preserve)
        XCTAssertEqual(prepended.action(after: current, atLatest: true), .preserve)
        let recovery = AIChatScrollSnapshot(conversationID: chat, turns: prepended.turns, pending: [], recovery: "Check status")
        XCTAssertEqual(recovery.action(after: prepended, atLatest: false), .offerLatest)
        XCTAssertEqual(recovery.action(after: prepended, atLatest: true), .revealLatest)
        let other = AIChatScrollSnapshot(conversationID: UUID(), turns: [], pending: [], recovery: nil)
        XCTAssertEqual(other.action(after: recovery, atLatest: false), .revealLatest)
    }
    private let conversation = AIConversation(id: UUID(), title: "Tokyo", createdAt: "2026-12-03T00:00:00.123456Z")
    private func settled(_ state: AIConversationState) -> XCTestExpectation {
        let signal = expectation(description: "authoritative operation settled")
        var delivered = false
        state.onChange = { if !state.busy && !delivered { delivered = true; signal.fulfill() } }
        return signal
    }
    func testLostSubmitResponseRecoversCompletedSameUUIDWithoutAnotherSubmit() async {
        let api = AIFake()
        let subject = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(subject); subject.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.networkConnectionLost)
        api.statusResult = .fixture(conversation: conversation.id, status: .completed)
        done = settled(subject); subject.send("Plan my trip"); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.submits.count, 1)
        XCTAssertEqual(api.statusIDs, [api.submits[0].id])
        XCTAssertNil(subject.unresolved)
        XCTAssertEqual(subject.requests.count, 1)
        XCTAssertEqual(subject.requests.first?.answer, "Saved travel answer")
    }
    func testStatus404KeepsImmutableUUIDAndQuestionForExplicitRetry() async {
        let api = AIFake()
        let state = AIConversationState(service: api); api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.timedOut); api.statusError = AIServiceError(code: "not_found")
        done = settled(state); state.send("Original question"); await fulfillment(of: [done], timeout: 1)
        let original = state.unresolved
        XCTAssertTrue(state.canRetryUnknown); XCTAssertNotNil(original)
        state.newChat(); XCTAssertEqual(state.unresolved, original)
        api.submitError = nil; api.statusError = nil
        done = settled(state); state.retryUnknown(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.submits.count, 2)
        XCTAssertEqual(api.submits[0], api.submits[1])
    }
    func testLogoutDropsLateBootstrapAndWalletWithoutTouchingRecovery() async {
        let api = AIFake()
        let subject = AIConversationState(service: api)
        let started = expectation(description: "bootstrap continuation installed")
        let returned = expectation(description: "late bootstrap returned")
        api.holdBootstrap = true; api.onBootstrap = { started.fulfill() }
        subject.onOperationFinished = { returned.fulfill() }
        subject.refresh(); await fulfillment(of: [started], timeout: 1)
        subject.end()
        api.bootstrapContinuation?.resume(returning: .fixture(conversation: conversation))
        await fulfillment(of: [returned], timeout: 1)
        XCTAssertNil(subject.snapshot); XCTAssertNil(subject.conversation); XCTAssertTrue(subject.requests.isEmpty)
        XCTAssertTrue(subject.ended)
    }
    func testPendingFromOtherDeviceWinsOverNewerConversationAndNewChat() async {
        let api = AIFake()
        let subject = AIConversationState(service: api)
        let pending = AIRequest.fixture(conversation: conversation.id, status: .pending)
        api.boot = .fixture(conversation: AIConversation(id: UUID(), title: "New chat", createdAt: "later"), pending: pending)
        api.statusResult = pending; subject.pollLimit = 1
        let done = settled(subject); subject.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(subject.conversation?.id, pending.conversationID)
        XCTAssertEqual(subject.unresolved?.id, pending.requestID)
        subject.newChat(); XCTAssertEqual(subject.unresolved?.id, pending.requestID)
        XCTAssertTrue(api.submits.isEmpty)
    }
    func testMissingProviderKeepsHistoryReadableAndConsentIsExplicit() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation, ready: false, consent: false)
        api.historyPage = .init(items: [.fixture(conversation: conversation.id, status: .completed)], nextCursor: nil)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.requests.count, 1); XCTAssertFalse(state.canSend)
        state.send("No service"); XCTAssertTrue(api.submits.isEmpty)
        done = settled(state); state.setConsent(accepted: true); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.acceptedVersions, ["siliconflow-v1"])
        done = settled(state); state.setConsent(accepted: false); await fulfillment(of: [done], timeout: 1)
        XCTAssertFalse(state.snapshot?.consentAccepted ?? true); XCTAssertEqual(state.requests.count, 1)
    }
    func testFailedTerminalRequiresNewExplicitGestureAndNewUUID() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitTerminal = .failed
        done = settled(state); state.send("Plan my trip"); await fulfillment(of: [done], timeout: 1)
        XCTAssertNil(state.unresolved); XCTAssertEqual(api.submits.count, 1)
        XCTAssertEqual(state.requests.first?.status, .failed)
        // Nothing queues another generation; only this fresh user send chooses a new ID.
        api.submitTerminal = .completed
        done = settled(state); state.send("Plan my trip"); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.submits.count, 2); XCTAssertNotEqual(api.submits[0].id, api.submits[1].id)
    }
    func testConsentGateAndRevocationLeaveSavedHistoryReadable() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation, consent: false)
        let saved = AIRequest.fixture(conversation: conversation.id, status: .completed)
        api.historyPage = .init(items: [saved], nextCursor: nil)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        state.send("Plan my trip"); XCTAssertTrue(api.submits.isEmpty)
        done = settled(state); state.setConsent(accepted: true); await fulfillment(of: [done], timeout: 1)
        XCTAssertTrue(state.canSend)
        done = settled(state); state.setConsent(accepted: false); await fulfillment(of: [done], timeout: 1)
        XCTAssertFalse(state.canSend); XCTAssertEqual(state.requests.map(\.id), [saved.id])
    }
    func testMismatchedProviderOrVersionBlocksGrantAndSendButKeepsHistoryAndRevocation() async {
        for (provider, version) in [("OpenAI", "openai-v1"), ("OpenAI", "siliconflow-v1"), ("SiliconFlow", "openai-v1"), ("SiliconFlow", "siliconflow-v2")] {
            let api = AIFake(), state = AIConversationState(service: api)
            api.boot = .fixture(conversation: conversation, provider: provider, version: version)
            let saved = AIRequest.fixture(conversation: conversation.id, status: .completed)
            api.historyPage = .init(items: [saved], nextCursor: nil)
            var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
            XCTAssertFalse(state.canSend)
            done = settled(state); state.setConsent(accepted: true); await fulfillment(of: [done], timeout: 1)
            state.send("Do not share under different terms")
            XCTAssertFalse(state.busy); XCTAssertEqual(state.requests.map(\.id), [saved.id])
            XCTAssertTrue(api.acceptedVersions.isEmpty); XCTAssertTrue(api.submits.isEmpty)
            done = settled(state); state.setConsent(accepted: false); await fulfillment(of: [done], timeout: 1)
            XCTAssertFalse(state.snapshot?.consentAccepted ?? true)
            XCTAssertEqual(state.requests.map(\.id), [saved.id])
        }
    }
    func testProviderChangeBlocksUnknownRetryWhileStatusAndSavedHistoryRemainAvailable() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.timedOut); api.statusError = AIServiceError(code: "not_found")
        done = settled(state); state.send("Original question"); await fulfillment(of: [done], timeout: 1)
        let original = api.submits[0]
        XCTAssertTrue(state.canRetryUnknown)
        api.boot = .fixture(conversation: conversation, provider: "OpenAI", version: "openai-v1")
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertFalse(state.canRetryUnknown)
        state.retryUnknown(); XCTAssertFalse(state.busy)
        XCTAssertEqual(api.submits, [original]); XCTAssertEqual(state.unresolved, original)
        api.statusError = nil; api.statusResults[original.id] = api.reply(original)
        done = settled(state); state.checkStatus(); await fulfillment(of: [done], timeout: 1)
        XCTAssertNil(state.unresolved); XCTAssertEqual(state.requests.map(\.id), [original.id])
        XCTAssertFalse(state.canSend)
    }
    func testMismatchedConsentResponseDoesNotAuthorizeSending() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation, consent: false)
        api.consentVersionOverride = "openai-v1"
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        done = settled(state); state.setConsent(accepted: true); await fulfillment(of: [done], timeout: 1)
        XCTAssertFalse(state.snapshot?.consentAccepted ?? true); XCTAssertFalse(state.canSend)
        XCTAssertEqual(state.message, AIServiceError(code: "provider_changed").localizedDescription)
        state.send("Not authorized"); XCTAssertTrue(api.submits.isEmpty)
    }
    func testLateSubmitAfterLogoutCannotPublishOldAnswerOrWallet() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        let loaded = settled(state); state.refresh(); await fulfillment(of: [loaded], timeout: 1)
        let started = expectation(description: "submit continuation installed")
        let returned = expectation(description: "old operation returned")
        api.holdSubmit = true; api.onSubmit = { started.fulfill() }
        state.send("Plan my trip"); await fulfillment(of: [started], timeout: 1)
        state.onOperationFinished = { returned.fulfill() }; state.end()
        api.submitContinuation?.resume(returning: api.reply(api.submits[0]))
        await fulfillment(of: [returned], timeout: 1)
        XCTAssertNil(state.snapshot); XCTAssertTrue(state.requests.isEmpty); XCTAssertNil(state.unresolved)
        XCTAssertTrue(api.statusIDs.isEmpty)
    }
    func testMultipleHistoryRefreshesDeduplicateAndKeepEmptyOlderFooter() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        let saved = AIRequest.fixture(conversation: conversation.id, status: .completed)
        let cursor = AICursor(timestamp: "2026-12-03T00:00:00.123456Z", id: UUID())
        api.historyPage = .init(items: [saved, saved], nextCursor: cursor)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.requests.count, 1)
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.requests.count, 1); XCTAssertEqual(state.nextCursor, cursor)
        let next = AICursor(timestamp: "earlier", id: UUID())
        api.historyPage = .init(items: [], nextCursor: next)
        done = settled(state); state.loadOlder(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.nextCursor, next); XCTAssertEqual(state.requests.count, 1)
    }
    func testHistoryCanResolveUncertaintyWhenStatusWasNotFound() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.timedOut); api.statusError = AIServiceError(code: "not_found")
        done = settled(state); state.send("Plan my trip"); await fulfillment(of: [done], timeout: 1)
        let original = api.submits[0]
        api.historyPage = .init(items: [api.reply(original).request], nextCursor: nil)
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertNil(state.unresolved); XCTAssertFalse(state.canRetryUnknown)
        XCTAssertEqual(state.requests.map(\.id), [original.id]); XCTAssertEqual(api.submits.count, 1)
    }
    func testRevocationDuringSubmitFencesLateSuccessAndKeepsFailedHistory() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        let started = expectation(description: "pending submit installed")
        api.holdSubmit = true; api.onSubmit = { started.fulfill() }
        state.send("Plan my trip"); await fulfillment(of: [started], timeout: 1)
        api.statusResult = .fixture(conversation: conversation.id, status: .failed)
        done = settled(state); state.setConsent(accepted: false); await fulfillment(of: [done], timeout: 1)
        XCTAssertFalse(state.snapshot?.consentAccepted ?? true)
        XCTAssertNil(state.unresolved); XCTAssertEqual(state.requests.first?.status, .failed)
        let returned = expectation(description: "late success discarded")
        state.onOperationFinished = { returned.fulfill() }
        api.submitContinuation?.resume(returning: api.reply(api.submits[0]))
        await fulfillment(of: [returned], timeout: 1)
        XCTAssertEqual(state.requests.first?.status, .failed)
        XCTAssertNil(state.requests.first?.answer); XCTAssertFalse(state.canSend)
    }
    func testInsufficientFundsLeavesOriginalDraftAndRequestsRecharge() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = AIServiceError(code: "insufficient_diamonds")
        done = settled(state); state.send("Plan my trip"); await fulfillment(of: [done], timeout: 1)
        XCTAssertTrue(state.needsDiamonds); XCTAssertNil(state.unresolved)
        XCTAssertEqual(state.draft, "Plan my trip"); XCTAssertTrue(api.statusIDs.isEmpty)
    }
    func testDistinctBootstrapPendingDoesNotReplaceCompletedUncertainRequest() async {
        let api = AIFake(), state = AIConversationState(service: api); state.pollLimit = 1
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.timedOut); api.statusError = AIServiceError(code: "assistant_unavailable")
        done = settled(state); state.send("Original A"); await fulfillment(of: [done], timeout: 1)
        let original = api.submits[0], otherChat = AIConversation(id: UUID(), title: "Other device", createdAt: "later")
        let other = AIRequest.fixture(conversation: otherChat.id, status: .pending)
        api.boot = .fixture(conversation: otherChat, pending: other); api.statusError = nil
        api.statusResults[original.id] = api.reply(original)
        api.statusResults[other.id] = .init(request: other, wallet: api.boot.wallet)
        api.historyPages[conversation.id] = .init(items: [api.reply(original).request], nextCursor: nil)
        let queriesBefore = api.statusIDs.count
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(Array(api.statusIDs.dropFirst(queriesBefore)), [original.id, other.id])
        XCTAssertEqual(state.unresolved?.id, other.id); XCTAssertFalse(state.canSend)
        XCTAssertEqual(state.conversation?.id, conversation.id)
        XCTAssertEqual(state.requests.map(\.id), [original.id]); XCTAssertNotNil(state.requests.first?.answer)
        state.newChat(); state.send("Fresh paid work")
        XCTAssertTrue(api.creationIDs.isEmpty); XCTAssertEqual(api.submits, [original])
    }
    func testDistinctBootstrapPendingRetainsUnknownOriginalForExplicitResolution() async {
        let api = AIFake(), state = AIConversationState(service: api); state.pollLimit = 1
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.submitError = URLError(.timedOut); api.statusError = AIServiceError(code: "not_found")
        done = settled(state); state.send("Immutable original A"); await fulfillment(of: [done], timeout: 1)
        let original = api.submits[0], otherChat = AIConversation(id: UUID(), title: "Other device", createdAt: "later")
        let other = AIRequest.fixture(conversation: otherChat.id, status: .pending)
        api.boot = .fixture(conversation: otherChat, pending: other); api.statusError = nil
        api.statusErrors[original.id] = AIServiceError(code: "not_found")
        api.statusResults[other.id] = .init(request: other, wallet: api.boot.wallet)
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.unresolved, original)
        XCTAssertEqual(state.pendingRequests.map(\.id), [original.id, other.id]); XCTAssertFalse(state.canSend)
        state.newChat(); state.send("Another question"); state.retryUnknown()
        XCTAssertEqual(api.submits, [original]); XCTAssertTrue(api.creationIDs.isEmpty)
        api.statusErrors[original.id] = AIServiceError(code: "assistant_unavailable")
        done = settled(state); state.checkStatus(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(state.unresolved, original); XCTAssertEqual(state.pendingRequests.count, 2)
    }
    func testLostCreationIsReconciledBeforeUseAndLaterNewChatGetsFreshKey() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        api.creationErrorOnce = URLError(.networkConnectionLost)
        done = settled(state); state.newChat(); await fulfillment(of: [done], timeout: 1)
        let lostKey = api.creationIDs[0], serverCreated = api.created[lostKey]!
        api.boot = .fixture(conversation: serverCreated)
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.creationIDs, [lostKey, lostKey]); XCTAssertEqual(state.conversation?.id, serverCreated.id)
        done = settled(state); state.send("Turn in recovered context"); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.submits.last?.conversationID, serverCreated.id)
        done = settled(state); state.newChat(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.creationIDs.count, 3); XCTAssertNotEqual(api.creationIDs[2], lostKey)
        XCTAssertNotEqual(state.conversation?.id, serverCreated.id); XCTAssertTrue(state.requests.isEmpty)
    }
    func testPausedCreationLateReplyIsFencedAndSameKeyRetiredOnReentry() async {
        let api = AIFake(), state = AIConversationState(service: api)
        api.boot = .fixture(conversation: conversation)
        var done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        let started = expectation(description: "server creation reply held")
        api.holdCreation = true; api.onCreation = { started.fulfill() }
        state.newChat(); await fulfillment(of: [started], timeout: 1)
        let key = api.creationIDs[0], created = api.created[key]!
        let returned = expectation(description: "paused create returned")
        state.onOperationFinished = { returned.fulfill() }; state.pause()
        api.creationContinuation?.resume(returning: created)
        await fulfillment(of: [returned], timeout: 1)
        XCTAssertEqual(state.conversation?.id, conversation.id)
        api.holdCreation = false; api.boot = .fixture(conversation: created); state.onOperationFinished = nil
        done = settled(state); state.refresh(); await fulfillment(of: [done], timeout: 1)
        XCTAssertEqual(api.creationIDs, [key, key]); XCTAssertEqual(state.conversation?.id, created.id)
        done = settled(state); state.send("Saved turn"); await fulfillment(of: [done], timeout: 1)
        done = settled(state); state.newChat(); await fulfillment(of: [done], timeout: 1)
        XCTAssertNotEqual(api.creationIDs.last, key); XCTAssertNotEqual(state.conversation?.id, created.id)
    }
    func testOpaquePagesDedupeShortEmptyPagesAndCycles() {
        let cursor = AICursor(timestamp: "2026-12-03T00:00:00.123456+00:00", id: UUID())
        var pages = AIPagination<AIRequest>()
        let reply = AIRequest.fixture(conversation: conversation.id, status: .completed)
        pages.merge(.init(items: [reply], nextCursor: cursor))
        pages.merge(.init(items: [reply], nextCursor: .init(timestamp: "earlier", id: UUID())))
        XCTAssertEqual(pages.items.count, 1)
        pages.merge(.init(items: [], nextCursor: cursor))
        XCTAssertNil(pages.nextCursor); XCTAssertTrue(pages.cycleDetected)
        XCTAssertEqual(cursor.json["timestamp"] as? String, cursor.timestamp)
        pages.reset(); pages.merge(.init(items: [], nextCursor: cursor))
        XCTAssertEqual(pages.nextCursor, cursor) // An empty page never hides a supplied footer cursor.
    }
}

private extension AIBootstrap {
    static func fixture(conversation: AIConversation, pending: AIRequest? = nil, ready: Bool = true, consent: Bool = true, provider: String = "SiliconFlow", version: String = "siliconflow-v1") -> AIBootstrap {
        .init(wallet: .init(available: 50, reserved: 0, claimedToday: false, nextDay: 1, nextReward: 10, reward: nil), price: 5, provider: provider, providerReady: ready, consentVersion: version, consentAccepted: consent, latestConversation: conversation, pendingRequest: pending)
    }
}
private extension AIRequest {
    static func fixture(conversation: UUID, status: AIRequest.Status) -> AIRequest {
        .init(requestID: UUID(), conversationID: conversation, question: "Plan my trip", answer: status == .completed ? "Saved travel answer" : nil, status: status, errorCode: nil, createdAt: "2026-12-03T00:00:00.123456Z", completedAt: nil)
    }
}
@MainActor
private final class AIFake: AIServing {
    var boot: AIBootstrap!
    var holdBootstrap = false
    var onBootstrap: (() -> Void)?
    var bootstrapContinuation: CheckedContinuation<AIBootstrap, Error>?
    var submitError: Error?, statusError: Error?
    var holdSubmit = false
    var onSubmit: (() -> Void)?
    var submitContinuation: CheckedContinuation<AIResult, Error>?
    var submitTerminal: AIRequest.Status = .completed
    var statusResult: AIRequest?
    var statusResults: [UUID: AIResult] = [:]
    var statusErrors: [UUID: Error] = [:]
    var historyPages: [UUID: AIPage<AIRequest>] = [:]
    var creationIDs: [UUID] = []
    var created: [UUID: AIConversation] = [:]
    var creationErrorOnce: Error?
    var holdCreation = false
    var onCreation: (() -> Void)?
    var creationContinuation: CheckedContinuation<AIConversation, Error>?
    var submits: [AIUnresolved] = [], statusIDs: [UUID] = [], acceptedVersions: [String] = []
    var consentVersionOverride: String?
    var historyPage = AIPage<AIRequest>(items: [], nextCursor: nil)
    func bootstrap() async throws -> AIBootstrap {
        if holdBootstrap { return try await withCheckedThrowingContinuation { bootstrapContinuation = $0; onBootstrap?() } }
        return boot
    }
    func consent(accept: Bool, version: String) async throws -> AIConsent {
        if accept { acceptedVersions.append(version) }
        return .init(consentAccepted: accept, consentVersion: consentVersionOverride ?? version)
    }
    func create(requestID: UUID) async throws -> AIConversation {
        creationIDs.append(requestID)
        let value = created[requestID] ?? AIConversation(id: UUID(), title: "New chat", createdAt: "new")
        created[requestID] = value
        if let error = creationErrorOnce { creationErrorOnce = nil; throw error }
        if holdCreation { return try await withCheckedThrowingContinuation { creationContinuation = $0; onCreation?() } }
        return value
    }
    func conversations(cursor: AICursor?) async throws -> AIPage<AIConversation> { .init(items: [], nextCursor: nil) }
    func history(conversationID: UUID, cursor: AICursor?) async throws -> AIPage<AIRequest> { historyPages[conversationID] ?? historyPage }
    func submit(_ value: AIUnresolved) async throws -> AIResult {
        submits.append(value); if let submitError { throw submitError }
        if holdSubmit { return try await withCheckedThrowingContinuation { submitContinuation = $0; onSubmit?() } }
        return reply(value)
    }
    func reply(_ value: AIUnresolved) -> AIResult {
        let reply = AIRequest.fixture(conversation: value.conversationID, status: submitTerminal)
        return .init(request: .init(requestID: value.id, conversationID: value.conversationID, question: value.question, answer: reply.answer, status: reply.status, errorCode: nil, createdAt: reply.createdAt, completedAt: nil), wallet: boot.wallet)
    }
    func status(requestID: UUID) async throws -> AIResult {
        statusIDs.append(requestID)
        if let error = statusErrors[requestID] { throw error }
        if let result = statusResults[requestID] { return result }
        if let statusError { throw statusError }
        let reply = statusResult!
        return .init(request: .init(requestID: requestID, conversationID: reply.conversationID, question: reply.question, answer: reply.answer, status: reply.status, errorCode: reply.errorCode, createdAt: reply.createdAt, completedAt: reply.completedAt), wallet: boot.wallet)
    }
}
