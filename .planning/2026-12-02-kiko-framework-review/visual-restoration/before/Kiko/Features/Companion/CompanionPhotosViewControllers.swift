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
    private var buying = false, loadRevision = 0
    var onWallet: (() -> Void)?
    init(state: CompanionState, ask: Bool) { self.state = state; self.ask = ask; super.init(nibName: nil, bundle: nil); title = ask ? "Ask for a photo" : "Her photos" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); note(ask ? "Choose her look, setting and mood from her gallery. Preview matching photos before unlocking. 11 Diamonds per new photo." : "Your unlocked photos stay yours. Choose a character in How she looks to browse her gallery. Each new photo is 11 Diamonds.")
        filters.axis = .vertical; filters.spacing = 12; list.axis = .vertical; list.spacing = 20
        content.addArrangedSubview(filters)
        row("Photo bundles", symbol: "square.stack") { [weak self] in guard let self else { return }; let vc = CompanionPhotoOffersViewController(state: self.state); vc.onWallet = self.onWallet; self.navigationController?.pushViewController(vc, animated: true) }
        row("Refresh gallery", symbol: "arrow.clockwise") { [weak self] in guard let self else { return }; self.task { try await self.load() } }
        content.addArrangedSubview(list); task { try await self.load(first: true) }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); if !loaded.isEmpty { task { try await self.load() } } }
    private func load(first: Bool = false) async throws {
        loadRevision += 1; let revision = loadRevision
        let value: CompanionItems<CompanionPhoto> = try await state.service.call("photos", ["criteria": criteria]); guard !ended, revision == loadRevision else { return }
        loaded = value.items
        if first && ask { makeFilters(value.items) }
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if value.items.isEmpty { list.addArrangedSubview(CompanionUI.label(criteria.isEmpty ? "No photos are available for this companion yet." : "No matching photo in her gallery. Try fewer preferences. No Diamonds were charged.")); return }
        for photo in value.items {
            let image = CompanionImageView(); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; image.layer.cornerRadius = 24
            image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: 1.1).isActive = true
            image.display(photo.unlocked ? photo.url : nil, placeholder: UIImage(named: photo.previewAsset))
            let title = CompanionUI.label(photo.title, size: 21, bold: true)
            let tags = CompanionUI.label(photo.tagLine, size: 14); tags.textColor = CompanionUI.secondary
            let open = CompanionUI.button(photo.unlocked ? "View photo" : "Unlock · 11 Diamonds", symbol: photo.unlocked ? "photo" : "lock.fill") { [weak self] in self?.open(photo) }
            list.addArrangedSubview(CompanionUI.stack([image, title, tags, open], spacing: 10))
        }
    }
    private func makeFilters(_ photos: [CompanionPhoto]) {
        filterButtons = [:]
        for (key, label) in [("wearing", "Wearing"), ("where", "Where"), ("when", "When"), ("mood", "Mood"), ("hair", "Hair")] {
            let options = Array(Set(photos.compactMap { $0.tags[key] })).sorted()
            var buttons: [UIButton] = []
            for option in ["Any"] + options {
                let b = CompanionUI.button(option, primary: false) { [weak self] in self?.criteria[key] = option == "Any" ? nil : option; self?.refreshFilterButtons() }
                b.configuration?.contentInsets = .init(top: 9, leading: 10, bottom: 9, trailing: 10)
                b.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var value = attributes; value.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13)); return value }
                b.accessibilityLabel = "\(label): \(option)"; b.accessibilityValue = option; buttons.append(b)
            }
            filterButtons[key] = buttons
            let choices = UIStackView(arrangedSubviews: buttons); choices.spacing = 7; choices.distribution = .fillProportionally
            filters.addArrangedSubview(CompanionUI.stack([CompanionUI.label(label, size: 17, bold: true), choices], spacing: 7))
        }
        refreshFilterButtons()
        let free = CompanionUI.field("Other preferences"); free.autocorrectionType = .yes; filters.addArrangedSubview(free)
        filters.addArrangedSubview(CompanionUI.button("Ask her", symbol: "sparkles") { [weak self, weak free] in guard let self else { return }; self.criteria["text"] = String((free?.text ?? "").prefix(300)); self.view.endEditing(true); self.task { try await self.load() } })
        filters.addArrangedSubview(CompanionUI.button("Clear preferences", primary: false) { [weak self, weak free] in guard let self else { return }; self.criteria = [:]; free?.text = ""; self.filters.arrangedSubviews.forEach { self.filters.removeArrangedSubview($0); $0.removeFromSuperview() }; self.task { try await self.load(first: true) } })
    }
    private func refreshFilterButtons() {
        for (key, buttons) in filterButtons { for button in buttons {
            let selected = button.accessibilityValue == (criteria[key] ?? "Any")
            button.configuration?.baseBackgroundColor = selected ? CompanionUI.pink : CompanionUI.card
            button.configuration?.baseForegroundColor = selected ? .white : CompanionUI.text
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
    private let list = UIStackView()
    private var requests: [UUID: UUID] = [:], buying = false, loadRevision = 0
    var onWallet: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Photo bundles" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); note("Bundles include only the specific photos below that you don't own yet. Offers expire in 5 minutes. If your collection changes, refresh for a new offer.")
        row("Refresh offers", symbol: "arrow.clockwise") { [weak self] in guard let self else { return }; self.task { try await self.load() } }
        list.axis = .vertical; list.spacing = 18; content.addArrangedSubview(list); task { try await self.load() }
    }
    private func load() async throws {
        loadRevision += 1; let revision = loadRevision
        let offers: CompanionItems<CompanionOffer> = try await state.service.call("offers"); guard !ended, revision == loadRevision else { return }
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if offers.items.isEmpty { list.addArrangedSubview(CompanionUI.label("No bundles available. You can unlock individual photos from Her photos.")) }
        for offer in offers.items {
            let card = CompanionUI.stack([CompanionUI.label("\(offer.count) photos · \(offer.price) Diamonds", size: 22, bold: true)], spacing: 10)
            for photo in offer.photos {
                let preview = UIImageView(image: UIImage(named: photo.previewAsset)); preview.contentMode = .scaleAspectFill; preview.clipsToBounds = true; preview.layer.cornerRadius = 18; preview.heightAnchor.constraint(equalToConstant: 160).isActive = true
                card.addArrangedSubview(preview); card.addArrangedSubview(CompanionUI.label(photo.title + "\n" + photo.tagLine, size: 14))
            }
            card.addArrangedSubview(CompanionUI.button("Unlock bundle · \(offer.price) Diamonds", symbol: "lock.fill") { [weak self] in self?.buy(offer) }); list.addArrangedSubview(card)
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
