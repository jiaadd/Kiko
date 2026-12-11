import XCTest
import StoreKit
import UIKit
@testable import Kiko

/// Regressions exercise the production payment runtime with controlled Apple, network and storage boundaries.
@MainActor
final class EntryPaymentTests: XCTestCase {
    func testBothAppBundlesFreezeTheirOwnNewOrderIdentity() async throws {
        for identifier in ["im.seex.sao2", "com.kiko.travelcommunity"] {
            let h = try makeHarness(bundleID: identifier)
            h.runtime.receive(orderCode: "new-bundle-order", productID: "outside.catalog")
            await pump()
            let record = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
            XCTAssertEqual(record.iWsd7SND12VNsUV, identifier)
            XCTAssertEqual(h.purchases, [record.EplP2rNCeDos1ANIgUTi])
            let ledger = try OwEpRruTF4XLg5kwO.nL2rP9kV7d(XCTUnwrap(h.disk))
            XCTAssertEqual(ledger.Vu4eAv8SGf.first?.iWsd7SND12VNsUV, identifier)
            h.runtime.detach()
        }
    }

    func testLegacyAndCurrentBundleEnvelopesRetainTheirOriginalBundleBinding() throws {
        let owner = UUID()
        var records: [fcYyHhw4RN6] = []
        for (index, identifier) in ["im.seex.sao2", "com.kiko.travelcommunity"].enumerated() {
            var record = Self.paid(owner: owner, order: "same-business-code", transaction: String(98001 + index), bundleID: identifier)
            record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record,
                wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: record.RLAiP8COWQ, 1703: record.L4oTp6eyTYFrnyQhiwkn!]]))
            XCTAssertEqual(record.AU1GArAlsA2I9V?.kzqB1LeBAMYq["bundleId"] as? String, identifier)
            XCTAssertTrue(try XCTUnwrap(record.AU1GArAlsA2I9V).ChNT5Rcc2(for: record))
            records.append(record)
        }
        let restored = try OwEpRruTF4XLg5kwO.nL2rP9kV7d(JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: records)))
        XCTAssertEqual(restored.Vu4eAv8SGf.map(\.iWsd7SND12VNsUV), ["im.seex.sao2", "com.kiko.travelcommunity"])
        XCTAssertFalse(try XCTUnwrap(restored.Vu4eAv8SGf[0].AU1GArAlsA2I9V).ChNT5Rcc2(for: restored.Vu4eAv8SGf[1]))
        XCTAssertFalse(try XCTUnwrap(restored.Vu4eAv8SGf[1].AU1GArAlsA2I9V).ChNT5Rcc2(for: restored.Vu4eAv8SGf[0]))
    }

    func testEachAppOnlyFinishesAndDeliversItsOwnFrozenOrder() async throws {
        for (identifier, other) in [("im.seex.sao2", "com.kiko.travelcommunity"), ("com.kiko.travelcommunity", "im.seex.sao2")] {
            let owner = UUID()
            var original = Self.paid(owner: owner, order: "foreign-complete", transaction: "98010", bundleID: other)
            var own = Self.paid(owner: owner, order: "own-complete", transaction: "98011", bundleID: identifier)
            original.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: original,
                wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: original.RLAiP8COWQ, 1703: "98010"]]))
            own.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: own,
                wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: own.RLAiP8COWQ, 1703: "98011"]]))
            let h = try makeHarness(records: [original, own], owner: owner,
                queueEvents: [Self.event(original), Self.event(own)], bundleID: identifier)
            await pump()
            XCTAssertEqual(h.sent.count, 1)
            XCTAssertEqual(h.sent.first?["bundleId"] as? String, identifier)
            XCTAssertEqual(h.sent.first?["transactionId"] as? String, "98011")
            XCTAssertEqual(h.sent.first?["orderCode"] as? String, "own-complete")
            XCTAssertEqual(h.finished, ["instance-98011"])
            XCTAssertTrue(h.purchases.isEmpty); XCTAssertEqual(h.refreshes, 0)
            let unchanged = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first { $0.EplP2rNCeDos1ANIgUTi == original.EplP2rNCeDos1ANIgUTi })
            let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
            XCTAssertEqual(try encoder.encode(unchanged), try encoder.encode(original))
            h.runtime.detach()
        }
    }

    func testForeignUnsubmittedIntentStaysUntouchedAndCannotSuppressANewOrder() async throws {
        for (identifier, other) in [("im.seex.sao2", "com.kiko.travelcommunity"), ("com.kiko.travelcommunity", "im.seex.sao2")] {
            let owner = UUID()
            let original = fcYyHhw4RN6(U63m0y42bhf1BKTMr: owner, YXJdAykmumkpchZu9: UUID(), no81i0bHbH3zZBji: "same-code",
                RLAiP8COWQ: "outside.catalog", EplP2rNCeDos1ANIgUTi: UUID(), UplqKA0oxqXPzM: "original-device",
                DQ3asD5oErBtPxMDT: "Sandbox", tjbNo08Cmb: "1.0", iWsd7SND12VNsUV: other)
            let h = try makeHarness(records: [original], owner: owner, bundleID: identifier)
            h.runtime.receive(orderCode: "same-code", productID: "outside.catalog"); await pump()
            XCTAssertEqual(h.purchases.count, 1)
            let saved = try OwEpRruTF4XLg5kwO.nL2rP9kV7d(XCTUnwrap(h.disk))
            XCTAssertEqual(saved.Vu4eAv8SGf.count, 2)
            let unchanged = try XCTUnwrap(saved.Vu4eAv8SGf.first { $0.EplP2rNCeDos1ANIgUTi == original.EplP2rNCeDos1ANIgUTi })
            XCTAssertEqual(unchanged.iWsd7SND12VNsUV, other)
            XCTAssertEqual(unchanged.hODKaQ2v1nVgHQv, .EcE0diQ4sTB1Op4O)
            XCTAssertEqual(unchanged.UplqKA0oxqXPzM, "original-device")
            XCTAssertEqual(saved.Vu4eAv8SGf.last?.iWsd7SND12VNsUV, identifier)
            h.runtime.detach()
        }
    }

    func testUnitTestAndUnrelatedBundleRuntimesCannotStartAPurchase() async throws {
        for identifier in [nil, "com.kiko.travelcommunity.tests", "im.seex.sao2.tests", "other.app"] {
            let h = try makeHarness(bundleID: identifier)
            h.runtime.receive(orderCode: "must-not-buy", productID: "outside.catalog")
            h.runtime.activeChanged(); await pump()
            XCTAssertTrue(h.lookups.isEmpty); XCTAssertTrue(h.purchases.isEmpty)
            XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty)
            XCTAssertFalse(h.runtime.YocWF4Y9i)
        }
    }

    func testReceiptRequiresProductAndCurrentTransactionOnTheSameUnrevokedLine() {
        let correct = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200", 1705: "100"]])
        XCTAssertTrue(gSOPMC0D2D8S.fHLfn9c4RQe5(correct, productID: "outside.catalog", transactionID: "200"))
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(correct, productID: "outside.catalog", transactionID: "100"))
        let split = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "100"], [1701: 1, 1702: "different", 1703: "200"]])
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(split, productID: "outside.catalog", transactionID: "200"))
        let revoked = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200", 1712: "2026-12-10"]])
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(revoked, productID: "outside.catalog", transactionID: "200"))
        let multiple = Self.receipt([[1701: 2, 1702: "outside.catalog", 1703: "200"]])
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(multiple, productID: "outside.catalog", transactionID: "200"))
        for invalid in [Data(), Data([0x30, 0x80, 0x00, 0x00]), Data([0x30, 0x84, 0xff, 0xff, 0xff, 0xff]), correct.dropLast()] {
            XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(Data(invalid), productID: "outside.catalog", transactionID: "200"))
        }
    }

    func testEmptyAppleCancellationDateStillMatchesTheOriginalTransaction() {
        // Apple includes an empty IA5STRING (16 00) for an uncanceled purchase.
        let emptyDate = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200", 1712: ""]])
        XCTAssertTrue(gSOPMC0D2D8S.fHLfn9c4RQe5(emptyDate, productID: "outside.catalog", transactionID: "200"))
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(emptyDate, productID: "outside.catalog", transactionID: "100"))
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(emptyDate, productID: "different", transactionID: "200"))

        let canceled = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200", 1712: "2026-12-10T06:30:59Z"]])
        XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(canceled, productID: "outside.catalog", transactionID: "200"))
        for invalid in [Data([0x0c, 0x00]), Data([0x04, 0x00]), Data([0x16, 0x01]), Data([0x16, 0x00, 0x05, 0x00])] {
            let malformedDate = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200", 1712: invalid]])
            XCTAssertFalse(gSOPMC0D2D8S.fHLfn9c4RQe5(malformedDate, productID: "outside.catalog", transactionID: "200"))
        }
    }

    func testUnwritableBindingPreventsEvenDirectoryIndependentProductLookup() async throws {
        let h = try makeHarness()
        h.failWrite = true
        h.runtime.receive(orderCode: " business order ", productID: "outside.catalog")
        await pump()
        XCTAssertTrue(h.lookups.isEmpty)
        XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertFalse(h.runtime.YocWF4Y9i)
    }

    func testBindingIsDurableBeforePurchaseAndSocketReplayNeverBuysTwice() async throws {
        let h = try makeHarness()
        h.runtime.receive(orderCode: " business order ", productID: "outside.catalog")
        await pump()
        XCTAssertEqual(h.lookups, ["outside.catalog"])
        XCTAssertEqual(h.purchases.count, 1)
        let durable = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: XCTUnwrap(h.disk))
        XCTAssertEqual(durable.Vu4eAv8SGf.first?.no81i0bHbH3zZBji, " business order ")
        XCTAssertEqual(durable.Vu4eAv8SGf.first?.UplqKA0oxqXPzM, "installation-1")
        XCTAssertEqual(durable.Vu4eAv8SGf.first?.EplP2rNCeDos1ANIgUTi, h.purchases.first)
        h.runtime.receive(orderCode: " business order ", productID: "outside.catalog")
        await pump()
        XCTAssertEqual(h.purchases.count, 1)
    }

    func testColdUnsubmittedIntentIsDurablyCanceledWithoutBuyingAndFreshSameSKUOrderCanProceed() async throws {
        let owner = UUID()
        let intent = fcYyHhw4RN6(U63m0y42bhf1BKTMr: owner, YXJdAykmumkpchZu9: UUID(), no81i0bHbH3zZBji: "unsent",
            RLAiP8COWQ: "outside.catalog", EplP2rNCeDos1ANIgUTi: UUID(), UplqKA0oxqXPzM: "installation-1", DQ3asD5oErBtPxMDT: "Sandbox", tjbNo08Cmb: "1.0")
        let h = try makeHarness(records: [intent], owner: owner)
        h.runtime.activeChanged(); h.runtime.receive(orderCode: "unsent", productID: "outside.catalog"); await pump()
        XCTAssertTrue(h.lookups.isEmpty); XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        let saved = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: XCTUnwrap(h.disk))
        let canceled = try XCTUnwrap(saved.Vu4eAv8SGf.first)
        XCTAssertEqual(canceled.hODKaQ2v1nVgHQv, .AxWe0nvxppH2p7kjSNDY)
        XCTAssertFalse(canceled.Ow38Sqm3lCRvk7); XCTAssertNil(canceled.L4oTp6eyTYFrnyQhiwkn)
        XCTAssertEqual(canceled.U63m0y42bhf1BKTMr, owner); XCTAssertEqual(canceled.no81i0bHbH3zZBji, "unsent")
        XCTAssertEqual(canceled.RLAiP8COWQ, "outside.catalog"); XCTAssertEqual(canceled.EplP2rNCeDos1ANIgUTi, intent.EplP2rNCeDos1ANIgUTi)
        h.runtime.receive(orderCode: "unsent", productID: "different.sku"); await pump()
        XCTAssertTrue(h.lookups.isEmpty)
        h.runtime.receive(orderCode: "explicit-new-order", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.lookups, ["outside.catalog"]); XCTAssertEqual(h.purchases.count, 1)
        XCTAssertNotEqual(h.purchases.first, intent.EplP2rNCeDos1ANIgUTi)
        h.runtime.detach()
    }

    func testLookupFailureBeforeAppleIsDefiniteFailureAndOnlyFreshOrderRetriesTheSKU() async throws {
        for error: Error in [WalletStorefrontError.productNotLoaded, URLError(.timedOut)] {
            let owner = UUID(), h = try makeHarness(owner: owner)
            h.lookupError = error
            h.runtime.receive(orderCode: "unavailable", productID: "outside.catalog"); await pump()
            let failed = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
            XCTAssertEqual(failed.hODKaQ2v1nVgHQv, .MR7SiJlXivlRjSP)
            XCTAssertFalse(failed.Ow38Sqm3lCRvk7); XCTAssertNil(failed.L4oTp6eyTYFrnyQhiwkn)
            XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
            let saved = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: XCTUnwrap(h.disk))
            h.runtime.detach()
            let cold = try makeHarness(records: saved.Vu4eAv8SGf, owner: owner)
            cold.runtime.activeChanged(); cold.runtime.receive(orderCode: "unavailable", productID: "outside.catalog"); await pump()
            XCTAssertTrue(cold.lookups.isEmpty); XCTAssertTrue(cold.purchases.isEmpty)
            cold.runtime.receive(orderCode: "explicit-retry", productID: "outside.catalog"); await pump()
            XCTAssertEqual(cold.lookups, ["outside.catalog"]); XCTAssertEqual(cold.purchases.count, 1)
            XCTAssertEqual(cold.runtime.CrV1uSjIzVmrRYh.first?.EplP2rNCeDos1ANIgUTi, failed.EplP2rNCeDos1ANIgUTi)
            cold.runtime.detach()
        }
    }

    func testColdUnknownAppleAttemptIsNeverCanceledOrRepurchasedByRecovery() async throws {
        let owner = UUID()
        var unknown = fcYyHhw4RN6(U63m0y42bhf1BKTMr: owner, YXJdAykmumkpchZu9: UUID(), no81i0bHbH3zZBji: "unknown",
            RLAiP8COWQ: "outside.catalog", EplP2rNCeDos1ANIgUTi: UUID(), UplqKA0oxqXPzM: "installation-1", DQ3asD5oErBtPxMDT: "Sandbox", tjbNo08Cmb: "1.0")
        unknown.hODKaQ2v1nVgHQv = .ViSu4PKz2SuZyipM20
        let h = try makeHarness(records: [unknown], owner: owner)
        h.runtime.activeChanged(); h.runtime.receive(orderCode: "unknown", productID: "outside.catalog"); h.clock.advance(130); await pump()
        XCTAssertTrue(h.lookups.isEmpty); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.hODKaQ2v1nVgHQv, .ViSu4PKz2SuZyipM20)
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.EplP2rNCeDos1ANIgUTi, unknown.EplP2rNCeDos1ANIgUTi)
        h.runtime.detach()
    }

    func testSubmittedPurchaseDoesNotUnlockOnAnUnspecifiedTimeout() async throws {
        let h = try makeHarness()
        h.runtime.receive(orderCode: "awaiting-apple", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.clock.advance(121); await pump()
        XCTAssertTrue(h.runtime.YocWF4Y9i, "Only the specified purchase lifecycle may release the foreground operation")
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh[0].hODKaQ2v1nVgHQv, .ViSu4PKz2SuZyipM20)
        XCTAssertEqual(h.purchases.count, 1)
        _ = h.event(.init(key: "awaiting-cancel", transactionID: nil, orderID: binding.uuidString,
                          state: .canceled, productID: "outside.catalog")); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i)
    }

    func testUnavailableProductUnlocksWithoutAnAddedAppPromptAndFreshOrderCanRetry() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene), root = UIViewController()
        window.rootViewController = root; window.makeKeyAndVisible(); root.loadViewIfNeeded()
        defer { root.dismiss(animated: false); window.isHidden = true }
        let h = try makeHarness(window: window)
        h.lookupError = WalletStorefrontError.productNotLoaded
        h.runtime.receive(orderCode: "unavailable-first", productID: "outside.catalog"); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertTrue(paymentCovers(in: window).isEmpty)
        XCTAssertFalse(root.view.accessibilityElementsHidden); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertNil(root.presentedViewController, "The integration must not add another App confirmation or error dialog")
        h.runtime.receive(orderCode: "unavailable-first", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.lookups, ["outside.catalog"])
        h.lookupError = nil
        h.runtime.receive(orderCode: "fresh-explicit-order", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.lookups, ["outside.catalog", "outside.catalog"])
        XCTAssertEqual(h.purchases.count, 1); XCTAssertTrue(h.runtime.YocWF4Y9i)
    }

    func testAppleCancellationUnlocksAndFreshOrderCanOpenWithoutReplayingCanceledOrder() async throws {
        let h = try makeHarness()
        h.runtime.receive(orderCode: "canceled-first", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        let error = NSError(domain: SKErrorDomain, code: SKError.Code.paymentCancelled.rawValue)
        XCTAssertTrue(h.event(.init(key: "canceled-instance", transactionID: nil, orderID: binding.uuidString,
                                  state: .canceled, productID: "outside.catalog", errorDomain: error.domain,
                                  errorCode: error.code, error: error)))
        await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertEqual(h.finished, ["canceled-instance"])
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.hODKaQ2v1nVgHQv, .AxWe0nvxppH2p7kjSNDY)
        h.runtime.receive(orderCode: "canceled-first", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.purchases.count, 1)
        h.runtime.receive(orderCode: "fresh-after-cancel", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.purchases.count, 2); XCTAssertNotEqual(h.purchases.last, binding)
        XCTAssertTrue(h.sent.isEmpty)
    }

    func testSocketPurchaseKeepsItsExactSKUAndRepeatedMessageDoesNotSubmitAgain() async throws {
        let h = try makeHarness()
        let message: [String: Any] = ["event": "sniy09", "s5qt3ygt": ["i4jerei": "socket-order", "n4jct9b4": "neiku_30"]]
        for _ in 0..<3 {
            guard case .VoiawV1P7Ob(let order, let product) = nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(message) else {
                return XCTFail("Missing purchase event")
            }
            h.runtime.receive(orderCode: order, productID: product); await pump()
        }
        XCTAssertEqual(h.lookups, ["neiku_30"]); XCTAssertEqual(h.purchases.count, 1)
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.RLAiP8COWQ, "neiku_30")
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.no81i0bHbH3zZBji, "socket-order")
        h.runtime.detach()
    }

    func testUnknownReceiptEnvironmentPreventsLookupAndUnboundIntent() async throws {
        let h = try makeHarness(); h.origin = nil
        h.runtime.receive(orderCode: "unknown-origin", productID: "neiku_30"); await pump()
        XCTAssertTrue(h.lookups.isEmpty); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.runtime.detach()
    }

    func testInactiveSocketIsDroppedAndDoesNotBuyAfterActivation() async throws {
        let h = try makeHarness()
        h.active = false
        h.runtime.receive(orderCode: "inactive", productID: "outside.catalog")
        h.active = true; h.runtime.activeChanged()
        await pump()
        XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh.isEmpty)
    }

    func testUnsentPurchaseWaitsForOriginalFocusAndSubmitsExactlyOnceWithinItsDeadline() async throws {
        for delay in [0.1, 0.35, 0.7] {
            let h = try makeHarness(); h.loseFocusDuringLookup = true
            h.runtime.receive(orderCode: "focus-return", productID: "outside.catalog"); await pump()
            XCTAssertTrue(h.purchases.isEmpty); XCTAssertTrue(h.runtime.YocWF4Y9i)
            h.runtime.activeChanged(); h.runtime.activeChanged(); await pump()
            XCTAssertTrue(h.purchases.isEmpty)
            h.active = true; h.clock.advance(delay); h.runtime.activeChanged(); await pump()
            XCTAssertEqual(h.purchases.count, 1)
            h.runtime.activeChanged(); h.runtime.receive(orderCode: "focus-return", productID: "outside.catalog")
            h.clock.advance(2); await pump(); XCTAssertEqual(h.purchases.count, 1)
            XCTAssertEqual(h.lookups, ["outside.catalog"])
            h.runtime.detach()
        }
    }

    func testUnsentFocusWaitIsDiscardedByTrueBackgroundAndCannotResumeFromReplay() async throws {
        let h = try makeHarness(); h.loseFocusDuringLookup = true
        h.runtime.receive(orderCode: "background", productID: "outside.catalog"); await pump()
        h.background = true; h.runtime.activeChanged(); await pump()
        h.background = false; h.active = true; h.clock.advance(0.35); h.runtime.activeChanged()
        h.runtime.receive(orderCode: "background", productID: "outside.catalog"); await pump()
        XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.runtime.detach()
    }

    func testUnsentFocusWaitIsDiscardedBySameAccountNewSession() async throws {
        let owner = UUID(), h = try makeHarness(owner: owner); h.loseFocusDuringLookup = true
        h.runtime.receive(orderCode: "new-session", productID: "outside.catalog"); await pump()
        h.bind(owner); h.active = true; h.clock.advance(0.35); h.runtime.activeChanged()
        h.runtime.receive(orderCode: "new-session", productID: "outside.catalog"); await pump()
        XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.runtime.detach()
    }

    func testUnsentFocusWaitExpiresWithoutExtendingItsMonotonicDeadline() async throws {
        let h = try makeHarness(); h.loseFocusDuringLookup = true
        h.runtime.receive(orderCode: "expired", productID: "outside.catalog"); await pump()
        h.clock.advance(1.5); h.runtime.activeChanged(); await pump()
        h.clock.advance(0.51); await pump()
        h.active = true; h.runtime.activeChanged()
        h.runtime.receive(orderCode: "expired", productID: "outside.catalog"); await pump()
        XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.runtime.detach()
    }

    func testUnsentFocusWaitIsDiscardedWhenItsOriginalWindowIsReplaced() async throws {
        let owner = UUID(), original = UIWindow(), h = try makeHarness(owner: owner, window: original)
        h.loseFocusDuringLookup = true
        h.runtime.receive(orderCode: "new-window", productID: "outside.catalog"); await pump()
        let replacement = UIWindow(); h.window = replacement
        h.runtime.z3C5AHWfYQjGl3nteKr(bkbUW9POKO8FjQ: owner, sKkPnC35ghmK: h.loginID, QGlHZMUXh5tc7: replacement) { _ in Data() }
        h.active = true; h.clock.advance(0.35); h.runtime.activeChanged(); await pump()
        XCTAssertTrue(h.purchases.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.runtime.detach()
    }

    func testSubmittedCheckoutReleasesItsOriginalWindowWithoutRebuying() async throws {
        let owner = UUID(), original = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        let originalRoot = UIViewController(); original.rootViewController = originalRoot
        let h = try makeHarness(owner: owner, window: original)
        h.runtime.receive(orderCode: "window-original", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        XCTAssertEqual(h.purchases.count, 1); XCTAssertTrue(h.runtime.YocWF4Y9i)
        let cover = try XCTUnwrap(paymentCovers(in: original).first)
        XCTAssertEqual(paymentCovers(in: original).count, 1); XCTAssertTrue(cover.isUserInteractionEnabled)
        XCTAssertEqual(cover.frame, original.bounds); XCTAssertTrue(originalRoot.view.accessibilityElementsHidden)
        let replacement = UIWindow(frame: original.frame); replacement.rootViewController = UIViewController()
        h.window = replacement
        h.runtime.z3C5AHWfYQjGl3nteKr(bkbUW9POKO8FjQ: owner, sKkPnC35ghmK: h.loginID, QGlHZMUXh5tc7: replacement) { _ in
            XCTFail("A same-session window change must keep the original delivery context")
            return Data()
        }
        h.runtime.activeChanged(); await pump()
        XCTAssertTrue(paymentCovers(in: original).isEmpty); XCTAssertTrue(paymentCovers(in: replacement).isEmpty)
        XCTAssertFalse(originalRoot.view.accessibilityElementsHidden); XCTAssertFalse(h.runtime.YocWF4Y9i)
        XCTAssertEqual(h.purchases.count, 1)
        let pending = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
        XCTAssertEqual(pending.hODKaQ2v1nVgHQv, .ViSu4PKz2SuZyipM20)
        XCTAssertEqual(pending.EplP2rNCeDos1ANIgUTi, binding); XCTAssertEqual(pending.U63m0y42bhf1BKTMr, owner)
        XCTAssertEqual(pending.no81i0bHbH3zZBji, "window-original"); XCTAssertEqual(pending.RLAiP8COWQ, "outside.catalog")
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "600"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(.init(key: "window-queue-instance", transactionID: "600", orderID: binding.uuidString, state: .purchased,
                                    productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)))
        await pump()
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.sent.first?["orderCode"] as? String, "window-original")
        XCTAssertEqual(h.finished, ["window-queue-instance"]); XCTAssertEqual(h.purchases.count, 1)
        XCTAssertFalse(h.runtime.YocWF4Y9i)
        XCTAssertTrue(paymentCovers(in: original).isEmpty)
        XCTAssertTrue(paymentCovers(in: replacement).isEmpty)
    }

    func testMissingInstallationIdentityPreventsPurchaseAndDoesNotPersistAnUnboundOrder() async throws {
        let h = try makeHarness(); h.runtime.installationID = nil
        h.runtime.receive(orderCode: "missing-device", productID: "outside.catalog"); await pump()
        XCTAssertTrue(h.lookups.isEmpty); XCTAssertTrue(h.purchases.isEmpty); XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh.isEmpty)
    }

    func testKnownBTransactionWithAConflictingBindingIsQuarantinedWithoutSKUOwnershipGuessing() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "bound", transaction: "200")
        let h = try makeHarness(records: [record], owner: owner)
        XCTAssertTrue(h.event(.init(key: "conflict", transactionID: "200", orderID: UUID().uuidString, state: .purchased,
                                    productID: "outside.catalog", quantity: 1, purchaseDate: record.FY0aQZR3MMKoESMjL64)))
        await pump()
        XCTAssertEqual(h.refreshes, 0); XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.sent.isEmpty)
    }

    func testColdPaidTransactionWithoutApplicationUsernameRefreshesAndResumesItsStoredOrder() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "cold-original-order", transaction: "97001")
        let replay = WalletTransactionEvent(key: "cold-apple-instance", transactionID: "97001", orderID: nil,
            state: .purchased, productID: record.RLAiP8COWQ, quantity: 1, purchaseDate: record.FY0aQZR3MMKoESMjL64)
        let stale = Self.receipt([[1701: 1, 1702: record.RLAiP8COWQ, 1703: "97000"]])
        let h = try makeHarness(records: [record], owner: owner,
            initialReceipt: .init(vdy37Fww9KXv9MnlXFtR: stale, XpuN2ZrRpyUiinaeeW: "Sandbox"), queueEvents: [replay])
        await pump()
        XCTAssertEqual(h.refreshes, 1, "Apple can omit applicationUsername after relaunch; the persisted exact transaction still owns receipt recovery")
        XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.purchases.isEmpty)
        let matching = Self.receipt([[1701: 1, 1702: record.RLAiP8COWQ, 1703: "97001"]])
        h.material = .init(vdy37Fww9KXv9MnlXFtR: matching, XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.runtime.activeChanged(); await pump()
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.sent.first?["orderCode"] as? String, "cold-original-order")
        XCTAssertEqual(h.sent.first?["transactionId"] as? String, "97001")
        XCTAssertEqual(h.sent.first?["payload"] as? String, matching.base64EncodedString())
        let retained = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
        XCTAssertEqual(retained.U63m0y42bhf1BKTMr, owner); XCTAssertEqual(retained.EplP2rNCeDos1ANIgUTi, record.EplP2rNCeDos1ANIgUTi)
        XCTAssertTrue(retained.kM967wtwu); XCTAssertTrue(retained.RkG1vcUx56P)
        h.runtime.activeChanged(); _ = h.event(replay); await pump()
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.finished, ["cold-apple-instance", "cold-apple-instance"]); XCTAssertTrue(h.purchases.isEmpty)
    }

    func testUnboundQueueRecoveryRejectsDifferentTransactionProductQuantityAndEnvironment() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "exact-owner-only", transaction: "97002")
        for mismatch in ["transaction", "product", "quantity", "environment", "owner"] {
            let event = WalletTransactionEvent(key: "unbound-mismatch", transactionID: mismatch == "transaction" ? "97003" : "97002",
                orderID: nil, state: .purchased, productID: mismatch == "product" ? "another.product" : record.RLAiP8COWQ,
                quantity: mismatch == "quantity" ? 2 : 1, purchaseDate: record.FY0aQZR3MMKoESMjL64)
            let h = try makeHarness(records: [record], owner: mismatch == "owner" ? UUID() : owner)
            if mismatch == "environment" { h.origin = "Production" }
            _ = h.event(event); h.runtime.activeChanged(); await pump()
            XCTAssertEqual(h.refreshes, 0, mismatch); XCTAssertTrue(h.sent.isEmpty, mismatch)
            XCTAssertTrue(h.finished.isEmpty, mismatch); XCTAssertTrue(h.purchases.isEmpty, mismatch)
            let retained = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
            XCTAssertEqual(retained.U63m0y42bhf1BKTMr, owner); XCTAssertEqual(retained.L4oTp6eyTYFrnyQhiwkn, "97002")
            h.runtime.detach()
        }
    }

    func testForeignOwnerBindingIsInterceptedBeforeNativeWalletAndWaitsForItsOwner() async throws {
        let owner = UUID(), other = UUID()
        let record = Self.paid(owner: owner, order: "old", transaction: "200")
        let h = try makeHarness(records: [record], owner: other)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(Self.event(record)))
        await pump()
        XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty); XCTAssertEqual(h.refreshes, 0)
        h.bind(owner)
        await pump()
        XCTAssertEqual(h.sent.count, 1)
        XCTAssertEqual(h.sent.first?["orderCode"] as? String, "old")
        XCTAssertEqual(h.finished, ["instance-200"])
    }

    func testPaidMissingTicketRemainsUnfinishedAndRefreshStopSurvivesColdStart() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "paid", transaction: "200")
        let h = try makeHarness(records: [record], owner: owner)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "100"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.refreshError = NSError(domain: SKErrorDomain, code: SKError.Code.unknown.rawValue,
                                 userInfo: [NSUnderlyingErrorKey: NSError(domain: NSURLErrorDomain, code: URLError.userCancelledAuthentication.rawValue)])
        XCTAssertTrue(h.event(Self.event(record)))
        await pump()
        XCTAssertEqual(h.refreshes, 1); XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty)
        let saved = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: XCTUnwrap(h.disk))
        XCTAssertTrue(saved.Vu4eAv8SGf[0].yeaIKC0sOJw)
        let cold = try makeHarness(records: saved.Vu4eAv8SGf, owner: owner)
        cold.material = h.material; XCTAssertTrue(cold.event(Self.event(record)))
        cold.runtime.activeChanged(); await pump()
        XCTAssertEqual(cold.refreshes, 0)
        XCTAssertTrue(cold.sent.isEmpty); XCTAssertTrue(cold.finished.isEmpty)
        cold.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        cold.runtime.activeChanged(); await pump()
        XCTAssertEqual(cold.sent.count, 1); XCTAssertEqual(cold.finished, ["instance-200"])
    }

    func testMatchingTicketUnlocksWhileFinishAndHTTPAreBothInFlightAndAnotherSKUCanBuy() async throws {
        let h = try makeHarness()
        h.holdDelivery = true; h.holdFinish = true
        h.runtime.receive(orderCode: "fresh", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "300"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(.init(key: "fresh-instance", transactionID: "300", orderID: binding.uuidString, state: .purchased,
                                    productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)))
        await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i, "The matched complete envelope is the foreground release boundary")
        XCTAssertEqual(h.finished, ["fresh-instance"], "Finish must start independently of HTTP acceptance")
        XCTAssertNotNil(h.finishContinuation); XCTAssertNotNil(h.deliveryContinuation)
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        XCTAssertEqual(h.refreshes, 0)
        XCTAssertEqual(h.sent.count, 1)
        XCTAssertEqual(Set(h.sent[0].keys), ["bundleId", "appVersion", "deviceNo", "orderCode", "productId", "transactionId", "payload", "environment"])
        XCTAssertEqual(h.sent[0]["transactionId"] as? String, "300")
        XCTAssertEqual(h.sent[0]["payload"] as? String, h.material?.vdy37Fww9KXv9MnlXFtR.base64EncodedString())
        h.runtime.receive(orderCode: "next", productID: "different.sku"); await pump()
        XCTAssertEqual(h.purchases.count, 2, "Neither finish nor HTTP may keep another SKU out of StoreKit")
        h.runtime.detach(); h.releaseFinish(); h.releaseDelivery(); await pump()
    }

    func testRefreshSuccessWithStaleTicketRereadsLocallyWithoutAnotherWakeOrNetwork() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "late", transaction: "200")
        let h = try makeHarness(records: [record], owner: owner)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "100"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(Self.event(record))); await pump()
        XCTAssertEqual(h.refreshes, 1); XCTAssertTrue(h.finished.isEmpty)
        h.network(false); await pump()
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.clock.advance(0.25); await pump()
        XCTAssertEqual(h.refreshes, 1); XCTAssertEqual(h.finished, ["instance-200"])
        XCTAssertTrue(h.sent.isEmpty)
        h.network(true); await pump()
        XCTAssertEqual(h.sent.count, 1)
    }

    func testBackgroundPausesMissingTicketReadsWhileFrozenOrdersStillFinishAndDeliver() async throws {
        let owner = UUID(), missing = Self.paid(owner: owner, order: "background-missing", transaction: "200")
        var frozen = Self.paid(owner: owner, order: "background-frozen", transaction: "300")
        frozen.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: frozen,
            wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "300"]]))
        let h = try makeHarness(records: [missing, frozen], owner: owner,
            initialReceipt: .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox"))
        h.active = false; h.background = true
        XCTAssertTrue(h.event(Self.event(missing))); XCTAssertTrue(h.event(Self.event(frozen)))
        h.runtime.activeChanged(); h.clock.advance(8); await pump()
        XCTAssertNil(h.runtime.CrV1uSjIzVmrRYh.first(where: { $0.no81i0bHbH3zZBji == "background-missing" })?.AU1GArAlsA2I9V)
        XCTAssertEqual(h.refreshes, 0); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertEqual(h.finished, ["instance-300"])
        XCTAssertEqual(h.sent.compactMap { $0["orderCode"] as? String }, ["background-frozen"])

        h.background = false; h.active = true; h.runtime.activeChanged(); await pump()
        XCTAssertEqual(h.refreshes, 0)
        XCTAssertEqual(Set(h.finished), ["instance-200", "instance-300"])
        XCTAssertEqual(Set(h.sent.compactMap { $0["orderCode"] as? String }), ["background-missing", "background-frozen"])
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh.allSatisfy { $0.U63m0y42bhf1BKTMr == owner && $0.kM967wtwu })
    }

    func testPaidCallbackWaitsForOriginalWindowFocusBeforeReadingItsMatchingTicket() async throws {
        let h = try makeHarness()
        h.runtime.receive(orderCode: "panel-focus", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.active = false
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(.init(key: "panel-instance", transactionID: "200", orderID: binding.uuidString,
            state: .purchased, productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)))
        await pump()
        XCTAssertTrue(h.runtime.YocWF4Y9i); XCTAssertEqual(h.refreshes, 0)
        XCTAssertNil(h.runtime.CrV1uSjIzVmrRYh.first?.AU1GArAlsA2I9V)
        XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.sent.isEmpty)
        h.clock.advance(0.35); h.active = true; h.runtime.activeChanged(); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertEqual(h.refreshes, 0)
        XCTAssertEqual(h.finished, ["panel-instance"]); XCTAssertEqual(h.sent.count, 1)
        XCTAssertEqual(h.purchases.count, 1)
    }

    func testExhaustedWrongTicketRereadsRetainTheirRemainingProgressAcrossColdStart() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "wrong-ticket", transaction: "200")
        let stale = wXITj0JiOg6N(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "100"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        let h = try makeHarness(records: [record], owner: owner, initialReceipt: stale)
        XCTAssertTrue(h.event(Self.event(record))); await pump()
        XCTAssertEqual(h.refreshes, 1)
        for elapsed in [0.25, 0.75, 2, 5] { h.clock.advance(elapsed); await pump() }
        let saved = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
        XCTAssertEqual(saved.sPd6DMg0f8n7Get, 4); XCTAssertNil(saved.AU1GArAlsA2I9V)
        XCTAssertFalse(saved.RkG1vcUx56P); XCTAssertFalse(saved.kM967wtwu)
        XCTAssertEqual(h.refreshes, 1); XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty)
        let disk = try XCTUnwrap(h.disk); h.runtime.detach()
        let cold = try makeHarness(owner: owner, persistedData: disk, initialReceipt: stale, queueEvents: [Self.event(record)])
        cold.clock.advance(9); await pump()
        XCTAssertEqual(cold.runtime.CrV1uSjIzVmrRYh.first?.sPd6DMg0f8n7Get, 4)
        XCTAssertEqual(cold.refreshes, 0); XCTAssertTrue(cold.sent.isEmpty); XCTAssertTrue(cold.finished.isEmpty)
        XCTAssertTrue(cold.purchases.isEmpty)
    }

    func testRereadCannotFreezeOrDeliverThePreviousOwnersTicketAfterAccountSwitch() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "owner-reread", transaction: "200")
        let h = try makeHarness(records: [record], owner: owner,
            initialReceipt: .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "100"]]), XpuN2ZrRpyUiinaeeW: "Sandbox"))
        XCTAssertTrue(h.event(Self.event(record))); await pump(); XCTAssertEqual(h.refreshes, 1)
        h.bind(UUID())
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.clock.advance(8); await pump()
        XCTAssertNil(h.runtime.CrV1uSjIzVmrRYh.first?.AU1GArAlsA2I9V)
        XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty)
        h.bind(owner); await pump()
        XCTAssertEqual(h.refreshes, 1); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.sent.first?["orderCode"] as? String, "owner-reread")
        XCTAssertEqual(h.finished, ["instance-200"])
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.U63m0y42bhf1BKTMr, owner)
    }

    func testOfflineEnvelopeSurvivesColdRuntimeAndReconnectsWithOriginalBody() async throws {
        let owner = UUID(), h = try makeHarness(owner: owner)
        h.runtime.receive(orderCode: "offline-original", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        let receipt = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "700"]])
        h.network(false)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: receipt, XpuN2ZrRpyUiinaeeW: "Sandbox")
        XCTAssertTrue(h.event(.init(key: "offline-queue-instance", transactionID: "700", orderID: binding.uuidString, state: .purchased,
                                    productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)))
        await pump()
        XCTAssertEqual(h.finished, ["offline-queue-instance"]); XCTAssertTrue(h.sent.isEmpty)
        let original = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first)
        XCTAssertNotNil(original.AU1GArAlsA2I9V); XCTAssertTrue(original.RkG1vcUx56P); XCTAssertFalse(original.kM967wtwu)
        XCTAssertFalse(h.runtime.YocWF4Y9i)
        let persisted = try XCTUnwrap(h.disk); h.runtime.detach()
        let cold = try makeHarness(owner: owner, persistedData: persisted, online: false)
        await pump()
        XCTAssertTrue(cold.lookups.isEmpty); XCTAssertTrue(cold.purchases.isEmpty); XCTAssertTrue(cold.sent.isEmpty)
        XCTAssertTrue(cold.finished.isEmpty); XCTAssertEqual(cold.refreshes, 0)
        cold.network(true); await pump()
        let sent = try XCTUnwrap(cold.sent.first)
        let expected: [String: Any] = ["bundleId": original.iWsd7SND12VNsUV, "appVersion": original.tjbNo08Cmb,
            "deviceNo": "installation-1", "orderCode": "offline-original", "productId": "outside.catalog", "transactionId": "700",
            "payload": receipt.base64EncodedString(), "environment": "Sandbox"]
        XCTAssertTrue(NSDictionary(dictionary: sent).isEqual(NSDictionary(dictionary: expected)))
        XCTAssertEqual(cold.sent.count, 1); XCTAssertTrue(cold.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        XCTAssertEqual(cold.runtime.CrV1uSjIzVmrRYh[0].EplP2rNCeDos1ANIgUTi, binding)
        cold.runtime.activeChanged(); cold.runtime.receive(orderCode: "offline-original", productID: "outside.catalog")
        cold.network(false); cold.network(true); await pump()
        XCTAssertEqual(cold.sent.count, 1); XCTAssertTrue(cold.purchases.isEmpty)
        let accepted = try XCTUnwrap(cold.disk); cold.runtime.detach()
        let again = try makeHarness(owner: owner, persistedData: accepted)
        await pump()
        XCTAssertTrue(again.sent.isEmpty); XCTAssertTrue(again.lookups.isEmpty); XCTAssertTrue(again.purchases.isEmpty)
    }

    func testProductionPaymentEvidenceSurvivesRemovalOfItsApplicationSupportDirectory() throws {
        let hooks = mwpB0KCc5To.tqoOWKoZAFfFz7DvD14()
        let original = try hooks.vasLwBwF5LVTPLUZ()
        let empty = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: []))
        let prior = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: original ?? empty)
        XCTAssertTrue(prior.Vu4eAv8SGf.isEmpty, "This test requires the isolated simulator without real purchases")
        guard prior.Vu4eAv8SGf.isEmpty else { return }
        defer { try? hooks.wwYrzge26vGwNEG3i22(original ?? empty) }
        var record = Self.paid(owner: UUID(), order: "isolated-uninstall-evidence", transaction: "94001")
        let receipt = Self.receipt([[1701: 1, 1702: record.RLAiP8COWQ, 1703: "94001"]])
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: receipt)
        let evidence = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [record]))
        try hooks.wwYrzge26vGwNEG3i22(evidence)
        let legacyDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("entry-payments", isDirectory: true)
        if FileManager.default.fileExists(atPath: legacyDirectory.path) { try FileManager.default.removeItem(at: legacyDirectory) }
        let cold = mwpB0KCc5To.tqoOWKoZAFfFz7DvD14()
        XCTAssertEqual(try cold.vasLwBwF5LVTPLUZ(), evidence, "Uninstall removes ApplicationSupport, so it cannot be the only copy")
    }

    func testSuccessfulHTTPBodiesDoNotAddBusinessCodeOrJSONRequirementsToAcceptance() async throws {
        // APITransport.send returns these raw bodies only after checking HTTP 200..<300.
        let bodies = [Data(), Data("{}".utf8), Data("{\"accepted\":false,\"code\":42}".utf8), Data("not JSON".utf8),
                      Data("{\"deliveryStatus\":\"rejected\",\"creditConfirmed\":false}".utf8)]
        for body in bodies {
            let owner = UUID(); var record = Self.paid(owner: owner, order: "any-2xx", transaction: "96000")
            record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record,
                wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: record.RLAiP8COWQ, 1703: "96000"]]))
            let h = try makeHarness(records: [record], owner: owner); h.deliveryBody = body; await pump()
            XCTAssertEqual(h.sent.count, 1); XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
            h.clock.advance(200); h.runtime.activeChanged(); await pump()
            XCTAssertEqual(h.sent.count, 1); XCTAssertFalse(h.runtime.YocWF4Y9i)
            h.runtime.detach()
        }
    }

    func testMatchedEnvelopeIsDurableBeforeFinishAndUnlockDoesNotWaitForHTTP() async throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640)); window.rootViewController = UIViewController()
        let h = try makeHarness(window: window); h.holdDelivery = true
        h.runtime.receive(orderCode: "durable-envelope", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.beforeFinish = { [weak h] in
            guard let disk = h?.disk, let saved = try? JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: disk),
                  let record = saved.Vu4eAv8SGf.first else { return XCTFail("The complete envelope must be durable before Apple finish") }
            XCTAssertEqual(record.EplP2rNCeDos1ANIgUTi, binding)
            XCTAssertTrue(record.AU1GArAlsA2I9V?.ChNT5Rcc2(for: record) == true)
            XCTAssertFalse(record.kM967wtwu, "Finish cannot depend on HTTP acceptance")
        }
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "96001", 1712: ""]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        _ = h.event(.init(key: "durable-instance", transactionID: "96001", orderID: binding.uuidString, state: .purchased,
            productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertEqual(h.finished, ["durable-instance"])
        XCTAssertTrue(paymentCovers(in: window).isEmpty); XCTAssertFalse(window.rootViewController!.view.accessibilityElementsHidden)
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        h.releaseDelivery(); await pump()
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu); XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].RkG1vcUx56P)
    }

    func testFailedAcceptanceWriteKeepsTheEnvelopeWithoutReacquiringUIOrBlockingFinish() async throws {
        let h = try makeHarness(); h.holdDelivery = true
        h.runtime.receive(orderCode: "acceptance-write-failure", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "96002"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        _ = h.event(.init(key: "acceptance-write-instance", transactionID: "96002", orderID: binding.uuidString, state: .purchased,
            productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)); await pump()
        XCTAssertEqual(h.finished, ["acceptance-write-instance"]); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.failAfterDelivery = true; h.releaseDelivery(); await pump()
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu); XCTAssertFalse(h.runtime.YocWF4Y9i)
        XCTAssertNotNil(h.runtime.CrV1uSjIzVmrRYh[0].AU1GArAlsA2I9V)
        h.failAfterDelivery = false; h.failWrite = false; h.clock.advance(2); await pump()
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu); XCTAssertEqual(h.finished, ["acceptance-write-instance"])
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertEqual(h.sent.count, 2)
        XCTAssertTrue(NSDictionary(dictionary: h.sent[0]).isEqual(NSDictionary(dictionary: h.sent[1])))
    }

    func testColdPaidRecoveryDoesNotAcquireForegroundUIAndStillKeepsTheOriginalOwner() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "cold-without-prompt", transaction: "96003")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640)); window.rootViewController = UIViewController()
        let h = try makeHarness(records: [record], owner: owner, window: window, online: false); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertTrue(paymentCovers(in: window).isEmpty)
        XCTAssertFalse(window.rootViewController!.view.accessibilityElementsHidden)
        h.bind(UUID()); h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "96003"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        _ = h.event(Self.event(record)); h.network(true); await pump()
        XCTAssertTrue(h.sent.isEmpty); XCTAssertTrue(h.finished.isEmpty); XCTAssertFalse(h.runtime.YocWF4Y9i)
        h.bind(owner); await pump()
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.sent[0]["orderCode"] as? String, record.no81i0bHbH3zZBji)
        XCTAssertEqual(h.finished, ["instance-96003"]); XCTAssertTrue(h.purchases.isEmpty)
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertTrue(paymentCovers(in: window).isEmpty)
    }

    func testMissingTicketReleasesForegroundAfterRefreshAndNeverAddsAContinuePrompt() async throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640)); window.rootViewController = UIViewController()
        let h = try makeHarness(window: window)
        h.runtime.receive(orderCode: "missing-current-ticket", productID: "outside.catalog"); await pump()
        let binding = try XCTUnwrap(h.purchases.first)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "96000"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        _ = h.event(.init(key: "missing-ticket-instance", transactionID: "96004", orderID: binding.uuidString,
                          state: .purchased, productID: "outside.catalog", quantity: 1, purchaseDate: h.clock.now)); await pump()
        XCTAssertEqual(h.refreshes, 1); XCTAssertFalse(h.runtime.YocWF4Y9i)
        XCTAssertTrue(paymentCovers(in: window).isEmpty); XCTAssertNil(window.rootViewController?.presentedViewController)
        XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.sent.isEmpty)
        XCTAssertEqual(h.runtime.CrV1uSjIzVmrRYh.first?.L4oTp6eyTYFrnyQhiwkn, "96004")
        h.active = false; h.background = true; h.runtime.activeChanged(); await pump()
        h.active = true; h.background = false; h.runtime.activeChanged(); await pump()
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.sent.isEmpty)
        XCTAssertEqual(h.purchases.count, 1)
    }

    func testLegacyWaitUIFieldsAreIgnoredWithoutChangingTheStoredOrderAndAcceptance() throws {
        var record = Self.paid(owner: UUID(), order: "legacy", transaction: "96005")
        record.kM967wtwu = true; record.RkG1vcUx56P = true
        var value = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        value["creditConfirmed"] = true; value["continueInBackground"] = true
        let decoded = try JSONDecoder().decode(fcYyHhw4RN6.self, from: JSONSerialization.data(withJSONObject: value))
        XCTAssertTrue(decoded.kM967wtwu); XCTAssertTrue(decoded.RkG1vcUx56P)
        XCTAssertEqual(decoded.EplP2rNCeDos1ANIgUTi, record.EplP2rNCeDos1ANIgUTi)
        XCTAssertEqual(decoded.L4oTp6eyTYFrnyQhiwkn, record.L4oTp6eyTYFrnyQhiwkn)
        let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any])
        XCTAssertNil(encoded["creditConfirmed"]); XCTAssertNil(encoded["continueInBackground"])
    }

    func testLegacyPaymentMigrationVerifiesSecureWriteBeforeRemovingOriginalFile() throws {
        let data = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [Self.paid(owner: UUID(), order: "migrate", transaction: "97001")]))
        let file = try legacyFile(data); var secure: Data?
        let vault = vV9L5QxA2E4pZ(f8J4pL6tR3: file, h7pR3kL8nQ: { secure }, g4dJ9vS2mT: {
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path)); secure = $0
        })
        XCTAssertEqual(try vault.v9oJ4P0rYQ(), data); XCTAssertEqual(secure, data)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try vault.v9oJ4P0rYQ(), data)
    }

    func testFailedMigrationRetainsLegacyFileAndDoesNotReturnUnprotectedEvidence() throws {
        let data = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [])), file = try legacyFile(data)
        for loseWrite in [true, false] {
            let vault = vV9L5QxA2E4pZ(f8J4pL6tR3: file, h7pR3kL8nQ: { nil }, g4dJ9vS2mT: { _ in
                if loseWrite { throw AccountError.secureStorage }
                // Simulate a reported success which cannot be read back.
            })
            XCTAssertThrowsError(try vault.v9oJ4P0rYQ())
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }

    func testUnreadableOrCorruptSecureSnapshotNeverFallsBackToStaleLegacyFile() throws {
        let data = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [])), file = try legacyFile(data)
        for unavailable in [true, false] {
            var writes = 0
            let vault = vV9L5QxA2E4pZ(f8J4pL6tR3: file, h7pR3kL8nQ: {
                if unavailable { throw AccountError.secureStorage }; return Data("corrupt".utf8)
            }, g4dJ9vS2mT: { _ in writes += 1 })
            XCTAssertThrowsError(try vault.v9oJ4P0rYQ()); XCTAssertEqual(writes, 0)
            XCTAssertEqual(try Data(contentsOf: file), data)
        }
    }

    func testCanonicalSecureSnapshotWinsAndInvalidLegacyCannotPoisonIt() throws {
        let data = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [])), file = try legacyFile(Data("bad file".utf8))
        var writes = 0
        let secure = vV9L5QxA2E4pZ(f8J4pL6tR3: file, h7pR3kL8nQ: { data }, g4dJ9vS2mT: { _ in writes += 1 })
        XCTAssertEqual(try secure.v9oJ4P0rYQ(), data); XCTAssertEqual(writes, 0)
        let missing = vV9L5QxA2E4pZ(f8J4pL6tR3: file, h7pR3kL8nQ: { nil }, g4dJ9vS2mT: { _ in writes += 1 })
        XCTAssertThrowsError(try missing.v9oJ4P0rYQ()); XCTAssertEqual(writes, 0)
        XCTAssertThrowsError(try secure.j7TxP5kN2W(Data("invalid new snapshot".utf8))); XCTAssertEqual(writes, 0)
    }

    private func legacyFile(_ data: Data) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("payment-vault-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("ledger-v1.json"); try data.write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return file
    }

    func testColdQueueTransactionRecoversTheOriginalUnknownBindingWithoutPurchasing() async throws {
        let owner = UUID()
        var original = fcYyHhw4RN6(U63m0y42bhf1BKTMr: owner, YXJdAykmumkpchZu9: UUID(), no81i0bHbH3zZBji: "killed-original",
            RLAiP8COWQ: "outside.catalog", EplP2rNCeDos1ANIgUTi: UUID(), UplqKA0oxqXPzM: "installation-1", DQ3asD5oErBtPxMDT: "Sandbox", tjbNo08Cmb: "1.0")
        original.hODKaQ2v1nVgHQv = .ViSu4PKz2SuZyipM20
        let persisted = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: [original]))
        let receipt = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "800"]])
        let queued = WalletTransactionEvent(key: "cold-queue-instance", transactionID: "800", orderID: original.EplP2rNCeDos1ANIgUTi.uuidString,
            state: .purchased, productID: "outside.catalog", quantity: 1, purchaseDate: Date(timeIntervalSince1970: 100))
        let cold = try makeHarness(owner: owner, persistedData: persisted, online: false,
            initialReceipt: .init(vdy37Fww9KXv9MnlXFtR: receipt, XpuN2ZrRpyUiinaeeW: "Sandbox"), queueEvents: [queued])
        await pump()
        XCTAssertGreaterThan(cold.reconciliations, 0); XCTAssertTrue(cold.lookups.isEmpty); XCTAssertTrue(cold.purchases.isEmpty)
        XCTAssertTrue(cold.sent.isEmpty); XCTAssertEqual(cold.finished, ["cold-queue-instance"])
        let recovered = try XCTUnwrap(cold.runtime.CrV1uSjIzVmrRYh.first)
        XCTAssertEqual(recovered.hODKaQ2v1nVgHQv, .RjHGowYZBzr6B); XCTAssertEqual(recovered.L4oTp6eyTYFrnyQhiwkn, "800")
        XCTAssertEqual(recovered.EplP2rNCeDos1ANIgUTi, original.EplP2rNCeDos1ANIgUTi)
        XCTAssertEqual(recovered.U63m0y42bhf1BKTMr, owner); XCTAssertEqual(recovered.no81i0bHbH3zZBji, "killed-original")
        XCTAssertEqual(recovered.RLAiP8COWQ, "outside.catalog"); XCTAssertNotNil(recovered.AU1GArAlsA2I9V)
        XCTAssertTrue(recovered.RkG1vcUx56P); XCTAssertFalse(recovered.kM967wtwu)
        let saved = try XCTUnwrap(cold.disk); cold.runtime.detach()
        let delivery = try makeHarness(owner: owner, persistedData: saved, online: false)
        await pump(); XCTAssertTrue(delivery.sent.isEmpty)
        delivery.network(true); await pump()
        XCTAssertEqual(delivery.sent.count, 1); XCTAssertEqual(delivery.sent.first?["orderCode"] as? String, "killed-original")
        XCTAssertEqual(delivery.sent.first?["transactionId"] as? String, "800")
        XCTAssertEqual(delivery.sent.first?["payload"] as? String, receipt.base64EncodedString())
        XCTAssertTrue(delivery.lookups.isEmpty); XCTAssertTrue(delivery.purchases.isEmpty); XCTAssertTrue(delivery.finished.isEmpty)
    }

    func testTemporaryRefreshFailuresRespectBackoffDespiteRepeatedActiveEvents() async throws {
        let owner = UUID(), record = Self.paid(owner: owner, order: "retry", transaction: "200")
        let h = try makeHarness(records: [record], owner: owner)
        h.refreshError = NSError(domain: NSURLErrorDomain, code: URLError.cannotConnectToHost.rawValue)
        XCTAssertTrue(h.event(Self.event(record))); await pump()
        XCTAssertEqual(h.refreshes, 1)
        for delay in [8.0, 16, 32, 60, 60] {
            h.runtime.activeChanged(); await pump()
            h.clock.advance(delay - 0.1); await pump()
            let before = h.refreshes
            h.runtime.activeChanged(); await pump()
            XCTAssertEqual(h.refreshes, before)
            h.clock.advance(0.1); await pump()
            XCTAssertEqual(h.refreshes, before + 1)
        }
    }

    func testHTTPBackoffHasOneInFlightPerOrderAndAcceptedReplayOnlyFinishesApple() async throws {
        let owner = UUID(); var record = Self.paid(owner: owner, order: "retry-http", transaction: "200")
        let receipt = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]])
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: receipt)
        record.RkG1vcUx56P = true
        let h = try makeHarness(records: [record], owner: owner)
        h.deliveryError = AccountError.server(code: "temporary", message: "", status: 503)
        await pump()
        XCTAssertEqual(h.sent.count, 1)
        for delay in [2.0, 4, 8, 16, 32, 60] {
            let before = h.sent.count
            h.clock.advance(delay - 0.1); await pump(); XCTAssertEqual(h.sent.count, before)
            h.clock.advance(0.1); await pump(); XCTAssertEqual(h.sent.count, before + 1)
        }
        h.deliveryError = nil; h.clock.advance(60); await pump()
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        let reports = h.sent.count
        XCTAssertTrue(h.event(Self.event(record))); await pump()
        XCTAssertEqual(h.finished, ["instance-200"])
        XCTAssertEqual(h.sent.count, reports); XCTAssertEqual(h.refreshes, 0)
    }

    func testRetryableHTTPStatusResponsesKeepTheFrozenOrderAndRetryWithoutAnotherPurchase() async throws {
        for status in [408, 425, 429] {
            let owner = UUID(); var record = Self.paid(owner: owner, order: "status-\(status)", transaction: "200")
            record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record,
                wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]))
            record.RkG1vcUx56P = true
            let h = try makeHarness(records: [record], owner: owner)
            h.deliveryError = AccountError.server(code: "retryable", message: "", status: status)
            await pump(); XCTAssertEqual(h.sent.count, 1)
            h.clock.advance(1.9); await pump(); XCTAssertEqual(h.sent.count, 1)
            h.clock.advance(0.1); await pump(); XCTAssertEqual(h.sent.count, 2)
            h.deliveryError = nil
            h.clock.advance(3.9); await pump(); XCTAssertEqual(h.sent.count, 2)
            h.clock.advance(0.1); await pump(); XCTAssertEqual(h.sent.count, 3)
            XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
            XCTAssertTrue(h.sent.allSatisfy { NSDictionary(dictionary: $0).isEqual(NSDictionary(dictionary: h.sent[0])) })
            h.clock.advance(60); await pump(); XCTAssertEqual(h.sent.count, 3)
            XCTAssertTrue(h.purchases.isEmpty); XCTAssertTrue(h.finished.isEmpty); XCTAssertEqual(h.refreshes, 0)
            h.runtime.detach()
        }
    }

    func testAcceptedSameInstanceRedeliverySupplementsFinishAndMergesConcurrentCallbacks() async throws {
        let owner = UUID(); var record = Self.paid(owner: owner, order: "same-instance", transaction: "200")
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]))
        record.kM967wtwu = true; record.RkG1vcUx56P = true
        let h = try makeHarness(records: [record], owner: owner), event = Self.event(record)
        h.holdFinish = true
        XCTAssertTrue(h.event(event)); await pump(); XCTAssertEqual(h.finished, ["instance-200"])
        XCTAssertTrue(h.event(event)); XCTAssertTrue(h.event(event)); await pump()
        XCTAssertEqual(h.finished, ["instance-200"])
        h.releaseFinish(); await pump()
        // Exactly the same queue key is explicitly listed as unfinished again after prior finish returned.
        XCTAssertTrue(h.event(event)); await pump()
        XCTAssertEqual(h.finished, ["instance-200", "instance-200"])
        XCTAssertTrue(h.sent.isEmpty); XCTAssertEqual(h.refreshes, 0); XCTAssertTrue(h.purchases.isEmpty)
        h.runtime.detach()
    }

    func testPermanentHTTPFailureWaitsForExternalWakeAndKeepsTheFrozenReceipt() async throws {
        let owner = UUID(); var record = Self.paid(owner: owner, order: "conflict", transaction: "200")
        let receipt = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]])
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: receipt)
        let h = try makeHarness(records: [record], owner: owner)
        h.deliveryError = AccountError.server(code: "conflict", message: "", status: 409)
        await pump(); XCTAssertEqual(h.sent.count, 1)
        h.clock.advance(500); await pump(); XCTAssertEqual(h.sent.count, 1)
        h.deliveryError = nil; h.runtime.activeChanged(); await pump()
        XCTAssertEqual(h.sent.count, 2)
        XCTAssertEqual(h.sent[0]["payload"] as? String, h.sent[1]["payload"] as? String)
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
    }

    func testAcceptanceMarkerWriteFailureDoesNotSpinAndResendsTheOriginalEnvelope() async throws {
        let owner = UUID(); var record = Self.paid(owner: owner, order: "disk-full", transaction: "200")
        let receipt = Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]])
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: receipt)
        let h = try makeHarness(records: [record], owner: owner)
        h.failAfterDelivery = true
        await pump(); XCTAssertEqual(h.sent.count, 1)
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        h.failAfterDelivery = false; h.failWrite = false
        h.clock.advance(2); await pump()
        XCTAssertEqual(h.sent.count, 2)
        XCTAssertEqual(h.sent[1]["payload"] as? String, receipt.base64EncodedString())
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
    }

    func testLateOldSessionHTTPDoesNotAcceptOrDeliverUsingTheNewIdentity() async throws {
        let owner = UUID(), other = UUID(); var record = Self.paid(owner: owner, order: "old-http", transaction: "200")
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]))
        let h = try makeHarness(records: [record], owner: owner)
        h.holdDelivery = true; await pump(); XCTAssertEqual(h.sent.count, 1)
        h.bind(other); h.releaseDelivery(); await pump()
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        XCTAssertEqual(h.sent.count, 1)
        h.bind(owner); await pump()
        XCTAssertEqual(h.sent.count, 2); XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
    }

    func testLateHTTPFromSameOwnerOldSessionCannotAcceptTheNewSessionRecovery() async throws {
        let owner = UUID(); var record = Self.paid(owner: owner, order: "same-owner-http", transaction: "200")
        record.AU1GArAlsA2I9V = PuuUBVOtMbNBU6BU2wv(fcYyHhw4RN6: record, wlrvgC6GIJuVXXtyeP: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]))
        let h = try makeHarness(records: [record], owner: owner)
        h.holdDelivery = true; await pump()
        let originalSession = h.loginID
        XCTAssertEqual(h.sentSessions, [originalSession])
        h.bind(owner)
        let replacementSession = h.loginID
        XCTAssertNotEqual(originalSession, replacementSession)
        h.releaseDelivery(continueHolding: true); await pump()
        XCTAssertFalse(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        XCTAssertEqual(h.sentSessions, [originalSession, replacementSession])
        XCTAssertEqual(h.sent[0]["payload"] as? String, h.sent[1]["payload"] as? String)
        h.releaseDelivery(); await pump()
        XCTAssertTrue(h.runtime.CrV1uSjIzVmrRYh[0].kM967wtwu)
        XCTAssertEqual(h.sentSessions.last, replacementSession)
        XCTAssertTrue(h.purchases.isEmpty)
        h.runtime.detach()
    }

    func testOldSameSKUTransactionSettlesItsOriginalOrderWithoutASecondPurchase() async throws {
        let owner = UUID(), old = Self.paid(owner: owner, order: "original", transaction: "200")
        let h = try makeHarness(records: [old], owner: owner)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.runtime.receive(orderCode: "new-order", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.purchases.count, 1)
        XCTAssertTrue(h.event(Self.event(old))); await pump()
        XCTAssertEqual(h.sent.first?["orderCode"] as? String, "original")
        XCTAssertEqual(h.purchases.count, 1)
        XCTAssertFalse(h.runtime.YocWF4Y9i); XCTAssertEqual(h.finished, ["instance-200"])
        XCTAssertNil(h.runtime.CrV1uSjIzVmrRYh.first(where: { $0.no81i0bHbH3zZBji == "new-order" })?.L4oTp6eyTYFrnyQhiwkn)
    }

    func testNonCancellationPurchaseErrorResumesTheExactQueuedOriginalInsteadOfTheNewOrder() async throws {
        let owner = UUID(), original = Self.paid(owner: owner, order: "error-original", transaction: "200")
        let h = try makeHarness(records: [original], owner: owner)
        await pump()
        // Queue evidence arrives while inactive, then the user starts the new purchase after focus returns.
        h.active = false; h.background = true
        XCTAssertTrue(h.event(Self.event(original))); await pump()
        XCTAssertEqual(h.refreshes, 0)
        h.active = true; h.background = false
        h.purchaseError = NSError(domain: SKErrorDomain, code: SKError.Code.unknown.rawValue)
        h.runtime.receive(orderCode: "error-new", productID: "outside.catalog"); await pump()
        XCTAssertEqual(h.lookups, ["outside.catalog"])
        XCTAssertEqual(h.refreshes, 1, "The non-cancellation error must resume the original queued purchase")
        let recovered = try XCTUnwrap(h.runtime.CrV1uSjIzVmrRYh.first(where: { $0.no81i0bHbH3zZBji == "error-original" }))
        XCTAssertEqual(recovered.EplP2rNCeDos1ANIgUTi, original.EplP2rNCeDos1ANIgUTi)
        XCTAssertEqual(recovered.L4oTp6eyTYFrnyQhiwkn, "200"); XCTAssertNotNil(recovered.JCpGkUvA2XI6MC8otA)
        XCTAssertNil(h.runtime.CrV1uSjIzVmrRYh.first(where: { $0.no81i0bHbH3zZBji == "error-new" })?.L4oTp6eyTYFrnyQhiwkn)
        XCTAssertTrue(h.purchases.isEmpty); XCTAssertTrue(h.finished.isEmpty); XCTAssertTrue(h.sent.isEmpty)
        h.material = .init(vdy37Fww9KXv9MnlXFtR: Self.receipt([[1701: 1, 1702: "outside.catalog", 1703: "200"]]), XpuN2ZrRpyUiinaeeW: "Sandbox")
        h.clock.advance(0.25); await pump()
        XCTAssertEqual(h.sent.count, 1); XCTAssertEqual(h.sent.first?["orderCode"] as? String, "error-original")
        XCTAssertEqual(h.finished, ["instance-200"]); XCTAssertTrue(h.purchases.isEmpty)
    }

    private func makeHarness(records: [fcYyHhw4RN6] = [], owner: UUID = UUID(), window: UIWindow? = nil,
                             persistedData: Data? = nil, online: Bool = true, initialReceipt: wXITj0JiOg6N? = nil,
                             queueEvents: [WalletTransactionEvent] = [], bundleID: String? = Bundle.main.bundleIdentifier) throws -> Harness {
        let harness = try Harness(records: records, owner: owner, window: window, persistedData: persistedData,
                                  online: online, initialReceipt: initialReceipt, queueEvents: queueEvents, bundleID: bundleID)
        addTeardownBlock {
            await MainActor.run {
                harness.runtime.detach(); harness.releaseDelivery(); harness.releaseFinish()
                // Hook closures retain their fixture until canceled work has actually returned.
                harness.runtime = nil
            }
            for _ in 0..<24 { await Task.yield() }
        }
        return harness
    }

    private func paymentCovers(in window: UIWindow) -> [UIView] {
        window.subviews.filter { view in
            view.subviews.contains { $0 is UIActivityIndicatorView && $0.accessibilityLabel == "Processing purchase" }
        }
    }

    private func pump() async { for _ in 0..<24 { await Task.yield() } }

    private static func paid(owner: UUID, order: String, transaction: String, bundleID: String = Bundle.main.bundleIdentifier ?? "") -> fcYyHhw4RN6 {
        var record = fcYyHhw4RN6(U63m0y42bhf1BKTMr: owner, YXJdAykmumkpchZu9: UUID(), no81i0bHbH3zZBji: order, RLAiP8COWQ: "outside.catalog", EplP2rNCeDos1ANIgUTi: UUID(),
                              UplqKA0oxqXPzM: "installation-1", DQ3asD5oErBtPxMDT: "Sandbox", tjbNo08Cmb: "1.0", iWsd7SND12VNsUV: bundleID)
        record.L4oTp6eyTYFrnyQhiwkn = transaction; record.HkGFWN7qBVg8Emm2 = 1; record.FY0aQZR3MMKoESMjL64 = Date(timeIntervalSince1970: 100)
        record.hODKaQ2v1nVgHQv = .RjHGowYZBzr6B; record.Ow38Sqm3lCRvk7 = true
        return record
    }
    private static func event(_ record: fcYyHhw4RN6) -> WalletTransactionEvent {
        .init(key: "instance-" + (record.L4oTp6eyTYFrnyQhiwkn ?? ""), transactionID: record.L4oTp6eyTYFrnyQhiwkn,
              orderID: record.EplP2rNCeDos1ANIgUTi.uuidString, state: .purchased, productID: record.RLAiP8COWQ,
              quantity: 1, purchaseDate: record.FY0aQZR3MMKoESMjL64)
    }

    // Hand-constructed PKCS#7 ContentInfo/SignedData and Apple receipt attribute fixtures.
    private static func receipt(_ lines: [[Int: Any]]) -> Data {
        func der(_ tag: UInt8, _ bytes: [UInt8]) -> [UInt8] {
            let length = bytes.count
            let size: [UInt8] = length < 128 ? [UInt8(length)] : length < 256 ? [0x81, UInt8(length)] : [0x82, UInt8(length >> 8), UInt8(length & 255)]
            return [tag] + size + bytes
        }
        func integer(_ n: Int) -> [UInt8] { der(0x02, n < 128 ? [UInt8(n)] : [UInt8(n >> 8), UInt8(n & 255)]) }
        func attribute(_ key: Int, _ value: [UInt8]) -> [UInt8] { der(0x30, integer(key) + integer(1) + der(0x04, value)) }
        let attributes = lines.flatMap { line in
            attribute(17, der(0x31, line.keys.sorted().flatMap { key in
                if let raw = line[key] as? Data { return attribute(key, Array(raw)) }
                return attribute(key, (line[key] as? Int).map(integer) ?? der(key == 1712 ? 0x16 : 0x0c, Array((line[key] as! String).utf8)))
            }))
        }
        let content = der(0x30, der(0x06, [0x2a,0x86,0x48,0x86,0xf7,0x0d,1,7,1]) + der(0xa0, der(0x04, der(0x31, attributes))))
        let signed = der(0x30, integer(1) + der(0x31, []) + content + der(0x31, []))
        return Data(der(0x30, der(0x06, [0x2a,0x86,0x48,0x86,0xf7,0x0d,1,7,2]) + der(0xa0, signed)))
    }
}

