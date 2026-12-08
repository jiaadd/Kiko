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
    func load(_ url: URL?) {
        // This is only the image already on this view, never a shared response cache.
        if let url, url == representedURL, operation != nil || image != nil { return }
        revision += 1; let version = revision
        operation?.cancel(); operation = nil; image = nil; representedURL = url
        layer.removeAllAnimations(); alpha = 1; progress.stopAnimating()
        guard let url, url.scheme == "https" else { return }
        let dimension = max(bounds.width, bounds.height)
        let pixelLimit = dimension > 0 ? min(2048, max(128, Int(ceil(dimension * max(1, traitCollection.displayScale))))) : 1280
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
    enum Style { case grid, rows }
    private let style: Style
    private var observers: [NSObjectProtocol] = []
    init(style: Style) {
        self.style = style; super.init(frame: .zero)
        backgroundColor = .clear; isUserInteractionEnabled = false; isAccessibilityElement = true
        accessibilityLabel = style == .grid ? "Loading travel moments" : "Loading people"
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
        if style == .grid {
            let columns = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 1 : 2
            let width = (bounds.width - 34 - CGFloat(columns - 1) * 16) / CGFloat(columns)
            let coverHeight = width * 200 / 170, height = coverHeight + 47
            for index in 0..<6 {
                let x = 17 + CGFloat(index % columns) * (width + 16), y = CGFloat(index / columns) * (height + 16)
                guard y < bounds.height else { continue }
                fill(CGRect(x: x, y: y, width: width, height: height), color: .white.withAlphaComponent(0.7), radius: 20)
                fill(CGRect(x: x + 1, y: y + 1, width: width - 2, height: coverHeight - 2), color: PrototypeUI.sky.withAlphaComponent(0.5), radius: 19)
                fill(CGRect(x: x + 12, y: y + coverHeight + 10, width: width * 0.7, height: 8), color: line, radius: 4)
                fill(CGRect(x: x + 12, y: y + coverHeight + 25, width: width * 0.45, height: 7), color: line, radius: 3.5)
            }
        } else {
            for index in 0..<5 {
                let y = 24 + CGFloat(index) * 106
                guard y < bounds.height else { continue }
                fill(CGRect(x: 18, y: y, width: bounds.width - 36, height: 88), color: .white.withAlphaComponent(0.75), radius: 14)
                fill(CGRect(x: 32, y: y + 18, width: 52, height: 52), color: line, radius: 26)
                fill(CGRect(x: 100, y: y + 26, width: max(30, (bounds.width - 145) * 0.7), height: 10), color: line, radius: 5)
                fill(CGRect(x: 100, y: y + 47, width: max(20, (bounds.width - 145) * 0.45), height: 8), color: line, radius: 4)
            }
        }
    }
    private func fill(_ rect: CGRect, color: UIColor, radius: CGFloat) { color.setFill(); UIBezierPath(roundedRect: rect, cornerRadius: radius).fill() }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
}

