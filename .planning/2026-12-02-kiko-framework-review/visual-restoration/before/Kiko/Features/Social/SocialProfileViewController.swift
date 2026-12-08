import UIKit

final class SocialProfileViewController: SocialScreen, UICollectionViewDataSource, UICollectionViewDelegate {
    var onOpenProfile: ((UUID) -> Void)?
    var onPeople: ((SocialPeopleSource) -> Void)?
    var onChat: ((SocialPerson) -> Void)?
    var onVideo: ((UUID) -> Void)?
    var onProfileUpdated: (() -> Void)?
    private let community: CommunityService
    private let authorID: UUID
    private var profile: SocialPerson?
    private var videos: [CommunityVideo] = []
    private var cursor: PageCursor?
    private var revision = 0
    private var loading = false
    private var changing = false
    private var authorizationEpoch = 0
    private let header = SocialProfileHeader()
    private var collection: UICollectionView!
    private let moderationButton = UIButton(type: .system)
    init(service: SocialService, community: CommunityService, authorID: UUID) { self.community = community; self.authorID = authorID; super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = nil; navigationItem.leftBarButtonItem = nil; navigationItem.rightBarButtonItem = nil
        let layout = UICollectionViewCompositionalLayout { _, environment in
            let width = (environment.container.effectiveContentSize.width - 50) / 2
            let height = VideoGridCell.height(for: width, captionFont: UIFontMetrics(forTextStyle: .caption1).scaledFont(for: PrototypeUI.font(13), compatibleWith: environment.traitCollection))
            let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(0.5), heightDimension: .absolute(height)))
            item.contentInsets = .init(top: 0, leading: 8, bottom: 0, trailing: 8)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)), subitems: [item, item])
            let section = NSCollectionLayoutSection(group: group); section.interGroupSpacing = 12; section.contentInsets = .init(top: 0, leading: 9, bottom: 12, trailing: 9)
            section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .estimated(730)), elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)]
            return section
        }
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout); collection.backgroundColor = .clear; collection.contentInsetAdjustmentBehavior = .never; collection.dataSource = self; collection.delegate = self
        collection.register(VideoGridCell.self, forCellWithReuseIdentifier: VideoGridCell.identifier); collection.register(SocialHeaderHost.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collection.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(collection)
        NSLayoutConstraint.activate([collection.topAnchor.constraint(equalTo: view.topAnchor), collection.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), collection.leadingAnchor.constraint(equalTo: view.leadingAnchor), collection.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        header.follow.addAction(UIAction { [weak self] _ in self?.followOrEdit() }, for: .touchUpInside)
        header.chat.addAction(UIAction { [weak self] _ in guard let self, let profile = self.profile, !self.ended else { return }; self.onChat?(profile) }, for: .touchUpInside)
        header.followers.addAction(UIAction { [weak self] _ in self?.openPeople(followers: true) }, for: .touchUpInside)
        header.following.addAction(UIAction { [weak self] _ in self?.openPeople(followers: false) }, for: .touchUpInside)
        header.more.addAction(UIAction { [weak self] _ in self?.fetchVideos(reset: false) }, for: .touchUpInside)
        header.retry.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .touchUpInside)
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
        moderationButton.setImage(UIImage(systemName: "ellipsis.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28)), for: .normal); moderationButton.tintColor = PrototypeUI.blue; moderationButton.accessibilityLabel = "Profile options"; moderationButton.addTarget(self, action: #selector(options), for: .touchUpInside)
        [back, moderationButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([back.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 10), back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), moderationButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -10), moderationButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), moderationButton.widthAnchor.constraint(equalToConstant: 44), moderationButton.heightAnchor.constraint(equalToConstant: 44)])
    }
    override func viewWillAppear(_ animated: Bool) { navigationController?.setNavigationBarHidden(true, animated: false); super.viewWillAppear(animated) }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { collection?.collectionViewLayout.invalidateLayout() } }
    override func refreshCommunityScreen() {
        guard isViewLoaded, !ended else { return }; revision += 1; let version = revision; loading = false
        header.retry.setTitle("Loading…", for: .normal)
        perform({ try await self.service.profile(self.authorID) }, apply: { [weak self] profile in
            guard let self, version == self.revision else { return }; self.profile = profile; self.header.configure(profile); self.collection.reloadData(); self.collection.collectionViewLayout.invalidateLayout(); self.fetchVideos(reset: true)
        }, failure: { [weak self] _ in
            guard let self, version == self.revision else { return }; self.profile = nil; self.videos = []; self.header.clear(); self.header.retry.setTitle("Couldn't load profile. Tap to retry.", for: .normal); self.collection.reloadData()
        })
    }
    override func handleSocialFailure(_ error: Error) -> Bool {
        guard SocialAuthorization.isDenied(error) else { return false }
        redactProfile(); return true
    }
    private func redactProfile() {
        authorizationEpoch += 1; revision += 1; cancelSocialOperations()
        profile = nil; videos = []; cursor = nil; loading = false; changing = false
        header.clear(); header.follow.isEnabled = true
        collection?.visibleCells.compactMap { $0 as? VideoGridCell }.forEach { $0.prepareForReuse() }
        collection?.reloadData(); header.retry.setTitle("Profile unavailable. Tap to retry.", for: .normal)
    }
    private func fetchVideos(reset: Bool) {
        guard !ended, !loading, profile != nil, reset || cursor != nil else { return }; loading = true
        let version = revision, cursor = reset ? nil : cursor
        perform({ try await self.service.videos(self.authorID, cursor: cursor) }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }; self.videos = CommunityValidation.merge(reset ? [] : self.videos, page.items); self.cursor = page.nextCursor; self.loading = false
            self.header.retry.setTitle(self.videos.isEmpty ? "No published videos" : nil, for: .normal); self.header.more.isHidden = page.nextCursor == nil; self.collection.reloadData()
        }, failure: { [weak self] _ in guard let self, version == self.revision else { return }; self.loading = false; self.header.retry.setTitle("Couldn't load videos. Tap to retry.", for: .normal) })
    }
    private func openPeople(followers: Bool) {
        guard !ended, profile != nil else { return }
        onPeople?(followers ? .followers(authorID) : .following(authorID))
    }
    private func followOrEdit() {
        guard let profile, !ended, !changing else { return }
        if profile.isSelf {
            let editor = SocialProfileEditor(service: service, profile: profile)
            editor.onSaved = { [weak self] in self?.onProfileUpdated?(); self?.refreshCommunityScreen() }
            present(UINavigationController(rootViewController: editor), animated: true)
        } else {
            changing = true; header.follow.isEnabled = false
            let epoch = authorizationEpoch
            perform({ try await self.service.follow(profile.id, value: !profile.isFollowing) }, apply: { [weak self] _ in
                guard let self, epoch == self.authorizationEpoch else { return }
                self.changing = false; self.header.follow.isEnabled = true
                // The mutation snapshot can precede a newer refresh or block. Reauthorize instead.
                self.refreshCommunityScreen()
            }, failure: { [weak self] error in
                guard let self, epoch == self.authorizationEpoch else { return }
                self.changing = false; self.header.follow.isEnabled = true; self.communityError(error)
            })
        }
    }
    @objc private func options() {
        guard let profile, !ended else { return }
        if profile.isSelf {
            let screen = SocialPeopleViewController(service: service, source: .blocked); navigationController?.pushViewController(screen, animated: true); return
        }
        let alert = UIAlertController(title: profile.preferredName, message: nil, preferredStyle: .actionSheet)
        if profile.isFriend {
            alert.addAction(UIAlertAction(title: profile.remark == nil ? "Set remark" : "Edit remark", style: .default) { [weak self] _ in
                self?.editFriendRemark(profile) { [weak self] _ in self?.refreshCommunityScreen() }
            })
        }
        alert.addAction(UIAlertAction(title: "Report", style: .default) { [weak self] _ in self?.showReport(target: profile.id, message: false) })
        alert.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak self] _ in
            guard let self else { return }; self.perform({ try await self.service.block(profile.id, value: true) }, apply: { self.redactProfile(); self.navigationController?.popViewController(animated: true) })
        }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); alert.popoverPresentationController?.sourceView = moderationButton; alert.popoverPresentationController?.sourceRect = moderationButton.bounds; present(alert, animated: true)
    }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { videos.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell { let cell = collectionView.dequeueReusableCell(withReuseIdentifier: VideoGridCell.identifier, for: indexPath) as! VideoGridCell; cell.configure(videos[indexPath.item]); return cell }
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView { let host = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! SocialHeaderHost; host.install(header); return host }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { guard !ended, videos[indexPath.item].available else { return }; onVideo?(videos[indexPath.item].id) }
    override func clearSocialState() {
        authorizationEpoch += 1; revision += 1; changing = false; loading = false; profile = nil; videos = []; cursor = nil; header.clear(); collection?.visibleCells.compactMap { $0 as? VideoGridCell }.forEach { $0.prepareForReuse() }; collection?.reloadData()
        if let nav = presentedViewController as? UINavigationController { nav.viewControllers.compactMap { $0 as? CommunityScreenLifecycle }.forEach { $0.endCommunitySession() } }
        onOpenProfile = nil; onPeople = nil; onChat = nil; onVideo = nil; onProfileUpdated = nil
    }
}

