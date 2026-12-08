import UIKit

final class ClimbWelcomeViewController: UIViewController {
    var onLogin: (() -> Void)?
    var onTerms: (() -> Void)?
    var onPrivacy: (() -> Void)?
    var notice: String?
    private var page = 0
    private let artwork = UIImageView()
    private let backdrop = CAGradientLayer()
    private let imageFade = CAGradientLayer()
    private let panel = UIView()
    private let words = UIStackView()
    private let footer = UIStackView()
    private var wordsTop: NSLayoutConstraint!
    override var prefersStatusBarHidden: Bool { page < 3 }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black; overrideUserInterfaceStyle = .dark
        backdrop.colors = [UIColor(red: 0.04, green: 0.18, blue: 0.10, alpha: 1).cgColor, UIColor.black.cgColor, UIColor.black.cgColor]
        backdrop.locations = [0, 0.35, 1]; view.layer.addSublayer(backdrop)
        artwork.contentMode = .scaleAspectFill; artwork.clipsToBounds = true; artwork.isAccessibilityElement = false; view.addSubview(artwork)
        imageFade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]; imageFade.locations = [0, 0.12, 0.86, 1]; artwork.layer.mask = imageFade
        panel.backgroundColor = UIColor.black.withAlphaComponent(0.92); panel.layer.cornerRadius = 36; view.addSubview(panel)
        [words, footer].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        words.axis = .vertical; words.spacing = 8; footer.axis = .vertical; footer.spacing = 14
        wordsTop = words.topAnchor.constraint(equalTo: view.topAnchor, constant: 58)
        NSLayoutConstraint.activate([wordsTop, words.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 42), words.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24), footer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 38), footer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -38), footer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40)])
        render()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews(); backdrop.frame = view.bounds
        if page < 3 { artwork.frame = CGRect(x: 0, y: view.bounds.height * 0.31, width: view.bounds.width, height: view.bounds.height * 0.63) }
        else { artwork.frame = CGRect(x: view.bounds.width * 0.30, y: 0, width: view.bounds.width * 0.70, height: view.bounds.height * 0.74) }
        imageFade.frame = artwork.bounds
        panel.isHidden = page < 3; panel.frame = CGRect(x: 0, y: footer.frame.minY - 30, width: view.bounds.width, height: view.bounds.height - footer.frame.minY + 30)
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated) }
    private func render() {
        words.arrangedSubviews.forEach { $0.removeFromSuperview() }; footer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let notice {
            let label = ClimbUI.label(notice, 14, color: ClimbUI.secondary); label.accessibilityIdentifier = "accountDeletionNotice"; footer.addArrangedSubview(label)
        }
        let titles = [("Climb", "Together"), ("Learn", "& Improve"), ("Discover", "More")]
        let bodies = ["Meet fellow climbers\nand share your journey.", "Watch tutorials,\nmaster new skills.", "Find climbing buddies\nand explore new spots."]
        wordsTop.constant = page < 3 ? max(48, view.bounds.height * 0.065) : view.bounds.height * 0.25
        if page < 3 {
            let pair = titles[page]
            let title = ClimbUI.heading(pair.0, size: 62), accent = ClimbUI.heading(pair.1, size: page == 1 ? 56 : 62); accent.textColor = ClimbUI.lime
            for label in [title, accent] { label.numberOfLines = 1; label.adjustsFontSizeToFitWidth = true; label.minimumScaleFactor = 0.8; words.addArrangedSubview(label) }
            words.setCustomSpacing(-5, after: title)
            let underline = ClimbWelcomeUnderline(); underline.backgroundColor = .clear; underline.isOpaque = false; underline.heightAnchor.constraint(equalToConstant: 18).isActive = true; words.addArrangedSubview(underline)
            let body = ClimbUI.label(bodies[page], 20, color: UIColor(red: 0.78, green: 0.91, blue: 0.94, alpha: 1)); words.addArrangedSubview(body)
            artwork.image = UIImage(named: ["climb_intro_together", "climb_intro_learn", "climb_intro_discover"][page])
            let next = ClimbUI.button(page == 2 ? "Get Start" : "Next") { [weak self] in guard let self else { return }; self.page += 1; self.render() }
            next.heightAnchor.constraint(equalToConstant: 52).isActive = true; footer.addArrangedSubview(next)
        } else {
            let logo = UIImageView(image: UIImage(named: "climb_logo")); logo.contentMode = .scaleAspectFit; logo.widthAnchor.constraint(equalToConstant: 86).isActive = true; logo.heightAnchor.constraint(equalToConstant: 86).isActive = true
            let logoRow = ClimbUI.stack([logo, UIView()], horizontal: true); words.addArrangedSubview(logoRow)
            let brand = ClimbUI.heading("Kiko", size: 68); brand.textColor = ClimbUI.lime; words.addArrangedSubview(brand)
            words.addArrangedSubview(ClimbUI.heading("Climb. Connect. Belong.", size: 17))
            artwork.image = UIImage(named: "climb_login_hero")
            let login = ClimbUI.button("Log In") { [weak self] in self?.onLogin?() }; login.heightAnchor.constraint(equalToConstant: 52).isActive = true; footer.addArrangedSubview(login)
            let signup = ClimbUI.button("Sign up", color: .black) { [weak self] in self?.onLogin?() }; signup.configuration?.baseForegroundColor = .white; signup.layer.borderColor = ClimbUI.lime.cgColor; signup.layer.borderWidth = 1; signup.layer.cornerRadius = 26; signup.heightAnchor.constraint(equalToConstant: 52).isActive = true; footer.addArrangedSubview(signup)
            let agreement = ClimbUI.label("By continuing, you agree to our", 11, color: ClimbUI.secondary); agreement.textAlignment = .center; footer.addArrangedSubview(agreement)
            let terms = UIButton(type: .system); terms.setTitle("User agreement", for: .normal); terms.tintColor = ClimbUI.secondary; terms.titleLabel?.font = ClimbUI.font(11); terms.addAction(UIAction { [weak self] _ in self?.onTerms?() }, for: .touchUpInside)
            let privacy = UIButton(type: .system); privacy.setTitle("Privacy agreement", for: .normal); privacy.tintColor = ClimbUI.secondary; privacy.titleLabel?.font = ClimbUI.font(11); privacy.addAction(UIAction { [weak self] _ in self?.onPrivacy?() }, for: .touchUpInside)
            let links = ClimbUI.stack([terms, privacy], spacing: 8, horizontal: true); links.distribution = .fillEqually; footer.addArrangedSubview(links)
        }
        setNeedsStatusBarAppearanceUpdate(); view.setNeedsLayout(); UIAccessibility.post(notification: .screenChanged, argument: words.arrangedSubviews.first)
    }
}

private final class ClimbWelcomeUnderline: UIView {
    override func draw(_ rect: CGRect) {
        let path = UIBezierPath(); path.move(to: CGPoint(x: rect.width * 0.24, y: rect.height - 2)); path.addQuadCurve(to: CGPoint(x: rect.width * 0.78, y: 4), controlPoint: CGPoint(x: rect.width * 0.5, y: -3)); ClimbUI.lime.setStroke(); path.lineWidth = 3; path.lineCapStyle = .round; path.stroke()
    }
}
