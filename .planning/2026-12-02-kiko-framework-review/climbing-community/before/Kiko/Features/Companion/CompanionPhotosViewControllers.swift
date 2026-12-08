import UIKit

@MainActor
final class CompanionPhotosViewController: CompanionScreen {
    private let state: CompanionState
    private let ask: Bool
    private let list = UIStackView(), filters = UIStackView()
    private var criteria: [String: String] = [:]
    private var filterButtons: [String: [UIButton]] = [:]
    private var loaded: [CompanionPhoto] = []
    private var requests = CompanionPhotoPurchaseStore()
    private var buying = false, loadRevision = 0, hasSearched = false, searching = false
    private let purchased = CompanionUI.label("Purchased photos · 0", size: 13)
    private var askAction: UIButton?
    var onWallet: (() -> Void)?
    init(state: CompanionState, ask: Bool) { self.state = state; self.ask = ask; super.init(nibName: nil, bundle: nil); title = ask ? "Ask for a photo" : "Her photos" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.spacing = 16
        filters.axis = .vertical; filters.spacing = 16; list.axis = .vertical; list.spacing = 12
        if ask {
            overrideUserInterfaceStyle = .light; view.backgroundColor = .white
            if let background = view as? CompanionBackgroundView { background.isPlain = true }
            content.addArrangedSubview(filters)
            let askButton = CompanionUI.button("Ask her") { [weak self] in
                guard let self, !self.searching else { return }; self.view.endEditing(true)
                if self.hasSearched { self.hasSearched = false; self.showSearchState(); return }
                self.searching = true; self.askAction?.isEnabled = false
                self.askAction?.configuration?.title = "Finding photos…"
                self.task {
                    defer { self.searching = false; self.askAction?.isEnabled = true; self.showSearchState() }
                    try await self.load(showResults: true)
                }
            }
            askAction = askButton; list.isHidden = true
            pinAction(askButton)
            let heading = CompanionUI.label("Ask for a photo", size: 16, bold: true)
            let close = CompanionUI.icon("xmark", label: "Close", color: .black, background: .clear) { [weak self] in self?.navigationController?.dismiss(animated: true) }
            let header = UIStackView(arrangedSubviews: [heading, UIView(), close]); header.alignment = .center; content.insertArrangedSubview(header, at: 0)
        } else {
            let more = CompanionUI.button("Get more photos") { [weak self] in self?.showOffers() }
            pinAction(CompanionUI.stack([purchased, more], spacing: 12))
        }
        if !ask { navigationItem.rightBarButtonItem = CompanionUI.barItem(CompanionUI.icon("arrow.clockwise", label: "Refresh gallery", color: CompanionUI.text, background: .clear) { [weak self] in self?.reloadGallery() }) }
        content.addArrangedSubview(list)
        let loading = CompanionUI.label("Loading her gallery…", size: 14); loading.textColor = CompanionUI.secondary; list.addArrangedSubview(loading)
        if ask { filters.addArrangedSubview(CompanionUI.label("Loading preferences…", size: 14)); askAction?.isEnabled = false }
        task {
            defer { self.askAction?.isEnabled = true }
            do { try await self.load(first: true) }
            catch {
                if self.ask, let label = self.filters.arrangedSubviews.first as? UILabel { label.text = "Couldn't load preferences. Tap Ask her to retry." }
                throw error
            }
        }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); if ask { navigationController?.setNavigationBarHidden(true, animated: animated) }; if !loaded.isEmpty { task { try await self.load() } } }
    @objc private func reloadGallery() { task { try await self.load(first: self.ask && self.filterButtons.isEmpty) } }
    private func showOffers() {
        let vc = CompanionPhotoOffersViewController(state: state); vc.onWallet = onWallet; navigationController?.pushViewController(vc, animated: true)
    }
    private func load(first: Bool = false, showResults: Bool = false) async throws {
        loadRevision += 1; let revision = loadRevision
        let value: CompanionItems<CompanionPhoto> = try await state.service.call("photos", ["criteria": criteria]); guard !ended, revision == loadRevision else { return }
        loaded = value.items
        if showResults { hasSearched = true }
        if ask && (first || filterButtons.isEmpty) { makeFilters(value.items) }; showSearchState()
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if value.items.isEmpty { list.addArrangedSubview(CompanionUI.label(criteria.isEmpty ? "No photos are available for this companion yet." : "No matching photo in her gallery. Try fewer preferences. No Diamonds were charged.")); return }
        purchased.text = "Purchased photos · \(value.items.filter(\.unlocked).count)"
        for start in stride(from: 0, to: value.items.count, by: 2) {
            let line = UIStackView(); line.spacing = 12; line.distribution = .fillEqually
            for photo in value.items[start..<min(start + 2, value.items.count)] { line.addArrangedSubview(photoCard(photo)) }
            if line.arrangedSubviews.count == 1 { line.addArrangedSubview(UIView()) }; list.addArrangedSubview(line)
        }
        if ask && hasSearched { view.layoutIfNeeded(); scroll.scrollRectToVisible(list.convert(list.bounds, to: scroll), animated: true) }
    }
    private func showSearchState() {
        guard ask else { return }; filters.isHidden = hasSearched; list.isHidden = !hasSearched
        askAction?.configuration?.title = hasSearched ? "Change preferences" : "Ask her"
        if !hasSearched { scroll.setContentOffset(.zero, animated: false) }
    }
    private func photoCard(_ photo: CompanionPhoto) -> UIButton {
        let card = UIButton(type: .system); card.layer.cornerRadius = 15; card.clipsToBounds = true
        card.accessibilityLabel = photo.title; card.accessibilityValue = photo.unlocked ? "Purchased, view photo" : "Unlock for 11 Diamonds"
        card.addAction(UIAction { [weak self] _ in self?.open(photo) }, for: .touchUpInside)
        let image = CompanionImageView(); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; image.isUserInteractionEnabled = false; image.accessibilityElementsHidden = true
        image.display(photo.unlocked ? photo.url : nil, placeholder: UIImage(named: photo.previewAsset)); CompanionUI.inset(image, in: card, padding: .zero)
        card.heightAnchor.constraint(equalTo: card.widthAnchor, multiplier: 1.38).isActive = true
        if !photo.unlocked {
            let lock = CompanionUI.label("🔒  ◇ 11", size: 13); lock.textColor = .white; lock.textAlignment = .center; lock.backgroundColor = UIColor.black.withAlphaComponent(0.45); lock.layer.cornerRadius = 11; lock.clipsToBounds = true; lock.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(lock)
            NSLayoutConstraint.activate([lock.centerXAnchor.constraint(equalTo: card.centerXAnchor), lock.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10), lock.widthAnchor.constraint(greaterThanOrEqualToConstant: 86), lock.heightAnchor.constraint(equalToConstant: 28)])
        }
        return card
    }
    private func makeFilters(_ photos: [CompanionPhoto]) {
        filterButtons = [:]; filters.arrangedSubviews.forEach { filters.removeArrangedSubview($0); $0.removeFromSuperview() }
        for (key, label) in [("wearing", "Wearing"), ("where", "Where"), ("when", "When"), ("mood", "Mood"), ("hair", "Hair")] {
            let options = Array(Set(photos.compactMap { $0.tags[key] })).sorted()
            var buttons: [UIButton] = []
            for option in ["Any"] + options {
                let b = CompanionUI.button(option, primary: false) { [weak self] in self?.criteria[key] = option == "Any" ? nil : option; self?.refreshFilterButtons() }
                b.configuration?.contentInsets = .init(top: 8, leading: 6, bottom: 8, trailing: 6); b.configuration?.cornerStyle = .capsule
                b.configuration?.background.backgroundInsets = .init(top: 6, leading: 0, bottom: 6, trailing: 0)
                b.titleLabel?.numberOfLines = 0
                b.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var value = attributes; value.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13)); return value }
                b.accessibilityLabel = "\(label): \(option)"; b.accessibilityValue = option; buttons.append(b)
            }
            filterButtons[key] = buttons
            let choices = CompanionUI.stack([], spacing: 7)
            let columns = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 1 : 3
            for start in stride(from: 0, to: buttons.count, by: columns) {
                let line = UIStackView(arrangedSubviews: Array(buttons[start..<min(start + columns, buttons.count)])); line.spacing = 7; line.distribution = .fillEqually
                while line.arrangedSubviews.count < columns { line.addArrangedSubview(UIView()) }; choices.addArrangedSubview(line)
            }
            let heading = CompanionUI.label(label, size: 12); heading.textColor = .secondaryLabel
            filters.addArrangedSubview(CompanionUI.stack([heading, choices], spacing: 8))
        }
        refreshFilterButtons()
        let free = CompanionUI.field("In your own words"); free.keyboardType = .default; free.autocorrectionType = .yes; free.backgroundColor = UIColor(white: 0.965, alpha: 1); free.layer.borderColor = UIColor.black.withAlphaComponent(0.05).cgColor
        free.addAction(UIAction { [weak self, weak free] _ in self?.criteria["text"] = String((free?.text ?? "").prefix(300)) }, for: .editingChanged)
        filters.addArrangedSubview(free)
        filters.addArrangedSubview(CompanionUI.textButton("Clear preferences") { [weak self] in
            guard let self else { return }; self.criteria = [:]; self.hasSearched = false; self.makeFilters(self.loaded); self.task { try await self.load(first: true) }
        })
    }
    private func refreshFilterButtons() {
        for (key, buttons) in filterButtons { for button in buttons {
            let selected = button.accessibilityValue == (criteria[key] ?? "Any")
            button.configuration?.baseBackgroundColor = selected ? CompanionUI.pink.withAlphaComponent(0.15) : UIColor(white: 0.965, alpha: 1)
            button.configuration?.baseForegroundColor = selected ? CompanionUI.pink : .black
            button.accessibilityTraits = selected ? [.button, .selected] : .button
        } }
    }
    private func open(_ photo: CompanionPhoto) {
        guard !ended, !buying else { return }
        if photo.unlocked { navigationController?.pushViewController(CompanionPhotoViewController(service: state.service, id: photo.id), animated: true); return }
        confirm("Unlock this photo?", "\(photo.title)\n\(photo.tagLine)\n\n11 Diamonds. This photo will be added to your gallery.", actionTitle: "Unlock") { [weak self] in self?.purchase(photo) }
    }
    private func purchase(_ photo: CompanionPhoto) {
        guard !buying else { return }; buying = true
        let purchase = requests.request(photoID: photo.id, conversationID: state.conversation?.id)
        task { [weak self] in
            guard let self else { return }; defer { self.buying = false }
            let fields = purchase.fields
            do {
                let value: CompanionPurchaseResult = try await self.state.service.call("unlock", fields); self.state.acceptPurchase(value)
                guard !self.ended else { return }; self.requests.remove(photoID: photo.id); try await self.load()
                self.navigationController?.pushViewController(CompanionPhotoViewController(service: self.state.service, id: photo.id), animated: true)
            } catch {
                guard !self.ended else { return }
                if ["insufficient_diamonds", "not_found", "consent_required", "age_required", "invalid_request"].contains(CompanionFailure.symbolic(error)) { self.requests.remove(photoID: photo.id) }
                if CompanionFailure.symbolic(error) == "insufficient_diamonds" { self.confirm("More Diamonds needed", error.localizedDescription, actionTitle: "Diamonds Store") { [weak self] in self?.onWallet?() } }
                else { throw error }
            }
        }
    }
}

