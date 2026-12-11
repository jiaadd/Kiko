import XCTest
import StoreKit
import UIKit
@testable import Kiko

@MainActor
final class WalletTransactionTests: XCTestCase {
    // These source regressions are intentionally not executed in this task.
    private func idleTransition(_ engine: WalletPaymentEngine) -> XCTestExpectation {
        let expected = expectation(description: "verification worker returned to idle")
        var observer: NSObjectProtocol?
        observer = NotificationCenter.default.addObserver(forName: WalletPaymentEngine.changed, object: engine, queue: nil) { note in
            guard note.userInfo?["verification_in_flight"] as? Bool == false else { return }
            if let observer { NotificationCenter.default.removeObserver(observer) }
            expected.fulfill()
        }
        addTeardownBlock { if let observer { NotificationCenter.default.removeObserver(observer) } }
        return expected
    }
    // SOURCE ONLY, no provider/queue execution in Module7.
    func testAccountDeletedProofFinishesWithoutWalletConfirmedNotification() async {
        let api = WalletAPIFake(), queue = WalletQueueFake()
        let started = expectation(description: "verified instance submitted"), finished = expectation(description: "verified instance finished")
        api.onVerify = { _ in started.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        let engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: api)
        let id = UUID(); engine.track(.init(orderID: id, appAccountToken: id, productID: "sku", diamonds: 100, catalogVersion: "v"))
        var confirmed = 0
        let observer = NotificationCenter.default.addObserver(forName: WalletPaymentEngine.confirmed, object: engine, queue: .main) { _ in confirmed += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        queue.deliver(.init(key: "exact", transactionID: "77", orderID: id.uuidString, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        queue.deliver(.init(key: "unverified", transactionID: "77", orderID: nil, state: .purchased))
        let next = expectation(description: "next verification installed")
        api.onVerify = { _ in next.fulfill() }
        api.resolve(.init(transactionID: "77", finishTransaction: true, outcome: "account_deleted", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        XCTAssertEqual(queue.finished, ["exact"]); XCTAssertEqual(confirmed, 0)
        XCTAssertFalse(engine.status.contains("Wallet updated")); XCTAssertFalse(engine.checkoutLocked)
        // A later instance must itself reach verification for account_deleted.
        await fulfillment(of: [next], timeout: 1)
        queue.onFinish = nil
        XCTAssertEqual(api.verifications, ["77", "77"])
        api.resolve(.init(transactionID: "77", finishTransaction: true, outcome: "account_deleted", wallet: nil))
    }
    func testSignedOutQueueWaitsForLiveAttach() async {
        let api = WalletAPIFake(), queue = WalletQueueFake(), started = expectation(description: "later live verification"), finished = expectation(description: "later verified finish")
        let engine = WalletPaymentEngine(queue: queue)
        queue.deliver(.init(key: "pending", transactionID: "42", orderID: nil, state: .purchased))
        engine.retryPending(); XCTAssertTrue(api.verifications.isEmpty); XCTAssertTrue(queue.finished.isEmpty)
        api.onVerify = { _ in started.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        engine.attach(userID: UUID(), service: api); await fulfillment(of: [started], timeout: 1)
        api.resolve(.init(transactionID: "42", finishTransaction: true, outcome: "account_deleted", wallet: nil))
        await fulfillment(of: [finished], timeout: 1); XCTAssertEqual(queue.finished, ["pending"])
    }
    func testDuplicateNotificationsHaveOneVerificationAndFinishOnlyOnServerContract() async {
        let api = WalletAPIFake(), queue = WalletQueueFake(), started = expectation(description: "verify started"), finished = expectation(description: "queue finished")
        api.onVerify = { _ in started.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        let engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: api)
        queue.deliver(.init(key: "a", transactionID: "123", orderID: nil, state: .purchased))
        queue.deliver(.init(key: "a", transactionID: "123", orderID: nil, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        XCTAssertEqual(api.verifications, ["123"])
        XCTAssertTrue(queue.finished.isEmpty)
        api.resolve(.init(transactionID: "123", finishTransaction: true, outcome: "credited_elsewhere", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        XCTAssertEqual(queue.finished, ["a"])
    }
    func testAlreadyVerifiedAppleIDFinishesDuplicateInstanceWithoutAnotherVerification() async {
        let api = WalletAPIFake(), queue = WalletQueueFake(), started = expectation(description: "verification installed"), finished = expectation(description: "first authorized finish")
        api.onVerify = { _ in started.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        let engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: api)
        queue.deliver(.init(key: "instance-1", transactionID: "123", orderID: nil, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        api.resolve(.init(transactionID: "123", finishTransaction: true, outcome: "credited_elsewhere", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        queue.onFinish = nil
        queue.deliver(.init(key: "instance-2", transactionID: "123", orderID: nil, state: .purchased))
        queue.deliver(.init(key: "instance-2", transactionID: "123", orderID: nil, state: .purchased))
        XCTAssertEqual(queue.finished, ["instance-1", "instance-2"])
        XCTAssertEqual(api.verifications, ["123"])
    }
    func testLogoutAndLateOldUserResponseCannotFinishOrPublishOldWallet() async {
        let api = WalletAPIFake(), queue = WalletQueueFake(), started = expectation(description: "old verify started")
        api.onVerify = { _ in started.fulfill() }
        let subject = WalletPaymentEngine(queue: queue)
        subject.attach(userID: UUID(), service: api)
        queue.deliver(.init(key: "old", transactionID: "12", orderID: nil, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        let idle = idleTransition(subject)
        subject.attach(userID: nil, service: nil)
        api.resolve(.init(transactionID: "12", finishTransaction: true, outcome: "credited", wallet: nil))
        await fulfillment(of: [idle], timeout: 1)
        XCTAssertTrue(queue.finished.isEmpty)
        XCTAssertEqual(subject.status, "")
        XCTAssertEqual(subject.pendingCount, 1)
    }
    func testNewIdentityWaitsForCanceledRequestBeforeReverification() async {
        let oldAPI = WalletAPIFake(), newAPI = WalletAPIFake(), queue = WalletQueueFake()
        let oldStarted = expectation(description: "old verify installed"), newStarted = expectation(description: "new verify installed"), finished = expectation(description: "new verified finish")
        oldAPI.onVerify = { _ in oldStarted.fulfill() }; newAPI.onVerify = { _ in newStarted.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        let engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: oldAPI)
        queue.deliver(.init(key: "t", transactionID: "555", orderID: nil, state: .purchased))
        await fulfillment(of: [oldStarted], timeout: 1)
        engine.attach(userID: UUID(), service: newAPI)
        queue.deliver(.init(key: "t", transactionID: "555", orderID: nil, state: .purchased))
        XCTAssertTrue(newAPI.verifications.isEmpty)
        oldAPI.resolve(.init(transactionID: "555", finishTransaction: true, outcome: "credited", wallet: nil))
        await fulfillment(of: [newStarted], timeout: 1)
        XCTAssertEqual(newAPI.verifications, ["555"])
        XCTAssertTrue(queue.finished.isEmpty)
        XCTAssertEqual(engine.status, "")
        newAPI.resolve(.init(transactionID: "555", finishTransaction: true, outcome: "credited_elsewhere", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        XCTAssertEqual(queue.finished, ["t"])
    }
    func testUnknownDeferredDoesNotExposeStatusOrBlockCheckout() {
        let queue = WalletQueueFake()
        let subject = WalletPaymentEngine(queue: queue)
        subject.attach(userID: UUID(), service: WalletAPIFake())
        queue.deliver(.init(key: "unknown", transactionID: nil, orderID: UUID().uuidString, state: .deferred))
        XCTAssertEqual(subject.status, "")
        XCTAssertFalse(subject.checkoutLocked)
        XCTAssertTrue(queue.finished.isEmpty)
    }
    func testDeferredCheckoutEndsItsCoverAndLateOldCallbacksCannotReleaseANewPreparation() async throws {
        let api = WalletAPIFake(), queue = WalletQueueFake(), engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: api)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.rootViewController = UIViewController(); window.makeKeyAndVisible()
        defer { engine.abandonCheckout(); window.isHidden = true }
        let firstPreparation = UUID(), firstOrder = UUID()
        XCTAssertTrue(engine.nBXBnSMGbLm9w(firstPreparation, RSzbLQmWqtO4I: window))
        engine.track(.init(orderID: firstOrder, appAccountToken: firstOrder, productID: "sku", diamonds: 100, catalogVersion: "v"))
        XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(firstPreparation))
        queue.deliver(.init(key: "first-deferred", transactionID: nil, orderID: firstOrder.uuidString, state: .deferred))
        XCTAssertFalse(engine.checkoutLocked)
        XCTAssertTrue(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.isEmpty)

        let oldPaidOrder = UUID()
        engine.track(.init(orderID: oldPaidOrder, appAccountToken: oldPaidOrder, productID: "sku", diamonds: 100, catalogVersion: "v"))
        engine.abandonCheckout()
        let newPreparation = UUID()
        XCTAssertTrue(engine.nBXBnSMGbLm9w(newPreparation, RSzbLQmWqtO4I: window))
        let cover = try XCTUnwrap(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" })
        let previousStatus = engine.status
        queue.deliver(.init(key: "late-cancel", transactionID: nil, orderID: firstOrder.uuidString, state: .canceled))
        queue.deliver(.init(key: "late-deferred", transactionID: nil, orderID: firstOrder.uuidString, state: .deferred))
        XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(newPreparation)); XCTAssertTrue(engine.checkoutLocked)
        XCTAssertEqual(engine.status, previousStatus)

        let started = expectation(description: "old purchase verification started"), finished = expectation(description: "old purchase independently finished")
        api.onVerify = { _ in started.fulfill() }; queue.onFinish = { if $0 == "old-paid" { finished.fulfill() } }
        queue.deliver(.init(key: "old-paid", transactionID: "701", orderID: oldPaidOrder.uuidString, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        api.resolve(.init(transactionID: "701", finishTransaction: true, outcome: "credited", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        for _ in 0..<8 { await Task.yield() }
        XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(newPreparation)); XCTAssertTrue(engine.checkoutLocked)
        XCTAssertEqual(engine.status, previousStatus)
        XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
        XCTAssertEqual(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.count, 1)
        let unboundStarted = expectation(description: "unbound old payment verification started"), unboundFinished = expectation(description: "unbound old payment finished independently")
        api.onVerify = { _ in unboundStarted.fulfill() }; queue.onFinish = { if $0 == "unbound-old" { unboundFinished.fulfill() } }
        queue.deliver(.init(key: "unbound-old", transactionID: "702", orderID: nil, state: .purchased))
        await fulfillment(of: [unboundStarted], timeout: 1)
        api.resolve(.init(transactionID: "702", finishTransaction: true, outcome: "credited_elsewhere", wallet: nil))
        await fulfillment(of: [unboundFinished], timeout: 1)
        for _ in 0..<8 { await Task.yield() }
        XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(newPreparation)); XCTAssertTrue(engine.checkoutLocked)
        XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
    }
    func testNativeVerificationFailureEndsOnlyItsForegroundAndRetrySettlesTheOriginalTransaction() async throws {
        for transportFailure in [false, true] {
            let api = WalletAPIFake(), queue = WalletQueueFake(), engine = WalletPaymentEngine(queue: queue)
            engine.attach(userID: UUID(), service: api)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let root = UIViewController(), window = UIWindow(windowScene: scene)
            window.rootViewController = root; window.makeKeyAndVisible()
            defer { engine.abandonCheckout(); engine.attach(userID: nil, service: nil); window.isHidden = true }
            let preparation = UUID(), order = UUID()
            XCTAssertTrue(engine.nBXBnSMGbLm9w(preparation, RSzbLQmWqtO4I: window))
            engine.track(.init(orderID: order, appAccountToken: order, productID: "sku", diamonds: 100, catalogVersion: "v"))
            let started = expectation(description: "foreground verification installed")
            api.onVerify = { _ in started.fulfill() }
            queue.deliver(.init(key: "original-paid", transactionID: "880", orderID: order.uuidString, state: .purchased))
            await fulfillment(of: [started], timeout: 1)
            let failed = idleTransition(engine)
            if transportFailure { api.reject(URLError(.notConnectedToInternet)) }
            else { api.resolve(.init(transactionID: "880", finishTransaction: false, outcome: "credited", wallet: nil)) }
            await fulfillment(of: [failed], timeout: 1)
            XCTAssertFalse(engine.checkoutLocked)
            XCTAssertTrue(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.isEmpty)
            XCTAssertFalse(root.view.accessibilityElementsHidden, "The existing Refresh / retry control must be reachable again")
            XCTAssertEqual(engine.pendingCount, 1); XCTAssertTrue(queue.finished.isEmpty)

            let retryStarted = expectation(description: "manual retry verifies the original Apple transaction")
            api.onVerify = { _ in retryStarted.fulfill() }; engine.retryPending()
            await fulfillment(of: [retryStarted], timeout: 1)
            XCTAssertEqual(api.verifications, ["880", "880"])
            let nextPreparation = UUID()
            XCTAssertTrue(engine.nBXBnSMGbLm9w(nextPreparation, RSzbLQmWqtO4I: window))
            let cover = try XCTUnwrap(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" })
            let previousStatus = engine.status, oldFailed = idleTransition(engine)
            api.reject(URLError(.badServerResponse))
            await fulfillment(of: [oldFailed], timeout: 1)
            XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(nextPreparation))
            XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
            XCTAssertEqual(engine.status, previousStatus)
            XCTAssertEqual(engine.pendingCount, 1); XCTAssertTrue(queue.finished.isEmpty)

            let finalStarted = expectation(description: "original transaction verification resumes"), finished = expectation(description: "authorized original transaction finishes once")
            api.onVerify = { _ in finalStarted.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
            engine.retryPending(); await fulfillment(of: [finalStarted], timeout: 1)
            api.resolve(.init(transactionID: "880", finishTransaction: true, outcome: "credited", wallet: nil))
            await fulfillment(of: [finished], timeout: 1)
            XCTAssertEqual(api.verifications, ["880", "880", "880"])
            XCTAssertEqual(queue.finished, ["original-paid"]); XCTAssertEqual(engine.pendingCount, 0)
            XCTAssertTrue(engine.WPJYTpbYbl4qnrFsR8lc(nextPreparation))
            XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
        }
    }
    func testUnverifiedResponseStaysUnfinishedAndManualRetryCanConfirm() async {
        let api = WalletAPIFake(), queue = WalletQueueFake(), started = expectation(description: "initial verify installed")
        api.onVerify = { _ in started.fulfill() }
        let engine = WalletPaymentEngine(queue: queue)
        engine.attach(userID: UUID(), service: api)
        queue.deliver(.init(key: "retry", transactionID: "9", orderID: nil, state: .purchased))
        await fulfillment(of: [started], timeout: 1)
        let idle = idleTransition(engine)
        api.resolve(.init(transactionID: "9", finishTransaction: false, outcome: "credited", wallet: nil))
        await fulfillment(of: [idle], timeout: 1)
        XCTAssertTrue(queue.finished.isEmpty)
        XCTAssertEqual(engine.status, "")
        let retryStarted = expectation(description: "manual retry installed"), finished = expectation(description: "retry finished")
        api.onVerify = { _ in retryStarted.fulfill() }; queue.onFinish = { _ in finished.fulfill() }
        engine.retryPending()
        await fulfillment(of: [retryStarted], timeout: 1)
        XCTAssertEqual(api.verifications, ["9", "9"])
        api.resolve(.init(transactionID: "9", finishTransaction: true, outcome: "credited_elsewhere", wallet: nil))
        await fulfillment(of: [finished], timeout: 1)
        XCTAssertEqual(queue.finished, ["retry"])
    }
    func testCancellationFinishesWithoutVerificationOrCredit() {
        let api = WalletAPIFake(), queue = WalletQueueFake()
        let subject = WalletPaymentEngine(queue: queue)
        subject.attach(userID: UUID(), service: api)
        queue.deliver(.init(key: "canceled", transactionID: nil, orderID: nil, state: .canceled))
        XCTAssertEqual(queue.finished, ["canceled"])
        XCTAssertTrue(api.verifications.isEmpty)
    }
    func testLostOrderReplyReusesRequestAcrossScreensUntilAuthoritativeReply() {
        let engine = WalletPaymentEngine(queue: WalletQueueFake())
        engine.attach(userID: UUID(), service: WalletAPIFake())
        let id = engine.requestID(for: "product")
        XCTAssertEqual(engine.requestID(for: "product"), id)
        engine.receivedOrder(for: "product", requestID: UUID())
        XCTAssertEqual(engine.requestID(for: "product"), id)
        engine.receivedOrder(for: "product", requestID: id)
        XCTAssertNotEqual(engine.requestID(for: "product"), id)
        let beforeLogout = engine.requestID(for: "product")
        engine.attach(userID: nil, service: nil)
        engine.attach(userID: UUID(), service: WalletAPIFake())
        XCTAssertNotEqual(engine.requestID(for: "product"), beforeLogout)
    }
    func testFinishRejectsMismatchedIDFalseFlagAndUnknownOutcome() {
        XCTAssertFalse(WalletConfirmation(transactionID: "2", finishTransaction: true, outcome: "credited", wallet: nil).permitsFinish("1"))
        XCTAssertFalse(WalletConfirmation(transactionID: "1", finishTransaction: false, outcome: "credited", wallet: nil).permitsFinish("1"))
        XCTAssertFalse(WalletConfirmation(transactionID: "1", finishTransaction: true, outcome: "unknown", wallet: nil).permitsFinish("1"))
    }
    func testOpaqueHistoryCursorPreservesMicrosecondsAndRejectsCycles() throws {
        let cursor = WalletCursor(timestamp: "2026-12-03T00:00:00.123456+00:00", eventKey: "purchase:123")
        let decoded = try JSONDecoder().decode(WalletCursor.self, from: JSONEncoder().encode(cursor))
        XCTAssertEqual(decoded, cursor)
        var chain = WalletCursorChain()
        XCTAssertTrue(chain.accept(cursor))
        XCTAssertTrue(chain.accept(.init(timestamp: "earlier", eventKey: "b")))
        XCTAssertFalse(chain.accept(cursor))
    }
}

@MainActor
private final class WalletQueueFake: WalletPaymentQueue {
    var onEvent: ((WalletTransactionEvent) -> Void)?
    var finished: [String] = []
    var onFinish: ((String) -> Void)?
    func deliver(_ event: WalletTransactionEvent) { onEvent?(event) }
    func reconcile() {}
    func finish(_ key: String) { finished.append(key); onFinish?(key) }
}
@MainActor
private final class WalletAPIFake: WalletServing {
    var verifications: [String] = []
    var onVerify: ((String) -> Void)?
    var continuation: CheckedContinuation<WalletConfirmation, Error>?
    func verify(_ id: String) async throws -> WalletConfirmation {
        verifications.append(id)
        return try await withCheckedThrowingContinuation { continuation = $0; onVerify?(id) }
    }
    func resolve(_ response: WalletConfirmation) { continuation?.resume(returning: response); continuation = nil }
    func reject(_ error: Error) { continuation?.resume(throwing: error); continuation = nil }
    func snapshot() async throws -> WalletSnapshot { throw AccountError.invalidResponse }
    func begin(requestID: UUID, productID: String) async throws -> WalletOrder { throw AccountError.invalidResponse }
    func history(cursor: WalletCursor?) async throws -> WalletHistoryPage { throw AccountError.invalidResponse }
}

final class WalletOrderTests: XCTestCase {
    func testOrderSnapshotRequiresTokenProductAmountAndCatalogMatch() {
        let id = UUID(), product = WalletProduct(productID: "pbpzlrnnkragkmfg", diamonds: 100)
        XCTAssertTrue(WalletOrder(orderID: id, appAccountToken: id, productID: product.productID, diamonds: 100, catalogVersion: "v1").matches(product, catalog: "v1"))
        XCTAssertFalse(WalletOrder(orderID: id, appAccountToken: UUID(), productID: product.productID, diamonds: 100, catalogVersion: "v1").matches(product, catalog: "v1"))
        XCTAssertFalse(WalletOrder(orderID: id, appAccountToken: id, productID: product.productID, diamonds: 220, catalogVersion: "v2").matches(product, catalog: "v1"))
    }
}

@MainActor
final class WalletLifetimeAndStatusTests: XCTestCase {
    func testDistinctIDlessTransactionsWithReusedLookupEachFinishAndUnlock() {
        var tokens = WalletObjectTokens<String>()
        let first = NSObject(), second = NSObject()
        let firstKey = tokens.token(for: first, lookup: "reused-address").uuidString
        let queue = WalletQueueFake()
        let subject = WalletPaymentEngine(queue: queue)
        subject.attach(userID: UUID(), service: WalletAPIFake())
        func order() -> WalletOrder { let id = UUID(); return .init(orderID: id, appAccountToken: id, productID: "sku", diamonds: 100, catalogVersion: "v") }
        let firstOrder = order(); subject.track(firstOrder)
        let firstEvent = WalletTransactionEvent(key: firstKey, transactionID: nil, orderID: firstOrder.orderID.uuidString, state: .canceled)
        queue.deliver(firstEvent); queue.deliver(firstEvent)
        XCTAssertEqual(queue.finished, [firstKey]); XCTAssertFalse(subject.checkoutLocked)
        let secondKey = tokens.token(for: second, lookup: "reused-address").uuidString
        XCTAssertNotEqual(firstKey, secondKey)
        let secondOrder = order(); subject.track(secondOrder)
        let secondEvent = WalletTransactionEvent(key: secondKey, transactionID: nil, orderID: secondOrder.orderID.uuidString, state: .failed)
        queue.deliver(secondEvent); queue.deliver(secondEvent)
        XCTAssertEqual(queue.finished, [firstKey, secondKey]); XCTAssertFalse(subject.checkoutLocked)
        XCTAssertEqual(tokens.token(for: second, lookup: "reused-address").uuidString, secondKey)
    }
    func testSameLiveInstanceKeepsItsTokenAcrossTransactionStateChanges() {
        var tokens = WalletObjectTokens<String>(); let transaction = NSObject()
        let purchasing = tokens.token(for: transaction, lookup: "address")
        let deferred = tokens.token(for: transaction, lookup: "address")
        let purchased = tokens.token(for: transaction, lookup: "address")
        XCTAssertEqual(purchasing, deferred); XCTAssertEqual(deferred, purchased)
        tokens.markFinished(transaction, lookup: "address")
        XCTAssertTrue(tokens.isFinished(transaction, lookup: "address"))
        XCTAssertEqual(tokens.token(for: transaction, lookup: "address"), purchased)
        let replacement = NSObject()
        XCTAssertNotEqual(tokens.token(for: replacement, lookup: "address"), purchased)
        XCTAssertFalse(tokens.isFinished(replacement, lookup: "address"))
    }
    func testCompletedRequestTimeoutCannotRemoveNewRequestAtReusedLookup() {
        var requests = WalletGenerationRegistry<String, String>()
        let first = requests.insert("first", at: "reused-address")
        XCTAssertEqual(requests.take(at: "reused-address", generation: first), "first")
        let second = requests.insert("second", at: "reused-address")
        XCTAssertNil(requests.take(at: "reused-address", generation: first))
        XCTAssertEqual(requests.take(at: "reused-address", generation: second), "second")
        XCTAssertNil(requests.take(at: "reused-address", generation: second))
    }
    func testCurrentPageAndPreflightErrorsSurviveOldEngineStatusUntilNewTransition() {
        var presentation = WalletStatusPresentation()
        XCTAssertEqual(presentation.render(engineStatus: "Purchase canceled.", revision: 1), "Purchase canceled.")
        presentation.showPageMessage("Couldn't refresh wallet. Pull down to retry.", engineRevision: 1)
        XCTAssertEqual(presentation.render(engineStatus: "Purchase canceled.", revision: 1), "Couldn't refresh wallet. Pull down to retry.")
        presentation.showPageMessage("Couldn't start purchase. Tap Continue to retry safely.", engineRevision: 1)
        XCTAssertEqual(presentation.render(engineStatus: "Purchase canceled.", revision: 1), "Couldn't start purchase. Tap Continue to retry safely.")
        XCTAssertEqual(presentation.render(engineStatus: "Awaiting purchase approval.", revision: 2), "Awaiting purchase approval.")
        presentation.showPageMessage(nil, engineRevision: 2)
        XCTAssertNil(presentation.render(engineStatus: "Awaiting purchase approval.", revision: 2))
        XCTAssertEqual(presentation.render(engineStatus: "Purchase confirmed. Wallet updated.", revision: 3), "Purchase confirmed. Wallet updated.")
        presentation.showPageMessage("Couldn't refresh wallet. Pull down to retry.", engineRevision: 3)
        XCTAssertEqual(presentation.render(engineStatus: "Purchase confirmed. Wallet updated.", revision: 3), "Couldn't refresh wallet. Pull down to retry.")
        presentation.clearPageMessage()
        XCTAssertEqual(presentation.render(engineStatus: "Awaiting purchase approval.", revision: 4), "Awaiting purchase approval.")
    }
}

@MainActor
final class WalletPackageSelectionTests: XCTestCase {
    // External App Store and commerce calls are replaced; screen rendering and checkout run normally.
    func testSelectedVerifiedPackageRequestsItsServerOrder() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "actual screen finishes product loading")
        api.onSnapshot = { }
        store.onLoad = { loaded.fulfill() }
        screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1)
        await Task.yield()
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        XCTAssertTrue(continueButton.isEnabled)
        let ordered = expectation(description: "Continue requests order for verified selection")
        api.onBegin = { ordered.fulfill() }
        continueButton.sendActions(for: .touchUpInside)
        await fulfillment(of: [ordered], timeout: 1)
        await Task.yield()
        XCTAssertEqual(api.requestedProducts, ["valid"])
        XCTAssertEqual(store.purchasedProducts, ["valid"])
        screen.endCommunitySession()
    }
    func testCatalogPricesRemainSelectableWhenAppleLookupReturnsEmpty() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "empty real StoreKit response applied")
        store.onLoad = { loaded.fulfill() }
        screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1)
        await Task.yield()
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        XCTAssertTrue(continueButton.isEnabled)
        let prices = descendants(screen.view).compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(prices.contains("US$0.99")); XCTAssertTrue(prices.contains("US$1.99"))
        let selected = try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 100 Coins" })
        XCTAssertTrue(selected.isEnabled); XCTAssertTrue(selected.isSelected)
        store.onLoad = nil
        continueButton.sendActions(for: .touchUpInside)
        for _ in 0..<8 { await Task.yield() }
        XCTAssertEqual(store.requestedLookups.last, Set(["missing"]))
        XCTAssertTrue(api.requestedProducts.isEmpty)
        XCTAssertTrue(store.purchasedProducts.isEmpty)
        screen.endCommunitySession()
    }
    func testContinueReloadsOnlySelectedAppleProductBeforeServerOrder() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "initial catalog lookup returned empty")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield(); store.onLoad = nil
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        store.loaded = [WalletSelectionProduct(id: "valid", price: "2.09")]
        let ordered = expectation(description: "selected product resolved before order")
        api.onBegin = { ordered.fulfill() }
        try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" }).sendActions(for: .touchUpInside)
        await fulfillment(of: [ordered], timeout: 1); await Task.yield()
        XCTAssertEqual(store.requestedLookups.last, Set(["valid"]))
        XCTAssertEqual(api.requestedProducts, ["valid"]); XCTAssertEqual(store.purchasedProducts, ["valid"])
        XCTAssertTrue(descendants(screen.view).compactMap { ($0 as? UILabel)?.text }.contains { $0.contains("2.09") }, "Actual Apple price supersedes reference USD")
        screen.endCommunitySession()
    }
    func testWalletPreparationUsesOneCoverAcrossProductAndOrderWaitsAndExitCancelsOnlyItsAttempt() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore(), engine = WalletPaymentEngine(queue: WalletQueueFake())
        let screen = WalletViewController(service: api, payments: engine, storeKit: store)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.rootViewController = screen; window.makeKeyAndVisible(); screen.loadViewIfNeeded()
        defer { screen.endCommunitySession(); window.isHidden = true }
        let loaded = expectation(description: "initial empty product lookup completed")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); for _ in 0..<8 { await Task.yield() }; store.onLoad = nil
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let resolving = expectation(description: "selected product lookup waits")
        store.delayProducts = true; store.onLoadStarted = { resolving.fulfill() }
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        continueButton.sendActions(for: .touchUpInside)
        let cover = try XCTUnwrap(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" })
        XCTAssertTrue(engine.checkoutLocked); XCTAssertTrue(cover.isUserInteractionEnabled)
        XCTAssertTrue(screen.view.accessibilityElementsHidden)
        await fulfillment(of: [resolving], timeout: 1)
        XCTAssertTrue(api.requestedProducts.isEmpty); XCTAssertTrue(store.purchasedProducts.isEmpty)

        let ordered = expectation(description: "server order waits under the same cover")
        api.delayOrder = true; api.onBegin = { ordered.fulfill() }
        store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]; store.resumeProducts()
        await fulfillment(of: [ordered], timeout: 1)
        XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
        XCTAssertEqual(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.count, 1)
        screen.endCommunitySession()
        XCTAssertFalse(engine.checkoutLocked)
        XCTAssertTrue(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.isEmpty)
        api.resumeOrder(); for _ in 0..<8 { await Task.yield() }
        XCTAssertTrue(store.purchasedProducts.isEmpty)
    }
    func testWalletProductPreparationFailureReleasesCoverAndAllowsFreshContinue() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore(), engine = WalletPaymentEngine(queue: WalletQueueFake())
        let screen = WalletViewController(service: api, payments: engine, storeKit: store)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.rootViewController = screen; window.makeKeyAndVisible(); screen.loadViewIfNeeded()
        defer { screen.endCommunitySession(); window.isHidden = true }
        let loaded = expectation(description: "initial empty lookup completed")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); for _ in 0..<8 { await Task.yield() }; store.onLoad = nil
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        continueButton.sendActions(for: .touchUpInside)
        XCTAssertTrue(engine.checkoutLocked)
        for _ in 0..<24 { await Task.yield() }
        XCTAssertFalse(engine.checkoutLocked); XCTAssertTrue(api.requestedProducts.isEmpty)
        XCTAssertTrue(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.isEmpty)
        XCTAssertFalse(screen.view.accessibilityElementsHidden)
        store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        continueButton.sendActions(for: .touchUpInside)
        for _ in 0..<24 { await Task.yield() }
        XCTAssertEqual(api.requestedProducts, ["valid"]); XCTAssertEqual(store.purchasedProducts, ["valid"])
        XCTAssertTrue(engine.checkoutLocked)
        XCTAssertEqual(window.subviews.filter { $0.accessibilityIdentifier == "entry.payment.cover" }.count, 1)
    }
    func testLateExitedWalletDeferCannotReleaseANewCoverWhenServerRequestIDIsReused() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore(), engine = WalletPaymentEngine(queue: WalletQueueFake())
        api.delayOrder = true; store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        let first = WalletViewController(service: api, payments: engine, storeKit: store)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.rootViewController = first; window.makeKeyAndVisible(); first.loadViewIfNeeded()
        let nextAPI = WalletSelectionAPI(), nextStore = WalletSelectionStore()
        nextAPI.delayOrder = true; nextStore.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        let next = WalletViewController(service: nextAPI, payments: engine, storeKit: nextStore)
        defer { first.endCommunitySession(); next.endCommunitySession(); api.resumeOrder(); nextAPI.resumeOrder(); window.isHidden = true }
        let loaded = expectation(description: "first screen product loaded")
        store.onLoad = { loaded.fulfill() }; first.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); for _ in 0..<8 { await Task.yield() }
        try XCTUnwrap(buttons(first).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let waiting = expectation(description: "first screen awaits order")
        api.onBegin = { waiting.fulfill() }
        try XCTUnwrap(buttons(first).first { $0.accessibilityIdentifier == "wallet.continue" }).sendActions(for: .touchUpInside)
        await fulfillment(of: [waiting], timeout: 1)
        let request = engine.requestID(for: "valid")
        first.endCommunitySession(); XCTAssertFalse(engine.checkoutLocked)

        window.rootViewController = next; next.loadViewIfNeeded()
        let nextLoaded = expectation(description: "next screen product loaded")
        nextStore.onLoad = { nextLoaded.fulfill() }; next.refreshCommunityScreen()
        await fulfillment(of: [nextLoaded], timeout: 1); for _ in 0..<8 { await Task.yield() }
        try XCTUnwrap(buttons(next).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let nextWaiting = expectation(description: "next screen awaits same idempotent server request")
        nextAPI.onBegin = { nextWaiting.fulfill() }
        try XCTUnwrap(buttons(next).first { $0.accessibilityIdentifier == "wallet.continue" }).sendActions(for: .touchUpInside)
        await fulfillment(of: [nextWaiting], timeout: 1)
        XCTAssertEqual(engine.requestID(for: "valid"), request)
        let cover = try XCTUnwrap(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" })
        api.resumeOrder(); for _ in 0..<24 { await Task.yield() }
        XCTAssertTrue(engine.checkoutLocked)
        XCTAssertTrue(window.subviews.first { $0.accessibilityIdentifier == "entry.payment.cover" } === cover)
        XCTAssertTrue(store.purchasedProducts.isEmpty); XCTAssertTrue(nextStore.purchasedProducts.isEmpty)
    }
    func testEndingWalletDuringSelectedProductReloadPreventsOrderAndPayment() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "initial catalog lookup returned empty")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield(); store.onLoad = nil
        let resolving = expectation(description: "selected product is awaiting App Store")
        store.delayProducts = true; store.onLoadStarted = { resolving.fulfill() }
        try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" }).sendActions(for: .touchUpInside)
        await fulfillment(of: [resolving], timeout: 1)
        screen.endCommunitySession(); store.loaded = [WalletSelectionProduct(id: "missing", price: "0.99")]; store.resumeProducts()
        for _ in 0..<8 { await Task.yield() }
        XCTAssertTrue(api.requestedProducts.isEmpty); XCTAssertTrue(store.purchasedProducts.isEmpty)
    }
    func testBalanceRefreshKeepsVerifiedSelectionWhileAppStorePricesReload() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "initial verified price applied")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield()
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        XCTAssertTrue(continueButton.isEnabled)
        store.onLoad = nil; store.delayProducts = true
        let reloading = expectation(description: "price refresh is suspended")
        store.onLoadStarted = { reloading.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [reloading], timeout: 1)
        XCTAssertTrue(continueButton.isEnabled, "Refreshing only the balance must not erase a verified package and selection")
        XCTAssertTrue(descendants(screen.view).compactMap { ($0 as? UILabel)?.text }.contains { $0.contains("1.99") })
        screen.endCommunitySession(); store.resumeProducts()
        await Task.yield()
        XCTAssertFalse(continueButton.isEnabled)
    }
    func testDeviceRestrictionKeepsVerifiedPriceVisibleButBlocksPayment() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        store.canMakePayments = false; store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "price returned for restricted device")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield()
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        XCTAssertFalse(continueButton.isEnabled)
        XCTAssertEqual(continueButton.title(for: .normal), "Purchases restricted")
        continueButton.sendActions(for: .touchUpInside)
        XCTAssertTrue(api.requestedProducts.isEmpty)
        XCTAssertTrue(store.purchasedProducts.isEmpty)
        XCTAssertTrue(descendants(screen.view).compactMap { ($0 as? UILabel)?.text }.contains { $0.contains("1.99") })
        screen.endCommunitySession()
    }
    func testEndingWalletWhileOrderIsAwaitedPreventsLatePayment() async throws {
        let api = WalletSelectionAPI(), store = WalletSelectionStore()
        store.loaded = [WalletSelectionProduct(id: "valid", price: "1.99")]
        api.delayOrder = true
        let screen = WalletViewController(service: api, payments: WalletPaymentEngine(queue: WalletQueueFake()), storeKit: store)
        defer { screen.endCommunitySession() }
        screen.loadViewIfNeeded()
        let loaded = expectation(description: "package loaded")
        store.onLoad = { loaded.fulfill() }; screen.refreshCommunityScreen()
        await fulfillment(of: [loaded], timeout: 1); await Task.yield()
        let ordered = expectation(description: "preflight awaiting reply")
        api.onBegin = { ordered.fulfill() }
        try XCTUnwrap(buttons(screen).first { $0.accessibilityLabel == "Select 220 Coins" }).sendActions(for: .touchUpInside)
        let continueButton = try XCTUnwrap(buttons(screen).first { $0.accessibilityIdentifier == "wallet.continue" })
        continueButton.sendActions(for: .touchUpInside)
        await fulfillment(of: [ordered], timeout: 1)
        screen.endCommunitySession(); api.resumeOrder()
        await Task.yield()
        XCTAssertTrue(store.purchasedProducts.isEmpty)
        XCTAssertFalse(continueButton.isEnabled)
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
    private func buttons(_ screen: UIViewController) -> [UIButton] { descendants(screen.view).compactMap { $0 as? UIButton } }
}

private final class WalletSelectionProduct: SKProduct {
    private let identifier: String, amount: NSDecimalNumber
    init(id: String, price: String) { identifier = id; amount = NSDecimalNumber(string: price); super.init() }
    override var productIdentifier: String { identifier }
    override var price: NSDecimalNumber { amount }
    override var priceLocale: Locale { Locale(identifier: "en_US") }
}
@MainActor
private final class WalletSelectionStore: WalletStorefront {
    var canMakePayments = true
    var loaded: [SKProduct] = []
    var onLoad: (() -> Void)?
    var onLoadStarted: (() -> Void)?
    var delayProducts = false
    private var productsContinuation: CheckedContinuation<[SKProduct], Never>?
    var purchasedProducts: [String] = []
    var requestedLookups: [Set<String>] = []
    func loadProducts(_ ids: Set<String>) async throws -> [SKProduct] {
        requestedLookups.append(ids)
        if delayProducts { return await withCheckedContinuation { productsContinuation = $0; onLoadStarted?() } }
        defer { onLoad?() }; return loaded.filter { ids.contains($0.productIdentifier) }
    }
    func resumeProducts() { productsContinuation?.resume(returning: loaded); productsContinuation = nil }
    func purchase(product: SKProduct, order: WalletOrder) throws {
        guard canMakePayments, loaded.contains(where: { $0 === product }), order.productID == product.productIdentifier else { throw AccountError.invalidResponse }
        purchasedProducts.append(product.productIdentifier)
    }
}
@MainActor
private final class WalletSelectionAPI: WalletServing {
    var onSnapshot: (() -> Void)?, onBegin: (() -> Void)?
    var requestedProducts: [String] = []
    var delayOrder = false
    private var orderContinuation: CheckedContinuation<WalletOrder, Never>?
    private var order: WalletOrder?
    func snapshot() async throws -> WalletSnapshot {
        defer { onSnapshot?() }
        return try JSONDecoder().decode(WalletSnapshot.self, from: Data("""
        {"wallet":{"available":495,"reserved":0,"claimed_today":false,"next_day":1,"next_reward":10},"catalog_version":"v1","products":[{"product_id":"missing","diamonds":100,"reference_usd":"0.99"},{"product_id":"valid","diamonds":220,"reference_usd":"1.99"}],"verification_ready":false}
        """.utf8))
    }
    func begin(requestID: UUID, productID: String) async throws -> WalletOrder {
        requestedProducts.append(productID)
        let id = UUID(); let value = WalletOrder(orderID: id, appAccountToken: id, productID: productID, diamonds: 220, catalogVersion: "v1")
        if delayOrder {
            order = value
            return await withCheckedContinuation { orderContinuation = $0; onBegin?() }
        }
        onBegin?(); return value
    }
    func resumeOrder() { if let order { orderContinuation?.resume(returning: order); orderContinuation = nil; self.order = nil } }
    func verify(_ id: String) async throws -> WalletConfirmation { throw AccountError.invalidResponse }
    func history(cursor: WalletCursor?) async throws -> WalletHistoryPage { throw AccountError.invalidResponse }
}
