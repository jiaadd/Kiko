import PhotosUI
import UIKit

final class ClimbProfileViewController: ClimbScreen {
    var onPeople: ((SocialPeopleSource) -> Void)?
    var onOpenProfile: ((UUID) -> Void)?
    var onChat: ((SocialPerson) -> Void)?
    var onVideo: ((UUID) -> Void)?
    var onProfileUpdated: (() -> Void)?
    var onEdit: (() -> Void)?
    var onSettings: (() -> Void)?
    var onRecharge: (() -> Void)?
    var onSaved: (() -> Void)?
    private let service: SocialService
    private let climbing: ClimbService
    private let authorID: UUID
    private var person: SocialPerson?
    private var summary: ClimbSummary?
    private var posts: [CommunityVideo] = []
    private var visibleThumbnails: [UUID: ClimbThumbnail] = [:]
    private var pageWindow = ClimbPageWindow()
    private var cursor: PageCursor?
    private var following = false
    private var loading = false
    init(service: SocialService, climbing: ClimbService, authorID: UUID) { self.service = service; self.climbing = climbing; self.authorID = authorID; super.init(nibName: nil, bundle: nil); title = "Me" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        if authorID == service.userID { scrollTop.isActive = false; scrollTop = scroll.topAnchor.constraint(equalTo: view.topAnchor); scrollTop.isActive = true; scroll.contentInsetAdjustmentBehavior = .never }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(authorID == service.userID, animated: animated) }
    func updateProfile(_ profile: Profile) { if isViewLoaded && profile.id == authorID { refreshCommunityScreen() } }
    func updateSocialProfile(_ profile: SocialPerson) { guard profile.id == authorID else { return }; person = profile; if isViewLoaded { render() } }
    override func refreshCommunityScreen() {
        guard !ended, !loading else { return }; loading = true; pageWindow.reset(); cancelRequests()
        let isSelf = authorID == service.userID
        let pageSource = isSelf && !following ? "mine" : "feed"
        let onlyFollowing = isSelf && following
        perform({ () -> (SocialPerson, ClimbSummary, VideoPage) in
            async let person = self.service.profile(self.authorID); async let summary = self.climbing.summary(self.authorID)
            async let page = self.climbing.page(source: pageSource, author: isSelf ? nil : self.authorID, following: onlyFollowing)
            return try await (person, summary, page)
        }, apply: { [weak self] value in guard let self else { return }; self.loading = false; self.person = value.0; self.summary = value.1; self.posts = value.2.items; self.visibleThumbnails = [:]; self.cursor = value.2.nextCursor; self.render() }, failure: { [weak self] error in guard let self else { return }; self.loading = false; self.person = nil; self.summary = nil; self.posts = []; self.clearContent(); self.empty("Profile unavailable", message: error.localizedDescription); self.content.addArrangedSubview(ClimbUI.button("Retry") { [weak self] in self?.refreshCommunityScreen() }) })
    }
    private func render() {
        clearContent(); guard let person, let summary else { return }
        title = person.isSelf ? "Me" : person.preferredName
        if person.isSelf { navigationItem.rightBarButtonItems = [UIBarButtonItem(image: UIImage(systemName: "gearshape"), style: .plain, target: self, action: #selector(settings)), UIBarButtonItem(image: UIImage(systemName: "bookmark"), style: .plain, target: self, action: #selector(saved))] }
        else { let options = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), style: .plain, target: self, action: #selector(memberOptions)); options.accessibilityLabel = "Member options"; navigationItem.rightBarButtonItem = options }
        let cover = UIView(); cover.heightAnchor.constraint(equalToConstant: person.isSelf ? 240 : 176).isActive = true
        let coverImage: UIView
        if let url = person.coverURL { let image = RemoteImageView(); image.load(url, maximumPixelSize: 1024); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; coverImage = image }
        else { coverImage = ClimbHeroArtwork() }
        coverImage.translatesAutoresizingMaskIntoConstraints = false; cover.addSubview(coverImage)
        let edge: CGFloat = person.isSelf ? 16 : 0
        NSLayoutConstraint.activate([coverImage.topAnchor.constraint(equalTo: cover.topAnchor, constant: person.isSelf ? -12 : 0), coverImage.bottomAnchor.constraint(equalTo: cover.bottomAnchor), coverImage.leadingAnchor.constraint(equalTo: cover.leadingAnchor, constant: -edge), coverImage.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: edge)])
        content.addArrangedSubview(cover)
        if person.isSelf {
            cover.isUserInteractionEnabled = true
            let gear = ClimbUI.icon("gearshape", label: "Setting") { [weak self] in self?.onSettings?() }
            let saved = ClimbUI.icon("bookmark", label: "Saved posts") { [weak self] in self?.onSaved?() }
            [gear, saved].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; $0.backgroundColor = UIColor.black.withAlphaComponent(0.3); $0.layer.cornerRadius = 22; cover.addSubview($0) }
            NSLayoutConstraint.activate([gear.trailingAnchor.constraint(equalTo: cover.trailingAnchor, constant: -8), gear.topAnchor.constraint(equalTo: cover.topAnchor, constant: 50), saved.trailingAnchor.constraint(equalTo: gear.leadingAnchor, constant: -4), saved.centerYAnchor.constraint(equalTo: gear.centerYAnchor)])
            content.setCustomSpacing(-34, after: cover)
        }
        let avatar = RemoteImageView(); avatar.load(person.avatarURL, maximumPixelSize: 240); if person.avatarURL == nil { avatar.image = UIImage(systemName: "person.crop.circle.fill"); avatar.tintColor = ClimbUI.secondary }; avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 38; avatar.layer.borderWidth = 2; avatar.layer.borderColor = ClimbUI.lime.cgColor; NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 76), avatar.heightAnchor.constraint(equalToConstant: 76)])
        let action = ClimbUI.button(person.isSelf ? "Edit profile" : person.isFollowing ? "Following" : "Follow", color: person.isSelf ? ClimbUI.field : ClimbUI.lime) { [weak self] in self?.followOrEdit() }; action.configuration?.baseForegroundColor = person.isSelf ? .white : .black
        let identity = ClimbUI.stack([avatar, UIView(), action], horizontal: true); identity.alignment = .center; content.addArrangedSubview(identity)
        content.addArrangedSubview(ClimbUI.label(person.preferredName, 24, heavy: true))
        if let age = summary.age { content.addArrangedSubview(ClimbUI.label("Age \(age)", 12, color: ClimbUI.secondary)) }
        if !person.bio.isEmpty { content.addArrangedSubview(ClimbUI.label(person.bio, 15, color: ClimbUI.secondary)) }
        let climbs = stat(summary.climbs, "Climbs") { [weak self] in self?.following = false; self?.refreshCommunityScreen() }
        let fans = stat(summary.fans, "Fans") { [weak self] in self?.onPeople?(.followers(person.id)) }
        let follow = stat(summary.following, "Following") { [weak self] in self?.onPeople?(.following(person.id)) }
        let stats = ClimbUI.stack([climbs, fans, follow], horizontal: true); stats.distribution = .fillEqually; let statsBox = ClimbUI.inset(stats, 10); ClimbUI.rounded(statsBox, radius: 14); content.addArrangedSubview(statsBox)
        if !person.isSelf { content.addArrangedSubview(ClimbUI.button("Message") { [weak self] in self?.onChat?(person) }) }
        if person.isSelf {
            let icons = ClimbUI.stack(spacing: 12, horizontal: true); icons.distribution = .fillEqually
            for item in summary.achievements { let trophy = UIButton(type: .system); trophy.setImage(UIImage(systemName: item.earned ? "trophy.fill" : "trophy"), for: .normal); trophy.tintColor = item.earned ? ClimbUI.gold : ClimbUI.secondary; trophy.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 32), forImageIn: .normal); trophy.heightAnchor.constraint(equalToConstant: 54).isActive = true; trophy.accessibilityLabel = "\(item.title), \(item.earned ? "earned" : "locked")"; trophy.addAction(UIAction { [weak self] _ in self?.achievements() }, for: .touchUpInside); icons.addArrangedSubview(trophy) }
            let box = ClimbUI.inset(ClimbUI.stack([ClimbUI.label("My Achievements", 16, heavy: true), icons])); ClimbUI.rounded(box, radius: 14); content.addArrangedSubview(box)
            let coins = ClimbUI.button("Coin store", color: ClimbUI.gold) { [weak self] in self?.onRecharge?() }; coins.configuration?.cornerStyle = .large; content.addArrangedSubview(coins)
            content.addArrangedSubview(ClimbUI.feedTabs(following: following) { [weak self] selected in guard let self, !self.loading else { return }; self.following = selected; self.refreshCommunityScreen() })
        }
        if posts.isEmpty { empty(message: following ? "Follow climbers to see their posts here." : "Climbing posts will appear here.") }
        for start in stride(from: 0, to: posts.count, by: 3) {
            let row = ClimbUI.stack(spacing: 8, horizontal: true); row.distribution = .fillEqually
            for i in 0..<3 {
                if start+i < posts.count {
                    let post = posts[start+i]; let cell = visibleThumbnails[post.id] ?? ClimbThumbnail(post: post) { [weak self] in self?.onVideo?(post.id) }; visibleThumbnails[post.id] = cell; row.addArrangedSubview(cell)
                } else { row.addArrangedSubview(UIView()) }
            }
            content.addArrangedSubview(row)
        }
        if pageWindow.hasPrevious || cursor != nil {
            let paging = ClimbUI.stack(spacing: 10, horizontal: true); paging.distribution = .fillEqually
            if pageWindow.hasPrevious { paging.addArrangedSubview(ClimbUI.button("Previous posts", color: ClimbUI.field) { [weak self] in self?.previous() }) }
            if cursor != nil { paging.addArrangedSubview(ClimbUI.button("Next posts", color: ClimbUI.field) { [weak self] in self?.more() }) }
            content.addArrangedSubview(paging)
        }
    }
    override func endCommunitySession() { person = nil; summary = nil; posts = []; visibleThumbnails = [:]; pageWindow.reset(); super.endCommunitySession() }
    private func stat(_ count: Int, _ label: String, action: @escaping () -> Void) -> UIButton { let b = ClimbUI.button("\(count)\n\(label)", color: ClimbUI.card, action: action); b.configuration?.baseForegroundColor = .white; b.configuration?.contentInsets = .init(top: 6, leading: 2, bottom: 6, trailing: 2); b.configuration?.titleAlignment = .center; b.titleLabel?.numberOfLines = 2; b.titleLabel?.adjustsFontSizeToFitWidth = true; b.titleLabel?.minimumScaleFactor = 0.8; b.heightAnchor.constraint(equalToConstant: 60).isActive = true; return b }
    private func more() { guard let cursor else { return }; loadPage(start: cursor, previous: false) }
    private func previous() { guard pageWindow.hasPrevious else { return }; loadPage(start: pageWindow.previousStart, previous: true) }
    private func loadPage(start: PageCursor?, previous: Bool) {
        guard !loading, !ended else { return }; loading = true; let isSelf = authorID == service.userID
        perform({ try await self.climbing.page(source: isSelf && !self.following ? "mine" : "feed", author: isSelf ? nil : self.authorID, following: isSelf && self.following, cursor: start) }, apply: { [weak self] page in
            guard let self else { return }; self.loading = false; self.posts = page.items; self.visibleThumbnails = [:]; self.cursor = page.nextCursor
            if previous { self.pageWindow.retreat() } else if let start { self.pageWindow.advance(to: start) }
            self.render(); self.view.layoutIfNeeded()
            if let row = self.content.arrangedSubviews.first(where: { ($0 as? UIStackView)?.arrangedSubviews.contains(where: { $0 is ClimbThumbnail }) == true }) { self.scroll.setContentOffset(CGPoint(x: 0, y: max(0, row.convert(row.bounds, to: self.scroll).minY - 12)), animated: false) }
        }, failure: { [weak self] error in self?.loading = false; self?.communityError(error) })
    }
    private func followOrEdit() { guard let person else { return }; if person.isSelf { onEdit?() } else { perform({ try await self.service.follow(person.id, value: !person.isFollowing) }, apply: { [weak self] _ in self?.onProfileUpdated?(); self?.refreshCommunityScreen() }) } }
    @objc private func settings() { onSettings?() }
    @objc private func saved() { onSaved?() }
    private func achievements() { guard let summary else { return }; let screen = ClimbAchievementsViewController(service: climbing, initial: summary); screen.hidesBottomBarWhenPushed = true; navigationController?.pushViewController(screen, animated: true) }
    @objc private func memberOptions() {
        guard let person, !person.isSelf else { return }; let menu = UIAlertController(title: person.preferredName, message: nil, preferredStyle: .actionSheet)
        if person.isFriend { menu.addAction(UIAlertAction(title: "Set remark", style: .default) { [weak self] _ in self?.remark(person) }) }
        menu.addAction(UIAlertAction(title: "Report member", style: .default) { [weak self] _ in self?.report(person) })
        menu.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak self] _ in guard let self else { return }; let alert = UIAlertController(title: "Block \(person.displayName)?", message: "Manage blocked members in Settings > Blacklist.", preferredStyle: .alert); alert.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak self] _ in guard let self else { return }; self.perform({ try await self.service.block(person.id, value: true) }, apply: { [weak self] in self?.refreshCommunityScreen() }) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); self.present(alert, animated: true) })
        menu.addAction(UIAlertAction(title: "Cancel", style: .cancel)); menu.popoverPresentationController?.sourceView = view; menu.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1); present(menu, animated: true)
    }
    private func remark(_ person: SocialPerson) {
        let alert = UIAlertController(title: "Private remark", message: "Only you can see this name. Leave blank to clear.", preferredStyle: .alert); alert.addTextField { $0.text = person.remark; $0.placeholder = "Up to 40 characters" }; alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in guard let self, let text = alert?.textFields?.first?.text else { return }; self.perform({ try await self.service.friendRemark(person.id, remark: text) }, apply: { [weak self] _ in self?.refreshCommunityScreen() }) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
    }
    private func report(_ person: SocialPerson) {
        let alert = UIAlertController(title: "Report member", message: "Select a reason", preferredStyle: .actionSheet)
        for reason in ["spam", "nudity", "violence", "harassment", "misinformation", "other"] { alert.addAction(UIAlertAction(title: reason.capitalized, style: .default) { [weak self] _ in guard let self else { return }; let id = UUID(); self.perform({ try await self.service.report(id: id, target: person.id, message: false, reason: reason, details: "") }, apply: { [weak self] in self?.communityNotice("Report received", "Thank you. You can follow the status in Contact Us > My reports.") }) }) }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); alert.popoverPresentationController?.sourceView = view; alert.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1); present(alert, animated: true)
    }
}

