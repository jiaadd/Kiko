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
        setting("How to use Kiko") { [weak self] in self?.coordinator?.guide() }
        setting("How she looks", detail: coordinator?.state.role?.name) { [weak self] in self?.coordinator?.chooseRole() }
        setting("Her personality") { [weak self] in self?.coordinator?.personality() }
        setting("What she remembers", detail: coordinator?.state.settings?.memoryEnabled == true ? "On" : "Off") { [weak self] in self?.coordinator?.memories() }
        setting("Her photos") { [weak self] in self?.coordinator?.photos() }
        setting("Diamonds Store", detail: coordinator?.state.wallet.map { "\($0.available) ◇" }) { [weak self] in self?.coordinator?.wallet() }
        setting("My profile", detail: coordinator?.state.settings?.displayName) { [weak self] in self?.coordinator?.profile() }
        setting("Sign-in information") { [weak self] in self?.coordinator?.signInInfo() }
        setting("Privacy & Data") { [weak self] in self?.coordinator?.privacy() }
        setting("Appearance", detail: coordinator?.state.settings?.appearance.capitalized) { [weak self] in self?.coordinator?.appearance() }
        setting("Help & Support") { [weak self] in self?.coordinator?.support() }
        setting("User Agreement") { [weak self] in self?.coordinator?.legal(.terms) }
        setting("Privacy Policy") { [weak self] in self?.coordinator?.legal(.privacy) }
        setting("Log out") { [weak self] in self?.confirm("Log out?", "Your chats, photos and Diamonds stay with your account.", actionTitle: "Log out") { [weak self] in self?.coordinator?.logout() } }
        setting("Delete account") { [weak self] in self?.coordinator?.deleteAccount() }
        note("Kiko is a virtual AI companion for adults aged 18 and over.")
    }
    private func setting(_ title: String, detail: String? = nil, action: @escaping () -> Void) {
        let button = UIButton(type: .system); button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.accessibilityLabel = title; button.accessibilityValue = detail
        let label = CompanionUI.label(title, size: 17), value = CompanionUI.label(detail ?? "", size: 14)
        value.textColor = CompanionUI.secondary; value.textAlignment = .right; value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let arrow = UIImageView(image: UIImage(systemName: "chevron.right")); arrow.tintColor = CompanionUI.secondary; arrow.contentMode = .scaleAspectFit
        let line = UIStackView(arrangedSubviews: [label, value, arrow]); line.spacing = 12; line.alignment = .center; line.isUserInteractionEnabled = false; line.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(line)
        let rule = UIView(); rule.backgroundColor = CompanionUI.secondary.withAlphaComponent(0.15); rule.translatesAutoresizingMaskIntoConstraints = false; button.addSubview(rule)
        NSLayoutConstraint.activate([button.heightAnchor.constraint(greaterThanOrEqualToConstant: 55), line.leadingAnchor.constraint(equalTo: button.leadingAnchor), line.trailingAnchor.constraint(equalTo: button.trailingAnchor), line.topAnchor.constraint(equalTo: button.topAnchor, constant: 15), line.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -15), arrow.widthAnchor.constraint(equalToConstant: 9), arrow.heightAnchor.constraint(equalToConstant: 14), rule.leadingAnchor.constraint(equalTo: button.leadingAnchor), rule.trailingAnchor.constraint(equalTo: button.trailingAnchor), rule.bottomAnchor.constraint(equalTo: button.bottomAnchor), rule.heightAnchor.constraint(equalToConstant: 0.5)])
        content.addArrangedSubview(button)
    }
}

@MainActor
final class CompanionPersonalityViewController: CompanionScreen {
    private let state: CompanionState
    private var sliders: [String: UISlider] = [:]
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Her personality" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); note("Shape how she talks with you. Changes apply to the next reply and keep your history and saved memories.")
        let items = [("playfulness", "Playfulness", "Serious", "Playful"), ("verbosity", "Reply length", "Brief", "Detailed"), ("depth", "Conversation depth", "Light", "Reflective"), ("energy", "Energy", "Calm", "Lively"), ("continuity", "Continuity", "In the moment", "Connected")]
        for (key, title, low, high) in items {
            let slider = UISlider(); slider.minimumValue = 0; slider.maximumValue = 1; slider.value = Float(state.settings?.personality[key] ?? 0.5); slider.minimumTrackTintColor = CompanionUI.pink; slider.accessibilityLabel = title
            let ends = UIStackView(arrangedSubviews: [CompanionUI.label(low, size: 13), CompanionUI.label(high, size: 13)]); ends.distribution = .equalSpacing
            content.addArrangedSubview(CompanionUI.stack([CompanionUI.label(title, size: 19, bold: true), slider, ends], spacing: 7)); sliders[key] = slider
        }
        let save = CompanionUI.button("Save personality") {}; save.removeTarget(nil, action: nil, for: .touchUpInside)
        save.addAction(UIAction { [weak self, weak save] _ in guard let self, let save, save.isEnabled else { return }; save.isEnabled = false
            let values = self.sliders.mapValues { Double($0.value) }
            self.task { defer { save.isEnabled = true }; try await self.state.save(["personality": values]); guard !self.ended else { return }; self.navigationController?.popViewController(animated: true) }
        }, for: .touchUpInside); content.addArrangedSubview(save)
    }
}