final class VideoGridCell: UICollectionViewCell {
    static let identifier = "VideoGridCell"
    static func height(for width: CGFloat, captionFont: UIFont) -> CGFloat {
        width * (200.0 / 170.0) + max(47, ceil(captionFont.lineHeight * 2) + 10)
    }
    private let cover = RemoteImageView()
    private let caption = UILabel()
    private let play = UIImageView(image: UIImage(systemName: "play.fill"))
    private let playDisc = UIView()
    private let badge = UILabel()
    private let remove = UIButton(type: .system)
    private let report = UIButton(type: .system)
    var onReport: (() -> Void)?
    var onRemove: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .black; contentView.layer.cornerRadius = 20; contentView.clipsToBounds = true
        cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true; cover.backgroundColor = UIColor(white: 0.88, alpha: 1)
        caption.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: PrototypeUI.font(13))
        caption.adjustsFontForContentSizeCategory = true; caption.numberOfLines = 2; caption.textColor = .white
        playDisc.backgroundColor = UIColor.black.withAlphaComponent(0.3); playDisc.layer.cornerRadius = 20
        play.tintColor = .white; play.contentMode = .scaleAspectFit
        badge.font = PrototypeUI.font(11, bold: true); badge.textColor = .white; badge.backgroundColor = .black.withAlphaComponent(0.65)
        badge.layer.cornerRadius = 7; badge.clipsToBounds = true; badge.numberOfLines = 2
        remove.setTitle("Remove", for: .normal); remove.tintColor = .white; remove.backgroundColor = .black.withAlphaComponent(0.65); remove.layer.cornerRadius = 10
        remove.addAction(UIAction { [weak self] _ in self?.onRemove?() }, for: .touchUpInside)
        report.setImage(UIImage(systemName: "ellipsis"), for: .normal)
        report.tintColor = .white; report.backgroundColor = .black.withAlphaComponent(0.5); report.layer.cornerRadius = 16
        report.accessibilityLabel = "Report post"
        report.addAction(UIAction { [weak self] _ in self?.onReport?() }, for: .touchUpInside)
        [cover, caption, playDisc, badge, remove, report].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview($0) }
        play.translatesAutoresizingMaskIntoConstraints = false; playDisc.addSubview(play)
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: contentView.topAnchor), cover.leadingAnchor.constraint(equalTo: contentView.leadingAnchor), cover.trailingAnchor.constraint(equalTo: contentView.trailingAnchor), cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 200.0 / 170.0),
            caption.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 5), caption.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12), caption.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10), caption.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -5),
            playDisc.centerXAnchor.constraint(equalTo: cover.centerXAnchor), playDisc.centerYAnchor.constraint(equalTo: cover.centerYAnchor), playDisc.widthAnchor.constraint(equalToConstant: 40), playDisc.heightAnchor.constraint(equalToConstant: 40),
            play.centerXAnchor.constraint(equalTo: playDisc.centerXAnchor, constant: 2), play.centerYAnchor.constraint(equalTo: playDisc.centerYAnchor), play.widthAnchor.constraint(equalToConstant: 22), play.heightAnchor.constraint(equalToConstant: 24),
            badge.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: 8), badge.topAnchor.constraint(equalTo: cover.topAnchor, constant: 8), badge.trailingAnchor.constraint(lessThanOrEqualTo: cover.trailingAnchor, constant: -8),
            report.topAnchor.constraint(equalTo: cover.topAnchor, constant: 4), report.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -4),
            report.widthAnchor.constraint(equalToConstant: 44), report.heightAnchor.constraint(equalToConstant: 44),
            remove.centerXAnchor.constraint(equalTo: cover.centerXAnchor), remove.centerYAnchor.constraint(equalTo: cover.centerYAnchor), remove.widthAnchor.constraint(greaterThanOrEqualToConstant: 90), remove.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func prepareForReuse() { super.prepareForReuse(); cover.load(nil); onRemove = nil; onReport = nil }
    func configure(_ video: CommunityVideo, showsReport: Bool = false) {
        report.isHidden = !showsReport || !video.available || video.isOwner
        cover.load(video.available ? video.coverURL : nil)
        caption.text = video.available ? (video.caption?.isEmpty == false ? video.caption : "Travel moment") : "Post unavailable"
        playDisc.isHidden = !video.available; remove.isHidden = video.available
        play.image = UIImage(systemName: video.isPhoto ? "photo.on.rectangle.angled" : "play.fill")
        badge.text = video.available ? (video.statusLabel ?? (video.isPhoto ? "\(video.imageURLs.count) photos" : nil)).map { "  \($0)  " } : nil; badge.isHidden = badge.text == nil
        accessibilityLabel = video.available ? [video.author?.displayName, video.caption, video.destination?.label, video.statusLabel].compactMap { $0 }.joined(separator: ". ") : "Post unavailable"
    }
}

protocol CommunityScreenLifecycle: AnyObject {
    func refreshCommunityScreen()
    func endCommunitySession()
}