private final class SocialHeaderHost: UICollectionReusableView {
    override func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        let result = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
        let size = systemLayoutSizeFitting(CGSize(width: result.size.width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        result.size.height = ceil(size.height)
        return result
    }
    func install(_ view: UIView) { guard view.superview !== self else { return }; subviews.forEach { $0.removeFromSuperview() }; view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view); NSLayoutConstraint.activate([view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor), view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor)]) }
}
final class SocialProfileHeader: UIView {
    let cover = RemoteImageView(), avatar = RemoteImageView()
    let name = KikoTheme.title("", size: 28), identity = KikoTheme.body(""), bio = KikoTheme.body("")
    let follow = KikoTheme.button("Follow"), chat = KikoTheme.button("Chatting"), followers = UIButton(type: .system), following = UIButton(type: .system), more = UIButton(type: .system), retry = UIButton(type: .system)
    override init(frame: CGRect) {
        super.init(frame: frame); cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true; cover.layer.cornerRadius = 12; cover.backgroundColor = PrototypeUI.sky
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 40; avatar.layer.borderColor = UIColor.white.cgColor; avatar.layer.borderWidth = 2
        name.font = PrototypeUI.font(20, bold: true); identity.font = PrototypeUI.font(12)
        let names = UIStackView(arrangedSubviews: [name, identity]); names.axis = .vertical; names.spacing = 8
        let person = UIStackView(arrangedSubviews: [avatar, names]); person.spacing = 14; person.alignment = .top
        avatar.transform = CGAffineTransform(translationX: 0, y: -40)
        [name, identity, bio].forEach { $0.numberOfLines = 0; $0.setContentCompressionResistancePriority(.required, for: .vertical) }
        let counts = UIStackView(arrangedSubviews: [followers, following]); counts.distribution = .fillEqually
        let actions = UIStackView(arrangedSubviews: [follow, chat]); actions.spacing = 13; actions.distribution = .fillEqually
        follow.configuration?.baseBackgroundColor = UIColor(red: 1, green: 0.84, blue: 0.53, alpha: 1); follow.configuration?.baseForegroundColor = PrototypeUI.text; chat.configuration?.baseBackgroundColor = UIColor(red: 0.43, green: 0.84, blue: 0.94, alpha: 1); chat.configuration?.baseForegroundColor = PrototypeUI.text
        let videoHeading = PrototypeUI.heading("Video", size: 24); videoHeading.setContentCompressionResistancePriority(.required, for: .vertical)
        let stack = UIStackView(arrangedSubviews: [person, bio, counts, actions, videoHeading, retry, more]); stack.axis = .vertical; stack.spacing = 14
        cover.translatesAutoresizingMaskIntoConstraints = false; stack.translatesAutoresizingMaskIntoConstraints = false; addSubview(cover); addSubview(stack)
        more.setTitle("Load more videos", for: .normal); more.isHidden = true
        NSLayoutConstraint.activate([cover.topAnchor.constraint(equalTo: topAnchor), cover.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -9), cover.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 9), cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 1.20), stack.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 10), stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8), stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16), avatar.widthAnchor.constraint(equalToConstant: 80), avatar.heightAnchor.constraint(equalToConstant: 80)])
        clear()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(_ value: SocialPerson) { cover.load(value.coverURL); avatar.load(value.avatarURL); name.text = value.preferredName; identity.text = (value.remark == nil ? "" : value.displayName + "\n") + "@" + value.id.uuidString; identity.font = .preferredFont(forTextStyle: .caption1); bio.text = value.bio; followers.setTitle("\(value.followerCount) Followers", for: .normal); following.setTitle("\(value.followingCount) Following", for: .normal); follow.setTitle(value.isSelf ? "Edit profile" : value.isFollowing ? "Following" : "+ Follow", for: .normal); follow.isHidden = false; chat.isHidden = value.isSelf; followers.isEnabled = true; following.isEnabled = true }
    func clear() { cover.load(nil); avatar.load(nil); name.text = nil; identity.text = nil; bio.text = nil; follow.isHidden = true; chat.isHidden = true; followers.setTitle(nil, for: .normal); following.setTitle(nil, for: .normal); followers.isEnabled = false; following.isEnabled = false; more.isHidden = true; retry.setTitle(nil, for: .normal) }
}

