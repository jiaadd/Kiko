import UIKit
import WebKit
import AVFoundation
import MessageUI

/// Purpose adapter for the existing LegalDocumentViewController web host/factory.
@MainActor
final class rP18uoIqb4ypRlW: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, MFMailComposeViewControllerDelegate {
    private final class WeakBridge: NSObject, WKScriptMessageHandler {
        weak var target: rP18uoIqb4ypRlW?
        init(_ target: rP18uoIqb4ypRlW) { self.target = target }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) { target?.userContentController(userContentController, didReceive: message) }
    }
    private let supportURL: URL?
    private let isCurrent: () -> Bool
    private let allowsClose: Bool
    private var index: URL?
    private var document = UUID()
    private var localAllowed = false
    private var ended = false
    private var ready = false
    private var currentNavigation: WKNavigation?
    private weak var owner: UIViewController?
    private var browser: WKWebView?
    private let spinner = UIActivityIndicatorView(style: .large)
    private var mailDocument: UUID?
    private var permissionRequests = 0
    var onReady: (() -> Void)?
    var onFailure: (() -> Void)?
    var onClose: (() -> Void)?
    var showsOwnLoading = true
    func underlyingLoadingEnded() { showsOwnLoading = true; spinner.isHidden = !spinner.isAnimating }

    init(supportURL: URL?, allowsClose: Bool = true, isCurrent: @escaping () -> Bool) {
        self.supportURL = supportURL; self.allowsClose = allowsClose; self.isCurrent = isCurrent
    }
    func mount(in owner: UIViewController) {
        guard !ended, browser == nil else { return }
        self.owner = owner
        NotificationCenter.default.addObserver(self, selector: #selector(resignedActive), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(suspendMedia), name: UIApplication.didEnterBackgroundNotification, object: nil)
        owner.view.backgroundColor = .clear
        let configuration = LegalDocumentViewController.webConfiguration(support: true)
        let bridge = WeakBridge(self)
        configuration.userContentController.add(bridge, name: "entryClose")
        configuration.userContentController.add(bridge, name: "Close")
        configuration.userContentController.add(bridge, name: "entryFeedback")
        let browser = WKWebView(frame: .zero, configuration: configuration)
        self.browser = browser; browser.navigationDelegate = self; browser.uiDelegate = self
        // Online B pages use WebKit history for edge-back navigation.
        browser.allowsBackForwardNavigationGestures = supportURL != nil; browser.isOpaque = false
        browser.backgroundColor = .clear; browser.scrollView.backgroundColor = .clear
        browser.translatesAutoresizingMaskIntoConstraints = false; owner.view.addSubview(browser)
        spinner.translatesAutoresizingMaskIntoConstraints = false; spinner.color = .white; owner.view.addSubview(spinner)
        NSLayoutConstraint.activate([
            browser.topAnchor.constraint(equalTo: owner.view.topAnchor), browser.bottomAnchor.constraint(equalTo: owner.view.bottomAnchor),
            browser.leadingAnchor.constraint(equalTo: owner.view.leadingAnchor), browser.trailingAnchor.constraint(equalTo: owner.view.trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: owner.view.centerXAnchor), spinner.centerYAnchor.constraint(equalTo: owner.view.centerYAnchor)
        ])
        spinner.startAnimating(); spinner.isHidden = !showsOwnLoading
        do {
            let file = try LKJfiDY3X.prepare(supportURL: supportURL); index = file
            currentNavigation = browser.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        } catch { spinner.stopAnimating(); onFailure?() }
    }
    func retryMainDocument() {
        guard !ended, isCurrent(), let browser, let index else { return }
        ready = false; spinner.startAnimating(); spinner.isHidden = !showsOwnLoading; localAllowed = false; document = UUID()
        currentNavigation = browser.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
    }
    func stop() {
        guard !ended else { return }
        suspendMedia()
        ended = true; localAllowed = false; document = UUID()
        NotificationCenter.default.removeObserver(self)
        spinner.stopAnimating()
        browser?.stopLoading(); browser?.loadHTMLString("", baseURL: nil)
        browser?.navigationDelegate = nil; browser?.uiDelegate = nil
        browser?.configuration.userContentController.removeScriptMessageHandler(forName: "entryClose")
        browser?.configuration.userContentController.removeScriptMessageHandler(forName: "Close")
        browser?.configuration.userContentController.removeScriptMessageHandler(forName: "entryFeedback")
        browser?.removeFromSuperview(); browser = nil
        if let index { LKJfiDY3X.remove(index) }; index = nil
    }
    @objc func suspendMedia() {
        if localAllowed { browser?.evaluateJavaScript("window.kikoCleanup?.()", completionHandler: nil) }
        browser?.setCameraCaptureState(.none, completionHandler: nil)
        browser?.setMicrophoneCaptureState(.none, completionHandler: nil)
        browser?.pauseAllMediaPlayback(completionHandler: nil)
    }
    @objc private func resignedActive() {
        // The system authorization panel itself briefly deactivates the app.
        if permissionRequests == 0 { suspendMedia() }
    }
    func close() {
        guard !ended, isCurrent(), allowsClose else { return }
        stop(); onClose?()
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard !ended, isCurrent() else { return }
        currentNavigation = navigation; document = UUID(); localAllowed = false
        spinner.startAnimating(); spinner.isHidden = !showsOwnLoading
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !ended, isCurrent(), currentNavigation === navigation else { return }
        localAllowed = webView.url?.standardizedFileURL == index?.standardizedFileURL && webView.url?.isFileURL == true
        // The bundled transition document stays invisible when an online URL is configured.
        if localAllowed, supportURL != nil { return }
        documentReady()
    }
    private func documentReady() {
        spinner.stopAnimating()
        if !ready { ready = true; onReady?() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(navigation) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(navigation) }
    private func failed(_ navigation: WKNavigation?) {
        guard !ended, isCurrent(), currentNavigation === navigation else { return }
        documentFailed()
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard !ended, isCurrent(), webView === browser else { return }
        documentFailed()
    }
    private func documentFailed() {
        suspendMedia(); localAllowed = false; document = UUID(); ready = false; spinner.stopAnimating()
        onFailure?()
    }

    static func allowsCapture(configured: URL?, document: URL?, frame: URL?, local: URL?,
                              scheme: String, host: String, port: Int) -> Bool {
        guard let document, let frame else { return false }
        if scheme == "file", let local, document.isFileURL, frame.isFileURL {
            return document.standardizedFileURL == local.standardizedFileURL && frame.standardizedFileURL == local.standardizedFileURL
        }
        guard let configured, configured.scheme?.lowercased() == "https", scheme.lowercased() == "https",
              let expectedHost = configured.host?.lowercased(), host.lowercased() == expectedHost,
              (port == 0 ? 443 : port) == (configured.port ?? 443) else { return false }
        let expectedPort = configured.port ?? 443
        for candidate in [document, frame] {
            guard candidate.scheme?.lowercased() == "https", candidate.host?.lowercased() == expectedHost,
                  (candidate.port ?? 443) == expectedPort, candidate.user == nil, candidate.password == nil else { return false }
        }
        return true
    }
    func webViewDidClose(_ webView: WKWebView) { close() }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard !ended, isCurrent(), navigationAction.targetFrame == nil else { return nil }
        webView.load(navigationAction.request); return nil
    }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        guard !ended, isCurrent(), webView === browser else { decisionHandler(.deny); return }
        let devices: [AVMediaType]
        switch type {
        case .camera: devices = [.video]
        case .microphone: devices = [.audio]
        case .cameraAndMicrophone: devices = [.video, .audio]
        @unknown default: decisionHandler(.deny); return
        }
        permissionRequests += 1
        Task { @MainActor in
            defer { permissionRequests -= 1 }
            var allowed = true
            for device in devices {
                let result: Bool
                switch AVCaptureDevice.authorizationStatus(for: device) {
                case .authorized: result = true
                case .notDetermined: result = await AVCaptureDevice.requestAccess(for: device)
                default: result = false
                }
                allowed = allowed && result
            }
            let stillCurrent = !ended && isCurrent() && browser === webView
            decisionHandler(allowed && stillCurrent ? .grant : .deny)
        }
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard !ended, isCurrent(), message.webView === browser, message.frameInfo.isMainFrame else { return }
        if message.name == "entryClose" {
            guard localAllowed, let index,
                  message.frameInfo.request.url?.standardizedFileURL == index.standardizedFileURL,
                  browser?.url?.standardizedFileURL == index.standardizedFileURL else { return }
            close(); return
        }
        if message.name == "Close" {
            guard let browser,
                  Self.allowsCapture(configured: supportURL, document: browser.url, frame: message.frameInfo.request.url,
                                     local: localAllowed ? index : nil,
                                     scheme: message.frameInfo.securityOrigin.protocol,
                                     host: message.frameInfo.securityOrigin.host,
                                     port: message.frameInfo.securityOrigin.port) else { return }
            close(); return
        }
        guard message.name == "entryFeedback", localAllowed, let index,
              message.frameInfo.request.url?.standardizedFileURL == index.standardizedFileURL,
              browser?.url?.standardizedFileURL == index.standardizedFileURL,
              let body = message.body as? [String: Any], let text = body["message"] as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 5000,
              let attachments = body["attachments"] as? [[String: String]], attachments.count <= 3,
              owner?.presentedViewController == nil else { return }
        var files: [(String, String, Data)] = []; var size = 0
        for file in attachments {
            guard let name = file["name"], !name.isEmpty, name.count <= 200, !name.contains("/"), !name.contains("\\"),
                  let type = file["type"], ["image/", "video/", "audio/"].contains(where: { type.hasPrefix($0) }) || type == "application/pdf",
                  let encoded = file["data"], encoded.utf8.count <= 14_000_000, let data = Data(base64Encoded: encoded), !data.isEmpty else { result("An attachment could not be read."); return }
            size += data.count; guard size <= 10 * 1024 * 1024 else { result("Attachments exceed 10 MB."); return }
            files.append((name, type, data))
        }
        guard MFMailComposeViewController.canSendMail() else { result("Mail is not configured on this device. Contact yhxy@kiko.com from your email app."); return }
        suspendMedia()
        let mail = MFMailComposeViewController(); mail.mailComposeDelegate = self
        mail.setToRecipients(["yhxy@kiko.com"]); mail.setSubject("Kiko support"); mail.setMessageBody(text, isHTML: false)
        files.forEach { mail.addAttachmentData($0.2, mimeType: $0.1, fileName: $0.0) }
        mailDocument = document; owner?.present(mail, animated: true)
    }
    private func result(_ message: String) {
        guard !ended, isCurrent(), localAllowed, let bytes = try? JSONSerialization.data(withJSONObject: [message]),
              let json = String(data: bytes, encoding: .utf8) else { return }
        browser?.evaluateJavaScript("window.kikoNativeResult?.(\(json)[0])", completionHandler: nil)
    }
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
        guard mailDocument == document else { return }; mailDocument = nil
        switch result {
        case .sent: self.result("Your feedback was handed to Mail for sending.")
        case .saved: self.result("Your email draft was saved in Mail.")
        case .cancelled: self.result("Sending was canceled.")
        default: self.result("Your email could not be sent. Please try again.")
        }
    }
}
