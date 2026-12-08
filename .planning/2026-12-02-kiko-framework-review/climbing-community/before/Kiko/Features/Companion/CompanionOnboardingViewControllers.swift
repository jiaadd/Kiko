import UIKit

@MainActor
final class CompanionAgeViewController: CompanionScreen {
    var onDecision: ((Bool) -> Void)?
    var onTerms: (() -> Void)?, onPrivacy: (() -> Void)?
    private let blocked: Bool
    init(blocked: Bool = false) { self.blocked = blocked; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = ""; overrideUserInterfaceStyle = .dark; content.spacing = 18
        let space = UIView(); space.heightAnchor.constraint(equalToConstant: 30).isActive = true; content.addArrangedSubview(space)
        let brand = CompanionSoftArtworkView(image: UIImage(named: "companion_age"))
        content.addArrangedSubview(brand)
        brand.heightAnchor.constraint(equalTo: content.widthAnchor, multiplier: 1.04).isActive = true
        let heading = CompanionUI.heading("Kiko is 18+", size: 28); heading.textAlignment = .center; content.addArrangedSubview(heading)
        let description = CompanionUI.label(blocked ? "You told us you're under 18, so this is where it stops. Kiko is only available to adults." : "You must be 18 or older to continue.\nMeet your fictional, adult AI companion.", size: 15)
        description.textAlignment = .center; description.textColor = blocked ? CompanionUI.secondary : .white; content.addArrangedSubview(description)
        if !blocked {
            content.setCustomSpacing(32, after: description)
            let adult = CompanionUI.button("I'm 18+ · Reply to her") { [weak self] in self?.onDecision?(true) }
            adult.accessibilityIdentifier = "companionAdult"
            let actionHost = UIView(); CompanionUI.inset(adult, in: actionHost, padding: .init(top: 0, left: 36, bottom: 0, right: 36)); content.addArrangedSubview(actionHost)
            let caption = CompanionUI.label("By continuing you agree to our", size: 12); caption.textColor = CompanionUI.secondary; caption.textAlignment = .center
            let terms = CompanionUI.textButton("Terms") { [weak self] in self?.onTerms?() }; terms.accessibilityIdentifier = "companionTerms"
            let privacy = CompanionUI.textButton("Privacy Policy") { [weak self] in self?.onPrivacy?() }; privacy.accessibilityIdentifier = "companionPrivacy"
            for link in [terms, privacy] {
                link.configuration?.contentInsets = .zero; link.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var result = attributes; result.font = .systemFont(ofSize: 12); return result }
                link.titleLabel?.numberOfLines = 1; link.setContentCompressionResistancePriority(.required, for: .horizontal); link.setContentHuggingPriority(.required, for: .horizontal)
            }
            let links = UIStackView(arrangedSubviews: [UIView(), terms, CompanionUI.label("and", size: 12), privacy, UIView()]); links.alignment = .center; links.spacing = 4
            links.arrangedSubviews.first?.widthAnchor.constraint(equalTo: links.arrangedSubviews.last!.widthAnchor).isActive = true
            let agreement = CompanionUI.stack([caption, links], spacing: 0); content.addArrangedSubview(agreement)
            let underage = CompanionUI.textButton("I'm under 18") { [weak self] in self?.onDecision?(false) }
            underage.accessibilityIdentifier = "companionUnderage"; content.addArrangedSubview(underage); content.setCustomSpacing(0, after: agreement)
        } else {
            content.addArrangedSubview(CompanionUI.textButton("Back") { [weak self] in self?.onDecision?(false) })
            let support = CompanionUI.label("Selected this by mistake? Contact yhxy@kiko.com.", size: 12); support.textColor = CompanionUI.secondary; support.textAlignment = .center; content.addArrangedSubview(support)
        }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated) }
}

@MainActor
final class CompanionConsentViewController: CompanionScreen {
    var onDecision: ((Bool) -> Void)?
    var onPrivacy: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad(); title = ""; overrideUserInterfaceStyle = .dark; content.spacing = 24
        content.isLayoutMarginsRelativeArrangement = true; content.layoutMargins = .init(top: 0, left: 34, bottom: 0, right: 34)
        let spacer = UIView(); spacer.heightAnchor.constraint(equalToConstant: 64).isActive = true; content.addArrangedSubview(spacer)
        let heading = CompanionUI.heading("Before you start", size: 28); heading.textAlignment = .center; content.addArrangedSubview(heading)
        let disclosure = CompanionUI.label("Your messages, recent chats, optional memories, preferred name, time zone and character preferences are shared with a third-party AI service to generate replies. She cannot respond without your permission.", size: 15)
        disclosure.accessibilityIdentifier = "companionSharingDisclosure"
        disclosure.textAlignment = .center; disclosure.textColor = CompanionUI.secondary; content.addArrangedSubview(disclosure)
        let details = CompanionUI.label("She is AI and can make mistakes. Voice input may use Apple's Speech service. Review it before sending. Memories are optional. Manage or withdraw sharing in Account.", size: 14)
        details.textColor = CompanionUI.secondary; details.textAlignment = .center; content.addArrangedSubview(details)
        content.addArrangedSubview(CompanionUI.button("Agree to continue") { [weak self] in self?.onDecision?(true) })
        content.addArrangedSubview(CompanionUI.textButton("Not now") { [weak self] in self?.onDecision?(false) })
        content.addArrangedSubview(CompanionUI.textButton("Read Privacy Policy") { [weak self] in self?.onPrivacy?() })
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated) }
}

