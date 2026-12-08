import UIKit

@MainActor
final class CompanionAccountViewController: CompanionScreen {
    private weak var coordinator: CompanionCoordinator?
    init(coordinator: CompanionCoordinator) { self.coordinator = coordinator; super.init(nibName: nil, bundle: nil); title = "Account" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.spacing = 0
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() }
        setting("What you can do here") { [weak self] in self?.coordinator?.guide() }
        setting("How she looks") { [weak self] in self?.coordinator?.looks() }
        setting("Her photos") { [weak self] in self?.coordinator?.photos() }
        setting("Coins Store") { [weak self] in self?.coordinator?.wallet() }
        setting("What she remembers", detail: coordinator?.state.settings?.memoryEnabled == true ? "On" : "Off") { [weak self] in self?.coordinator?.memories() }
        setting("Profile") { [weak self] in self?.coordinator?.profile() }
        setting("How you sign in") { [weak self] in self?.coordinator?.signInInfo() }
        setting("Privacy and data") { [weak self] in self?.coordinator?.privacy() }
        setting("Appearance", detail: coordinator?.state.settings?.appearance.capitalized) { [weak self] in self?.coordinator?.appearance() }
        setting("Support") { [weak self] in self?.coordinator?.support() }
        setting("User Agreement") { [weak self] in self?.coordinator?.legal(.terms) }
        setting("Privacy Policy") { [weak self] in self?.coordinator?.legal(.privacy) }
        setting("Sign out") { [weak self] in self?.confirm("Sign out?", "Your chats, photos and Diamonds stay with your account.", actionTitle: "Sign out") { [weak self] in self?.coordinator?.logout() } }
        setting("Delete account") { [weak self] in self?.coordinator?.deleteAccount() }
        note("Kiko is a virtual AI companion for adults aged 18 and over.")
    }
    private func setting(_ title: String, detail: String? = nil, action: @escaping () -> Void) {
        let button = UIButton(type: .system); button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.accessibilityLabel = title; button.accessibilityValue = detail
        let label = CompanionUI.label(title, size: 15), value = CompanionUI.label(detail ?? "", size: 14)
        value.textColor = CompanionUI.secondary; value.textAlignment = .right; value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let arrow = UIImageView(image: UIImage(systemName: "chevron.right")); arrow.tintColor = CompanionUI.secondary; arrow.contentMode = .scaleAspectFit
        let line = UIStackView(arrangedSubviews: [label, value, arrow]); line.spacing = 12; line.alignment = .center; line.isUserInteractionEnabled = false; line.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(line)
        let rule = UIView(); rule.backgroundColor = CompanionUI.secondary.withAlphaComponent(0.15); rule.translatesAutoresizingMaskIntoConstraints = false; button.addSubview(rule)
        NSLayoutConstraint.activate([button.heightAnchor.constraint(greaterThanOrEqualToConstant: 51), line.leadingAnchor.constraint(equalTo: button.leadingAnchor), line.trailingAnchor.constraint(equalTo: button.trailingAnchor), line.topAnchor.constraint(equalTo: button.topAnchor, constant: 12), line.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -12), arrow.widthAnchor.constraint(equalToConstant: 9), arrow.heightAnchor.constraint(equalToConstant: 14), rule.leadingAnchor.constraint(equalTo: button.leadingAnchor), rule.trailingAnchor.constraint(equalTo: button.trailingAnchor), rule.bottomAnchor.constraint(equalTo: button.bottomAnchor), rule.heightAnchor.constraint(equalToConstant: 0.5)])
        content.addArrangedSubview(button)
    }
}

