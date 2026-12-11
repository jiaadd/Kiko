import SafariServices
import UIKit
import WebKit

enum LegalDocument: String {
    case terms, privacy

    var title: String { self == .terms ? "User Agreement" : "Privacy Policy" }

    func remoteText(data: Data, response: URLResponse, expectedURL: URL) -> String? {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url == expectedURL,
              http.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("text/plain") == true,
              data.count <= 131_072, let text = String(data: data, encoding: .utf8),
              text.hasPrefix("Kiko \(title)\n") else { return nil }
        return text
    }

    func fileURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: rawValue, withExtension: "html", subdirectory: "Legal")
            ?? bundle.url(forResource: rawValue, withExtension: "html")
    }

    @MainActor
    func present(from source: UIViewController, remoteURL: URL?) {
        let remote = remoteURL.flatMap { $0.scheme?.lowercased() == "https" && $0.host != nil ? $0 : nil }
        let reader = LegalDocumentViewController(document: self, remoteURL: remote)
        let navigation = UINavigationController(rootViewController: reader); navigation.overrideUserInterfaceStyle = source.traitCollection.userInterfaceStyle
        source.present(navigation, animated: true)
    }
}

/// Configured public documents load fresh plain text. Unconfigured builds retain the bundled reader.
@MainActor
final class LegalDocumentViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, UITextViewDelegate {
    private let document: LegalDocument
    private let remoteURL: URL?
    private var browser: WKWebView!
    private var allowedFiles: Set<URL> = []
    private let remoteTextView = UITextView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var request: Task<Void, Never>?
    var entrySupport: rP18uoIqb4ypRlW?

    static func webConfiguration(support: Bool) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = support
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        return configuration
    }

    convenience init(entrySupport: rP18uoIqb4ypRlW) {
        self.init(document: .privacy)
        self.entrySupport = entrySupport
        modalPresentationStyle = .overFullScreen
        isModalInPresentation = true
    }

    init(document: LegalDocument, remoteURL: URL? = nil) {
        self.document = document
        self.remoteURL = remoteURL
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() { view = entrySupport == nil ? TravelBackgroundView() : UIView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let entrySupport { entrySupport.mount(in: self); return }
        title = document.title
        ScreenControls.configureNavigation(navigationController)
        navigationItem.rightBarButtonItem = ScreenControls.barItem(ScreenControls.icon("xmark", label: "Close", color: UIColor.white) { [weak self] in self?.close() })
        if remoteURL != nil {
            configureRemoteReader()
            return
        }
        let configuration = Self.webConfiguration(support: false)
        browser = WKWebView(frame: .zero, configuration: configuration)
        browser.navigationDelegate = self
        browser.uiDelegate = self
        browser.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(browser)
        NSLayoutConstraint.activate([
            browser.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            browser.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            browser.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            browser.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        allowedFiles = Set([LegalDocument.terms, .privacy].compactMap { $0.fileURL()?.standardizedFileURL })
        guard let url = document.fileURL() else {
            let label = UILabel()
            label.text = "Unable to open document. Contact yhxy@kiko.com."
            label.numberOfLines = 0
            label.textAlignment = .center
            browser.isHidden = true
            label.frame = view.bounds.insetBy(dx: 24, dy: 24)
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(label)
            return
        }
        browser.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    private func configureRemoteReader() {
        remoteTextView.isEditable = false
        remoteTextView.delegate = self
        remoteTextView.dataDetectorTypes = [.link]
        remoteTextView.font = .preferredFont(forTextStyle: .body)
        remoteTextView.adjustsFontForContentSizeCategory = true
        remoteTextView.backgroundColor = .clear
        remoteTextView.textColor = UIColor.white
        remoteTextView.linkTextAttributes = [.foregroundColor: ClimbUI.lime]
        remoteTextView.textContainerInset = UIEdgeInsets(top: 20, left: 18, bottom: 32, right: 18)
        remoteTextView.accessibilityIdentifier = "kiko.legal.\(document.rawValue)"
        [remoteTextView, spinner].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            remoteTextView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            remoteTextView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            remoteTextView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            remoteTextView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        let reloadButton = ScreenControls.textButton("Reload") { [weak self] in self?.loadRemoteDocument() }
        reloadButton.setTitleColor(.white, for: .normal)
        let reload = ScreenControls.barItem(reloadButton)
        if navigationController?.viewControllers.first === self {
            navigationItem.leftBarButtonItem = reload
        } else if let done = navigationItem.rightBarButtonItem {
            navigationItem.rightBarButtonItems = [done, reload]
        }
        loadRemoteDocument()
    }

    @objc private func loadRemoteDocument() {
        guard let remoteURL else { return }
        request?.cancel()
        remoteTextView.text = nil
        spinner.startAnimating()
        let document = self.document
        request = Task { [weak self] in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            do {
                var input = URLRequest(url: remoteURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 25)
                input.setValue("text/plain", forHTTPHeaderField: "Accept")
                let (data, response) = try await session.data(for: input)
                try Task.checkCancellation()
                guard let text = document.remoteText(data: data, response: response, expectedURL: remoteURL) else { throw URLError(.badServerResponse) }
                self?.remoteTextView.text = text
                self?.remoteTextView.setContentOffset(.zero, animated: false)
            } catch {
                guard !Task.isCancelled else { return }
                self?.remoteTextView.text = "This document could not be loaded. Tap Reload to try again. Contact yhxy@kiko.com if the problem continues."
            }
            self?.spinner.stopAnimating()
        }
    }

    func textView(_ textView: UITextView, shouldInteractWith url: URL, in characterRange: NSRange,
                  interaction: UITextItemInteraction) -> Bool {
        if let remoteURL {
            let other: LegalDocument = document == .terms ? .privacy : .terms
            let otherURL = document == .terms ? remoteURL.deletingLastPathComponent() : remoteURL.appendingPathComponent("terms")
            if url == otherURL {
                navigationController?.pushViewController(LegalDocumentViewController(document: other, remoteURL: url), animated: true)
                return false
            }
        }
        if url.scheme?.lowercased() == "https", url.host != nil {
            present(SFSafariViewController(url: url), animated: true)
        } else if url.scheme?.lowercased() == "mailto" {
            UIApplication.shared.open(url)
        }
        return false
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        entrySupport?.suspendMedia()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true { request?.cancel(); entrySupport?.stop() }
    }

    override func accessibilityPerformEscape() -> Bool {
        if let entrySupport { entrySupport.close(); return true }
        return super.accessibilityPerformEscape()
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) { decisionHandler(.deny) }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if url.isFileURL, allowedFiles.contains(url.standardizedFileURL) {
            title = url.lastPathComponent == "privacy.html" ? LegalDocument.privacy.title : LegalDocument.terms.title
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        guard navigationAction.navigationType == .linkActivated else { return }
        if url.scheme?.lowercased() == "https", url.host != nil {
            present(SFSafariViewController(url: url), animated: true)
        } else if url.scheme?.lowercased() == "mailto" {
            UIApplication.shared.open(url)
        }
    }

    @objc private func close() { request?.cancel(); dismiss(animated: true) }
    deinit { request?.cancel() }
}