final class SocialProfileEditor: SocialScreen {
    var onSaved: (() -> Void)?
    private let profile: SocialPerson
    private let name = UITextField(), bio = UITextView()
    private let preview = RemoteImageView(), coverPreview = RemoteImageView()
    private var coverPayload: (UUID, Data)?
    private var avatarPayload: (UUID, Data)?
    private var saving = false
    init(service: SocialService, profile: SocialPerson) { self.profile = profile; super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Edit Profile"; name.text = profile.displayName; name.placeholder = "Please enter the name…"; name.font = PrototypeUI.font(15); name.backgroundColor = .white; name.layer.cornerRadius = 11; name.layer.borderWidth = 0.5; name.layer.borderColor = PrototypeUI.text.cgColor
        let pad = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 1)); name.leftView = pad; name.leftViewMode = .always
        bio.text = profile.bio; bio.font = PrototypeUI.font(15); bio.backgroundColor = .clear; bio.accessibilityLabel = "Bio (up to 300 characters)"
        let bioCard = UIView(); bioCard.backgroundColor = .white; bioCard.layer.cornerRadius = 11; bioCard.layer.borderWidth = 0.5; bioCard.layer.borderColor = PrototypeUI.text.cgColor
        let bioLabel = UILabel(); bioLabel.text = "Bio · up to 300 characters"; bioLabel.font = PrototypeUI.font(12); bioLabel.textColor = KikoTheme.secondary; bioLabel.isAccessibilityElement = false
        [bioLabel, bio].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; bioCard.addSubview($0) }
        bio.textContainerInset = UIEdgeInsets(top: 0, left: 5, bottom: 4, right: 5)
        NSLayoutConstraint.activate([
            bioLabel.topAnchor.constraint(equalTo: bioCard.topAnchor, constant: 8), bioLabel.leadingAnchor.constraint(equalTo: bioCard.leadingAnchor, constant: 12), bioLabel.trailingAnchor.constraint(equalTo: bioCard.trailingAnchor, constant: -12),
            bio.topAnchor.constraint(equalTo: bioLabel.bottomAnchor, constant: 2), bio.leadingAnchor.constraint(equalTo: bioCard.leadingAnchor, constant: 2), bio.trailingAnchor.constraint(equalTo: bioCard.trailingAnchor, constant: -2), bio.bottomAnchor.constraint(equalTo: bioCard.bottomAnchor, constant: -4)
        ])
        coverPreview.load(profile.coverURL); coverPreview.contentMode = .scaleAspectFill; coverPreview.clipsToBounds = true; coverPreview.layer.cornerRadius = 11; coverPreview.backgroundColor = .white; coverPreview.layer.borderWidth = 0.5; coverPreview.layer.borderColor = PrototypeUI.text.cgColor
        let changeCover = UIButton(type: .system); changeCover.setTitle("▧\nChange the background image", for: .normal); changeCover.titleLabel?.numberOfLines = 2; changeCover.titleLabel?.textAlignment = .center; changeCover.titleLabel?.font = PrototypeUI.font(15); changeCover.backgroundColor = .white.withAlphaComponent(0.65); changeCover.translatesAutoresizingMaskIntoConstraints = false; coverPreview.addSubview(changeCover); coverPreview.isUserInteractionEnabled = true
        NSLayoutConstraint.activate([changeCover.leadingAnchor.constraint(equalTo: coverPreview.leadingAnchor), changeCover.trailingAnchor.constraint(equalTo: coverPreview.trailingAnchor), changeCover.bottomAnchor.constraint(equalTo: coverPreview.bottomAnchor), changeCover.heightAnchor.constraint(equalToConstant: 60)])
        changeCover.addAction(UIAction { [weak self] _ in self?.pickImage { [weak self] data in self?.coverPayload = (UUID(), data); self?.coverPreview.load(nil); self?.coverPreview.image = UIImage(data: data) } }, for: .touchUpInside)
        preview.load(profile.avatarURL); preview.contentMode = .scaleAspectFill; preview.clipsToBounds = true; preview.layer.cornerRadius = 11; preview.layer.borderWidth = 0.5; preview.layer.borderColor = PrototypeUI.text.cgColor
        let photo = UIButton(type: .system); photo.setTitle("+ Change photo", for: .normal); photo.addAction(UIAction { [weak self] _ in self?.pickImage { [weak self] data in self?.avatarPayload = (UUID(), data); self?.preview.load(nil); self?.preview.image = UIImage(data: data) } }, for: .touchUpInside)
        let photos = UIStackView(arrangedSubviews: [preview, photo]); photos.spacing = 14; photos.alignment = .center
        let stack = UIStackView(arrangedSubviews: [coverPreview, name, bioCard, photos]); stack.axis = .vertical; stack.spacing = 10; stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll); scroll.addSubview(stack)
        let saveButton = KikoTheme.button("Save"); saveButton.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(saveButton); saveButton.addTarget(self, action: #selector(save), for: .touchUpInside)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: saveButton.topAnchor, constant: -16), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 19), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -19), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -38), coverPreview.heightAnchor.constraint(equalToConstant: 200), name.heightAnchor.constraint(equalToConstant: 70), bioCard.heightAnchor.constraint(equalToConstant: 80), preview.widthAnchor.constraint(equalToConstant: 100), preview.heightAnchor.constraint(equalToConstant: 100), saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 19), saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -19), saveButton.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -20)])
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.cancel() }))
    }
    @objc private func cancel() { endCommunitySession() }
    @objc private func save() {
        guard !saving, !ended else { return }; let name = name.text ?? "", bio = bio.text ?? "", payload = avatarPayload, cover = coverPayload; saving = true; view.isUserInteractionEnabled = false; isModalInPresentation = true; navigationItem.rightBarButtonItem?.isEnabled = false
        perform({ () -> Void in
            _ = try await self.service.update(name: name, bio: bio)
            if let payload { _ = try await self.service.avatar(payload.1, id: payload.0) }
            if let cover { _ = try await self.service.cover(cover.1, id: cover.0) }
        }, apply: { self.onSaved?(); self.dismiss(animated: true); self.endCommunitySession() }, failure: { error in self.saving = false; self.view.isUserInteractionEnabled = true; self.isModalInPresentation = false; self.navigationItem.rightBarButtonItem?.isEnabled = true; self.communityError(error) })
    }
    override func clearSocialState() { name.text = nil; bio.text = nil; avatarPayload = nil; coverPayload = nil; preview.load(nil); coverPreview.load(nil); onSaved = nil }
}