@MainActor
final class CompanionLooksViewController: CompanionScreen {
    private let state: CompanionState
    private let portrait = UIImageView(), face = CompanionUI.label("", size: 15)
    private var portraitAspect: NSLayoutConstraint?
    var onFace: (() -> Void)?, onManner: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.spacing = 20
        content.addArrangedSubview(CompanionUI.heading("How she looks"))
        note("Changing this changes nothing she knows about you.")
        let host = UIView(), crop = UIView(); crop.clipsToBounds = true; crop.layer.cornerRadius = 24; crop.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(crop)
        portrait.contentMode = .scaleAspectFill; portrait.translatesAutoresizingMaskIntoConstraints = false; crop.addSubview(portrait)
        content.addArrangedSubview(host)
        NSLayoutConstraint.activate([crop.topAnchor.constraint(equalTo: host.topAnchor, constant: 14), crop.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -14), crop.centerXAnchor.constraint(equalTo: host.centerXAnchor), crop.widthAnchor.constraint(equalTo: host.widthAnchor, multiplier: 0.68), crop.heightAnchor.constraint(equalTo: crop.widthAnchor, multiplier: 1.32), portrait.topAnchor.constraint(equalTo: crop.topAnchor), portrait.leadingAnchor.constraint(equalTo: crop.leadingAnchor), portrait.trailingAnchor.constraint(equalTo: crop.trailingAnchor)])
        let faceRow = appearanceRow("Her face", value: face) { [weak self] in self?.onFace?() }
        let manner = CompanionUI.label("Make her yours", size: 13); manner.textColor = CompanionUI.secondary
        let mannerRow = appearanceRow("Her manner", value: manner) { [weak self] in self?.onManner?() }
        content.addArrangedSubview(CompanionUI.panel([faceRow, CompanionUI.rule(), mannerRow], spacing: 0))
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); portrait.image = state.role.flatMap { UIImage(named: $0.heroAsset) }; face.text = state.role?.name ?? "Choose"
        portraitAspect?.isActive = false
        let size = portrait.image?.size ?? CGSize(width: 1, height: 1.5)
        portraitAspect = portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: size.height / max(1, size.width)); portraitAspect?.isActive = true
    }
    private func appearanceRow(_ title: String, value: UILabel, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system); button.accessibilityLabel = title; button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        let arrow = UIImageView(image: UIImage(systemName: "chevron.right")); arrow.tintColor = CompanionUI.secondary; arrow.widthAnchor.constraint(equalToConstant: 9).isActive = true
        value.textColor = CompanionUI.secondary
        let line = UIStackView(arrangedSubviews: [CompanionUI.label(title, size: 16), UIView(), value, arrow]); line.spacing = 10; line.alignment = .center; line.isUserInteractionEnabled = false
        CompanionUI.inset(line, in: button, padding: .init(top: 18, left: 0, bottom: 18, right: 0)); return button
    }
}

@MainActor
final class CompanionPersonalityViewController: CompanionScreen {
    private let state: CompanionState
    private var sliders: [String: UISlider] = [:]
    private var faceAction: UIButton?
    var onFace: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        let face = CompanionUI.button("Her face · \(state.role?.name ?? "Choose")", symbol: "chevron.right", primary: false) { [weak self] in self?.onFace?() }
        faceAction = face
        face.configuration?.baseBackgroundColor = .clear; face.contentHorizontalAlignment = .leading
        let heading = CompanionUI.heading("Her manner", size: 25)
        let detail = CompanionUI.label("Tune the way she talks. Your conversations and memories stay with you.", size: 14); detail.textColor = CompanionUI.secondary
        var fields: [UIView] = [face, CompanionUI.rule(), heading, detail]
        let items = [("playfulness", "Playfulness", "Serious", "Playful"), ("verbosity", "Reply length", "Brief", "Detailed"), ("depth", "Conversation depth", "Light", "Reflective"), ("energy", "Energy", "Calm", "Lively"), ("continuity", "Continuity", "In the moment", "Connected")]
        for (key, title, low, high) in items {
            let slider = UISlider(); slider.minimumValue = 0; slider.maximumValue = 1; slider.value = Float(state.settings?.personality[key] ?? 0.5)
            slider.minimumTrackTintColor = CompanionUI.pink; slider.maximumTrackTintColor = CompanionUI.secondary.withAlphaComponent(0.3); slider.thumbTintColor = CompanionUI.pink; slider.accessibilityLabel = title
            let thumb = UIGraphicsImageRenderer(size: CGSize(width: 13, height: 13)).image { context in CompanionUI.pink.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 13, height: 13)) }; slider.setThumbImage(thumb, for: .normal)
            let left = CompanionUI.label(low, size: 12), right = CompanionUI.label(high, size: 12); left.textColor = CompanionUI.secondary; right.textColor = CompanionUI.secondary
            let ends = UIStackView(arrangedSubviews: [left, UIView(), right]); ends.spacing = 8
            fields.append(CompanionUI.stack([slider, ends], spacing: 0)); sliders[key] = slider
        }
        let save = CompanionUI.button("Save") {}
        save.addAction(UIAction { [weak self, weak save] _ in guard let self, let save, save.isEnabled else { return }; save.isEnabled = false
            let values = self.sliders.mapValues { Double($0.value) }
            self.task { defer { save.isEnabled = true }; try await self.state.save(["personality": values]); guard !self.ended else { return }; self.navigationController?.popViewController(animated: true) }
        }, for: .touchUpInside)
        fields.append(save); fields.append(CompanionUI.textButton("Close") { [weak self] in self?.navigationController?.popViewController(animated: true) })
        content.addArrangedSubview(CompanionUI.panel(fields, spacing: 18))
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); faceAction?.configuration?.title = "Her face · \(state.role?.name ?? "Choose")"
    }
}