@MainActor
private final class Clock {
    var now = Date(timeIntervalSince1970: 1_000)
    var uptime: TimeInterval = 0
    private var waits: [UUID: (Date, CheckedContinuation<Void, Error>)] = [:]
    func pause(_ seconds: TimeInterval) async throws {
        let id = UUID()
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()) }
                else { waits[id] = (now.addingTimeInterval(seconds), continuation) }
            }
        }, onCancel: { Task { @MainActor in self.waits.removeValue(forKey: id)?.1.resume(throwing: CancellationError()) } })
    }
    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds); uptime += seconds
        let due = waits.filter { $0.value.0 <= now }.map(\.key)
        for id in due { waits.removeValue(forKey: id)?.1.resume() }
    }
}

@MainActor
private final class Harness {
    let clock = Clock()
    var runtime: gNzx13S5p9kTlbN!
    var disk: Data?
    var failWrite = false, active = true, holdDelivery = false, failAfterDelivery = false
    var background = false, loseFocusDuringLookup = false
    var holdFinish = false
    var deliveryBody = Data()
    var beforeFinish: (() -> Void)?
    var window: UIWindow?
    var loginID = UUID()
    var origin: String? = "Sandbox"
    var material: wXITj0JiOg6N?
    var lookups: [String] = [], purchases: [UUID] = [], finished: [String] = [], sent: [[String: Any]] = []
    var sentSessions: [UUID] = []
    var refreshes = 0
    var reconciliations = 0
    var queueEvents: [WalletTransactionEvent] = []
    var lookupError: Error?, purchaseError: Error?, refreshError: Error?, deliveryError: Error?
    var event: (WalletTransactionEvent) -> Bool = { _ in false }
    var network: (Bool) -> Void = { _ in }
    var deliveryContinuation: CheckedContinuation<Void, Never>?
    var finishContinuation: CheckedContinuation<Void, Never>?
    init(records: [fcYyHhw4RN6] = [], owner: UUID = UUID(), window: UIWindow? = nil,
         persistedData: Data? = nil, online: Bool = true, initialReceipt: wXITj0JiOg6N? = nil,
         queueEvents: [WalletTransactionEvent] = [], bundleID: String? = Bundle.main.bundleIdentifier) throws {
        self.window = window; self.material = initialReceipt; self.queueEvents = queueEvents
        if let persistedData { disk = persistedData }
        else { disk = try JSONEncoder().encode(OwEpRruTF4XLg5kwO(Vu4eAv8SGf: records)) }
        let hooks = mwpB0KCc5To(vasLwBwF5LVTPLUZ: { [self] in self.disk }, wwYrzge26vGwNEG3i22: { [self] in
            if self.failWrite { throw AccountError.secureStorage }; self.disk = $0
        }, j2a8Z9GKgxi2ypO: { [self] in
            XCTAssertTrue(self.active && !self.background, "Local receipt reads require the original foreground window")
            return self.material
        }, da1rrtVBAIZpV5lD: { [self] in self.origin }, XSHhdVLVpnz3: { [self] product, binding in
            self.lookups.append(product)
            if let error = self.lookupError { throw error }
            if self.loseFocusDuringLookup { self.active = false }
            return { [self] in
                let saved = try JSONDecoder().decode(OwEpRruTF4XLg5kwO.self, from: XCTUnwrap(self.disk))
                XCTAssertTrue(saved.Vu4eAv8SGf.contains { $0.EplP2rNCeDos1ANIgUTi == binding })
                if let error = self.purchaseError { throw error }
                self.purchases.append(binding)
            }
        }, wqSoFQ4aE2l3wjjoA: { [self] in
            self.refreshes += 1; if let error = self.refreshError { throw error }
        }, BbnIg3yOoCgRmA65YF3: { [self] in
            self.beforeFinish?()
            self.finished.append($0)
            if self.holdFinish { await withCheckedContinuation { self.finishContinuation = $0 } }
        }, I3owbXFC0DMqE2s8cw: { [self] in
            self.reconciliations += 1
            for event in self.queueEvents where !self.finished.contains(event.key) { _ = self.event(event) }
        }, VgqWqIjVbegYKRdH0: { [self] in self.event = $0 },
        VE1i1Lgzx9gWZk3R: { [self] _ in self.active }, iuBDhhaHaPNT3DcoEI8J: { [self] _ in self.background },
        UpD2gU6KY: { [self] in self.clock.uptime }, akFRO8HTx0o77lN: { [self] callback in self.network = callback; callback(online); return {} },
        hyQKHp8QsV4FkK73: { _ in {} }, kbNSKLAYzfBfMmX3z6el: { [self] in self.clock.now }, lFegTMWr70qhvvcdyi: { [self] in try await self.clock.pause($0) })
        runtime = gNzx13S5p9kTlbN(mwpB0KCc5To: hooks, QM9QcxZrenHWzrDgT: bundleID)
        runtime.installationID = { "installation-1" }
        runtime.start(); bind(owner)
    }
    func bind(_ owner: UUID) {
        loginID = UUID()
        let session = loginID
        runtime.z3C5AHWfYQjGl3nteKr(bkbUW9POKO8FjQ: owner, sKkPnC35ghmK: loginID, QGlHZMUXh5tc7: window) { [self] envelope in
            self.sent.append(envelope.kzqB1LeBAMYq)
            self.sentSessions.append(session)
            if self.holdDelivery { await withCheckedContinuation { self.deliveryContinuation = $0 } }
            if let error = self.deliveryError { throw error }
            if self.failAfterDelivery { self.failWrite = true }
            return self.deliveryBody
        }
    }
    func releaseDelivery(continueHolding: Bool = false) {
        holdDelivery = continueHolding
        let continuation = deliveryContinuation; deliveryContinuation = nil; continuation?.resume()
    }
    func releaseFinish() { holdFinish = false; finishContinuation?.resume(); finishContinuation = nil }
}
