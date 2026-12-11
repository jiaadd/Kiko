import AVKit
import UIKit

final class ClimbHomeViewController: ClimbScreen {
    let service: ClimbService
    var onPublish: ((String?) -> Void)?
    var onPost: ((UUID) -> Void)?
    var onProfile: ((UUID) -> Void)?
    var onGuides: ((Bool) -> Void)?
    var onTopics: (() -> Void)?
    var onTopic: ((ClimbTopic) -> Void)?
    private var posts: [CommunityVideo] = []
    private var visibleCards: [UUID: ClimbPostCard] = [:]
    private var topics: [ClimbTopic] = []
    private var pageWindow = ClimbPageWindow()
    private var cursor: PageCursor?
    private var loading = false
    private var following = false
    private var liking = Set<UUID>()
    private var engagementRevision = 0
    private var backgroundLoading = false
    private var backgroundQueued = false
    private let topic: ClimbTopic?
    private let source: String
    private let authorID: UUID?
    init(service: ClimbService, topic: ClimbTopic? = nil, source: String = "feed", authorID: UUID? = nil) {
        self.service = service; self.topic = topic; self.source = source; self.authorID = authorID
        super.init(nibName: nil, bundle: nil)
        title = topic?.title ?? (source == "saved" ? "Saved" : source == "mine" ? "My Climbs" : "Kiko")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private var isHome: Bool { topic == nil && source == "feed" && authorID == nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "camera.fill"), style: .plain, target: self, action: #selector(publish))
        if isHome { scrollTop.isActive = false; scrollTop = scroll.topAnchor.constraint(equalTo: view.topAnchor); scrollTop.isActive = true; scroll.contentInsetAdjustmentBehavior = .never }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(isHome, animated: animated) }
    @objc private func publish() { onPublish?(topic?.id) }
    override func refreshCommunityScreen() {
        guard !loading, !ended else { return }; cancelRequests(); engagementRevision += 1; liking = []; backgroundLoading = false; backgroundQueued = false; loading = true; posts = []; visibleCards = [:]; pageWindow.reset(); cursor = nil; render()
        perform({ async let page = self.service.page(source: self.source, topic: self.topic?.id, author: self.authorID, following: self.following); async let catalog = self.service.catalog(); return try await (page, catalog) }, apply: { [weak self] result in
            let (page, catalog) = result
            guard let self else { return }; self.loading = false; self.posts = page.items; self.cursor = page.nextCursor; self.topics = catalog.topics; self.render()
            #if DEBUG
            if self.isHome { NSLog("Kiko entry milestone=a_feed_data_applied uptime=%.3f", ProcessInfo.processInfo.systemUptime) }
            #endif
        }, failure: { [weak self] error in self?.loading = false; self?.render(error: error) })
    }
    private func more() { guard let cursor else { return }; loadPage(start: cursor, previous: false) }
    private func previous() { guard pageWindow.hasPrevious else { return }; loadPage(start: pageWindow.previousStart, previous: true) }
    private func loadPage(start: PageCursor?, previous: Bool) {
        guard !loading, !ended else { return }; cancelContentRequests(); engagementRevision += 1; backgroundLoading = false; backgroundQueued = false; loading = true
        perform({ try await self.service.page(source: self.source, topic: self.topic?.id, author: self.authorID, following: self.following, cursor: start) }, apply: { [weak self] page in
            guard let self else { return }; self.loading = false; self.posts = page.items; self.visibleCards = [:]; self.cursor = page.nextCursor
            if previous { self.pageWindow.retreat() } else if let start { self.pageWindow.advance(to: start) }
            self.render(); self.view.layoutIfNeeded()
            if let first = self.content.arrangedSubviews.first(where: { $0 is ClimbPostCard }) { self.scroll.scrollRectToVisible(first.convert(first.bounds, to: self.scroll), animated: false) }
        }, failure: { [weak self] error in self?.loading = false; self?.communityError(error) })
    }
    private func render(error: Error? = nil) {
        clearContent()
        if isHome {
            content.addArrangedSubview(hero())
            let all = UIButton(type: .system); all.setTitle("See all ›", for: .normal); all.tintColor = ClimbUI.secondary; all.addAction(UIAction { [weak self] _ in self?.onTopics?() }, for: .touchUpInside)
            let title = ClimbUI.stack([ClimbUI.label("Featured Topics", 16, heavy: true), UIView(), all], horizontal: true)
            let chips = ClimbUI.stack(spacing: 8, horizontal: true)
            for topic in topics {
                let b = UIButton(type: .custom); b.accessibilityLabel = "Open topic " + topic.title
                let art = UIImageView(image: UIImage(named: topic.artwork)); art.contentMode = .scaleAspectFill; art.clipsToBounds = true; art.layer.cornerRadius = 9; art.alpha = 0.65
                let label = ClimbUI.label("#" + topic.title, 10, heavy: true); label.textAlignment = .center
                [art, label].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; b.addSubview($0); $0.isUserInteractionEnabled = false }
                NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 74), art.leadingAnchor.constraint(equalTo: b.leadingAnchor), art.trailingAnchor.constraint(equalTo: b.trailingAnchor), art.topAnchor.constraint(equalTo: b.topAnchor), art.bottomAnchor.constraint(equalTo: b.bottomAnchor), label.leadingAnchor.constraint(equalTo: b.leadingAnchor, constant: 2), label.trailingAnchor.constraint(equalTo: b.trailingAnchor, constant: -2), label.bottomAnchor.constraint(equalTo: b.bottomAnchor, constant: -5)])
                b.addAction(UIAction { [weak self] _ in self?.onTopic?(topic) }, for: .touchUpInside); chips.addArrangedSubview(b)
            }
            let rail = UIScrollView(); rail.showsHorizontalScrollIndicator = false; rail.addSubview(chips); chips.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([chips.leadingAnchor.constraint(equalTo: rail.contentLayoutGuide.leadingAnchor), chips.trailingAnchor.constraint(equalTo: rail.contentLayoutGuide.trailingAnchor), chips.topAnchor.constraint(equalTo: rail.contentLayoutGuide.topAnchor), chips.bottomAnchor.constraint(equalTo: rail.contentLayoutGuide.bottomAnchor), chips.heightAnchor.constraint(equalTo: rail.frameLayoutGuide.heightAnchor), rail.heightAnchor.constraint(equalToConstant: 74)])
            let box = ClimbUI.inset(ClimbUI.stack([title, rail], spacing: 8)); ClimbUI.rounded(box); content.addArrangedSubview(box)
            content.addArrangedSubview(ClimbUI.feedTabs(following: following) { [weak self] selected in guard let self, !self.loading else { return }; self.following = selected; self.refreshCommunityScreen() })
        }
        if let error { content.addArrangedSubview(ClimbUI.label(error.localizedDescription, 14, color: ClimbUI.secondary)); content.addArrangedSubview(ClimbUI.button("Retry") { [weak self] in self?.refreshCommunityScreen() }); return }
        if loading && posts.isEmpty { let spinner = UIActivityIndicatorView(style: .medium); spinner.color = ClimbUI.lime; spinner.startAnimating(); content.addArrangedSubview(spinner); return }
        if posts.isEmpty { empty(message: following ? "Follow climbers to see their latest stories." : "Share your first climbing story."); content.addArrangedSubview(ClimbUI.button("Create a post") { [weak self] in self?.publish() }) }
        for post in posts {
            let card = visibleCards[post.id] ?? ClimbPostCard(post: post, open: { [weak self] in self?.onPost?(post.id) }, profile: { [weak self] in if let id = post.author?.id { self?.onProfile?(id) } }, like: { [weak self] in self?.like(post) }, options: { [weak self] in self?.options(post) }); visibleCards[post.id] = card; content.addArrangedSubview(card)
        }
        if pageWindow.hasPrevious || cursor != nil {
            let paging = ClimbUI.stack(spacing: 10, horizontal: true); paging.distribution = .fillEqually
            if pageWindow.hasPrevious { paging.addArrangedSubview(ClimbUI.button("Previous posts", color: ClimbUI.field) { [weak self] in self?.previous() }) }
            if cursor != nil { paging.addArrangedSubview(ClimbUI.button("Next posts", color: ClimbUI.field) { [weak self] in self?.more() }) }
            content.addArrangedSubview(paging)
        }
    }
    private func hero() -> UIView {
        let box = UIView(); box.heightAnchor.constraint(equalToConstant: 330).isActive = true
        let sky = ClimbHeroArtwork()
        let brand = ClimbUI.heading("Kiko", size: 29); brand.textColor = .black
        let camera = ClimbUI.icon("camera.fill", label: "Create a post") { [weak self] in self?.publish() }; camera.tintColor = ClimbUI.lime; camera.backgroundColor = .black; camera.layer.cornerRadius = 22; camera.layer.borderColor = UIColor.white.cgColor; camera.layer.borderWidth = 1.5
        let guide = feature("Skills\nGuide", artwork: "climb_feature_guide", bright: true) { [weak self] in self?.onGuides?(false) }
        let video = feature("Tutorial\nVideo", artwork: "climb_feature_video", bright: false) { [weak self] in self?.onGuides?(true) }
        let features = ClimbUI.stack([guide, video], spacing: 8, horizontal: true); features.distribution = .fillEqually
        [sky, brand, camera, features].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; box.addSubview($0) }
        NSLayoutConstraint.activate([sky.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: -16), sky.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: 16), sky.topAnchor.constraint(equalTo: box.topAnchor, constant: -12), sky.bottomAnchor.constraint(equalTo: box.bottomAnchor), brand.leadingAnchor.constraint(equalTo: box.leadingAnchor), brand.topAnchor.constraint(equalTo: box.topAnchor, constant: 54), camera.trailingAnchor.constraint(equalTo: box.trailingAnchor), camera.centerYAnchor.constraint(equalTo: brand.centerYAnchor), features.leadingAnchor.constraint(equalTo: box.leadingAnchor), features.trailingAnchor.constraint(equalTo: box.trailingAnchor), features.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -6), features.heightAnchor.constraint(equalToConstant: 94)])
        return box
    }
    private func feature(_ title: String, artwork: String, bright: Bool, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .custom); b.backgroundColor = bright ? ClimbUI.lime : ClimbUI.field; b.layer.cornerRadius = 20; b.clipsToBounds = true; b.layer.borderColor = UIColor.white.withAlphaComponent(0.7).cgColor; b.layer.borderWidth = 1; b.accessibilityLabel = title.replacingOccurrences(of: "\n", with: " "); b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        let text = ClimbUI.heading(title, size: 18); text.textColor = bright ? .black : .white
        let art = UIImageView(image: UIImage(named: artwork)); art.contentMode = .scaleAspectFit
        let go = ClimbUI.label("Go  ›", 11, color: bright ? ClimbUI.lime : .black, heavy: true); go.textAlignment = .center; go.backgroundColor = bright ? .black : ClimbUI.lime; go.layer.cornerRadius = 10; go.clipsToBounds = true
        [art, text, go].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; $0.isUserInteractionEnabled = false; b.addSubview($0) }
        NSLayoutConstraint.activate([art.trailingAnchor.constraint(equalTo: b.trailingAnchor, constant: -4), art.centerYAnchor.constraint(equalTo: b.centerYAnchor), art.widthAnchor.constraint(equalTo: b.widthAnchor, multiplier: 0.48), art.heightAnchor.constraint(equalTo: b.heightAnchor, constant: -8), text.leadingAnchor.constraint(equalTo: b.leadingAnchor, constant: 12), text.topAnchor.constraint(equalTo: b.topAnchor, constant: 12), text.trailingAnchor.constraint(lessThanOrEqualTo: b.trailingAnchor, constant: -58), go.leadingAnchor.constraint(equalTo: text.leadingAnchor), go.bottomAnchor.constraint(equalTo: b.bottomAnchor, constant: -10), go.widthAnchor.constraint(equalToConstant: 48), go.heightAnchor.constraint(equalToConstant: 20)])
        return b
    }
    private func like(_ post: CommunityVideo) {
        guard !loading, !ended, !liking.contains(post.id), let current = posts.first(where: { $0.id == post.id }), current.status == "published" else { return }
        liking.insert(post.id); engagementRevision += 1
        visibleCards[post.id]?.updateEngagements(current, busy: true)
        perform({ try await self.service.community.set("like", id: current.id, value: !current.isLiked) }, apply: { [weak self] changed in
            guard let self else { return }; self.liking.remove(current.id); self.engagementRevision += 1
            if let i = self.posts.firstIndex(where: { $0.id == changed.id }) { self.posts[i] = changed; self.visibleCards[changed.id]?.updateEngagements(changed) }
            if self.backgroundQueued { self.refreshVisiblePosts() }
        }, failure: { [weak self] error in
            guard let self else { return }; self.liking.remove(current.id); self.engagementRevision += 1
            if let value = self.posts.first(where: { $0.id == current.id }) { self.visibleCards[current.id]?.updateEngagements(value) }
            self.communityError(error); if self.backgroundQueued { self.refreshVisiblePosts() }
        })
    }
    /// Realtime echoes revalidate the current server page without rebuilding the hero or images.
    func refreshVisiblePosts() {
        guard !ended else { return }
        guard !loading, !backgroundLoading, liking.isEmpty else { backgroundQueued = true; return }
        guard !posts.isEmpty else { refreshCommunityScreen(); return }
        backgroundQueued = false; backgroundLoading = true; let revision = engagementRevision
        perform({ try await self.service.page(source: self.source, topic: self.topic?.id, author: self.authorID, following: self.following, cursor: self.pageWindow.currentStart) }, contentLoad: true, apply: { [weak self] page in
            guard let self else { return }; self.backgroundLoading = false
            guard revision == self.engagementRevision, self.liking.isEmpty else { self.backgroundQueued = true; if self.liking.isEmpty { self.refreshVisiblePosts() }; return }
            let sameContent = self.posts.count == page.items.count && zip(self.posts, page.items).allSatisfy { old, new in
                old.id == new.id && old.available == new.available && old.status == new.status && old.caption == new.caption && old.topicID == new.topicID && old.author?.id == new.author?.id && old.author?.displayName == new.author?.displayName
            }
            self.posts = page.items; self.cursor = page.nextCursor
            if sameContent { for post in page.items { self.visibleCards[post.id]?.updateEngagements(post) } }
            else { let offset = self.scroll.contentOffset; self.visibleCards = [:]; self.render(); self.view.layoutIfNeeded(); self.scroll.setContentOffset(offset, animated: false) }
            if self.backgroundQueued { self.refreshVisiblePosts() }
        }, failure: { [weak self] error in
            guard let self else { return }; self.backgroundLoading = false
            // Fail closed when the server cannot confirm visibility; retry stays explicit.
            self.posts = []; self.visibleCards = [:]; self.render(error: error)
        })
    }
    private func options(_ post: CommunityVideo) { ClimbPostActions.show(post, service: service.community, source: self) { [weak self] in self?.refreshCommunityScreen() } }
    override func endCommunitySession() { posts = []; topics = []; visibleCards = [:]; pageWindow.reset(); super.endCommunitySession() }
}

