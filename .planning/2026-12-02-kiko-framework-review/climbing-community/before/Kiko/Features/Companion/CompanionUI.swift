import UIKit

@MainActor
enum CompanionUI {
    static let pink = UIColor(red: 1, green: 0.29, blue: 0.67, alpha: 1)
    static let purple = UIColor(red: 0.47, green: 0.28, blue: 0.89, alpha: 1)
    static let text = UIColor { $0.userInterfaceStyle == .dark ? .white : UIColor(red: 0.12, green: 0.08, blue: 0.23, alpha: 1) }
    static let secondary = UIColor { $0.userInterfaceStyle == .dark ? .white.withAlphaComponent(0.68) : .secondaryLabel }
    static let card = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.38, green: 0.40, blue: 0.50, alpha: 0.65) : UIColor(red: 0.89, green: 0.88, blue: 0.93, alpha: 0.95) }
    static func roundedFont(_ size: CGFloat, weight: UIFont.Weight = .heavy) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: size)
    }
    static func heading(_ text: String, size: CGFloat = 32) -> UILabel {
        let label = Self.label(text, size: size, bold: true)
        label.font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: roundedFont(size, weight: .black))
        return label
    }
    static func label(_ text: String, size: CGFloat = 16, bold: Bool = false) -> UILabel {
        let label = UILabel(); label.text = text; label.numberOfLines = 0; label.textColor = Self.text
        label.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size, weight: bold ? .semibold : .regular))
        label.adjustsFontForContentSizeCategory = true; return label
    }
    static func button(_ title: String, symbol: String? = nil, primary: Bool = true, action: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled(); c.title = title
        c.baseBackgroundColor = primary ? .clear : card; c.baseForegroundColor = primary ? .white : text
        if primary { c.background.customView = CompanionGradientBackground() }
        c.cornerStyle = primary ? .capsule : .fixed; c.background.cornerRadius = primary ? 24 : 10
        c.contentInsets = .init(top: 11, leading: 16, bottom: 11, trailing: 16)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes; result.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 15, weight: primary ? .semibold : .regular)); return result
        }
        if let symbol { c.image = UIImage(systemName: symbol); c.imagePadding = 8 }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() }); b.titleLabel?.adjustsFontForContentSizeCategory = true
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true; return b
    }
    static func textButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let b = button(title, primary: false, action: action)
        b.configuration?.baseBackgroundColor = .clear; b.configuration?.baseForegroundColor = secondary
        return b
    }
    static func icon(_ symbol: String, label: String, color: UIColor = .white, background: UIColor = .black.withAlphaComponent(0.28), action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)), for: .normal)
        b.tintColor = color; b.backgroundColor = background; b.layer.cornerRadius = 22; b.accessibilityLabel = label
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 44), b.heightAnchor.constraint(equalToConstant: 44)])
        return b
    }
    static func stack(_ views: [UIView], spacing: CGFloat = 16) -> UIStackView {
        let s = UIStackView(arrangedSubviews: views); s.axis = .vertical; s.spacing = spacing; return s
    }
    static func inset(_ child: UIView, in host: UIView, padding: UIEdgeInsets) {
        child.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(child)
        NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo: host.topAnchor, constant: padding.top), child.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -padding.bottom), child.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: padding.left), child.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -padding.right)])
    }
    static func panel(_ views: [UIView], spacing: CGFloat = 16) -> UIStackView {
        let stack = Self.stack(views, spacing: spacing); stack.backgroundColor = card; stack.layer.cornerRadius = 14
        stack.isLayoutMarginsRelativeArrangement = true; stack.layoutMargins = .init(top: 16, left: 18, bottom: 16, right: 18); return stack
    }
    static func rule() -> UIView {
        let line = UIView(); line.backgroundColor = secondary.withAlphaComponent(0.18); line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true; return line
    }
    static func field(_ placeholder: String, value: String = "") -> UITextField {
        let f = AccountTextField(placeholder: placeholder); f.text = value; f.textColor = text
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: secondary])
        f.backgroundColor = card; f.layer.cornerRadius = 10; f.layer.borderWidth = 0.5
        f.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        f.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true; return f
    }
    static func style(_ name: String, on window: UIWindow?) {
        window?.overrideUserInterfaceStyle = name == "light" ? .light : name == "dark" ? .dark : .unspecified
    }
    static func configureNavigation(_ navigation: UINavigationController?) {
        let appearance = UINavigationBarAppearance(); appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: text, .font: UIFont.systemFont(ofSize: 16, weight: .medium)]
        navigation?.navigationBar.standardAppearance = appearance; navigation?.navigationBar.scrollEdgeAppearance = appearance
        navigation?.navigationBar.compactAppearance = appearance; navigation?.navigationBar.tintColor = text
    }
    static func barItem(_ view: UIView) -> UIBarButtonItem {
        let item = UIBarButtonItem(customView: view)
        if #available(iOS 26.0, *) { item.hidesSharedBackground = true }
        return item
    }
}