private final class ClimbThumbnail: UIButton {
    private let picture = RemoteImageView()
    init(post: CommunityVideo, action: @escaping () -> Void) {
        super.init(frame: .zero); picture.load(post.coverURL ?? post.imageURLs.compactMap { $0 }.first, maximumPixelSize: 360); picture.contentMode = .scaleAspectFill; picture.clipsToBounds = true; picture.layer.cornerRadius = 12; picture.translatesAutoresizingMaskIntoConstraints = false; picture.isUserInteractionEnabled = false; addSubview(picture)
        NSLayoutConstraint.activate([heightAnchor.constraint(equalTo: widthAnchor, multiplier: 1.15), picture.topAnchor.constraint(equalTo: topAnchor), picture.leadingAnchor.constraint(equalTo: leadingAnchor), picture.trailingAnchor.constraint(equalTo: trailingAnchor), picture.bottomAnchor.constraint(equalTo: bottomAnchor)])
        accessibilityLabel = post.statusLabel.map { "\($0). \(post.caption ?? "Climbing post")" } ?? post.caption ?? "Open post"; addAction(UIAction { _ in action() }, for: .touchUpInside)
        if let status = post.statusLabel { let label = ClimbUI.label(status, 10, color: ClimbUI.lime); label.backgroundColor = UIColor.black.withAlphaComponent(0.7); label.translatesAutoresizingMaskIntoConstraints = false; addSubview(label); NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4), label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4), label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)]) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class ClimbAchievementsViewController: ClimbScreen {
    private let service: ClimbService; private var summary: ClimbSummary
    init(service: ClimbService, initial: ClimbSummary) { self.service = service; summary = initial; super.init(nibName: nil, bundle: nil); title = "My Achievements" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func refreshCommunityScreen() { cancelRequests(); render(); perform({ try await self.service.summary() }, apply: { [weak self] value in self?.summary = value; self?.render() }) }
    private func render() { clearContent(); for badge in summary.achievements { let icon = UIImageView(image: UIImage(systemName: badge.earned ? "trophy.fill" : "lock.fill")); icon.contentMode = .scaleAspectFit; icon.tintColor = badge.earned ? ClimbUI.gold : ClimbUI.secondary; icon.widthAnchor.constraint(equalToConstant: 44).isActive = true; let words = ClimbUI.stack([ClimbUI.label(badge.title, 18, heavy: true), ClimbUI.label(badge.description, 14, color: ClimbUI.secondary), ClimbUI.label(badge.earned ? "Earned" : "\(badge.progress) / \(badge.target)", 13, color: badge.earned ? ClimbUI.lime : ClimbUI.secondary)]); let card = ClimbUI.inset(ClimbUI.stack([icon, words], spacing: 16, horizontal: true)); ClimbUI.rounded(card); content.addArrangedSubview(card) } }
}

struct ClimbMediaSelection {
    private(set) var id = UUID()
    private(set) var data: Data?
    mutating func select(_ newData: Data) { if data != newData { id = UUID() }; data = newData }
    mutating func didUpload(id uploadedID: UUID) { if id == uploadedID { data = nil } }
    mutating func clear() { data = nil; id = UUID() }
}

final class ClimbProfileEditor: ClimbScreen, PHPickerViewControllerDelegate {
    var onSaved: (() -> Void)?
    private let service: SocialService; private let climbing: ClimbService; private let person: SocialPerson
    private let avatar = RemoteImageView(); private let name = AccountTextField(placeholder: "Nickname"); private let age = AccountTextField(placeholder: "Age (optional)"); private let bio = UITextView()
    private var avatarSelection = ClimbMediaSelection(); private var coverSelection = ClimbMediaSelection(); private var pickingCover = false; private var saving = false; private var loadedAge = false
    private var saveButton: UIButton!
    init(service: SocialService, climbing: ClimbService, person: SocialPerson) { self.service = service; self.climbing = climbing; self.person = person; super.init(nibName: nil, bundle: nil); title = "Edit profile" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(close)); scroll.refreshControl = nil
        avatar.load(person.avatarURL, maximumPixelSize: 240); if person.avatarURL == nil { avatar.image = UIImage(systemName: "camera.fill"); avatar.contentMode = .center; avatar.tintColor = .white; avatar.backgroundColor = ClimbUI.field } else { avatar.contentMode = .scaleAspectFill }; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 45; avatar.heightAnchor.constraint(equalToConstant: 90).isActive = true; avatar.widthAnchor.constraint(equalToConstant: 90).isActive = true
        let holder = UIView(); holder.heightAnchor.constraint(equalToConstant: 90).isActive = true; avatar.translatesAutoresizingMaskIntoConstraints = false; holder.addSubview(avatar); NSLayoutConstraint.activate([avatar.centerXAnchor.constraint(equalTo: holder.centerXAnchor), avatar.topAnchor.constraint(equalTo: holder.topAnchor)]); avatar.layer.borderColor = ClimbUI.lime.withAlphaComponent(0.6).cgColor; avatar.layer.borderWidth = 1; content.addArrangedSubview(holder)
        content.addArrangedSubview(ClimbUI.button("Change avatar", color: ClimbUI.field) { [weak self] in self?.pick(cover: false) }); content.addArrangedSubview(ClimbUI.button("Change cover", color: ClimbUI.field) { [weak self] in self?.pick(cover: true) })
        name.text = person.displayName; name.autocapitalizationType = .words; name.textContentType = .nickname; age.keyboardType = .numberPad; age.textContentType = nil
        for (title, field) in [("Nickname", name), ("Age", age)] { AccountCanvasViewController.style(field); content.addArrangedSubview(ClimbUI.label(title, 15, heavy: true)); content.addArrangedSubview(field) }
        content.addArrangedSubview(ClimbUI.label("About me", 15, heavy: true)); bio.text = person.bio; bio.accessibilityLabel = "About me"; bio.font = ClimbUI.font(16); bio.textColor = .white; bio.backgroundColor = ClimbUI.field; bio.layer.cornerRadius = 12; bio.textContainerInset = .init(top: 14, left: 12, bottom: 14, right: 12); bio.heightAnchor.constraint(equalToConstant: 140).isActive = true; content.addArrangedSubview(bio)
        saveButton = ClimbUI.button("Save") { [weak self] in self?.save() }; content.addArrangedSubview(saveButton); saveButton.isEnabled = false
    }
    override func refreshCommunityScreen() { guard !loadedAge, !saving else { return }; perform({ try await self.climbing.summary() }, apply: { [weak self] summary in self?.age.text = summary.age.map(String.init); self?.loadedAge = true; self?.saveButton.isEnabled = true }, failure: { [weak self] error in guard let self else { return }; self.communityError(error); let retry = ClimbUI.button("Retry profile") { [weak self] in self?.refreshCommunityScreen() }; self.content.addArrangedSubview(retry) }) }
    @objc private func close() { guard !saving else { return }; dismiss(animated: true) }
    private func pick(cover: Bool) { guard !ended, !saving else { return }; pickingCover = cover; var c = PHPickerConfiguration(); c.selectionLimit = 1; c.filter = .images; let p = PHPickerViewController(configuration: c); p.delegate = self; present(p, animated: true) }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true); guard let provider = results.first?.itemProvider else { return }; let cover = pickingCover
        provider.loadDataRepresentation(forTypeIdentifier: "public.image") { [weak self] data, _ in let jpeg = data.flatMap { SocialImagePreparation.jpeg($0) }; Task { @MainActor in guard let self, !self.ended, !self.saving else { return }; guard let jpeg else { self.communityNotice("Photo unavailable", "Choose a different photo."); return }; if cover { self.coverSelection.select(jpeg); self.communityNotice("Cover selected", "Tap Save to update your cover.") } else { self.avatarSelection.select(jpeg); self.avatar.contentMode = .scaleAspectFill; self.avatar.image = UIImage(data: jpeg) } } }
    }
    private func save() {
        guard !saving, loadedAge else { return }; let nickname = (name.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), text = bio.text ?? "", rawAge = (age.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nickname.isEmpty, nickname.count <= 40, text.count <= 300, rawAge.isEmpty || (Int(rawAge).map { (13...120).contains($0) } == true) else { communityNotice("Check your profile", "Use a nickname of 1–40 characters, a biography up to 300 characters, and an optional age from 13 to 120."); return }
        saving = true; saveButton.isEnabled = false; content.isUserInteractionEnabled = false; isModalInPresentation = true; navigationItem.hidesBackButton = true; view.endEditing(true)
        perform({ () -> Void in
            if let data = self.avatarSelection.data { let id = self.avatarSelection.id; _ = try await self.service.avatar(data, id: id); self.avatarSelection.didUpload(id: id) }
            if let data = self.coverSelection.data { let id = self.coverSelection.id; _ = try await self.service.cover(data, id: id); self.coverSelection.didUpload(id: id) }
            _ = try await self.service.update(name: nickname, bio: text); _ = try await self.climbing.updateAge(Int(rawAge))
        }, apply: { [weak self] in guard let self else { return }; self.saving = false; self.onSaved?(); self.dismiss(animated: true) }, failure: { [weak self] error in guard let self else { return }; self.saving = false; self.saveButton.isEnabled = true; self.content.isUserInteractionEnabled = true; self.isModalInPresentation = false; self.navigationItem.hidesBackButton = false; self.communityError(error) })
    }
    override func endCommunitySession() { avatarSelection.clear(); coverSelection.clear(); name.text = nil; age.text = nil; bio.text = nil; super.endCommunitySession() }
}