@MainActor
final class CompanionProfileViewController: CompanionScreen {
    private let state: CompanionState
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Profile" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.spacing = 14
        let name = CompanionUI.field("Please enter your name", value: state.settings?.displayName ?? ""); name.keyboardType = .default; name.textContentType = .nickname
        var zoneID = state.settings?.timeZone ?? TimeZone.current.identifier
        let zone = CompanionUI.button(zoneID, symbol: "chevron.down", primary: false) {}; zone.configuration?.imagePlacement = .trailing; zone.contentHorizontalAlignment = .leading; zone.accessibilityLabel = "Your time zone"; zone.accessibilityValue = zoneID
        zone.configuration?.contentInsets = .init(top: 17, leading: 18, bottom: 17, trailing: 18)
        let select: (String) -> Void = { [weak zone] value in zoneID = value; zone?.configuration?.title = value; zone?.accessibilityValue = value }
        let groups = Dictionary(grouping: TimeZone.knownTimeZoneIdentifiers) { $0.components(separatedBy: "/").first ?? "Other" }
        let menus = groups.keys.sorted().map { region in UIMenu(title: region, children: (groups[region] ?? []).map { identifier in UIAction(title: identifier.replacingOccurrences(of: "_", with: " ")) { _ in select(identifier) } }) }
        let choices: [UIMenuElement] = [UIAction(title: "Use device time zone") { _ in select(TimeZone.current.identifier) }] + menus
        zone.menu = UIMenu(children: choices); zone.showsMenuAsPrimaryAction = true
        content.addArrangedSubview(CompanionUI.label("What she calls you", size: 17)); content.addArrangedSubview(name); content.setCustomSpacing(32, after: name)
        content.addArrangedSubview(CompanionUI.label("Your time zone", size: 17)); content.addArrangedSubview(zone)
        let save = CompanionUI.button("Save") {}
        save.addAction(UIAction { [weak self, weak save] _ in guard let self, let save, save.isEnabled else { return }
            let preferred = (name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard preferred.count <= 60, TimeZone(identifier: zoneID) != nil else { self.alert("Check your profile", "Use a name up to 60 characters and a valid time zone."); return }; save.isEnabled = false; self.view.endEditing(true)
            self.task { defer { save.isEnabled = true }; try await self.state.save(["display_name": preferred, "time_zone": zoneID]); guard !self.ended else { return }; self.navigationController?.popViewController(animated: true) }
        }, for: .touchUpInside); pinAction(save)
    }
}

@MainActor
final class CompanionAppearanceViewController: CompanionScreen {
    private let state: CompanionState
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Appearance" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); render() }
    private func render() {
        content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() }
        for (key, name) in [("light", "Light"), ("dark", "Dark"), ("system", "System")] {
            let button = UIButton(type: .system); button.accessibilityLabel = name
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }; self.task { try await self.state.save(["appearance": key]); guard !self.ended else { return }; self.render() }
            }, for: .touchUpInside)
            let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill")); check.tintColor = CompanionUI.text; check.contentMode = .scaleAspectFit
            check.widthAnchor.constraint(equalToConstant: 16).isActive = true; check.heightAnchor.constraint(equalToConstant: 16).isActive = true; check.isHidden = state.settings?.appearance != key
            let line = UIStackView(arrangedSubviews: [CompanionUI.label(name, size: 15), UIView(), check]); line.spacing = 12; line.alignment = .center; line.isUserInteractionEnabled = false
            CompanionUI.inset(line, in: button, padding: .init(top: 17, left: 16, bottom: 17, right: 16)); button.backgroundColor = CompanionUI.card
            if state.settings?.appearance == key { button.accessibilityTraits.insert(.selected) }
            button.layer.borderWidth = 0.5; button.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor; button.layer.cornerRadius = 10
            content.addArrangedSubview(button)
        }
        note("System follows your device")
    }
}