@MainActor
final class CompanionGradientBackground: UIView {
    private let gradient = CAGradientLayer()
    override init(frame: CGRect) {
        super.init(frame: frame)
        gradient.colors = [UIColor(red: 1, green: 0.43, blue: 1, alpha: 1).cgColor, CompanionUI.pink.cgColor]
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
    var isPlain = false { didSet { gradient.isHidden = isPlain } }
    override init(frame: CGRect) { super.init(frame: frame); layer.insertSublayer(gradient, at: 0); updateColors() }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); updateColors() }
    private func updateColors() {
        gradient.startPoint = CGPoint(x: 0, y: 0.25); gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.locations = [0, 0.58, 1]
        gradient.colors = traitCollection.userInterfaceStyle == .dark ? [UIColor(red: 0.055, green: 0.068, blue: 0.15, alpha: 1).cgColor, UIColor(red: 0.11, green: 0.15, blue: 0.26, alpha: 1).cgColor, UIColor(red: 0.29, green: 0.11, blue: 0.38, alpha: 1).cgColor] : [UIColor(red: 0.96, green: 0.94, blue: 1, alpha: 1).cgColor, UIColor(red: 0.97, green: 0.95, blue: 1, alpha: 1).cgColor, UIColor(red: 0.91, green: 0.83, blue: 0.97, alpha: 1).cgColor]
    }
}

@MainActor
final class CompanionSheetNavigationController: UINavigationController {
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if presentingViewController == nil { viewControllers.forEach { ($0 as? CommunityScreenLifecycle)?.endCommunitySession() } }
    }
}

/// Soft edges let the supplied 18+ illustration blend into the live gradient.
@MainActor
final class CompanionSoftArtworkView: UIImageView {
    private let fade = CAGradientLayer()
    override init(image: UIImage?) {
        super.init(image: image); contentMode = .scaleAspectFit
        fade.type = .radial; fade.startPoint = CGPoint(x: 0.5, y: 0.5); fade.endPoint = CGPoint(x: 1, y: 1)
        fade.colors = [UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor]; fade.locations = [0, 0.38, 0.84]; layer.mask = fade
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); fade.frame = bounds }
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
    private var scrollBottom: NSLayoutConstraint?
    override func loadView() { view = CompanionBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.largeTitleDisplayMode = .never
        content.axis = .vertical; content.spacing = 18; content.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false; scroll.alwaysBounceVertical = true; scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll); scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        scrollBottom = scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor); scrollBottom?.isActive = true
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: animated)
        CompanionUI.configureNavigation(navigationController)
        if (navigationController?.viewControllers.count ?? 0) > 1 {
            let back = CompanionUI.icon("arrow.uturn.backward", label: "Back", color: CompanionUI.text) { [weak self] in self?.navigationController?.popViewController(animated: true) }
            navigationItem.leftBarButtonItem = CompanionUI.barItem(back)
        }
    }
    func pinAction(_ footer: UIView) {
        footer.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(footer); scrollBottom?.isActive = false
        scrollBottom = scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -14); scrollBottom?.isActive = true
        NSLayoutConstraint.activate([footer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16), footer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16), footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -14)])
    }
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
