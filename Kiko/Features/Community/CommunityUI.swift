import UIKit
import ImageIO

extension UIViewController {
    func communityError(_ error: Error) {
        if error is CancellationError || (error as? AccountError) == .superseded { return }
        communityNotice("Couldn't continue", (error as? AccountError)?.errorDescription ?? "Check your connection and try again.")
    }
    func communityNotice(_ title: String, _ message: String? = nil) {
        guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

final class RemoteImageView: UIImageView {
    typealias Loader = @MainActor (URLRequest) async throws -> (Data, URLResponse)
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.httpCookieStorage = nil; config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 20; config.timeoutIntervalForResource = 25
        return URLSession(configuration: config)
    }()
    private var operation: Task<Void, Never>?
    private var representedURL: URL?
    private var revision = 0
    private let progress = UIActivityIndicatorView(style: .medium)
    private let loader: Loader
    var activeRequest: Task<Void, Never>? { operation }
    init(loader: Loader? = nil) {
        self.loader = loader ?? { request in try await RemoteImageView.session.data(for: request) }
        super.init(frame: .zero)
        progress.color = PrototypeUI.blue; progress.hidesWhenStopped = true
        progress.isAccessibilityElement = false; progress.isUserInteractionEnabled = false
        progress.translatesAutoresizingMaskIntoConstraints = false; addSubview(progress)
        NSLayoutConstraint.activate([progress.centerXAnchor.constraint(equalTo: centerXAnchor), progress.centerYAnchor.constraint(equalTo: centerYAnchor)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func load(_ url: URL?, maximumPixelSize: Int? = nil) {
        // This is only the image already on this view, never a shared response cache.
        if let url, url == representedURL, operation != nil || image != nil { return }
        revision += 1; let version = revision
        operation?.cancel(); operation = nil; image = nil; representedURL = url
        layer.removeAllAnimations(); alpha = 1; progress.stopAnimating()
        guard let url, url.scheme == "https" else { return }
        let dimension = max(bounds.width, bounds.height)
        let pixelLimit = maximumPixelSize.map { min(2048, max(64, $0)) } ?? (dimension > 0 ? min(2048, max(128, Int(ceil(dimension * max(1, traitCollection.displayScale))))) : 1280)
        let loader = loader
        progress.startAnimating()
        operation = Task { [weak self] in
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
                let (data, response) = try await loader(request)
                try Task.checkCancellation()
                guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                      data.count <= 8 * 1024 * 1024 else { throw AccountError.invalidResponse }
                // ImageIO creates a bounded, eagerly decoded thumbnail away from the UI actor.
                let decoded = await Task.detached(priority: .userInitiated) { Self.decode(data, pixelLimit: pixelLimit) }.value
                try Task.checkCancellation()
                guard let self, version == self.revision else { return }
                self.operation = nil; self.progress.stopAnimating()
                guard let decoded else { return }
                let image = UIImage(cgImage: decoded)
                self.image = image
                if self.window != nil, !UIAccessibility.isReduceMotionEnabled {
                    self.alpha = 0
                    // Animate opacity without a transition snapshot retaining an old image on reuse.
                    UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.alpha = 1 }
                }
            } catch {
                guard !Task.isCancelled, let self, version == self.revision else { return }
                self.operation = nil; self.progress.stopAnimating()
                // No failed result is retained; a retry/server refresh can request this URL again.
            }
        }
    }
    nonisolated private static func decode(_ data: Data, pixelLimit: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                      kCGImageSourceCreateThumbnailWithTransform: true,
                                      kCGImageSourceThumbnailMaxPixelSize: pixelLimit,
                                      kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
    deinit { operation?.cancel() }
}

/// Layout-only placeholders, with no user data and no stored response.
final class ContentLoadingView: UIView {
    private var observers: [NSObjectProtocol] = []
    init() {
        super.init(frame: .zero)
        backgroundColor = .clear; isUserInteractionEnabled = false; isAccessibilityElement = true
        accessibilityLabel = "Loading people"
        accessibilityTraits = .staticText
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                Task { @MainActor in self?.updateAnimation(paused: note.name == UIApplication.willResignActiveNotification) }
            })
        }
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func didMoveToWindow() { super.didMoveToWindow(); updateAnimation() }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); setNeedsDisplay() }
    private func updateAnimation(paused: Bool = false) {
        layer.removeAnimation(forKey: "loadingPulse")
        guard window != nil, !paused, UIApplication.shared.applicationState == .active, !UIAccessibility.isReduceMotionEnabled else { return }
        let pulse = CABasicAnimation(keyPath: "opacity"); pulse.fromValue = 1; pulse.toValue = 0.55
        pulse.duration = 0.9; pulse.autoreverses = true; pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(pulse, forKey: "loadingPulse")
    }
    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard bounds.width > 34 else { return }
        let line = PrototypeUI.blue.withAlphaComponent(0.13)
        for index in 0..<5 {
            let y = 24 + CGFloat(index) * 106
            guard y < bounds.height else { continue }
            fill(CGRect(x: 18, y: y, width: bounds.width - 36, height: 88), color: .white.withAlphaComponent(0.75), radius: 14)
            fill(CGRect(x: 32, y: y + 18, width: 52, height: 52), color: line, radius: 26)
            fill(CGRect(x: 100, y: y + 26, width: max(30, (bounds.width - 145) * 0.7), height: 10), color: line, radius: 5)
            fill(CGRect(x: 100, y: y + 47, width: max(20, (bounds.width - 145) * 0.45), height: 8), color: line, radius: 4)
        }
    
    }
    private func fill(_ rect: CGRect, color: UIColor, radius: CGFloat) { color.setFill(); UIBezierPath(roundedRect: rect, cornerRadius: radius).fill() }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
}

protocol CommunityScreenLifecycle: AnyObject {
    func refreshCommunityScreen()
    func endCommunitySession()
}
