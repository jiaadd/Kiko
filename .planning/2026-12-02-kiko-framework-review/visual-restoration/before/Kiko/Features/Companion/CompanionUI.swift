import UIKit

@MainActor
enum CompanionUI {
    static let pink = UIColor(red: 0.91, green: 0.29, blue: 0.68, alpha: 1)
    static let purple = UIColor(red: 0.47, green: 0.28, blue: 0.89, alpha: 1)
    static let text = UIColor { $0.userInterfaceStyle == .dark ? .white : UIColor(red: 0.12, green: 0.08, blue: 0.23, alpha: 1) }
    static let secondary = UIColor { $0.userInterfaceStyle == .dark ? .white.withAlphaComponent(0.68) : .secondaryLabel }
    static let card = UIColor { $0.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.09) : UIColor.white.withAlphaComponent(0.9) }
    static func label(_ text: String, size: CGFloat = 16, bold: Bool = false) -> UILabel {
        let label = UILabel(); label.text = text; label.numberOfLines = 0; label.textColor = Self.text
        label.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size, weight: bold ? .semibold : .regular))
        label.adjustsFontForContentSizeCategory = true; return label
    }
    static func button(_ title: String, symbol: String? = nil, primary: Bool = true, action: @escaping () -> Void) -> UIButton {
        var c = primary ? UIButton.Configuration.filled() : .tinted(); c.title = title
        c.baseBackgroundColor = primary ? .clear : card; c.baseForegroundColor = primary ? .white : text
        if primary { c.background.customView = CompanionGradientBackground() }
        c.cornerStyle = .capsule; c.contentInsets = .init(top: 13, leading: 17, bottom: 13, trailing: 17)
        if let symbol { c.image = UIImage(systemName: symbol); c.imagePadding = 8 }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() }); b.titleLabel?.adjustsFontForContentSizeCategory = true
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 46).isActive = true; return b
    }
    static func stack(_ views: [UIView], spacing: CGFloat = 16) -> UIStackView {
        let s = UIStackView(arrangedSubviews: views); s.axis = .vertical; s.spacing = spacing; return s
    }
    static func field(_ placeholder: String, value: String = "") -> UITextField {
        let f = AccountTextField(placeholder: placeholder); f.text = value; f.textColor = text
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: secondary])
        f.backgroundColor = card; f.layer.cornerRadius = 16
        f.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true; return f
    }
    static func style(_ name: String, on window: UIWindow?) {
        window?.overrideUserInterfaceStyle = name == "light" ? .light : name == "dark" ? .dark : .unspecified
    }
}

@MainActor
private final class CompanionGradientBackground: UIView {
    private let gradient = CAGradientLayer()
    override init(frame: CGRect) {
        super.init(frame: frame)
        gradient.colors = [UIColor(red: 0.96, green: 0.35, blue: 0.96, alpha: 1).cgColor, CompanionUI.pink.cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0.5); gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradient, at: 0); clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews(); gradient.frame = bounds; layer.cornerRadius = min(bounds.height / 2, 30)
    }
}

@MainActor
final class CompanionBackgroundView: UIView {
    private let gradient = CAGradientLayer()
    override init(frame: CGRect) { super.init(frame: frame); layer.insertSublayer(gradient, at: 0); updateColors() }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); updateColors() }
    private func updateColors() {
        gradient.startPoint = CGPoint(x: 0.1, y: 0); gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.colors = traitCollection.userInterfaceStyle == .dark ? [UIColor(red: 0.055, green: 0.065, blue: 0.14, alpha: 1).cgColor, UIColor(red: 0.10, green: 0.12, blue: 0.22, alpha: 1).cgColor, UIColor(red: 0.27, green: 0.11, blue: 0.37, alpha: 1).cgColor] : [UIColor(red: 0.97, green: 0.94, blue: 1, alpha: 1).cgColor, UIColor(red: 1, green: 0.95, blue: 0.98, alpha: 1).cgColor]
    }
}

/// All remote image sessions are ephemeral. No disk or shared URL cache is used.
@MainActor
final class CompanionImageView: UIImageView {
    private var job: Task<Void, Never>?
    private var epoch = UUID()
    func display(_ url: URL?, placeholder: UIImage? = nil) {
        job?.cancel(); epoch = UUID(); let current = epoch; image = placeholder
        guard let url, url.scheme == "https" else { return }
        job = Task { [weak self] in
            let config = URLSessionConfiguration.ephemeral; config.urlCache = nil; config.httpCookieStorage = nil
            let session = URLSession(configuration: config); defer { session.finishTasksAndInvalidate() }
            do {
                let (data, response) = try await session.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
                guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 12_582_912 else { return }
                let decoded = await Task.detached(priority: .userInitiated) { UIImage(data: data)?.preparingForDisplay() }.value
                guard !Task.isCancelled, let self, self.epoch == current else { return }; self.image = decoded
            } catch { /* A fresh signed link can be obtained by reloading the photo. */ }
        }
    }
    func clear() { job?.cancel(); job = nil; epoch = UUID(); image = nil }
    deinit { job?.cancel() }
}

@MainActor
class CompanionScreen: UIViewController, CommunityScreenLifecycle {
    let content = UIStackView(), scroll = UIScrollView()
    private(set) var ended = false
    private var jobs: [Task<Void, Never>] = []
    override func loadView() { view = CompanionBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.largeTitleDisplayMode = .never
        content.axis = .vertical; content.spacing = 18; content.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false; scroll.alwaysBounceVertical = true; scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll); scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 22), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -22),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 22), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -44)
        ])
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: animated) }
    func task(_ operation: @escaping () async throws -> Void) {
        guard !ended else { return }
        jobs.append(Task { [weak self] in
            do { try await operation() } catch is CancellationError {} catch { guard let self, !self.ended else { return }; self.fail(error) }
        })
    }
    func row(_ title: String, detail: String? = nil, symbol: String? = nil, action: @escaping () -> Void) {
        let b = CompanionUI.button(detail.map { title + "\n" + $0 } ?? title, symbol: symbol, primary: false, action: action)
        b.configuration?.cornerStyle = .large
        b.configuration?.titleAlignment = .leading; b.contentHorizontalAlignment = .leading; content.addArrangedSubview(b)
    }
    func note(_ message: String, accessibilityIdentifier: String? = nil) { let label = CompanionUI.label(message, size: 14); label.textColor = CompanionUI.secondary; label.accessibilityIdentifier = accessibilityIdentifier; content.addArrangedSubview(label) }
    func fail(_ error: Error) { alert("Couldn't complete request", error.localizedDescription) }
    func alert(_ title: String, _ text: String) {
        guard !ended, viewIfLoaded?.window != nil, presentedViewController == nil else { return }
        let a = UIAlertController(title: title, message: text, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true)
    }
    func confirm(_ title: String, _ message: String, actionTitle: String = "Continue", destructive: Bool = false, action: @escaping () -> Void) {
        guard !ended else { return }; let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel)); a.addAction(UIAlertAction(title: actionTitle, style: destructive ? .destructive : .default) { [weak self] _ in guard self?.ended == false else { return }; action() }); present(a, animated: true)
    }
    func refreshCommunityScreen() {}
    func endCommunitySession() {
        ended = true; jobs.forEach { $0.cancel() }; jobs = []
        func clear(_ view: UIView) { (view as? CompanionImageView)?.clear(); view.subviews.forEach(clear) }
        if let view = viewIfLoaded { clear(view) }
    }
    deinit { jobs.forEach { $0.cancel() } }
}
