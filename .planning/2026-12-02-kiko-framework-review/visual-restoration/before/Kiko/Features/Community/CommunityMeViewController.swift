import UIKit

final class CommunityMeViewController: UIViewController, CommunityScreenLifecycle, UICollectionViewDataSource, UICollectionViewDelegate {
    var onMyTrips: (() -> Void)?
    private var profile: Profile
    private let store: AccountStore
    private let service: CommunityService
    private let name = KikoTheme.title("")
    private let avatar = RemoteImageView()
    private let balance = KikoTheme.title("—", size: 36)
    private let reservation = KikoTheme.body("")
    private let schedule = KikoTheme.body("")
    private let status = KikoTheme.body("")
    private let videoStatus = UIButton(type: .system)
    private let checkin = PrototypeUI.gradientButton("Check in")
    private let cover = RemoteImageView(), biography = KikoTheme.body(""), identity = KikoTheme.body("")
    private let following = UIButton(type: .system), followers = UIButton(type: .system), friends = UIButton(type: .system)
    private let header = UIStackView()
    private let walletRow = UIStackView()
    private var collection: UICollectionView!
    private lazy var videoModel = VideoFeedModel(service: service, source: .mine)
    var onRefreshIdentity: (() -> Void)?
    var onVideo: ((UUID) -> Void)?
    private let refresh = KikoTheme.button("Refresh wallet", primary: false)
    private var walletSnapshot: WalletCheckinSnapshot?
    private var wallet: CommunityWallet? { walletSnapshot?.wallet }
    private var operation: Task<Void, Never>?
    private var generation = 0
    private var claiming = false
    private var ended = false
    var onCollection: ((VideoCollectionSource) -> Void)?
    var onProfile: (() -> Void)?
    var onFollowers: (() -> Void)?
    var onFollowing: (() -> Void)?
    var onFriends: (() -> Void)?
    var onRecharge: (() -> Void)?
    var onSettings: (() -> Void)?