@MainActor
final class CompanionMemoriesViewController: CompanionScreen {
    private let state: CompanionState
    private let list = UIStackView(), toggle = UISwitch()
    private var loadRevision = 0
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "What she remembers" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = ""; content.addArrangedSubview(CompanionUI.heading("What she remembers")); toggle.isOn = state.settings?.memoryEnabled == true; toggle.onTintColor = CompanionUI.pink; toggle.accessibilityLabel = "Remember things I share"
        note("The little things you choose to share. You decide what stays.")
        let header = UIStackView(arrangedSubviews: [CompanionUI.label("Remember things I share", bold: true), toggle]); header.spacing = 12; header.alignment = .center; content.addArrangedSubview(header)
        note("Optional memories save interests and preferences you share. Turning this off stops adding and using memories. You can delete them below; your visible chat history stays available.")
        toggle.addAction(UIAction { [weak self] _ in guard let self else { return }; self.toggle.isEnabled = false
            self.task { defer { self.toggle.isEnabled = true; self.toggle.isOn = self.state.settings?.memoryEnabled == true }; try await self.state.save(["memory_enabled": self.toggle.isOn]) }
        }, for: .valueChanged)
        row("Clear all memories", symbol: "trash") { [weak self] in self?.confirm("Clear all memories?", "Saved memories will be deleted. Your chat history stays available.", actionTitle: "Clear memories", destructive: true) { [weak self] in
            guard let self else { return }; self.task { let _: CompanionAcknowledgement = try await self.state.service.call("clear_memories"); try await self.load() }
        } }
        list.axis = .vertical; list.spacing = 12; content.addArrangedSubview(list); row("Refresh", symbol: "arrow.clockwise") { [weak self] in self?.task { [weak self] in guard let self else { return }; try await self.load() } }; task { try await self.load() }
        pinAction(CompanionUI.button("Talk to her") { [weak self] in self?.navigationController?.popToRootViewController(animated: true) })
    }
    private func load() async throws {
        loadRevision += 1; let revision = loadRevision
        let result: CompanionItems<CompanionMemory> = try await state.service.call("memories"); guard !ended, revision == loadRevision else { return }
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if result.items.isEmpty { list.addArrangedSubview(CompanionUI.label("No saved memories yet.", size: 15)) }
        for memory in result.items {
            let remove = CompanionUI.button(memory.body, symbol: "minus.circle", primary: false) { [weak self] in
                guard let self else { return }; self.confirm("Delete memory?", memory.body, actionTitle: "Delete", destructive: true) { [weak self] in guard let self else { return }; self.task { let _: CompanionAcknowledgement = try await self.state.service.call("delete_memory", ["memory_id": memory.id.uuidString]); try await self.load() } }
            }; remove.configuration?.cornerStyle = .large; remove.configuration?.titleAlignment = .leading; remove.contentHorizontalAlignment = .leading; list.addArrangedSubview(remove)
        }
    }
}

