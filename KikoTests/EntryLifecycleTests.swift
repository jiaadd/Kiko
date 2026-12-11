import XCTest
import UIKit
import WebKit
@testable import Kiko

@MainActor
final class EntryLifecycleTests: XCTestCase {
    func testEntryBundlePolicyAcceptsOnlyTheTwoAppIdentifiers() {
        XCTAssertTrue(UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt("im.seex.sao2"))
        XCTAssertTrue(UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt("com.kiko.travelcommunity"))
        for identifier in [nil, "", "com.kiko.travelcommunity.tests", "im.seex.sao2.tests", "com.kiko.travelcommunity.preview",
                           " com.kiko.travelcommunity", "com.kiko.travelcommunity ", "COM.KIKO.TRAVELCOMMUNITY"] {
            XCTAssertFalse(UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(identifier))
        }
    }

    func testEntryRequestBodiesRetainTheirActualAppBundleAndStartupFields() throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.test")!, publicAPIKey: "fixture", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: EmptyEntryCredentials(), usesLocalEntry: true)
        let identity = ScinXhLy5RmI(userID: UUID(), sessionID: UUID())
        for identifier in ["im.seex.sao2", "com.kiko.travelcommunity"] {
            let client = xHS5PkPXq(account: account, configuration: configuration, identity: identity, TwimsRi0ncmYIsiyLTY: identifier)
            XCTAssertEqual(try client.hkO0KzIJIw1P()["bundleId"] as? String, identifier)
            let startup = try client.hkO0KzIJIw1P(["bundleId": "com.kiko.travelcommunity.tests", "appVersion": "1.2.3", "deviceNo": "original-device"])
            XCTAssertEqual(startup.count, 3)
            XCTAssertEqual(startup["bundleId"] as? String, identifier)
            XCTAssertEqual(startup["appVersion"] as? String, "1.2.3")
            XCTAssertEqual(startup["deviceNo"] as? String, "original-device")
        }
    }

    func testUnitTestAndUnrelatedBundlesRejectEntryRequestsBeforeNetworkOrStorage() async {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.test")!, publicAPIKey: "fixture", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: EmptyEntryCredentials(), usesLocalEntry: true)
        let identity = ScinXhLy5RmI(userID: UUID(), sessionID: UUID())
        for identifier in [nil, "com.kiko.travelcommunity.tests", "im.seex.sao2.tests", "other.app"] {
            let client = xHS5PkPXq(account: account, configuration: configuration, identity: identity, TwimsRi0ncmYIsiyLTY: identifier)
            XCTAssertThrowsError(try client.hkO0KzIJIw1P()) { XCTAssertEqual($0 as? AccountError, .invalidResponse) }
            do { _ = try await client.route(); XCTFail("Unsupported bundle must not request a route") }
            catch { XCTAssertEqual(error as? AccountError, .invalidResponse) }
            do { _ = try await client.startup(); XCTFail("Unsupported bundle must not read or request startup data") }
            catch { XCTAssertEqual(error as? AccountError, .invalidResponse) }
        }
    }

    func testRepeatedSettingsLogoutIsConsumedOnceAndBlocksFurtherActions() {
        let settings = gbqMJiq5cowRW4()
        var logouts = 0, support = 0
        settings.onLogout = { logouts += 1 }
        settings.onSupport = { support += 1 }
        settings.loadViewIfNeeded()
        settings.tableView(settings.tableView, didSelectRowAt: IndexPath(row: 1, section: 0))
        settings.tableView(settings.tableView, didSelectRowAt: IndexPath(row: 1, section: 0))
        settings.tableView(settings.tableView, didSelectRowAt: IndexPath(row: 0, section: 0))
        XCTAssertEqual(logouts, 1)
        XCTAssertEqual(support, 0)
        XCTAssertFalse(settings.view.isUserInteractionEnabled)
        XCTAssertEqual(settings.navigationItem.rightBarButtonItem?.isEnabled, false)
    }

    func testLoadingLogoutConsumesRepeatedActionsAndAllowsANewAttempt() throws {
        let loading = WEgVEkvf3CwD0w7PjjSf()
        var logouts = 0, retries = 0
        loading.onLogout = { logouts += 1 }
        loading.onRetry = { retries += 1 }
        func button(in view: UIView, title: String) -> UIButton? {
            if let control = view as? UIButton, control.title(for: .normal) == title { return control }
            return view.subviews.lazy.compactMap { button(in: $0, title: title) }.first
        }
        loading.configure(branded: false, error: "Unable to continue")
        let logout = try XCTUnwrap(button(in: loading, title: "Log out"))
        let retry = try XCTUnwrap(button(in: loading, title: "Retry"))
        logout.sendActions(for: .touchUpInside)
        logout.sendActions(for: .touchUpInside)
        retry.sendActions(for: .touchUpInside)
        XCTAssertEqual(logouts, 1)
        XCTAssertEqual(retries, 0)
        XCTAssertFalse(logout.isEnabled)
        XCTAssertFalse(retry.isEnabled)
        loading.configure(branded: false, error: "Unable to continue")
        XCTAssertTrue(logout.isEnabled)
        XCTAssertTrue(retry.isEnabled)
        retry.sendActions(for: .touchUpInside)
        XCTAssertEqual(retries, 1)
        logout.sendActions(for: .touchUpInside)
        XCTAssertEqual(logouts, 2)
    }

    func testHomeCanFinishInTheSameUpdateOnlyAfterDocumentReadiness() {
        var state = jaFOIZ98Y8MsrR2Mvlq3()
        XCTAssertFalse(state.ZPrDse9rG())
        XCTAssertTrue(state.aYWd0htyOxf0e3X())
        state.NPdDlGg4Ro5Jv3zsKz1()
        XCTAssertFalse(state.ZPrDse9rG())
        state.pG2n0OEQakgU6dSWGMdi()
        XCTAssertTrue(state.ZPrDse9rG())
    }

    func testDuplicateReadinessAndSubscriptionRecoveryKeepTheHomeReady() {
        var state = jaFOIZ98Y8MsrR2Mvlq3()
        state.pG2n0OEQakgU6dSWGMdi()
        state.pG2n0OEQakgU6dSWGMdi()
        XCTAssertTrue(state.aYWd0htyOxf0e3X())
        state.NPdDlGg4Ro5Jv3zsKz1()
        XCTAssertTrue(state.ZPrDse9rG())
    }

    func testSubscriptionRetryConsumesOneAttemptUntilItsResult() {
        var state = jaFOIZ98Y8MsrR2Mvlq3()
        XCTAssertTrue(state.aYWd0htyOxf0e3X())
        XCTAssertFalse(state.aYWd0htyOxf0e3X())
        state.NPdDlGg4Ro5Jv3zsKz1()
        XCTAssertTrue(state.aYWd0htyOxf0e3X())
        XCTAssertFalse(state.aYWd0htyOxf0e3X())
    }

    func testCanceledHomeReadinessCannotFinishUntilTheNewDocumentIsReady() {
        var state = jaFOIZ98Y8MsrR2Mvlq3()
        state.pG2n0OEQakgU6dSWGMdi()
        state.aEqeOjz0jS3XFhK()
        XCTAssertFalse(state.ZPrDse9rG())
        XCTAssertTrue(state.aYWd0htyOxf0e3X())
        state.NPdDlGg4Ro5Jv3zsKz1()
        XCTAssertFalse(state.ZPrDse9rG())
        state.pG2n0OEQakgU6dSWGMdi()
        XCTAssertTrue(state.ZPrDse9rG())
    }

    func testRepeatedLocalLoadingUsesOneSubviewWithoutControllerOwnershipConflict() async throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.test")!, publicAPIKey: "fixture", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: EmptyEntryCredentials(), usesLocalEntry: true)
        let window = UIWindow()
        let coordinator = AppCoordinator(window: window, store: account, configuration: configuration, usesLocalEntry: true)
        coordinator.start(initialURL: nil)
        let initial = try XCTUnwrap(window.rootViewController?.view.subviews.first as? WEgVEkvf3CwD0w7PjjSf)
        coordinator.start(initialURL: nil)
        XCTAssertTrue(window.rootViewController?.view.subviews.first === initial)
        XCTAssertFalse(window.rootViewController?.view === initial)
        await Task.yield()
    }

    func testInstallationIdentityIsStableAndWebDataIsNonPersistent() throws {
        let first = try MW2Hcfz9ku.shared.installationID()
        XCTAssertNotNil(UUID(uuidString: first))
        XCTAssertEqual(try MW2Hcfz9ku.shared.installationID(), first)
        XCTAssertFalse(LegalDocumentViewController.webConfiguration(support: true).websiteDataStore.isPersistent)
        let evidence = XCTAttachment(string: first); evidence.name = "installation-identity"; evidence.lifetime = .keepAlways; add(evidence)
    }
    func testWebLoadingIndicatorHandsOffWithoutDuplicatingOrRevivingAStoppedSpinner() async throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, isCurrent: { true })
        adapter.showsOwnLoading = false
        let ready = expectation(description: "Local page ready")
        adapter.onReady = { ready.fulfill() }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        let spinner = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? UIActivityIndicatorView }.first)
        XCTAssertTrue(spinner.isAnimating)
        XCTAssertTrue(spinner.isHidden)
        adapter.underlyingLoadingEnded()
        XCTAssertFalse(spinner.isHidden)
        await fulfillment(of: [ready], timeout: 10)
        XCTAssertFalse(spinner.isAnimating)
        adapter.underlyingLoadingEnded()
        XCTAssertTrue(spinner.isHidden)
    }
    func testCloseBridgeRequiresConfiguredOriginAndCurrentDocument() throws {
        let configured = try XCTUnwrap(URL(string: "https://support.example/room"))
        let local = URL(fileURLWithPath: "/tmp/one/index.html")
        func allowed(_ document: String, _ frame: String, _ host: String = "support.example", _ port: Int = 443, _ scheme: String = "https") -> Bool {
            rP18uoIqb4ypRlW.allowsCapture(configured: configured, document: URL(string: document), frame: URL(string: frame), local: nil, scheme: scheme, host: host, port: port)
        }
        XCTAssertTrue(allowed("https://support.example/chat", "https://support.example/call"))
        XCTAssertTrue(allowed("https://support.example/chat", "https://support.example/call", "SUPPORT.EXAMPLE", 0))
        XCTAssertFalse(allowed("https://foreign.example/chat", "https://support.example/call"))
        XCTAssertFalse(allowed("https://support.example/chat", "https://foreign.example/frame"))
        XCTAssertFalse(allowed("https://support.example/chat", "https://support.example/call", "foreign.example"))
        XCTAssertFalse(allowed("https://support.example/chat", "https://support.example/call", "support.example", 8443))
        XCTAssertFalse(allowed("https://support.example/chat", "https://support.example/call", "support.example", 443, "http"))
        XCTAssertTrue(rP18uoIqb4ypRlW.allowsCapture(configured: nil, document: local, frame: local, local: local, scheme: "file", host: "", port: 0))
        XCTAssertFalse(rP18uoIqb4ypRlW.allowsCapture(configured: nil, document: local, frame: URL(fileURLWithPath: "/tmp/two/index.html"), local: local, scheme: "file", host: "", port: 0))
    }

    func testSupportProcessTerminationKeepsContentWithoutAddingRecoveryControls() async throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, isCurrent: { true })
        var closes = 0
        adapter.onClose = { closes += 1 }
        let initial = expectation(description: "Local support document ready")
        adapter.onReady = { initial.fulfill() }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        await fulfillment(of: [initial], timeout: 10)
        let browser = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? WKWebView }.first)
        adapter.webViewWebContentProcessDidTerminate(browser)
        XCTAssertTrue(browser.superview === owner.view)
        XCTAssertEqual(closes, 0)
        XCTAssertTrue(owner.view.subviews.compactMap { $0 as? UIStackView }.isEmpty)
        XCTAssertTrue(owner.view.subviews.compactMap { $0 as? UIActivityIndicatorView }.allSatisfy { !$0.isAnimating })
    }

    func testHomeDocumentFailureUsesItsHostRetryWithoutSupportErrorOverlay() async throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, isCurrent: { true })
        var failures = 0
        adapter.onFailure = { failures += 1 }
        let initial = expectation(description: "Home document ready")
        adapter.onReady = { initial.fulfill() }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        await fulfillment(of: [initial], timeout: 10)
        let browser = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? WKWebView }.first)
        adapter.webViewWebContentProcessDidTerminate(browser)
        XCTAssertEqual(failures, 1)
        XCTAssertTrue(browser.superview === owner.view)
        XCTAssertTrue(owner.view.subviews.compactMap { $0 as? UIStackView }.isEmpty)
        let reloaded = expectation(description: "Explicit reload recovers")
        adapter.onReady = { reloaded.fulfill() }
        adapter.retryMainDocument()
        await fulfillment(of: [reloaded], timeout: 10)
        XCTAssertEqual(failures, 1)
    }

    func testCompletedNavigationDoesNotRejectAnEmptyDocument() async throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, isCurrent: { true })
        let initial = expectation(description: "Initial document ready")
        var failures = 0
        adapter.onFailure = { failures += 1 }
        adapter.onReady = { initial.fulfill() }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        await fulfillment(of: [initial], timeout: 10)
        let browser = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? WKWebView }.first)
        adapter.webViewWebContentProcessDidTerminate(browser)
        failures = 0
        let loaded = expectation(description: "Empty main document completed")
        adapter.onReady = { loaded.fulfill() }
        browser.loadHTMLString("<html><body></body></html>", baseURL: URL(string: "https://different.example.test/"))
        await fulfillment(of: [loaded], timeout: 10)
        XCTAssertEqual(failures, 0)
        XCTAssertTrue(owner.view.subviews.compactMap { $0 as? UIActivityIndicatorView }.allSatisfy { !$0.isAnimating })
    }

    func testHomeCloseSignalsKeepTheSessionAndDocumentMounted() throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, allowsClose: false, isCurrent: { true })
        var logouts = 0
        adapter.onClose = { logouts += 1 }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        let browser = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? WKWebView }.first)
        adapter.close()
        adapter.webViewDidClose(browser)
        XCTAssertEqual(logouts, 0)
        XCTAssertTrue(browser.isDescendant(of: owner.view))
        XCTAssertTrue(browser.navigationDelegate === adapter)
    }

    func testLegacyCloseBridgeClosesTheCurrentLocalDocumentOnlyOnce() async throws {
        let owner = UIViewController()
        let adapter = rP18uoIqb4ypRlW(supportURL: nil, isCurrent: { true })
        let ready = expectation(description: "Local document ready")
        let closed = expectation(description: "Current document closed")
        adapter.onReady = { ready.fulfill() }; adapter.onClose = { closed.fulfill() }
        adapter.mount(in: owner)
        defer { adapter.stop() }
        await fulfillment(of: [ready], timeout: 10)
        let browser = try XCTUnwrap(owner.view.subviews.compactMap { $0 as? WKWebView }.first)
        _ = try? await browser.evaluateJavaScript("window.webkit.messageHandlers.Close.postMessage({})")
        await fulfillment(of: [closed], timeout: 3)
        adapter.close()
    }
    private let identity = ScinXhLy5RmI(userID: UUID(), sessionID: UUID())
    private func payload(_ changes: [String: Any] = [:]) throws -> Data {
        var fields: [String: Any] = ["jjgktc1ku": "[?rewind=1]private-room", "scgbca9e70": "wss://example.test/?token=original", "vsawn76f": "https://example.test/page", "future": ["keep": true]]
        changes.forEach { fields[$0.key] = $0.value }
        return try JSONSerialization.data(withJSONObject: ["code": 0, "data": fields])
    }
    func testSnapshotPreservesRawResponseAndTreatsSupportAsOptional() throws {
        let raw = try payload(["vsawn76f": "#{h5Url}"])
        let snapshot = try xvgXgL9dC(identity: identity, raw: raw)
        XCTAssertEqual(snapshot.raw, raw)
        XCTAssertNil(snapshot.supportURL)
        XCTAssertEqual(snapshot.channel, "[?rewind=1]private-room")
        XCTAssertEqual(snapshot.socketURL.absoluteString, "wss://example.test/?token=original")
    }
    func testExactDefaultH5SelectsNativeCommunityWithoutSocketOrNavigableSnapshot() throws {
        let marker = "https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community"
        for fields: [String: Any] in [["vsawn76f": marker], ["vsawn76f": marker, "jjgktc1ku": "#{roomId}", "scgbca9e70": "#{webSocketUrl}"]] {
            let raw = try JSONSerialization.data(withJSONObject: ["code": 0, "data": fields])
            XCTAssertNil(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
            XCTAssertThrowsError(try xvgXgL9dC(identity: identity, raw: raw), "The marker must never become a saved or navigable Socket snapshot")
        }
    }

    func testDefaultH5RequiresAnExactTypedAddressInsteadOfOriginOrPrefixMatching() throws {
        let marker = "https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community"
        for value: Any in [marker + "/", " " + marker, marker + " ", marker.replacingOccurrences(of: "#", with: "?"),
                           marker.replacingOccurrences(of: "https:", with: "http:"), marker.replacingOccurrences(of: "kiko-native-community", with: "other"),
                           "https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms", "#{h5Url}", NSNull(), false, 0, [], [:]] {
            let raw = try JSONSerialization.data(withJSONObject: ["code": 0, "data": ["vsawn76f": value]])
            XCTAssertThrowsError(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
        }
    }

    func testDefaultH5DoesNotTurnErrorsOrMalformedResponsesIntoCommunityAccess() throws {
        let marker = "https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community"
        for code: Any in [false, true, "0", 1, -1, NSNull()] {
            let raw = try JSONSerialization.data(withJSONObject: ["code": code, "data": ["vsawn76f": marker]])
            XCTAssertThrowsError(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
        }
        for value: Any in [NSNull(), marker, [], [marker]] {
            let raw = try JSONSerialization.data(withJSONObject: ["code": 0, "data": value])
            XCTAssertThrowsError(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
        }
        for raw in [Data(), Data("not-json".utf8), Data(repeating: 32, count: 262_145)] {
            XCTAssertThrowsError(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
        }
    }

    func testNormalStartupStillRequiresSocketFieldsAndPreservesOriginalBytes() throws {
        for support: Any in ["https://example.test/page", "#{h5Url}", NSNull()] {
            let raw = try payload(["vsawn76f": support])
            let snapshot = try XCTUnwrap(xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw))
            XCTAssertEqual(snapshot.raw, raw)
            XCTAssertEqual(snapshot.identity, identity)
            XCTAssertEqual(snapshot.channel, "[?rewind=1]private-room")
            XCTAssertEqual(snapshot.socketURL.absoluteString, "wss://example.test/?token=original")
        }
    }

    func testInvalidRequiredStartupFieldsAreNeverAccepted() throws {
        for change in [["jjgktc1ku": " "], ["scgbca9e70": "https://example.test"], ["scgbca9e70": "#{webSocketUrl}"], ["jjgktc1ku": "#{roomId}"]] {
            XCTAssertThrowsError(try xvgXgL9dC(identity: identity, raw: payload(change)))
            XCTAssertThrowsError(try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: payload(change)))
        }
        XCTAssertThrowsError(try xvgXgL9dC(identity: identity, raw: JSONSerialization.data(withJSONObject: ["code": false, "data": ["jjgktc1ku": "room", "scgbca9e70": "wss://example.test"]])))
    }
    func testInvitationValuesAndPurchaseStringsRetainContract() {
        for value: Any in ["text", "#{h5Url}", 0, false] {
            XCTAssertNotNil(nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(["event": "ym3jmw2ut", "yo9yurqcd1": value]))
        }
        for value: Any in [NSNull(), "", " \n", [], [:]] {
            XCTAssertNil(nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(["event": "ym3jmw2ut", "yo9yurqcd1": value]))
        }
        let event = nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(["event": "sniy09", "s5qt3ygt": ["i4jerei": " order ", "n4jct9b4": " sku "]])
        guard case .VoiawV1P7Ob(let order, let sku) = event else { return XCTFail("Missing purchase") }
        XCTAssertEqual(order, " order "); XCTAssertEqual(sku, " sku ")
        XCTAssertNil(nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(["event": "sniy09", "s5qt3ygt": ["i4jerei": "valid", "n4jct9b4": 123]]))
    }
    func testOnlyExactRewindPrefixChangesOnRestoreOrReconnect() {
        XCTAssertEqual(pBMmZBS4MgsAp.subscription("[?rewind=1]room", restored: false, confirmed: false), "[?rewind=1]room")
        XCTAssertEqual(pBMmZBS4MgsAp.subscription("[?rewind=1]room", restored: true, confirmed: false), "room")
        XCTAssertEqual(pBMmZBS4MgsAp.subscription("room", restored: true, confirmed: true), "room")
        XCTAssertEqual(pBMmZBS4MgsAp.subscription("[?rewind=10]room", restored: true, confirmed: true), "[?rewind=10]room")
    }

    func testPurchaseDecoderForwardsRawStringsAndPlaceholdersAndRejectsEitherInvalidField() {
        for (order, sku) in [(" \norder\n ", " \nsku\n "), ("#{orderCode}", "#{batchNo}")] {
            let message: [String: Any] = ["event": "sniy09", "s5qt3ygt": ["i4jerei": order, "n4jct9b4": sku]]
            guard case .VoiawV1P7Ob(let actualOrder, let actualSKU) = nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(message) else {
                return XCTFail("Both nonempty raw strings must reach the purchase handler")
            }
            XCTAssertEqual(actualOrder, order); XCTAssertEqual(actualSKU, sku)
        }
        for field in ["i4jerei", "n4jct9b4"] {
            for invalid: Any? in [nil, NSNull(), 0, false, [], [:], "", " \n\t"] {
                var values: [String: Any] = ["i4jerei": "valid-order", "n4jct9b4": "valid-sku"]
                values[field] = invalid
                XCTAssertNil(nlXo2oJbifp5H8uWn9T.QUQ5zno3kjq4Z9xnK15(["event": "sniy09", "s5qt3ygt": values]))
            }
        }
    }
}

@MainActor
private final class EmptyEntryCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ credentials: SessionCredentials) throws {}
    func clear() throws {}
}