    init(profile: Profile, store: AccountStore, service: CommunityService) {
        self.profile = profile; self.store = store; self.service = service
        super.init(nibName: nil, bundle: nil)
        title = "Me"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() { view = TravelBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.title = nil
        let layout = UICollectionViewCompositionalLayout { _, environment in
            let width = (environment.container.effectiveContentSize.width - 50) / 2
            let height = VideoGridCell.height(for: width, captionFont: UIFontMetrics(forTextStyle: .caption1).scaledFont(for: PrototypeUI.font(13), compatibleWith: environment.traitCollection))
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(0.5), heightDimension: .absolute(height)))
            item.contentInsets = .init(top: 0, leading: 8, bottom: 0, trailing: 8)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)), subitems: [item, item])
            let section = NSCollectionLayoutSection(group: group); section.interGroupSpacing = 14; section.contentInsets = .init(top: 0, leading: 9, bottom: 20, trailing: 9)
            section.boundarySupplementaryItems = [.init(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(640)), elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)]
            return section
        }
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout); collection.backgroundColor = .clear; collection.contentInsetAdjustmentBehavior = .never; collection.dataSource = self; collection.delegate = self
        collection.register(VideoGridCell.self, forCellWithReuseIdentifier: VideoGridCell.identifier)
        collection.register(MeHeaderHost.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collection.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(collection)
        NSLayoutConstraint.activate([collection.topAnchor.constraint(equalTo: view.topAnchor), collection.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), collection.leadingAnchor.constraint(equalTo: view.leadingAnchor), collection.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        header.axis = .vertical; header.spacing = 12
        cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true; cover.layer.cornerRadius = 12; cover.backgroundColor = PrototypeUI.sky
        cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.52).isActive = true
        let coverHost = UIView(); coverHost.addSubview(cover); cover.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([cover.topAnchor.constraint(equalTo: coverHost.topAnchor), cover.leadingAnchor.constraint(equalTo: coverHost.leadingAnchor, constant: -17), cover.trailingAnchor.constraint(equalTo: coverHost.trailingAnchor, constant: 17), cover.bottomAnchor.constraint(equalTo: coverHost.bottomAnchor)])
        let gear = UIButton(type: .system); gear.setImage(UIImage(systemName: "gearshape"), for: .normal); gear.tintColor = .white; gear.accessibilityLabel = "Settings"; gear.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(gear)
        NSLayoutConstraint.activate([gear.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8), gear.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), gear.widthAnchor.constraint(equalToConstant: 44), gear.heightAnchor.constraint(equalToConstant: 44)])
        gear.addAction(UIAction { [weak self] _ in self?.onSettings?() }, for: .touchUpInside)
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 52; avatar.layer.borderColor = UIColor.white.cgColor; avatar.layer.borderWidth = 3
        avatar.widthAnchor.constraint(equalToConstant: 104).isActive = true; avatar.heightAnchor.constraint(equalToConstant: 104).isActive = true
        name.font = PrototypeUI.font(28, bold: true); name.text = profile.displayName; name.textColor = .white
        name.shadowColor = UIColor.black.withAlphaComponent(0.65); name.shadowOffset = CGSize(width: 0, height: 1)
        identity.font = PrototypeUI.font(13)
        let names = UIStackView(arrangedSubviews: [name, identity]); names.axis = .vertical; names.spacing = 5
        let edit = UIButton(type: .system); edit.setImage(UIImage(systemName: "square.and.pencil"), for: .normal); edit.accessibilityLabel = "Edit profile"
        edit.addAction(UIAction { [weak self] _ in self?.onProfile?() }, for: .touchUpInside)
        let person = UIStackView(arrangedSubviews: [avatar, names, edit]); person.spacing = 16; person.alignment = .center
        let personHost = UIView(); person.translatesAutoresizingMaskIntoConstraints = false; personHost.addSubview(person)
        NSLayoutConstraint.activate([person.topAnchor.constraint(equalTo: personHost.topAnchor, constant: -48), person.leadingAnchor.constraint(equalTo: personHost.leadingAnchor, constant: 8), person.trailingAnchor.constraint(equalTo: personHost.trailingAnchor, constant: -8), person.bottomAnchor.constraint(equalTo: personHost.bottomAnchor)])
        biography.font = PrototypeUI.font(14)
        [following, followers, friends].forEach { $0.titleLabel?.numberOfLines = 2; $0.setTitleColor(.white, for: .normal); $0.titleLabel?.font = PrototypeUI.font(16, bold: true); $0.titleLabel?.textAlignment = .center }
        friends.accessibilityLabel = "Friends"
        let counts = UIStackView(arrangedSubviews: [following, followers, friends]); counts.distribution = .fillEqually; counts.backgroundColor = UIColor(white: 0.55, alpha: 0.65); counts.layer.cornerRadius = 11; counts.heightAnchor.constraint(equalToConstant: 70).isActive = true
        following.addAction(UIAction { [weak self] _ in self?.onFollowing?() }, for: .touchUpInside); followers.addAction(UIAction { [weak self] _ in self?.onFollowers?() }, for: .touchUpInside)
        friends.addAction(UIAction { [weak self] _ in guard let self, !self.ended else { return }; self.onFriends?() }, for: .touchUpInside)
        balance.font = PrototypeUI.font(26, bold: true); balance.textColor = .yellow
        let recharge = PrototypeUI.gradientButton("Recharge"); recharge.titleLabel?.font = UIFontMetrics(forTextStyle: .callout).scaledFont(for: PrototypeUI.font(16, bold: true)); recharge.titleLabel?.adjustsFontForContentSizeCategory = true
        recharge.contentEdgeInsets = .init(top: 6, left: 10, bottom: 6, right: 10)
        recharge.setContentHuggingPriority(.required, for: .horizontal); recharge.setContentCompressionResistancePriority(.required, for: .horizontal); recharge.addAction(UIAction { [weak self] _ in self?.showWallet() }, for: .touchUpInside)
        let diamond = WalletDiamondArtwork(pile: false); diamond.widthAnchor.constraint(equalToConstant: 28).isActive = true; diamond.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let amount = UIStackView(arrangedSubviews: [diamond, balance]); amount.alignment = .center; amount.spacing = 4
        amount.setContentHuggingPriority(.required, for: .horizontal)
        [amount, UIView(), recharge].forEach { walletRow.addArrangedSubview($0) }; walletRow.alignment = .center; walletRow.spacing = 8
        walletRow.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        let daily = moduleButton("Check in", symbol: "calendar.badge.checkmark", color: UIColor(red: 0.86, green: 0.97, blue: 0.91, alpha: 1))
        daily.addAction(UIAction { [weak self] _ in self?.showCheckin() }, for: .touchUpInside)
        let saved = moduleButton("Saved", symbol: "bookmark.fill", color: UIColor(red: 0.88, green: 0.94, blue: 1, alpha: 1)); saved.addAction(UIAction { [weak self] _ in self?.onCollection?(.saved) }, for: .touchUpInside)
        let modules = UIStackView(arrangedSubviews: [daily, saved]); modules.spacing = 11; modules.distribution = .fillEqually
        let trips = AIChatUI.button("My Trips") { [weak self] in self?.onMyTrips?() }; trips.backgroundColor = .white; trips.layer.cornerRadius = 12
        let walletCard = UIStackView(arrangedSubviews: [walletRow, reservation, modules, trips, status, refresh]); walletCard.axis = .vertical; walletCard.spacing = 10; walletCard.backgroundColor = UIColor(white: 0.55, alpha: 0.65); walletCard.layer.cornerRadius = 22; walletCard.isLayoutMarginsRelativeArrangement = true; walletCard.directionalLayoutMargins = .init(top: 12, leading: 12, bottom: 18, trailing: 12)
        [coverHost, personHost, biography, counts, walletCard, PrototypeUI.heading("Video", size: 24), videoStatus].forEach { header.addArrangedSubview($0) }
        header.setCustomSpacing(0, after: coverHost)
        checkin.addAction(UIAction { [weak self] _ in self?.claimReward() }, for: .touchUpInside)
        refresh.addAction(UIAction { [weak self] _ in self?.loadWallet() }, for: .touchUpInside)
        videoStatus.addAction(UIAction { [weak self] _ in self?.videoModel.reload() }, for: .touchUpInside)
        videoModel.onChange = { [weak self] in
            guard let self else { return }
            self.videoStatus.setTitle(self.videoModel.loading && self.videoModel.items.isEmpty ? "Loading posts…" : self.videoModel.error != nil ? "Couldn't load posts. Tap to retry." : self.videoModel.items.isEmpty ? "No posts yet" : nil, for: .normal)
            self.videoStatus.isHidden = !self.videoModel.items.isEmpty && self.videoModel.error == nil
            if !self.videoModel.loading || self.videoModel.items.isEmpty { self.collection.reloadData() }
        }; renderWallet()
    }
    private func moduleButton(_ title: String, symbol: String, color: UIColor) -> UIButton {
        let button = UIButton(type: .custom); button.accessibilityLabel = title
        button.backgroundColor = color; button.layer.cornerRadius = 12
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
        let label = UILabel(); label.text = title; label.textColor = title == "Saved" ? PrototypeUI.blue : UIColor(red: 0.13, green: 0.60, blue: 0.46, alpha: 1)
        label.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: PrototypeUI.font(18, bold: true)); label.adjustsFontForContentSizeCategory = true; label.numberOfLines = 0
        let arrow = UIImageView(image: UIImage(systemName: "arrow.right.circle.fill")); arrow.tintColor = label.textColor.withAlphaComponent(0.35)
        let art: UIView = title == "Check in" ? MeCalendarArtwork() : UIImageView(image: UIImage(systemName: symbol))
        art.tintColor = PrototypeUI.blue; (art as? UIImageView)?.contentMode = .scaleAspectFit
        [label, arrow, art].forEach { $0.isUserInteractionEnabled = false; $0.isAccessibilityElement = false; $0.translatesAutoresizingMaskIntoConstraints = false; button.addSubview($0) }
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: button.topAnchor, constant: 10), label.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 10), label.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -8),
            arrow.leadingAnchor.constraint(equalTo: label.leadingAnchor), arrow.topAnchor.constraint(greaterThanOrEqualTo: label.bottomAnchor, constant: 6), arrow.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -12), arrow.widthAnchor.constraint(equalToConstant: 20), arrow.heightAnchor.constraint(equalToConstant: 20),
            art.widthAnchor.constraint(equalToConstant: title == "Check in" ? 60 : 36), art.heightAnchor.constraint(equalToConstant: title == "Check in" ? 54 : 36), art.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -4), art.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -2)
        ])
        return button
    }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { videoModel.items.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell { let cell = collectionView.dequeueReusableCell(withReuseIdentifier: VideoGridCell.identifier, for: indexPath) as! VideoGridCell; cell.configure(videoModel.items[indexPath.item]); return cell }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView { let host = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! MeHeaderHost; host.install(header); return host }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { let item = videoModel.items[indexPath.item]; if item.available { onVideo?(item.id) } }
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) { if indexPath.item >= videoModel.items.count - 4 { videoModel.loadMore() } }
    func updateSocialProfile(_ value: SocialPerson) { guard !ended else { return }; loadViewIfNeeded(); updateSocialIdentity(name: value.displayName, avatarURL: value.avatarURL); cover.load(value.coverURL); biography.text = value.bio; identity.text = "@" + value.id.uuidString; following.setTitle("\(value.followingCount)\nFollowing", for: .normal); followers.setTitle("\(value.followerCount)\nFollowers", for: .normal); friends.setTitle("\(value.friendCount)\nFriends", for: .normal); friends.accessibilityValue = "\(value.friendCount)" }
    private func showWallet() {
        onRecharge?()
    }
    private func showCheckin() {
        let sheet = MeCheckinScreen(); sheet.modalPresentationStyle = .overFullScreen; sheet.modalTransitionStyle = .crossDissolve; sheet.onReset = { [weak self] in self?.loadWallet() }; sheet.onClaim = { [weak self] in self?.claimReward() }; sheet.render(walletSnapshot); present(sheet, animated: true)
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { walletRow.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal; collection?.collectionViewLayout.invalidateLayout() } }
    override func viewWillAppear(_ animated: Bool) { navigationController?.setNavigationBarHidden(true, animated: false); super.viewWillAppear(animated); guard !ended else { return }; onRefreshIdentity?(); loadWallet(); videoModel.reload() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        videoModel.cancel()
        if !claiming { generation += 1; operation?.cancel(); operation = nil }
    }
    func updateProfile(_ profile: Profile) { guard !ended else { return }; self.profile = profile; name.text = profile.displayName }
    func updateSocialIdentity(name: String, avatarURL: URL?) {
        guard !ended else { return }
        self.name.text = name
        avatar.load(avatarURL)
        if avatarURL == nil { avatar.image = UIImage(systemName: "person.crop.circle.fill") }
    }
    func refreshCommunityScreen() { if !ended, isViewLoaded, view.window != nil, !claiming { loadWallet(); videoModel.reload(); onRefreshIdentity?() } }
    func endCommunitySession() { ended = true; (presentedViewController as? CommunityScreenLifecycle)?.endCommunitySession(); following.setTitle(nil, for: .normal); followers.setTitle(nil, for: .normal); friends.setTitle(nil, for: .normal); friends.accessibilityValue = nil; onVideo = nil; onCollection = nil; onRefreshIdentity = nil; onProfile = nil; onFollowing = nil; onFollowers = nil; onFriends = nil; onSettings = nil; onRecharge = nil; generation += 1; operation?.cancel(); operation = nil; walletSnapshot = nil; claiming = false; videoModel.clear(); cover.load(nil); biography.text = nil; identity.text = nil; avatar.load(nil); name.text = nil; if isViewLoaded { renderWallet() } }

    private func loadWallet() {
        guard !claiming, !ended else { return }
        generation += 1; let token = generation
        operation?.cancel(); walletSnapshot = nil; status.text = "Loading wallet…"; renderWallet()
        refresh.isEnabled = false
        operation = Task { [weak self] in
            guard let self else { return }
            defer { if token == self.generation { self.refresh.isEnabled = true; self.operation = nil } }
            do {
                let value = try await self.service.wallet()
                guard token == self.generation, !Task.isCancelled else { return }
                self.walletSnapshot = WalletCheckinSnapshot(wallet: value); self.status.text = nil; self.renderWallet()
            } catch {
                guard token == self.generation, !Task.isCancelled else { return }
                self.status.text = "We couldn't load your wallet. Tap Refresh wallet to try again."
                self.renderWallet()
            }
        }
    }
    private func renderWallet() {
        refresh.isHidden = wallet != nil || ended
        status.isHidden = status.text == nil || ended
        balance.text = wallet.map { "\($0.available)" } ?? "—"
        reservation.text = wallet.map { "\($0.reserved) reserved for videos in review" }
        reservation.isHidden = wallet?.reserved == 0 || wallet == nil
        schedule.text = wallet.map { "Day \($0.nextDay) · \($0.nextReward) Diamonds\nDaily check-in resets at midnight UTC. Complete seven consecutive days to earn 100 Diamonds." }
        checkin.configuration?.title = wallet?.claimedToday == true ? "Checked in today" : "Check in"
        checkin.isEnabled = wallet != nil && wallet?.claimedToday == false && !claiming
        checkin.configuration?.showsActivityIndicator = claiming
        (presentedViewController as? MeCheckinScreen)?.render(walletSnapshot, busy: claiming)
    }
    private func claimReward() {
        guard !ended, !claiming, wallet?.claimedToday == false else { return }
        generation += 1; let token = generation; operation?.cancel(); claiming = true
        refresh.isEnabled = false; renderWallet()
        operation = Task { [weak self] in
            guard let self else { return }
            defer { if token == self.generation { self.claiming = false; self.refresh.isEnabled = true; self.renderWallet(); self.operation = nil } }
            do {
                let value = try await self.service.checkin()
                guard token == self.generation, !Task.isCancelled else { return }
                self.walletSnapshot = WalletCheckinSnapshot(wallet: value); self.status.text = nil
                if let reward = value.reward, reward > 0 { self.communityNotice("Check-in complete", "\(reward) Diamonds earned. Your wallet has been updated.") }
            } catch {
                guard token == self.generation, !Task.isCancelled else { return }
                // A lost response can follow an accepted credit. Reload server state before another claim.
                self.walletSnapshot = nil; self.status.text = "Refresh your wallet to check whether today's reward was received."
                (self.presentedViewController as? MeCheckinScreen)?.dismiss(animated: true)
                self.communityError(error)
            }
        }
    }
    private func confirmLogout() {
        let alert = UIAlertController(title: "Log out of Kiko?", message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Log out", style: .destructive) { [weak self] _ in
            do { try self?.store.signOut() } catch { self?.communityError(error) }
        })
        present(alert, animated: true)
    }
}