@MainActor
final class CompanionPrivacyViewController: CompanionScreen {
    private let state: CompanionState
    var onReview: (() -> Void)?, onHistory: (() -> Void)?, onMemories: (() -> Void)?, onPolicy: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Privacy & Data" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); render() }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); if isViewLoaded { render() } }
    private func render() {
        content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() }
        let sharing = state.settings?.consentVersion == "companion-v1"
        content.addArrangedSubview(CompanionUI.label(sharing ? "AI sharing is on" : "AI sharing is off", size: 26, bold: true))
        note("AI requests include messages, recent context, character settings, preferred name, time zone and enabled memories. Kiko uses Supabase and SiliconFlow. Voice recognition may use Apple's Speech service. User content is loaded from the server without a persistent device cache.")
        if sharing { row("Withdraw AI sharing", symbol: "hand.raised") { [weak self] in self?.confirm("Withdraw AI sharing?", "New replies and photo unlocks will stop. Existing chats and purchased photos stay available. Any reply in progress will be canceled without a charge.", actionTitle: "Withdraw") { [weak self] in
            guard let self else { return }; self.task { let value: CompanionSettingsResult = try await self.state.service.call("consent", ["accept": false, "version": "companion-v1"]); self.state.acceptSettings(value.settings); guard !self.ended else { return }; self.render() }
        } } } else { row("Review & enable AI sharing", symbol: "sparkles") { [weak self] in self?.onReview?() } }
        row("Manage conversations", symbol: "text.bubble") { [weak self] in self?.onHistory?() }
        row("Manage memories", symbol: "brain") { [weak self] in self?.onMemories?() }
        row("Privacy Policy", symbol: "doc.text") { [weak self] in self?.onPolicy?() }
    }
}

@MainActor
final class CompanionGuideViewController: CompanionScreen {
    override func viewDidLoad() {
        super.viewDidLoad(); title = "What you can do here"; content.spacing = 28
        for (index, item) in [("Chat Anytime", "Your AI companion is here to listen. Text or reviewed voice messages: 5 Diamonds per completed reply.", "companion_luna"), ("Share Moments", "Discover her gallery. Choose a setting and mood, then unlock a photo for 11 Diamonds.", "companion_sophie"), ("Make It Personal", "Choose her look and manner. Save the little things you share with optional memories.", "companion_ava")].enumerated() {
            let card = CompanionGuideCard(number: String(format: "%02d", index + 1), title: item.0, body: item.1, asset: item.2)
            content.addArrangedSubview(card)
        }
        note("History and New chat stay in the chat header. Report replies from their ••• menu. Manage your data and get support in Account.")
    }
}

@MainActor
private final class CompanionGuideCard: UIView {
    private let glow = CAGradientLayer()
    init(number: String, title: String, body: String, asset: String) {
        super.init(frame: .zero); backgroundColor = CompanionUI.card; layer.cornerRadius = 14; clipsToBounds = true
        glow.colors = [CompanionUI.purple.withAlphaComponent(0.05).cgColor, CompanionUI.pink.withAlphaComponent(0.40).cgColor]; glow.startPoint = .init(x: 0, y: 1); glow.endPoint = .init(x: 1, y: 0); layer.addSublayer(glow)
        let image = UIImageView(image: UIImage(named: asset)); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; image.translatesAutoresizingMaskIntoConstraints = false; addSubview(image)
        image.setContentHuggingPriority(.init(1), for: .vertical); image.setContentCompressionResistancePriority(.init(1), for: .vertical)
        let fade = CAGradientLayer(); fade.colors = [UIColor.clear.cgColor, UIColor.white.cgColor]; fade.startPoint = .init(x: 0, y: 0.5); fade.endPoint = .init(x: 0.65, y: 0.5); image.layer.mask = fade
        let count = CompanionUI.heading(number, size: 20); count.textColor = CompanionUI.secondary
        let heading = CompanionUI.heading(title, size: 23), detail = CompanionUI.label(body, size: 14); detail.textColor = CompanionUI.secondary
        let text = CompanionUI.stack([count, heading, detail], spacing: 8); text.translatesAutoresizingMaskIntoConstraints = false; addSubview(text)
        NSLayoutConstraint.activate([heightAnchor.constraint(greaterThanOrEqualToConstant: 190), image.topAnchor.constraint(equalTo: topAnchor), image.trailingAnchor.constraint(equalTo: trailingAnchor), image.bottomAnchor.constraint(equalTo: bottomAnchor), image.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.40), text.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16), text.topAnchor.constraint(equalTo: topAnchor, constant: 22), text.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20), text.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.62)])
        image.accessibilityElementsHidden = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); glow.frame = bounds; for image in subviews.compactMap({ $0 as? UIImageView }) { image.layer.mask?.frame = image.bounds } }
}