@MainActor
final class CompanionPhotoOffersViewController: CompanionScreen {
    private let state: CompanionState
    private let list = UIStackView(), purchased = CompanionUI.label("Purchased photos · —", size: 13)
    private var requests: [UUID: UUID] = [:], buying = false, loadRevision = 0
    var onWallet: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Get more photos" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.addArrangedSubview(purchased)
        row("Refresh offers", symbol: "arrow.clockwise") { [weak self] in guard let self else { return }; self.task { try await self.load() } }
        list.axis = .vertical; list.spacing = 18; content.addArrangedSubview(list); task { try await self.load() }
    }
    private func load() async throws {
        loadRevision += 1; let revision = loadRevision
        async let gallery: CompanionItems<CompanionPhoto> = state.service.call("photos", ["criteria": [:]])
        async let quoted: CompanionItems<CompanionOffer> = state.service.call("offers")
        let (photos, offers) = try await (gallery, quoted); guard !ended, revision == loadRevision else { return }
        purchased.text = "Purchased photos · \(photos.items.filter(\.unlocked).count)"
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if offers.items.isEmpty { list.addArrangedSubview(CompanionUI.label("No bundles available. You can unlock individual photos from Her photos.")) }
        for offer in offers.items {
            let button = UIButton(type: .system); button.backgroundColor = CompanionUI.card; button.layer.cornerRadius = 10
            button.accessibilityLabel = "\(offer.count) photos, \(offer.price) Diamonds"; button.addAction(UIAction { [weak self] _ in self?.buy(offer) }, for: .touchUpInside)
            let amount = CompanionUI.label("\(offer.count) photos", size: 15), price = CompanionUI.label("💎 \(offer.price)", size: 15)
            let line = UIStackView(arrangedSubviews: [amount, UIView(), price]); line.spacing = 10; line.alignment = .center; line.isUserInteractionEnabled = false
            CompanionUI.inset(line, in: button, padding: .init(top: 18, left: 16, bottom: 18, right: 16)); list.addArrangedSubview(button)

        }
    }
    private func buy(_ offer: CompanionOffer) {
        guard !buying else { return }
        confirm("Unlock these \(offer.count) photos?", offer.photos.map { $0.title }.joined(separator: "\n") + "\n\n\(offer.price) Diamonds. These photos will be added to your gallery.", actionTitle: "Unlock bundle") { [weak self] in
            guard let self, !self.buying else { return }; self.buying = true; let id = self.requests[offer.id] ?? UUID(); self.requests[offer.id] = id
            self.task { defer { self.buying = false }
                do {
                    let result: CompanionPurchaseResult = try await self.state.service.call("unlock", ["request_id": id.uuidString, "quote_id": offer.id.uuidString]); self.state.acceptPurchase(result); guard !self.ended else { return }; self.requests[offer.id] = nil; try await self.load(); self.alert("Photos unlocked", "\(result.items.count) photos added to Her photos.")
                } catch {
                    guard !self.ended else { return }
                    if CompanionFailure.symbolic(error) == "quote_changed" { try await self.load(); throw error }
                    if CompanionFailure.symbolic(error) == "insufficient_diamonds" { self.confirm("More Diamonds needed", error.localizedDescription, actionTitle: "Diamonds Store") { [weak self] in self?.onWallet?() } } else { throw error }
                }
            }
        }
    }
}

@MainActor
final class CompanionPhotoViewController: CompanionScreen {
    private let service: CompanionService, id: UUID
    private let image = CompanionImageView()
    init(service: CompanionService, id: UUID) { self.service = service; self.id = id; super.init(nibName: nil, bundle: nil); title = "Her photo" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); image.contentMode = .scaleAspectFit; image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: 1.5).isActive = true; content.addArrangedSubview(image)
        row("Reload photo", symbol: "arrow.clockwise") { [weak self] in guard let self else { return }; self.task { try await self.load() } }; task { try await self.load() }
    }
    private func load() async throws {
        let value: CompanionPhotoResult = try await service.call("photo", ["photo_id": id.uuidString]); guard !ended else { return }
        guard value.photo.unlocked, let url = value.photo.url else { throw CompanionFailure.code("not_found") }
        title = value.photo.title; image.display(url, placeholder: UIImage(named: value.photo.previewAsset))
    }
    override func endCommunitySession() { image.clear(); super.endCommunitySession() }
}