@MainActor
final class CompanionProfileViewController: CompanionScreen {
    private let state: CompanionState
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "My profile" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); let name = CompanionUI.field("Your preferred name", value: state.settings?.displayName ?? "")
        let zone = CompanionUI.field("Time zone", value: state.settings?.timeZone ?? TimeZone.current.identifier); zone.autocapitalizationType = .none; zone.autocorrectionType = .no
        content.addArrangedSubview(CompanionUI.label("What should she call you?", size: 24, bold: true)); content.addArrangedSubview(name)
        content.addArrangedSubview(CompanionUI.label("Your time zone", bold: true)); content.addArrangedSubview(zone)
        note("Use a time zone such as Asia/Shanghai, Europe/London or America/New_York.")
        row("Use device time zone", detail: TimeZone.current.identifier) { zone.text = TimeZone.current.identifier }
        let save = CompanionUI.button("Save") {}
        save.addAction(UIAction { [weak self, weak save] _ in guard let self, let save, save.isEnabled else { return }
            let preferred = (name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), timezone = (zone.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard preferred.count <= 60, TimeZone(identifier: timezone) != nil else { self.alert("Check your profile", "Use a name up to 60 characters and a valid time zone."); return }; save.isEnabled = false
            self.task { defer { save.isEnabled = true }; try await self.state.save(["display_name": preferred, "time_zone": timezone]); guard !self.ended else { return }; self.navigationController?.popViewController(animated: true) }
        }, for: .touchUpInside); content.addArrangedSubview(save)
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
        for (key, name) in [("light", "Light"), ("dark", "Dark"), ("system", "Follow system")] {
            row(name, symbol: state.settings?.appearance == key ? "checkmark.circle.fill" : "circle") { [weak self] in
                guard let self else { return }; self.task { try await self.state.save(["appearance": key]); guard !self.ended else { return }; self.render() }
            }
        }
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
        super.viewDidLoad(); toggle.isOn = state.settings?.memoryEnabled == true; toggle.onTintColor = CompanionUI.pink; toggle.accessibilityLabel = "Remember things I share"
        let header = UIStackView(arrangedSubviews: [CompanionUI.label("Remember things I share", bold: true), toggle]); header.spacing = 12; header.alignment = .center; content.addArrangedSubview(header)
        note("When enabled, she can save ordinary interests and preferences you explicitly share. Turning memories off stops using and adding them. Saved memories stay until you delete them. Deleting memories also resets the recent context used by the AI, while visible chat history stays available. Deleting a chat does not delete saved memories.")
        toggle.addAction(UIAction { [weak self] _ in guard let self else { return }; self.toggle.isEnabled = false
            self.task { defer { self.toggle.isEnabled = true; self.toggle.isOn = self.state.settings?.memoryEnabled == true }; try await self.state.save(["memory_enabled": self.toggle.isOn]) }
        }, for: .valueChanged)
        row("Clear all memories", symbol: "trash") { [weak self] in self?.confirm("Clear all memories?", "Saved memories will be deleted. Your chat history stays available.", actionTitle: "Clear memories", destructive: true) { [weak self] in
            guard let self else { return }; self.task { let _: CompanionAcknowledgement = try await self.state.service.call("clear_memories"); try await self.load() }
        } }
        list.axis = .vertical; list.spacing = 12; content.addArrangedSubview(list); row("Refresh", symbol: "arrow.clockwise") { [weak self] in self?.task { [weak self] in guard let self else { return }; try await self.load() } }; task { try await self.load() }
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
        super.viewDidLoad(); title = "How to use Kiko"
        for (title, body) in [("Chat anytime", "Choose a companion and start with a message. Each completed reply costs 5 Diamonds. Failed replies release the reserved Diamonds. History and New chat stay at the top of the conversation."), ("Share moments", "Use the microphone to record up to 60 seconds. Review and edit the transcript before sending. Only text goes to the chat model. You can replay your confirmed recording."), ("Make it personal", "Change her look or personality, choose a preferred name and time zone, and optionally enable memories. Changing her look keeps your conversations and memories."), ("Ask for a photo", "Choose preferences and browse matching photos from her prepared gallery. Confirm the actual photo's tags before unlocking it for 11 Diamonds. Previously unlocked photos are free to view again."), ("Keep control", "Manage memories and chats in Account. Report a reply using its Report action. Contact yhxy@kiko.com if you need help.")] {
            content.addArrangedSubview(CompanionUI.label(title, size: 23, bold: true)); note(body)
        }
    }
}