final class ClimbPostCard: UIView {
    private let heart = UIButton(type: .system)
    private let comments = UIButton(type: .system)
    init(post: CommunityVideo, open: @escaping () -> Void, profile: @escaping () -> Void, like: @escaping () -> Void, options: @escaping () -> Void) {
        super.init(frame: .zero); ClimbUI.rounded(self)
        let avatar = RemoteImageView(); avatar.load(post.author?.avatarURL.flatMap(URL.init(string:)), maximumPixelSize: 160); avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 20
        NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 40), avatar.heightAnchor.constraint(equalToConstant: 40)])
        let name = UIButton(type: .system); name.setTitle(post.author?.displayName ?? "Climber", for: .normal); name.setTitleColor(.white, for: .normal); name.contentHorizontalAlignment = .left; name.titleLabel?.font = ClimbUI.font(15)
        name.addAction(UIAction { _ in profile() }, for: .touchUpInside)
        let meta = ClimbUI.label(post.topicTitle.map { "#\($0)" } ?? "Climbing community", 11, color: ClimbUI.secondary)
        let identity = ClimbUI.stack([avatar, ClimbUI.stack([name, meta], spacing: 0), UIView()], spacing: 8, horizontal: true); identity.alignment = .center
        let caption = ClimbUI.label(post.caption ?? "", 15)
        let cover = RemoteImageView(); cover.load(post.coverURL ?? post.imageURLs.compactMap { $0 }.first, maximumPixelSize: 960); cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true; cover.layer.cornerRadius = 12; cover.isUserInteractionEnabled = true; cover.addGestureRecognizer(UITapGestureRecognizer(target: BlockTapTarget.retain(on: cover, action: open), action: #selector(BlockTapTarget.invoke)))
        cover.accessibilityLabel = post.isPhoto ? "Open photos" : "Play video"; cover.isAccessibilityElement = true; cover.accessibilityTraits = .button
        cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.88).isActive = true
        if !post.isPhoto { let play = ClimbUI.icon("play.circle.fill", label: "Play video", action: open); play.translatesAutoresizingMaskIntoConstraints = false; cover.addSubview(play); NSLayoutConstraint.activate([play.centerXAnchor.constraint(equalTo: cover.centerXAnchor), play.centerYAnchor.constraint(equalTo: cover.centerYAnchor)]) }
        heart.addAction(UIAction { _ in like() }, for: .touchUpInside)
        comments.setImage(UIImage(systemName: "bubble.right"), for: .normal); comments.tintColor = ClimbUI.secondary; comments.addAction(UIAction { _ in open() }, for: .touchUpInside)
        let row = ClimbUI.stack([heart, comments, UIView(), ClimbUI.icon("ellipsis", label: "Post options", action: options)], spacing: 20, horizontal: true)
        let elements: [UIView] = [identity, caption, cover] + (post.statusLabel.map { [ClimbUI.label($0, 13, color: ClimbUI.lime)] } ?? []) + [row]
        let box = ClimbUI.inset(ClimbUI.stack(elements, spacing: 8)); box.translatesAutoresizingMaskIntoConstraints = false; addSubview(box); NSLayoutConstraint.activate([box.topAnchor.constraint(equalTo: topAnchor), box.bottomAnchor.constraint(equalTo: bottomAnchor), box.leadingAnchor.constraint(equalTo: leadingAnchor), box.trailingAnchor.constraint(equalTo: trailingAnchor)])
        updateEngagements(post)
    }
    func updateEngagements(_ post: CommunityVideo, busy: Bool = false) {
        heart.setImage(UIImage(systemName: post.isLiked ? "heart.fill" : "heart"), for: .normal)
        heart.setTitle("  \(post.likeCount)", for: .normal); heart.tintColor = post.isLiked ? .systemPink : ClimbUI.secondary
        heart.accessibilityLabel = "\(post.isLiked ? "Unlike" : "Like"), \(post.likeCount) likes"
        heart.isEnabled = post.available && post.status == "published" && !busy
        comments.setTitle("  \(post.commentCount)", for: .normal); comments.accessibilityLabel = "\(post.commentCount) comments"
        comments.isEnabled = post.available && post.status == "published"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Retains a gesture's target on the owning view, without retaining a screen.
private final class BlockTapTarget: NSObject {
    private let action: () -> Void
    private init(action: @escaping () -> Void) { self.action = action }
    private static var key: UInt8 = 0
    static func retain(on view: UIView, action: @escaping () -> Void) -> BlockTapTarget { let target = BlockTapTarget(action: action); objc_setAssociatedObject(view, &key, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC); return target }
    @objc func invoke() { action() }
}

enum ClimbPostActions {
    @MainActor static func show(_ post: CommunityVideo, service: CommunityService, source: ClimbScreen, changed: @escaping () -> Void) {
        guard !source.ended, post.available else { return }
        if !post.isOwner {
            let sheet = ClimbPostQuickActions(saved: post.isSaved, canBlock: post.author != nil)
            sheet.onReport = { [weak source] in guard let source, !source.ended else { return }; let nav = UINavigationController(rootViewController: VideoReportViewController(videoID: post.id, service: service)); ClimbUI.configureNavigation(nav); source.present(nav, animated: true) }
            sheet.onSave = { [weak source] in guard let source, !source.ended else { return }; source.perform({ try await service.set("save", id: post.id, value: !post.isSaved) }, apply: { _ in changed() }) }
            sheet.onBlock = { [weak source] in
                guard let source, !source.ended, let author = post.author else { return }
                let alert = UIAlertController(title: "Block \(author.displayName)?", message: "Manage blocked members in Settings > Blacklist.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak source] _ in source?.perform({ try await service.block(author.id) }, apply: { changed() }) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); source.present(alert, animated: true)
            }
            source.present(sheet, animated: true); return
        }
        let menu = UIAlertController(title: "Post options", message: nil, preferredStyle: .actionSheet)
        if post.isOwner {
            menu.addAction(UIAlertAction(title: "Edit caption", style: .default) { [weak source] _ in
                let alert = UIAlertController(title: "Edit caption", message: "Up to 500 characters. Editing is free.", preferredStyle: .alert); alert.addTextField { $0.text = post.caption }
                alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak source, weak alert] _ in guard let source, let text = alert?.textFields?.first?.text else { return }; source.perform({ try await service.edit(post.id, caption: text) }, apply: { _ in changed() }) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); source?.present(alert, animated: true)
            })
            menu.addAction(UIAlertAction(title: "Delete post", style: .destructive) { [weak source] _ in
                let alert = UIAlertController(title: "Delete this post?", message: "Published Coins are not refunded. Pending Coins are released.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak source] _ in source?.perform({ try await service.delete(post.id) }, apply: { changed() }) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); source?.present(alert, animated: true)
            })
        }
        menu.addAction(UIAlertAction(title: post.isSaved ? "Remove from Saved" : "Save post", style: .default) { [weak source] _ in source?.perform({ try await service.set("save", id: post.id, value: !post.isSaved) }, apply: { _ in changed() }) })
        menu.addAction(UIAlertAction(title: "Cancel", style: .cancel)); menu.popoverPresentationController?.sourceView = source.view; menu.popoverPresentationController?.sourceRect = CGRect(x: source.view.bounds.midX, y: source.view.bounds.midY, width: 1, height: 1); source.present(menu, animated: true)
    }
}

final class ClimbPostQuickActions: UIViewController, CommunityScreenLifecycle {
    var onReport: (() -> Void)?, onBlock: (() -> Void)?, onSave: (() -> Void)?
    private let saved: Bool, canBlock: Bool
    private var ended = false
    init(saved: Bool, canBlock: Bool) { self.saved = saved; self.canBlock = canBlock; super.init(nibName: nil, bundle: nil); modalPresentationStyle = .pageSheet }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); overrideUserInterfaceStyle = .dark; view.backgroundColor = ClimbUI.card
        sheetPresentationController?.detents = [.custom { _ in 180 }]; sheetPresentationController?.preferredCornerRadius = 24
        let row = ClimbUI.stack(spacing: 20, horizontal: true); row.distribution = .fillEqually; row.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(row)
        for (index, title, symbol) in [(0,"Report","exclamationmark.bubble.fill"),(1,"Block","nosign"),(2,saved ? "Unsave" : "Save","bookmark.fill")] {
            let button = UIButton(type: .system); var c = UIButton.Configuration.plain(); c.title = title
            let icon = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 29))?.withTintColor(.white, renderingMode: .alwaysOriginal)
            c.image = UIGraphicsImageRenderer(size: CGSize(width: 72, height: 72)).image { context in UIColor(white: 0.30, alpha: 1).setFill(); context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 72, height: 72)); icon?.draw(in: CGRect(x: 21, y: 21, width: 30, height: 30)) }.withRenderingMode(.alwaysOriginal)
            c.imagePlacement = .top; c.imagePadding = 12; c.baseForegroundColor = .white; c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var result = attributes; result.font = UIFont.systemFont(ofSize: 15); return result }; button.configuration = c; button.accessibilityLabel = title
            button.isEnabled = index != 1 || canBlock
            button.addAction(UIAction { [weak self] _ in guard let self, !self.ended else { return }; let action = index == 0 ? self.onReport : index == 1 ? self.onBlock : self.onSave; self.dismiss(animated: true) { [self] in guard !self.ended else { return }; action?() } }, for: .touchUpInside)
            row.addArrangedSubview(button)
        }
        NSLayoutConstraint.activate([row.topAnchor.constraint(equalTo: view.topAnchor, constant: 20), row.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20), row.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20), row.heightAnchor.constraint(equalToConstant: 112)])
    }
    func refreshCommunityScreen() {}
    func endCommunitySession() { ended = true; onReport = nil; onBlock = nil; onSave = nil; viewIfLoaded?.isUserInteractionEnabled = false }
}
