import UIKit
import SafariServices

/// Account pages keep native controls and crop only the illustration out of the supplied artwork.
@MainActor
class AccountCanvasViewController: FormViewController {
    private let accountScroll = UIScrollView()
    private var accountBack: UIButton?
    var cancelAction: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        // Replace the shared form geometry, retaining its validation, busy and alert behavior.
        content.removeFromSuperview()
        view.subviews.forEach { $0.removeFromSuperview() }
        accountScroll.translatesAutoresizingMaskIntoConstraints = false
        accountScroll.keyboardDismissMode = .interactive
        accountScroll.alwaysBounceVertical = true
        accountScroll.showsVerticalScrollIndicator = false
        content.spacing = 20
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(accountScroll)
        accountScroll.addSubview(content)
        NSLayoutConstraint.activate([
            accountScroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            accountScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            accountScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            accountScroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.topAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.topAnchor, constant: 12),
            content.leadingAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.leadingAnchor, constant: 19),
            content.trailingAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.trailingAnchor, constant: -19),
            content.bottomAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.bottomAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: accountScroll.frameLayoutGuide.widthAnchor, constant: -38)
        ])
        let header = UIView()
        header.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let brand = UILabel()
        brand.text = ""
        brand.font = PrototypeUI.font(19, bold: true)
        brand.textColor = CompanionUI.text
        brand.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(brand)
        NSLayoutConstraint.activate([
            brand.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            brand.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        if cancelAction != nil || (navigationController?.viewControllers.count ?? 0) > 1 {
            let back = CompanionUI.icon("arrow.uturn.backward", label: "Back") { [weak self] in
                guard let self, !self.isBusy else { return }
                if let cancel = self.cancelAction { cancel() }
                else { self.navigationController?.popViewController(animated: true) }
            }
            back.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(back)
            NSLayoutConstraint.activate([
                back.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: -10),
                back.centerYAnchor.constraint(equalTo: header.centerYAnchor)
            ])
            accountBack = back
        }
        content.addArrangedSubview(header)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func setBusy(_ busy: Bool, button: UIButton) {
        super.setBusy(busy, button: button)
        accountBack?.isEnabled = !busy
    }

    func addAccountBackdrop(_ backdrop: UIView) {
        // Append above TravelBackgroundView's gradient layer, then restore native controls
        // to the front. Inserting at subview index zero can sit below that opaque layer.
        view.addSubview(backdrop)
        view.bringSubviewToFront(accountScroll)
    }

    func addAccountIntro(title: String, message: String) {
        let space = UIView(); space.heightAnchor.constraint(equalToConstant: 18).isActive = true; content.addArrangedSubview(space)
        let heading = CompanionUI.heading(title == "Log in" ? "Don't lose her" : title, size: 32)
        heading.textAlignment = .left
        heading.textColor = CompanionUI.text
        content.addArrangedSubview(heading)
        if title == "Log in" { content.setCustomSpacing(36, after: heading); return }
        let body = Self.caption(message)
        content.addArrangedSubview(body)
        content.setCustomSpacing(30, after: body)
    }

    static func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15))
        label.adjustsFontForContentSizeCategory = true
        label.textColor = CompanionUI.secondary
        label.numberOfLines = 0
        label.textAlignment = .left
        return label
    }

    static func style(_ field: AccountTextField) {
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17))
        field.attributedPlaceholder = NSAttributedString(string: field.placeholder ?? "", attributes: [.foregroundColor: CompanionUI.secondary])
        (field.rightView as? UIButton)?.tintColor = CompanionUI.text
        field.backgroundColor = CompanionUI.card
        field.textColor = CompanionUI.text
        field.layer.cornerRadius = 12
        field.layer.borderWidth = 0
    }

    static func capsule(_ title: String) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.baseBackgroundColor = .clear
        configuration.background.customView = CompanionGradientBackground()
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 24, bottom: 15, trailing: 24)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            return result
        }
        let button = UIButton(configuration: configuration)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        return button
    }

    static func textButton(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(CompanionUI.text, for: .normal)
        button.titleLabel?.font = PrototypeUI.font(15)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }
}

/// Transparent illustration keeps the native account gradient continuous.
final class AccountPlanetView: UIView {
    private let artwork: UIImageView
    private let aspect: CGFloat
    init() {
        let image = UIImage(named: "AccountWelcomePlanetClean")
        artwork = UIImageView(image: image)
        aspect = image.map { $0.size.height / max($0.size.width, 1) } ?? 1
        super.init(frame: .zero)
        isAccessibilityElement = false
        artwork.isAccessibilityElement = false
        artwork.layer.contentsGravity = .resize
        artwork.clipsToBounds = true
        addSubview(artwork)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        let width = min(bounds.width, bounds.height / aspect)
        artwork.frame = CGRect(x: (bounds.width - width) / 2, y: (bounds.height - width * aspect) / 2, width: width, height: width * aspect)
    }
}