/// Samples only the decorative calendar; the check-in control stays native.
private final class MeCalendarArtwork: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isAccessibilityElement = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard let image = UIImage(named: "me_calendar_source")?.cgImage,
              let crop = image.cropping(to: CGRect(x: 246, y: 946, width: 120, height: 122)) else { return }
        UIImage(cgImage: crop).draw(in: bounds)
    }
}

private final class MeHeaderHost: UICollectionReusableView {
    func install(_ view: UIView) { guard view.superview !== self else { return }; subviews.forEach { $0.removeFromSuperview() }; view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view); NSLayoutConstraint.activate([view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16), view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8)]) }
}
private final class MeDailyCard: UIView {
    private let gradient = CAGradientLayer()
    override init(frame: CGRect) {
        super.init(frame: frame)
        gradient.colors = [UIColor(red: 1, green: 0.85, blue: 0.52, alpha: 1).cgColor, UIColor(red: 1, green: 0.97, blue: 0.94, alpha: 1).cgColor, UIColor(red: 1, green: 0.97, blue: 0.94, alpha: 1).cgColor]
        gradient.locations = [0, 0.55, 1]; layer.insertSublayer(gradient, at: 0)
        layer.cornerRadius = 36; layer.borderWidth = 2; layer.borderColor = UIColor.white.cgColor; clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds; gradient.cornerRadius = 36 }
}
final class MeCheckinScreen: UIViewController, CommunityScreenLifecycle {
    var onClaim: (() -> Void)?
    var onReset: (() -> Void)?
    private var resetClock: WalletResetClock?
    private var timer: Timer?
    private let countdown = WalletUI.label("", style: .caption1)
    private var resetRequested = false
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); startCountdown() }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); timer?.invalidate(); timer = nil }
    private func startCountdown() {
        timer?.invalidate(); updateCountdown()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.updateCountdown() } }
    }
    private func updateCountdown() {
        guard let clock = resetClock else { countdown.text = nil; return }
        countdown.text = clock.text
        if clock.seconds == 0, !resetRequested { resetRequested = true; claim.isEnabled = false; timer?.invalidate(); timer = nil; onReset?() }
    }
    private let titleLabel = PrototypeUI.heading("Daily Moment", size: 27, outlined: true)
    private let days = UIStackView(), message = KikoTheme.body(""), claim = PrototypeUI.gradientButton("Check in")
    private var walletSnapshot: WalletCheckinSnapshot?
    private var wallet: CommunityWallet? { walletSnapshot?.wallet }
    override func loadView() { view = UIView(); view.backgroundColor = UIColor.black.withAlphaComponent(0.55) }
    override func viewDidLoad() {
        super.viewDidLoad()
        let card = MeDailyCard(); card.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(card)
        let stack = UIStackView(arrangedSubviews: [titleLabel, days, message, countdown, claim]); stack.axis = .vertical; stack.spacing = 20; stack.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(stack)
        days.axis = .vertical; days.spacing = 12; message.font = PrototypeUI.font(14); message.textAlignment = .center; message.textColor = UIColor(red: 0.64, green: 0.48, blue: 0.03, alpha: 1)
        let decoration = WalletDiamondArtwork(pile: true)
        decoration.translatesAutoresizingMaskIntoConstraints = false
        decoration.isUserInteractionEnabled = false
        decoration.accessibilityElementsHidden = true
        decoration.layer.cornerRadius = 42
        decoration.clipsToBounds = true
        view.addSubview(decoration)
        let close = UIButton(type: .system); close.setImage(UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 26)), for: .normal); close.tintColor = .white; close.accessibilityLabel = "Close check in"; close.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(close)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24), card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 30), card.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -60),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14), stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 24), stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22),
            decoration.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8), decoration.bottomAnchor.constraint(equalTo: card.topAnchor, constant: 8), decoration.widthAnchor.constraint(equalToConstant: 110), decoration.heightAnchor.constraint(equalToConstant: 84),
            close.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 18), close.centerXAnchor.constraint(equalTo: card.centerXAnchor), close.widthAnchor.constraint(equalToConstant: 44), close.heightAnchor.constraint(equalToConstant: 44)
        ])
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        claim.addAction(UIAction { [weak self] _ in self?.onClaim?() }, for: .touchUpInside)
        render(walletSnapshot)
    }
    func render(_ snapshot: WalletCheckinSnapshot?, busy: Bool = false) {
        if walletSnapshot?.id != snapshot?.id { resetRequested = false }
        walletSnapshot = snapshot
        resetClock = snapshot?.resetClock
        let wallet = snapshot?.wallet
        guard isViewLoaded else { return }
        days.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let rewards = [10, 10, 10, 10, 15, 20, 25]
        let highlightedDay = wallet.map { $0.claimedToday ? ($0.nextDay == 1 ? 7 : $0.nextDay - 1) : $0.nextDay }
        for range in [1...4, 5...7] {
            let row = UIStackView(); row.spacing = 7; row.alignment = .fill
            if range.lowerBound == 1 { row.distribution = .fillEqually }
            var tiles: [UIView] = []
            for day in range {
                let current = highlightedDay == day
                let tile = UIView()
                tile.backgroundColor = .white.withAlphaComponent(0.7)
                tile.layer.cornerRadius = 20
                tile.layer.borderWidth = 2
                tile.layer.borderColor = current ? PrototypeUI.text.cgColor : UIColor.white.cgColor
                let dayLabel = UILabel()
                dayLabel.text = current && wallet?.claimedToday == true ? "Claimed" : "Day \(day)"
                dayLabel.font = PrototypeUI.font(12, bold: true)
                dayLabel.textAlignment = .center
                let diamond = WalletDiamondArtwork(pile: false)
                diamond.layer.cornerRadius = 24
                diamond.clipsToBounds = true
                diamond.accessibilityElementsHidden = true
                diamond.isUserInteractionEnabled = false
                let rewardLabel = UILabel()
                rewardLabel.text = "\(rewards[day - 1])\nDiamonds"
                rewardLabel.font = PrototypeUI.font(11, bold: true)
                rewardLabel.numberOfLines = 2
                rewardLabel.textAlignment = .center
                [dayLabel, diamond, rewardLabel].forEach { child in
                    child.translatesAutoresizingMaskIntoConstraints = false
                    child.isAccessibilityElement = false
                    tile.addSubview(child)
                }
                tile.isAccessibilityElement = true
                tile.accessibilityTraits = .staticText
                tile.accessibilityLabel = "Day \(day), \(rewards[day - 1]) Diamonds" + (current ? (wallet?.claimedToday == true ? ", claimed today" : ", current reward") : "")
                NSLayoutConstraint.activate([
                    tile.heightAnchor.constraint(equalToConstant: 108),
                    dayLabel.topAnchor.constraint(equalTo: tile.topAnchor, constant: 8),
                    dayLabel.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 2),
                    dayLabel.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -2),
                    diamond.topAnchor.constraint(equalTo: dayLabel.bottomAnchor, constant: 1),
                    diamond.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
                    diamond.widthAnchor.constraint(equalToConstant: 48),
                    diamond.heightAnchor.constraint(equalToConstant: 48),
                    rewardLabel.topAnchor.constraint(equalTo: diamond.bottomAnchor),
                    rewardLabel.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 2),
                    rewardLabel.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -2),
                    rewardLabel.bottomAnchor.constraint(lessThanOrEqualTo: tile.bottomAnchor, constant: -4)
                ])
                row.addArrangedSubview(tile); tiles.append(tile)
            }
            if tiles.count == 3 { NSLayoutConstraint.activate([tiles[0].widthAnchor.constraint(equalTo: tiles[1].widthAnchor), tiles[2].widthAnchor.constraint(equalTo: tiles[0].widthAnchor, multiplier: 2, constant: 7)]) }
            days.addArrangedSubview(row)
        }
        message.text = wallet.map { "Day \($0.nextDay) · \($0.nextReward) Diamonds\nCheck in for 7 consecutive days to earn 100 Diamonds. Resets at midnight UTC." } ?? "Wallet unavailable. Close and refresh your wallet."
        claim.setTitle(wallet?.claimedToday == true ? "Claimed today" : busy ? "Checking in…" : "Check in", for: .normal)
        claim.isEnabled = wallet != nil && wallet?.claimedToday == false && !busy && resetClock?.seconds != 0
        // Boundary refresh can synchronously render a loading snapshot; finish this
        // render before invoking it so a nested refresh cannot be overwritten.
        updateCountdown()
        if timer == nil, viewIfLoaded?.window != nil, let clock = resetClock, clock.seconds > 0 { startCountdown() }
    }
    func refreshCommunityScreen() { onReset?() }
    func endCommunitySession() { timer?.invalidate(); timer = nil; resetClock = nil; countdown.text = nil; walletSnapshot = nil; onClaim = nil; onReset = nil; message.text = nil; days.arrangedSubviews.forEach { $0.removeFromSuperview() }; claim.isEnabled = false; dismiss(animated: false) }
}