@MainActor
final class CompanionRoleViewController: UIViewController, CommunityScreenLifecycle {
    private let roles: [CompanionRole]
    private var index = 0, busy = false, ended = false
    private let hero = UIImageView(), fade = CAGradientLayer(), stack = UIStackView()
    private let name = CompanionUI.heading("", size: 38), bio = CompanionUI.label("", size: 15), tags = UIStackView()
    private var talkButton: UIButton!
    var onSelect: ((CompanionRole, @escaping (Bool) -> Void) -> Void)?
    var onBack: (() -> Void)?
    init(roles: [CompanionRole], selected: String?) { self.roles = roles; index = roles.firstIndex { $0.id == selected } ?? 0; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black; view.overrideUserInterfaceStyle = .dark
        hero.contentMode = .scaleAspectFill; hero.clipsToBounds = true; hero.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(hero)
        NSLayoutConstraint.activate([hero.topAnchor.constraint(equalTo: view.topAnchor), hero.bottomAnchor.constraint(equalTo: view.bottomAnchor), hero.leadingAnchor.constraint(equalTo: view.leadingAnchor), hero.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        fade.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.92).cgColor]; fade.locations = [0.25, 1]; view.layer.addSublayer(fade)
        name.textColor = .white; name.textAlignment = .center; bio.textColor = .white; bio.textAlignment = .center
        tags.spacing = 8; tags.distribution = .fillEqually
        talkButton = CompanionUI.button("Talk to her") { [weak self] in self?.choose() }
        let previous = CompanionUI.icon("chevron.left", label: "Previous companion") { [weak self] in self?.move(-1) }
        let following = CompanionUI.icon("chevron.right", label: "Next companion") { [weak self] in self?.move(1) }
        previous.accessibilityLabel = "Previous companion"; following.accessibilityLabel = "Next companion"
        for arrow in [previous, following] { arrow.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(arrow); arrow.centerYAnchor.constraint(equalTo: view.centerYAnchor).isActive = true }
        previous.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20).isActive = true; following.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20).isActive = true
        [name, tags, bio, talkButton!].forEach { stack.addArrangedSubview($0) }; stack.axis = .vertical; stack.spacing = 16; stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        stack.setCustomSpacing(30, after: bio)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor, constant: 10), stack.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor, constant: -10), stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20), stack.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 22)])
        if onBack != nil || (navigationController?.viewControllers.count ?? 0) > 1 {
            let back = CompanionUI.icon("arrow.uturn.backward", label: "Back") { [weak self] in guard let self, !self.busy else { return }; if let onBack = self.onBack { onBack() } else { self.navigationController?.popViewController(animated: true) } }
            back.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(back)
            NSLayoutConstraint.activate([back.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16), back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4)])
        }
        render()
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated) }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); fade.frame = view.bounds }
    private func render() {
        guard !roles.isEmpty else { talkButton.isEnabled = false; name.text = "No companions available"; return }; let r = roles[index]; hero.image = UIImage(named: r.heroAsset); name.text = "\(r.name), \(r.age)"; bio.text = r.description
        tags.arrangedSubviews.forEach { tags.removeArrangedSubview($0); $0.removeFromSuperview() }
        let colors: [UIColor] = [UIColor(red: 0.88, green: 0.28, blue: 0.44, alpha: 0.9), UIColor(red: 0.29, green: 0.59, blue: 0.85, alpha: 0.9), UIColor(red: 0.38, green: 0.73, blue: 0.49, alpha: 0.9)]
        for (index, tag) in r.tags.enumerated() { let label = CompanionUI.label(tag, size: 12); label.textColor = .white; label.textAlignment = .center; label.backgroundColor = colors[index % colors.count]; label.layer.cornerRadius = 12; label.clipsToBounds = true; label.heightAnchor.constraint(greaterThanOrEqualToConstant: 26).isActive = true; tags.addArrangedSubview(label) }
    }
    private func move(_ delta: Int) { guard !busy, !roles.isEmpty else { return }; index = (index + delta + roles.count) % roles.count; render() }
    private func choose() { guard !busy, !ended, !roles.isEmpty else { return }; busy = true; talkButton.isEnabled = false; onSelect?(roles[index], { [weak self] _ in self?.busy = false; self?.talkButton.isEnabled = true }) }
    func refreshCommunityScreen() {}
    func endCommunitySession() { ended = true; hero.image = nil; onSelect = nil; onBack = nil }
}
