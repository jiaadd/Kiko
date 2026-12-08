import UIKit

@MainActor
final class CompanionAgeViewController: CompanionScreen {
    var onDecision: ((Bool) -> Void)?
    private let blocked: Bool
    init(blocked: Bool = false) { self.blocked = blocked; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = ""
        let brand = UIImageView(image: UIImage(named: "companion_age")); brand.contentMode = .scaleAspectFit; brand.heightAnchor.constraint(equalToConstant: 320).isActive = true
        content.addArrangedSubview(brand)
        let heading = CompanionUI.label(blocked ? "A space for adults" : "Kiko is 18+", size: 32, bold: true); heading.textAlignment = .center; content.addArrangedSubview(heading)
        let description = CompanionUI.label(blocked ? "Kiko is only available to adults aged 18 and over. If you selected your age incorrectly, contact yhxy@kiko.com." : "You must be 18 or older to continue. Meet your fictional, adult AI companion.", size: 17); description.textAlignment = .center; content.addArrangedSubview(description)
        if !blocked {
            content.addArrangedSubview(CompanionUI.button("I am 18 or older") { [weak self] in self?.onDecision?(true) })
            content.addArrangedSubview(CompanionUI.button("I am under 18", primary: false) { [weak self] in self?.onDecision?(false) })
        } else { content.addArrangedSubview(CompanionUI.button("Back to sign in", primary: false) { [weak self] in self?.onDecision?(false) }) }
    }
}

@MainActor
final class CompanionConsentViewController: CompanionScreen {
    var onDecision: ((Bool) -> Void)?
    var onPrivacy: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Before you begin"
        content.addArrangedSubview(CompanionUI.label("A little about your AI companion", size: 30, bold: true))
        note("Your companion is AI, not a real person. Replies can be inaccurate and are not professional advice or an emergency service.")
        let disclosure = CompanionUI.label("Your messages, recent chat context, selected character and personality, preferred name, time zone and memories you enable are sent through Kiko's Supabase backend to SiliconFlow to generate replies.", size: 15)
        disclosure.accessibilityIdentifier = "companionSharingDisclosure"
        let shared = CompanionUI.stack([CompanionUI.label("What is shared", bold: true), disclosure], spacing: 8)
        shared.backgroundColor = CompanionUI.card; shared.layer.cornerRadius = 16; shared.isLayoutMarginsRelativeArrangement = true; shared.layoutMargins = .init(top: 16, left: 16, bottom: 16, right: 16); content.addArrangedSubview(shared)
        note("Voice input uses Apple's Speech recognition service, which may process audio on Apple servers depending on availability. You review the transcript before sending. Your confirmed recording is stored privately in Supabase for your playback; SiliconFlow receives text, not the audio.")
        note("Memories are off until you enable them. You can review or delete memories, delete chats or withdraw AI sharing in Privacy & Data. Withdrawing sharing stops new AI requests. Avoid sharing sensitive personal information.")
        content.addArrangedSubview(CompanionUI.button("Read Privacy Policy", primary: false) { [weak self] in self?.onPrivacy?() })
        content.addArrangedSubview(CompanionUI.button("Agree & Continue") { [weak self] in self?.onDecision?(true) })
        content.addArrangedSubview(CompanionUI.button("Not now", primary: false) { [weak self] in self?.onDecision?(false) })
    }
}

@MainActor
final class CompanionRoleViewController: UIViewController, CommunityScreenLifecycle {
    private let roles: [CompanionRole]
    private var index = 0, busy = false, ended = false
    private let hero = UIImageView(), fade = CAGradientLayer(), stack = UIStackView()
    private let name = CompanionUI.label("", size: 36, bold: true), bio = CompanionUI.label("", size: 16), tags = UIStackView()
    private var talkButton: UIButton!
    var onSelect: ((CompanionRole, @escaping (Bool) -> Void) -> Void)?
    init(roles: [CompanionRole], selected: String?) { self.roles = roles; index = roles.firstIndex { $0.id == selected } ?? 0; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black; view.overrideUserInterfaceStyle = .dark
        hero.contentMode = .scaleAspectFill; hero.clipsToBounds = true; hero.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(hero)
        NSLayoutConstraint.activate([hero.topAnchor.constraint(equalTo: view.topAnchor), hero.bottomAnchor.constraint(equalTo: view.bottomAnchor), hero.leadingAnchor.constraint(equalTo: view.leadingAnchor), hero.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        fade.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.92).cgColor]; fade.locations = [0.25, 1]; view.layer.addSublayer(fade)
        name.textColor = .white; name.textAlignment = .center; bio.textColor = .white; bio.textAlignment = .center
        tags.spacing = 8; tags.distribution = .fillEqually
        let label = CompanionUI.label("Choose your companion", size: 14, bold: true); label.textColor = .white.withAlphaComponent(0.75); label.textAlignment = .center
        talkButton = CompanionUI.button("Talk to her", symbol: "heart.fill") { [weak self] in self?.choose() }
        let previous = CompanionUI.button("", symbol: "chevron.left", primary: false) { [weak self] in self?.move(-1) }
        let following = CompanionUI.button("", symbol: "chevron.right", primary: false) { [weak self] in self?.move(1) }
        previous.accessibilityLabel = "Previous companion"; following.accessibilityLabel = "Next companion"
        for arrow in [previous, following] { arrow.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(arrow); NSLayoutConstraint.activate([arrow.centerYAnchor.constraint(equalTo: view.centerYAnchor), arrow.widthAnchor.constraint(equalToConstant: 46)]) }
        previous.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20).isActive = true; following.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20).isActive = true
        [label, name, tags, bio, talkButton!].forEach { stack.addArrangedSubview($0) }; stack.axis = .vertical; stack.spacing = 14; stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        talkButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor, constant: 10), stack.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor, constant: -10), stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20), stack.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 22)])
        if (navigationController?.viewControllers.count ?? 0) > 1 {
            let back = CompanionUI.button("", symbol: "chevron.left", primary: false) { [weak self] in self?.navigationController?.popViewController(animated: true) }; back.accessibilityLabel = "Back"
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
        for tag in r.tags { let label = CompanionUI.label(tag, size: 13); label.textColor = .white; label.textAlignment = .center; label.backgroundColor = .white.withAlphaComponent(0.18); label.layer.cornerRadius = 16; label.clipsToBounds = true; label.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true; tags.addArrangedSubview(label) }
    }
    private func move(_ delta: Int) { guard !busy, !roles.isEmpty else { return }; index = (index + delta + roles.count) % roles.count; render() }
    private func choose() { guard !busy, !ended, !roles.isEmpty else { return }; busy = true; talkButton.isEnabled = false; onSelect?(roles[index], { [weak self] _ in self?.busy = false; self?.talkButton.isEnabled = true }) }
    func refreshCommunityScreen() {}
    func endCommunitySession() { ended = true; hero.image = nil; onSelect = nil }
}
