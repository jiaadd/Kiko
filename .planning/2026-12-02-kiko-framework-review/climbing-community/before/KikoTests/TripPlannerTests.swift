import XCTest
import UIKit
@testable import Kiko

@MainActor final class TripPlannerEntryTests: XCTestCase {
    func testAssistantOffersTripPlannerWithoutChangingTheExistingChatControls() {
        let controller = TravelAssistantViewController(state: AIConversationState(service: TripEntryAI()))
        defer { controller.endCommunitySession() }
        controller.loadViewIfNeeded()
        let titles = descendants(controller.view).compactMap { view -> String? in
            guard let button = view as? UIButton else { return nil }
            return button.configuration?.title ?? button.title(for: .normal)
        }
        XCTAssertTrue(titles.contains("Trip Planner"))
        XCTAssertTrue(titles.contains("History"))
        XCTAssertTrue(titles.contains("New chat"))
    }
    func testPlannerClearsVisibleDraftFieldsWhenItsLifecyclePauses() {
        let controller = TripPlannerViewController(state: TripPlannerState(service: TripFake()))
        controller.loadViewIfNeeded(); defer { controller.endCommunitySession() }
        let fields = descendants(controller.view).compactMap { $0 as? UITextField }
        let preferences = descendants(controller.view).compactMap { $0 as? UITextView }.first
        fields.first { $0.accessibilityLabel == "Destination city" }?.text = "Private destination"
        fields.first { $0.accessibilityLabel == "Budget per person (USD)" }?.text = "250"
        preferences?.text = "Personal travel preferences"
        controller.pauseContent()
        XCTAssertTrue(fields.allSatisfy { ($0.text ?? "").isEmpty })
        XCTAssertTrue((preferences?.text ?? "").isEmpty)
    }
    func testLongTripDetailCanScrollToAndTapItsPackingChecklist() async {
        let service = TripFake()
        let loaded = expectation(description: "server trip read")
        service.onTripRead = { loaded.fulfill() }
        let controller = TripDetailViewController(service: service, tripID: service.value.id)
        let navigation = UINavigationController(rootViewController: controller)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else { window = UIWindow(frame: .zero) }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = navigation; window.isHidden = false
        defer { controller.endCommunitySession(); window.isHidden = true; window.rootViewController = nil }
        window.layoutIfNeeded(); controller.view.layoutIfNeeded()
        await fulfillment(of: [loaded], timeout: 3)
        for _ in 0..<8 { await Task.yield(); window.layoutIfNeeded() }
        XCTAssertTrue(controller.scroll.isScrollEnabled)
        XCTAssertTrue(controller.scroll.panGestureRecognizer.isEnabled)
        XCTAssertGreaterThan(controller.scroll.contentSize.height, controller.scroll.bounds.height + 100)
        controller.scroll.setContentOffset(CGPoint(x: 0, y: controller.scroll.contentSize.height - controller.scroll.bounds.height), animated: false)
        window.layoutIfNeeded()
        let packing = descendants(controller.view).compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Comfortable walking shoes" }
        XCTAssertNotNil(packing)
        if let packing {
            let frame = packing.convert(packing.bounds, to: controller.view)
            XCTAssertTrue(controller.view.bounds.intersects(frame))
            let point = CGPoint(x: frame.midX, y: frame.midY)
            let target = controller.view.hitTest(point, with: nil)
            XCTAssertTrue(target === packing || target?.isDescendant(of: packing) == true)
        }
    }
    func testSavingTripEditorReturnsOnlyToItsDetail() async throws {
        let service = TripFake()
        service.updateResult = .success(tripValue(id: service.value.id, revision: 2))
        let detail = TripDetailViewController(service: service, tripID: service.value.id)
        let editor = TripEditViewController(service: service, trip: service.value)
        let navigation = TripNavigationProbe()
        navigation.setViewControllers([UIViewController(), detail, editor], animated: false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = navigation; window.isHidden = false; window.layoutIfNeeded()
        defer { editor.endCommunitySession(); detail.endCommunitySession(); window.isHidden = true; window.rootViewController = nil }
        let save = try XCTUnwrap(descendants(editor.view).compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Save changes · free" })
        save.sendActions(for: .touchUpInside)
        for _ in 0..<30 { await Task.yield(); window.layoutIfNeeded() }
        XCTAssertEqual(service.edits.count, 1)
        XCTAssertEqual(navigation.popCount, 1, "Lifecycle rendering must not request a second return")
        XCTAssertEqual(navigation.viewControllers.count, 2)
        XCTAssertTrue(navigation.topViewController === detail, "Saving must keep the trip detail on the stack")
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
}
@MainActor private final class TripNavigationProbe: UINavigationController {
    var popCount = 0
    override func popViewController(animated: Bool) -> UIViewController? {
        popCount += 1
        return super.popViewController(animated: animated)
    }
}
@MainActor private final class TripEntryAI: AIServing {
    func bootstrap() async throws -> AIBootstrap { throw AccountError.invalidResponse }
    func consent(accept: Bool, version: String) async throws -> AIConsent { throw AccountError.invalidResponse }
    func create(requestID: UUID) async throws -> AIConversation { throw AccountError.invalidResponse }
    func conversations(cursor: AICursor?) async throws -> AIPage<AIConversation> { throw AccountError.invalidResponse }
    func history(conversationID: UUID, cursor: AICursor?) async throws -> AIPage<AIRequest> { throw AccountError.invalidResponse }
    func submit(_ value: AIUnresolved) async throws -> AIResult { throw AccountError.invalidResponse }
    func status(requestID: UUID) async throws -> AIResult { throw AccountError.invalidResponse }
}

@MainActor final class TripPlannerStateTests: XCTestCase {
    // Removing bounds or allowing partial AI output must fail before a paid request is sent.
    func testDraftAndDocumentRejectOutOfRangeAndIncompletePlans() {
        XCTAssertTrue(tripDraft.isValid)
        XCTAssertFalse(TripDraft(destination: " ", days: 8, budgetUSD: 0, style: .food, preferences: "").isValid)
        XCTAssertTrue(tripDocument.isValid(dayCount: 1))
        XCTAssertFalse(tripDocument.isValid(dayCount: 2))
        var duplicate = tripDocument; duplicate.packing.append(duplicate.packing[0])
        XCTAssertFalse(duplicate.isValid(dayCount: 1))
    }
    // Losing the original ID on timeout would allow a second 20-Diamond generation.
    func testUncertainGenerationRetriesTheSameFrozenDraftAndReceivesSavedTrip() async {
        let service = TripFake(); let state = TripPlannerState(service: service)
        await state.refresh(); await state.generate(tripDraft)
        XCTAssertEqual(state.unresolved.count, 1)
        XCTAssertFalse(state.canGenerate)
        XCTAssertTrue(state.canRetryOriginal)
        guard let original = state.unresolved.first else { return }
        service.generateResult = .success(.init(request: tripRequest(original.id, .completed, tripID: service.value.id), wallet: tripWallet(80)))
        await state.retryOriginal()
        XCTAssertEqual(service.submissions.map(\.id), [original.id, original.id])
        XCTAssertEqual(service.submissions.last?.draft.destination, "Paris")
        XCTAssertTrue(state.unresolved.isEmpty)
        XCTAssertEqual(state.lastRequest?.tripID, service.value.id)
        XCTAssertEqual(state.snapshot?.wallet.available, 80)
    }
    // A second device's pending B must not replace this device's uncertain A.
    func testBootstrapPendingDoesNotDiscardDifferentUncertainRequest() async {
        let service = TripFake(); let state = TripPlannerState(service: service)
        await state.refresh(); await state.generate(tripDraft)
        let original = state.unresolved.first?.id
        let other = UUID(); service.boot = tripBoot(pending: tripRequest(other, .pending))
        service.statuses[other] = .success(.init(request: tripRequest(other, .pending), wallet: tripWallet(60)))
        await state.refresh(); await state.generate(tripDraft)
        XCTAssertEqual(state.unresolved.count, 2)
        XCTAssertTrue(state.unresolved.contains { $0.id == original })
        XCTAssertTrue(state.unresolved.contains { $0.id == other })
        XCTAssertFalse(state.canRetryOriginal)
        XCTAssertEqual(service.submissions.count, 1)
    }
    func testRetryRejectionAndAnotherDevicesPendingTripKeepTheUncertainOriginal() async {
        let service = TripFake(); let state = TripPlannerState(service: service)
        await state.refresh(); await state.generate(tripDraft)
        let original = state.unresolved.first?.id
        let other = UUID(); service.boot = tripBoot(pending: tripRequest(other, .pending))
        service.statuses[other] = .success(.init(request: tripRequest(other, .pending), wallet: tripWallet(60)))
        service.generateResult = .failure(TripServiceError(code: "request_in_progress"))
        await state.retryOriginal()
        XCTAssertEqual(state.unresolved.count, 2)
        XCTAssertTrue(state.unresolved.contains { $0.id == original })
        XCTAssertTrue(state.unresolved.contains { $0.id == other })
        XCTAssertFalse(state.canGenerate)
        XCTAssertFalse(state.canRetryOriginal)
        XCTAssertEqual(service.submissions.count, 2)
    }
    func testDefiniteRejectionAllowsFreshAttemptWithoutPretendingItWasSaved() async {
        let service = TripFake(); service.generateResult = .failure(TripServiceError(code: "insufficient_diamonds"))
        let state = TripPlannerState(service: service)
        await state.refresh(); await state.generate(tripDraft)
        XCTAssertTrue(state.unresolved.isEmpty)
        XCTAssertTrue(state.needsDiamonds)
        XCTAssertNil(state.lastRequest)
        XCTAssertNotNil(state.message)
    }
    // A timed-out edit can have committed. Replay must keep the original op/revision/doc,
    // and the returned latest server version must win over our older copy.
    func testUncertainEditReplaysOriginalOperationAndShowsLatestServerVersion() async {
        let service = TripFake(); let state = TripDetailState(service: service, tripID: service.value.id)
        await state.load()
        var changed = tripDocument; changed.packing[0].packed = true
        await state.save(changed)
        XCTAssertNotNil(state.pendingEdit)
        var newest = changed; newest.title = "Edited on another device"
        service.updateResult = .success(tripValue(id: service.value.id, revision: 3, document: newest))
        await state.retrySave()
        XCTAssertEqual(service.edits.count, 2)
        XCTAssertEqual(service.edits.first, service.edits.last)
        XCTAssertNil(state.pendingEdit)
        XCTAssertEqual(state.trip?.revision, 3)
        XCTAssertEqual(state.trip?.document.title, "Edited on another device")
    }
    func testLogoutClearsTripRecoveryAndSavedDetails() async {
        let service = TripFake(); let state = TripPlannerState(service: service)
        await state.refresh(); await state.generate(tripDraft); state.end()
        XCTAssertTrue(state.ended); XCTAssertNil(state.snapshot); XCTAssertTrue(state.unresolved.isEmpty)
        await state.refresh(); await state.retryOriginal()
        XCTAssertNil(state.snapshot); XCTAssertEqual(service.submissions.count, 1)
        let detail = TripDetailState(service: service, tripID: service.value.id)
        await detail.load(); detail.end(); await detail.load()
        XCTAssertTrue(detail.ended); XCTAssertNil(detail.trip)
    }
}

private let tripDraft = TripDraft(destination: "Paris", days: 1, budgetUSD: 200, style: .culture, preferences: "Museums")
private var tripDocument: TripDocument { .init(title: "A day in Paris", budgetSummary: "Estimated budget: USD 200.", days: [.init(day: 1, morning: "Visit the museum", afternoon: "Walk beside the river", evening: "Dinner in the city", transport: "Walk and take the metro")], packing: [.init(id: "item-1", text: "Comfortable walking shoes", packed: false)]) }
private func tripWallet(_ available: Int) -> CommunityWallet { .init(available: available, reserved: 0, claimedToday: false, nextDay: 1, nextReward: 10, reward: nil) }
private func tripRequest(_ id: UUID, _ status: TripRequest.Status, tripID: UUID? = nil) -> TripRequest { .init(requestID: id, status: status, errorCode: nil, tripID: tripID, draft: tripDraft, createdAt: "2026-12-04T10:00:00Z", deleted: false) }
private func tripBoot(pending: TripRequest? = nil) -> TripBootstrap { .init(wallet: tripWallet(100), price: 20, provider: "SiliconFlow", providerReady: true, consentVersion: "siliconflow-v1", consentAccepted: true, pendingRequest: pending) }
private func tripValue(id: UUID, revision: Int = 1, document: TripDocument = tripDocument) -> TripValue { .init(id: id, destination: "Paris", dayCount: 1, document: document, revision: revision, createdAt: "2026-12-04T10:00:00Z", updatedAt: "2026-12-04T10:00:00Z") }

@MainActor private final class TripFake: TripServing {
    var onTripRead: (() -> Void)?
    var boot = tripBoot()
    let value = tripValue(id: UUID())
    var submissions: [TripSubmission] = []
    var edits: [TripEdit] = []
    var statuses: [UUID: Result<TripResult, Error>] = [:]
    var generateResult: Result<TripResult, Error> = .failure(URLError(.timedOut))
    var updateResult: Result<TripValue, Error> = .failure(URLError(.timedOut))
    func bootstrap() async throws -> TripBootstrap { boot }
    func consent(accept: Bool, version: String) async throws -> AIConsent { .init(consentAccepted: accept, consentVersion: version) }
    func generate(_ value: TripSubmission) async throws -> TripResult { submissions.append(value); return try generateResult.get() }
    func status(requestID: UUID) async throws -> TripResult { try (statuses[requestID] ?? .failure(TripServiceError(code: "not_found"))).get() }
    func trips(cursor: AICursor?) async throws -> AIPage<TripSummary> { .init(items: [], nextCursor: nil) }
    func trip(id: UUID) async throws -> TripValue { onTripRead?(); return value }
    func update(_ edit: TripEdit) async throws -> TripValue { edits.append(edit); return try updateResult.get() }
    func delete(id: UUID) async throws {}
}