/// Continuous illustration with baked source UI removed in sibling artwork assets.
/// All text, pagination and buttons remain native foreground views.
final class AccountOnboardingBackdropView: UIView {
    private let scene: UIImageView

    init(page: Int) {
        scene = UIImageView(image: UIImage(named: "AccountOnboarding\(page + 1)Clean"))
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        scene.contentMode = .scaleToFill
        addSubview(scene)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // One full image avoids the native-gradient/crop seam and rectangular UI patches.
        scene.frame = bounds
    }
}

final class WelcomeViewController: AccountCanvasViewController {
    private let configuration: AppConfiguration
    var onLogin: (() -> Void)?
    private var onboardingPage = 0
    private let pageControl = UIPageControl()
    private var onboardingBackdrop: AccountOnboardingBackdropView?
    private var onboardingPageHeight: NSLayoutConstraint?
    private weak var rootNoticeLabel: UILabel?

    init(configuration: AppConfiguration) { self.configuration = configuration; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let forward = UISwipeGestureRecognizer(target: self, action: #selector(swipeForward))
        forward.direction = .left
        let backward = UISwipeGestureRecognizer(target: self, action: #selector(swipeBackward))
        backward.direction = .right
        view.addGestureRecognizer(forward)
        view.addGestureRecognizer(backward)
        pageControl.numberOfPages = 3
        pageControl.pageIndicatorTintColor = UIColor.black.withAlphaComponent(0.15)
        pageControl.currentPageIndicatorTintColor = PrototypeUI.blue
        pageControl.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.onboardingPage = self.pageControl.currentPage
            self.showOnboarding()
        }, for: .valueChanged)
        showOnboarding()
    }

    func addRootNotice(_ label: UILabel) {
        rootNoticeLabel = label
        content.insertArrangedSubview(label, at: 0)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let onboardingPageHeight else { return }
        let noticeHeight = rootNoticeLabel?.superview === content ? (rootNoticeLabel?.bounds.height ?? 0) : 0
        // The scroll view has 12 pt above and 20 pt below its stack. The original
        // -32 pt page height exactly accounts for those insets. A root notice also
        // consumes its own height and the stack's inter-item spacing.
        let target = -32 - (noticeHeight > 0 ? noticeHeight + content.spacing : 0)
        if abs(onboardingPageHeight.constant - target) > 0.5 { onboardingPageHeight.constant = target }
    }

    private func clearPage() {
        rootNoticeLabel = nil
        onboardingPageHeight = nil
        content.arrangedSubviews.forEach { child in
            content.removeArrangedSubview(child)
            child.removeFromSuperview()
        }
    }

