import AVKit
import UIKit

final class ClimbPostDetailViewController: ClimbScreen {
    var onOpenProfile: ((UUID) -> Void)?
    var onChat: ((UUID) -> Void)?
    private let id: UUID
    private let service: CommunityService
    private var post: CommunityVideo?
    private var comments: [VideoComment] = []
    private var loading = false
    private var reloadQueued = false
    private var sending = false
    private var startingVideo = false
    private var pending: (id: UUID, body: String)?
    private let input = UITextField()
    private var send: UIButton!
    private var player: AVPlayer?
    init(id: UUID, service: CommunityService) { self.id = id; self.service = service; super.init(nibName: nil, bundle: nil); title = "Details" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), style: .plain, target: self, action: #selector(options)); navigationItem.rightBarButtonItem?.accessibilityLabel = "Post options"
        input.placeholder = "Say something..."; input.textColor = .white; input.backgroundColor = ClimbUI.field; input.layer.cornerRadius = 20; input.font = ClimbUI.font(15); input.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1)); input.leftViewMode = .always; input.accessibilityLabel = "Comment"
        send = ClimbUI.button("Send") { [weak self] in self?.sendComment() }
        let dock = ClimbUI.inset(ClimbUI.stack([input, send], horizontal: true), 10); dock.backgroundColor = ClimbUI.card; dock.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(dock)
        NSLayoutConstraint.activate([dock.leadingAnchor.constraint(equalTo: view.leadingAnchor), dock.trailingAnchor.constraint(equalTo: view.trailingAnchor), dock.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)])
        scroll.contentInset.bottom = 76; scroll.verticalScrollIndicatorInsets.bottom = 76
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); player?.pause() }
    override func refreshCommunityScreen() {
        guard !ended else { return }; guard !loading else { reloadQueued = true; return }
        loading = true; reloadQueued = false; cancelContentRequests(); post = nil; comments = []; clearContent()
        let spinner = UIActivityIndicatorView(style: .medium); spinner.color = ClimbUI.lime; spinner.startAnimating(); content.addArrangedSubview(spinner)
        perform({ () -> (CommunityVideo, [VideoComment]) in
            let post = try await self.service.detail(self.id)
            if post.available && post.status == "published" { let page: CommentPage = try await self.service.call("comments", fields: ["id": self.id.uuidString, "limit": 3]); return (post, page.items) }
            return (post, [])
        }, contentLoad: true, apply: { [weak self] value in guard let self else { return }; self.loading = false; self.post = value.0; self.comments = value.1; self.render(); if self.reloadQueued { self.refreshCommunityScreen() } }, failure: { [weak self] error in
            guard let self else { return }; self.loading = false; self.clearContent(); self.input.isEnabled = false; self.send.isEnabled = false; self.empty("Post unavailable", message: error.localizedDescription); self.content.addArrangedSubview(ClimbUI.button("Retry") { [weak self] in self?.refreshCommunityScreen() }); if self.reloadQueued { self.refreshCommunityScreen() }
        })
    }
    private func render() {
        clearContent(); input.isEnabled = post?.available == true && post?.status == "published"; send.isEnabled = input.isEnabled && !sending
        guard let post, post.available else { empty("Post unavailable", message: "This post is no longer available."); return }
        if post.isPhoto {
            let gallery = PhotoGalleryView(); gallery.setURLs(post.imageURLs.isEmpty ? [post.coverURL] : post.imageURLs); gallery.layer.cornerRadius = 12; gallery.clipsToBounds = true; gallery.heightAnchor.constraint(equalTo: gallery.widthAnchor, multiplier: 1.12).isActive = true; content.addArrangedSubview(gallery)
        } else {
            let cover = RemoteImageView(); cover.load(post.coverURL); cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true; cover.layer.cornerRadius = 12; cover.isUserInteractionEnabled = true; cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 1.12).isActive = true
            let play = ClimbUI.icon("play.circle.fill", label: "Play video") { [weak self] in self?.play() }; cover.addSubview(play); play.translatesAutoresizingMaskIntoConstraints = false; NSLayoutConstraint.activate([play.centerXAnchor.constraint(equalTo: cover.centerXAnchor), play.centerYAnchor.constraint(equalTo: cover.centerYAnchor)]); content.addArrangedSubview(cover)
        }
        if let caption = post.caption, !caption.isEmpty { content.addArrangedSubview(ClimbUI.label(caption, 16)) }
        let author = UIButton(type: .system); author.setTitle(post.author?.displayName ?? "Climber", for: .normal); author.tintColor = .white; author.contentHorizontalAlignment = .left; author.addAction(UIAction { [weak self] _ in if let id = self?.post?.author?.id { self?.onOpenProfile?(id) } }, for: .touchUpInside)
        let like = UIButton(type: .system); like.setImage(UIImage(systemName: post.isLiked ? "heart.fill" : "heart"), for: .normal); like.setTitle("  \(post.likeCount)", for: .normal); like.tintColor = post.isLiked ? .systemPink : ClimbUI.secondary; like.isEnabled = post.status == "published"; like.addAction(UIAction { [weak self] _ in self?.like() }, for: .touchUpInside)
        content.addArrangedSubview(ClimbUI.stack([author, UIView(), like], horizontal: true))
        if !post.isOwner, let person = post.author {
            let follow = ClimbUI.button(post.isFollowing ? "Following" : "Follow") { [weak self] in guard let self else { return }; self.perform({ try await self.service.follow(person.id, value: !post.isFollowing) }, apply: { [weak self] _ in self?.refreshCommunityScreen() }) }
            let chat = ClimbUI.button("Message", color: ClimbUI.field) { [weak self] in self?.onChat?(person.id) }; chat.configuration?.baseForegroundColor = .white
            let row = ClimbUI.stack([follow, chat], horizontal: true); row.distribution = .fillEqually; content.addArrangedSubview(row)
        }
        if let status = post.statusLabel { content.addArrangedSubview(ClimbUI.label(status, 14, color: ClimbUI.lime)) }
        content.addArrangedSubview(ClimbUI.label("Comment · \(post.commentCount)", 16, heavy: true))
        if comments.isEmpty { content.addArrangedSubview(ClimbUI.label("Start the conversation.", 14, color: ClimbUI.secondary)) }
        for comment in comments {
            let name = UIButton(type: .system); name.setTitle(comment.author.displayName, for: .normal); name.tintColor = .white; name.contentHorizontalAlignment = .left; name.titleLabel?.font = ClimbUI.font(13, heavy: true); name.addAction(UIAction { [weak self] _ in self?.onOpenProfile?(comment.author.id) }, for: .touchUpInside)
            let options = ClimbUI.icon("ellipsis", label: "Comment options") { [weak self] in self?.commentOptions(comment) }
            let header = ClimbUI.stack([name, UIView(), options], spacing: 4, horizontal: true)
            content.addArrangedSubview(ClimbUI.stack([header, ClimbUI.label(comment.body, 14, color: ClimbUI.secondary)], spacing: 2))
        }
        if post.status == "published" { content.addArrangedSubview(ClimbUI.button("View all comments", color: ClimbUI.field) { [weak self] in self?.allComments() }) }
    }
    private func play() {
        guard !ended, !startingVideo else { return }; startingVideo = true
        perform({ try await self.service.detail(self.id) }, apply: { [weak self] fresh in
            guard let self else { return }; self.startingVideo = false; self.post = fresh
            guard fresh.available, let url = fresh.videoURL else { self.render(); self.communityNotice("Video unavailable", "This post is no longer available."); return }
            let screen = AVPlayerViewController(); let player = AVPlayer(url: url); self.player = player; screen.player = player; self.present(screen, animated: true) { player.play() }
        }, failure: { [weak self] error in self?.startingVideo = false; self?.communityError(error) })
    }
    private func like() {
        guard let post else { return }; perform({ try await self.service.set("like", id: self.id, value: !post.isLiked) }, apply: { [weak self] updated in self?.post = updated; self?.render() })
    }
    private func sendComment() {
        guard !sending, post?.available == true, post?.status == "published" else { return }
        do {
            let text = try CommunityValidation.comment(input.text ?? ""); let request = pending?.body == text ? pending! : (id: UUID(), body: text); pending = request; sending = true; send.isEnabled = false
            perform({ () -> CommentEnvelope in try await self.service.call("create_comment", fields: ["id": self.id.uuidString, "comment_id": request.id.uuidString, "body": request.body]) }, apply: { [weak self] _ in guard let self else { return }; self.sending = false; self.pending = nil; self.input.text = nil; self.view.endEditing(true); self.refreshCommunityScreen() }, failure: { [weak self] error in self?.sending = false; self?.send.isEnabled = true; self?.communityError(error) })
        } catch { communityError(error) }
    }
    private func allComments() {
        guard !ended else { return }; let screen = VideoCommentsViewController(videoID: id, service: service); screen.onChange = { [weak self] in self?.refreshCommunityScreen() }; screen.onOpenProfile = { [weak self, weak screen] id in screen?.dismiss(animated: true) { self?.onOpenProfile?(id) } }; present(screen, animated: true)
    }
    @objc private func options() { guard let post else { return }; ClimbPostActions.show(post, service: service, source: self) { [weak self] in self?.refreshCommunityScreen() } }
    private func commentOptions(_ comment: VideoComment) {
        guard !ended else { return }; let menu = UIAlertController(title: "Comment", message: nil, preferredStyle: .actionSheet)
        if comment.isOwner { menu.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in guard let self else { return }; self.perform({ () -> CommunityOK in try await self.service.call("delete_comment", fields: ["comment_id": comment.id.uuidString]) }, apply: { [weak self] _ in self?.refreshCommunityScreen() }) }) }
        else { menu.addAction(UIAlertAction(title: "Report comment", style: .default) { [weak self] _ in guard let self else { return }; let nav = UINavigationController(rootViewController: VideoReportViewController(commentID: comment.id, service: self.service)); ClimbUI.configureNavigation(nav); self.present(nav, animated: true) }); menu.addAction(UIAlertAction(title: "Block member", style: .destructive) { [weak self] _ in guard let self else { return }; self.perform({ try await self.service.block(comment.author.id) }, apply: { [weak self] in self?.refreshCommunityScreen() }) }) }
        menu.addAction(UIAlertAction(title: "Cancel", style: .cancel)); menu.popoverPresentationController?.sourceView = view; menu.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1); present(menu, animated: true)
    }
    override func endCommunitySession() { player?.pause(); player = nil; pending = nil; input.text = nil; super.endCommunitySession(); post = nil; comments = []; onOpenProfile = nil; onChat = nil }
}