    private func showOnboarding() {
        clearPage()
        onboardingBackdrop?.removeFromSuperview()
        let backdrop = AccountOnboardingBackdropView(page: onboardingPage)
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        addAccountBackdrop(backdrop)
        NSLayoutConstraint.activate([
            backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: view.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        onboardingBackdrop = backdrop
        let page = UIView()
        page.translatesAutoresizingMaskIntoConstraints = false
        // One native composition, with controls over the lower illustration like the reference.
        content.addArrangedSubview(page)
        let pageHeight = page.heightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.heightAnchor, constant: -32)
        pageHeight.isActive = true
        onboardingPageHeight = pageHeight
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.goBack() })
        let titles = ["Start Your Journey", "Watch Travel Videos", "AI Trip Planner"]
        let messages = ["Discover the world with travelers like you", "Share moments, watch short videos, and explore together", "Explore travel planning with Kiko AI"]
        let heading = UILabel()
        heading.text = titles[onboardingPage]
        heading.font = PrototypeUI.font(29, bold: true)
        heading.textAlignment = .center
        heading.textColor = CompanionUI.text
        heading.numberOfLines = 0
        let foreground: UIColor = onboardingPage == 1 ? .white : CompanionUI.text
        heading.textColor = foreground
        heading.accessibilityTraits = .header
        let subtitle = Self.caption(messages[onboardingPage])
        subtitle.textColor = foreground
        let next = onboardingPage == 2 ? Self.capsule("Let's Go") : Self.textButton("Next")
        if onboardingPage != 2 { next.setTitleColor(foreground, for: .normal) }
        next.addAction(UIAction { [weak self] _ in self?.advance() }, for: .touchUpInside)
        pageControl.currentPage = onboardingPage
        pageControl.pageIndicatorTintColor = UIColor.white.withAlphaComponent(0.4)
        pageControl.currentPageIndicatorTintColor = .white
        let elements: [UIView] = [back, heading, subtitle, pageControl, next]
        for child in elements {
            child.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(child)
        }
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: -10),
            back.topAnchor.constraint(equalTo: page.topAnchor),
            heading.topAnchor.constraint(equalTo: back.bottomAnchor, constant: 20),
            heading.leadingAnchor.constraint(equalTo: page.leadingAnchor),
            heading.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            subtitle.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 12),
            subtitle.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 8),
            subtitle.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -8),
            pageControl.centerXAnchor.constraint(equalTo: page.centerXAnchor)
        ])
        if onboardingPage == 2 {
            NSLayoutConstraint.activate([
                next.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 24),
                next.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -24),
                next.bottomAnchor.constraint(equalTo: page.bottomAnchor),
                pageControl.bottomAnchor.constraint(equalTo: next.topAnchor, constant: -12)
            ])
        } else {
            NSLayoutConstraint.activate([
                next.trailingAnchor.constraint(equalTo: page.trailingAnchor),
                next.topAnchor.constraint(equalTo: page.topAnchor),
                next.widthAnchor.constraint(equalToConstant: 72),
                pageControl.bottomAnchor.constraint(equalTo: page.bottomAnchor, constant: -8)
            ])
        }
    }

    @objc private func swipeForward() {
        guard onboardingPage < 3 else { return }
        advance()
    }

    @objc private func swipeBackward() {
        guard onboardingPage > 0 else { return }
        goBack()
    }

    private func goBack() {
        if onboardingPage == 0 { onboardingPage = 3; showWelcome() }
        else { onboardingPage -= 1; showOnboarding() }
    }

    private func advance() {
        onboardingPage += 1
        if onboardingPage == 3 { showWelcome() }
        else { showOnboarding() }
    }

    private func showWelcome() {
        clearPage()
        onboardingBackdrop?.removeFromSuperview()
        onboardingBackdrop = nil
        content.spacing = 20
        let header = UIView()
        header.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let brand = Self.caption("Kiko")
        brand.font = PrototypeUI.font(19, bold: true)
        brand.translatesAutoresizingMaskIntoConstraints = false
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.goBack() })
        back.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(brand)
        header.addSubview(back)
        NSLayoutConstraint.activate([
            brand.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            brand.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            back.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: -10),
            back.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        content.addArrangedSubview(header)
        let art = UIImageView(image: UIImage(named: "companion_brand"))
        art.contentMode = .scaleAspectFit
        content.addArrangedSubview(art)
        art.heightAnchor.constraint(equalTo: content.widthAnchor, multiplier: 650.0 / 780.0).isActive = true
        content.setCustomSpacing(32, after: art)
        let welcome = PrototypeUI.heading("Welcome", size: 58, outlined: true)
        welcome.font = UIFont(name: "AvenirNext-Heavy", size: 58) ?? .boldSystemFont(ofSize: 58)
        welcome.attributedText = NSAttributedString(string: "Welcome", attributes: [
            .font: welcome.font as Any,
            .foregroundColor: UIColor(red: 0.89, green: 0.96, blue: 0.97, alpha: 1),
            .strokeColor: UIColor.black,
            .strokeWidth: -10
        ])
        welcome.textAlignment = .center
        welcome.numberOfLines = 1
        welcome.adjustsFontSizeToFitWidth = true
        welcome.minimumScaleFactor = 0.65
        content.addArrangedSubview(welcome)
        content.setCustomSpacing(72, after: welcome)
        let login = Self.capsule("Log in")
        login.addAction(UIAction { [weak self] _ in self?.onLogin?() }, for: .touchUpInside)
        content.addArrangedSubview(login)
        content.setCustomSpacing(88, after: login)
        content.addArrangedSubview(Self.caption("By signing up, you agree to the"))
        let links = UIStackView()
        links.spacing = 4
        links.alignment = .center
        links.distribution = .fillEqually
        for (document, url) in [(LegalDocument.terms, configuration.termsURL), (LegalDocument.privacy, configuration.privacyURL)] {
            let button = Self.textButton(document.title)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                document.present(from: self, remoteURL: url)
            }, for: .touchUpInside)
            links.addArrangedSubview(button)
        }
        if let caption = content.arrangedSubviews.last { content.setCustomSpacing(0, after: caption) }
        content.addArrangedSubview(links)
    }
}
