import UIKit
import AVFoundation

private final class VideoSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

final class VideoDetailViewController: UIViewController, CommunityScreenLifecycle, UIAdaptivePresentationControllerDelegate {
    private let id: UUID
    private let service: CommunityService
    private let surface = VideoSurface()
    private let poster = RemoteImageView()
    private let gallery = PhotoGalleryView()
    private let report = UIButton(type: .system)
    private let avatar = RemoteImageView()
    private var avatarURL: URL?
    private let timestamp = UILabel()
    private let caption = UILabel()
    private let author = UILabel()
    private let destination = UILabel()
    private let status = UILabel()
    private let like = UIButton(type: .system)
    private let save = UIButton(type: .system)
    private let comments = UIButton(type: .system)
    private let follow = UIButton(type: .system)
    private let chat = PrototypeUI.gradientButton("Chat")
    private let play = UIButton(type: .system)
    private let mute = UIButton(type: .system)
    private let retry = KikoTheme.button("Try again")
    private let spinner = UIActivityIndicatorView(style: .large)
    private let errorLabel = UILabel()
    private var video: CommunityVideo?
    private var player: AVPlayer?
    private var loadTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var generation = 0
    private var busy = false
    private var statusObservation: NSKeyValueObservation?
    private var timeObservation: NSKeyValueObservation?
    private var frameObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var backgroundObserver: NSObjectProtocol?
    private var appeared = false
    private var wantsPlayback = false
    var onOpenProfile: ((UUID) -> Void)?
    var onChat: ((UUID) -> Void)?
    private var mayPlay: Bool {
        appeared && viewIfLoaded?.window != nil && presentedViewController == nil &&
        navigationController?.topViewController === self && UIApplication.shared.applicationState == .active
    }

    init(id: UUID, service: CommunityService) { self.id = id; self.service = service; super.init(nibName: nil, bundle: nil); hidesBottomBarWhenPushed = true }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        surface.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(surface)
        NSLayoutConstraint.activate([surface.leadingAnchor.constraint(equalTo: view.leadingAnchor), surface.trailingAnchor.constraint(equalTo: view.trailingAnchor), surface.topAnchor.constraint(equalTo: view.topAnchor), surface.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        poster.contentMode = .scaleAspectFill; poster.clipsToBounds = true; poster.isHidden = true
        poster.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(poster)
        NSLayoutConstraint.activate([poster.leadingAnchor.constraint(equalTo: view.leadingAnchor), poster.trailingAnchor.constraint(equalTo: view.trailingAnchor), poster.topAnchor.constraint(equalTo: view.topAnchor), poster.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        gallery.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(gallery); gallery.isHidden = true
        NSLayoutConstraint.activate([gallery.leadingAnchor.constraint(equalTo: view.leadingAnchor), gallery.trailingAnchor.constraint(equalTo: view.trailingAnchor), gallery.topAnchor.constraint(equalTo: view.topAnchor), gallery.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        surface.playerLayer.videoGravity = .resizeAspectFill
        let shade = VideoBottomShade()
        shade.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(shade)
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
        configure(mute, title: "Muted", symbol: "speaker.slash.fill")
        mute.addAction(UIAction { [weak self] _ in self?.toggleMute() }, for: .touchUpInside)
        let more = overlayButton("More", "ellipsis")
        more.addAction(UIAction { [weak self] _ in self?.showMore() }, for: .touchUpInside)
        configure(report, title: "Report post", symbol: "flag")
        report.addAction(UIAction { [weak self] _ in self?.showReport() }, for: .touchUpInside)
        let top = UIStackView(arrangedSubviews: [back, UIView(), mute, report, more]); top.spacing = 10
        let actions = UIStackView(arrangedSubviews: [like, comments, save]); actions.axis = .vertical; actions.spacing = 18
        [caption, author, destination, timestamp, status].forEach { $0.textColor = .white; $0.numberOfLines = 0 }
        author.font = PrototypeUI.font(16); caption.font = PrototypeUI.font(14); caption.numberOfLines = 4
        destination.font = PrototypeUI.font(12); timestamp.font = PrototypeUI.font(12); status.font = PrototypeUI.font(12)
        avatar.backgroundColor = .white.withAlphaComponent(0.2); avatar.layer.cornerRadius = 22; avatar.layer.borderWidth = 0.5; avatar.layer.borderColor = UIColor.white.cgColor
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true
        avatar.isUserInteractionEnabled = true; avatar.accessibilityLabel = "Open author profile"; avatar.accessibilityTraits = .button
        avatar.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openAuthor)))
        configure(follow, title: "Follow", symbol: "plus")
        chat.titleLabel?.font = PrototypeUI.font(14)
        chat.addAction(UIAction { [weak self] _ in
            guard let self, let authorID = self.video?.author?.id, self.video?.isOwner == false else { return }
            self.suspendPlayback(); self.onChat?(authorID)
        }, for: .touchUpInside)
        author.isUserInteractionEnabled = true
        author.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openAuthor)))
        author.accessibilityTraits.insert(.button)
        let byline = UIStackView(arrangedSubviews: [timestamp, destination]); byline.spacing = 12
        let authorText = UIStackView(arrangedSubviews: [author, byline]); authorText.axis = .vertical; authorText.spacing = 3
        let identity = UIStackView(arrangedSubviews: [avatar, authorText, chat]); identity.spacing = 10; identity.alignment = .center
        avatar.widthAnchor.constraint(equalToConstant: 44).isActive = true; avatar.heightAnchor.constraint(equalToConstant: 44).isActive = true
        chat.widthAnchor.constraint(equalToConstant: 76).isActive = true
        let info = UIStackView(arrangedSubviews: [identity, caption, status]); info.axis = .vertical; info.spacing = 10
        configure(play, title: "Play", symbol: "play.fill")
        play.addAction(UIAction { [weak self] _ in self?.togglePlayback() }, for: .touchUpInside)
        retry.addAction(UIAction { [weak self] _ in self?.loadVideo() }, for: .touchUpInside)
        errorLabel.textColor = .white; errorLabel.numberOfLines = 0; errorLabel.textAlignment = .center; errorLabel.font = PrototypeUI.font(16)
        spinner.color = .white
        let loadState = UIStackView(arrangedSubviews: [spinner, errorLabel, retry]); loadState.axis = .vertical; loadState.spacing = 16
        [top, actions, info, follow, play, loadState].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), top.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 10), top.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            info.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 27), info.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -27), info.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -48),
            actions.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -32), actions.bottomAnchor.constraint(equalTo: info.topAnchor, constant: -24), actions.widthAnchor.constraint(equalToConstant: 54),
            follow.centerXAnchor.constraint(equalTo: avatar.centerXAnchor), follow.centerYAnchor.constraint(equalTo: avatar.bottomAnchor),
            shade.leadingAnchor.constraint(equalTo: view.leadingAnchor), shade.trailingAnchor.constraint(equalTo: view.trailingAnchor), shade.bottomAnchor.constraint(equalTo: view.bottomAnchor), shade.topAnchor.constraint(equalTo: info.topAnchor, constant: -100),
            play.centerXAnchor.constraint(equalTo: view.centerXAnchor), play.centerYAnchor.constraint(equalTo: view.centerYAnchor), play.widthAnchor.constraint(equalToConstant: 60), play.heightAnchor.constraint(equalToConstant: 60),
            loadState.centerYAnchor.constraint(equalTo: view.centerYAnchor), loadState.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28), loadState.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28)
        ])
        like.addAction(UIAction { [weak self] _ in self?.toggleRelation("like") }, for: .touchUpInside)
        save.addAction(UIAction { [weak self] _ in self?.toggleRelation("save") }, for: .touchUpInside)
        comments.addAction(UIAction { [weak self] _ in self?.showComments() }, for: .touchUpInside)
        follow.addAction(UIAction { [weak self] _ in self?.toggleFollow() }, for: .touchUpInside)
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.suspendPlayback() }
        }
        render()
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); appeared = true; navigationController?.setNavigationBarHidden(true, animated: animated); loadVideo() }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); if mayPlay, wantsPlayback { player?.play() }; updatePlaybackLoading() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); appeared = false; suspendPlayback(); navigationController?.setNavigationBarHidden(false, animated: animated) }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isMovingFromParent || navigationController?.isBeingDismissed == true { endCommunitySession() } }
    deinit { if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }; if let endObserver { NotificationCenter.default.removeObserver(endObserver) } }

    private func overlayButton(_ title: String, _ symbol: String) -> UIButton { let button = UIButton(type: .system); configure(button, title: title, symbol: symbol); return button }
    @objc private func openAuthor() {
        guard let authorID = video?.author?.id else { return }
        suspendPlayback(); onOpenProfile?(authorID)
    }
    private func configure(_ button: UIButton, title: String, symbol: String) {
        var configuration = UIButton.Configuration.plain()
        let counter = button === like || button === comments || button === save
        let small = button === follow
        configuration.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: small ? 12 : button === play ? 29 : counter ? 26 : 18, weight: .bold))
        configuration.title = counter ? title : nil
        configuration.imagePlacement = .top; configuration.imagePadding = 6
        configuration.baseForegroundColor = button === like && video?.isLiked == true ? .systemOrange : small ? .black : .white
        configuration.background.backgroundColor = small ? .clear : .black.withAlphaComponent(button === play ? 0.35 : 0.16)
        if small {
            configuration.image = UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).image { context in
                PrototypeUI.sky.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 18, height: 18))
                UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold))?.withTintColor(.black, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 4, y: 4, width: 10, height: 10))
            }
        }
        configuration.background.cornerRadius = button === play ? 30 : 22
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var values = attributes; values.font = PrototypeUI.font(13); return values
        }
        button.configuration = configuration; button.accessibilityLabel = title
        if !button.constraints.contains(where: { $0.identifier == "minimumTouchHeight" }) {
            let height = button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
            height.identifier = "minimumTouchHeight"; height.isActive = true
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }
    }

    private func loadVideo(autoplay: Bool = true) {
        generation += 1; let value = generation
        wantsPlayback = autoplay
        loadTask?.cancel(); stopPlayer(); gallery.setURLs([]); video = nil; render()
        spinner.startAnimating(); errorLabel.text = nil; retry.isHidden = true
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let video = try await self.service.detail(self.id)
                guard value == self.generation, !Task.isCancelled else { return }
                self.video = video; self.render()
                if video.isPhoto, !video.imageURLs.isEmpty, video.imageURLs.allSatisfy({ $0?.scheme == "https" }) {
                    self.gallery.setURLs(video.imageURLs)
                    self.spinner.stopAnimating(); self.errorLabel.text = nil; self.retry.isHidden = true
                } else if !video.isPhoto, let url = video.videoURL, url.scheme == "https" { self.installPlayer(url) }
                else { self.spinner.stopAnimating(); self.errorLabel.text = video.statusLabel ?? "Post unavailable"; self.retry.isHidden = false }
            } catch {
                guard value == self.generation, !Task.isCancelled else { return }
                self.spinner.stopAnimating(); self.errorLabel.text = "This post couldn't be loaded."; self.retry.isHidden = false
            }
        }
    }
    private func installPlayer(_ url: URL) {
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item); player.isMuted = true
        self.player = player; surface.playerLayer.player = player
        poster.load(video?.coverURL); poster.isHidden = false
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, self.player?.currentItem === item else { return }
                self.updatePlaybackLoading()
            }
        }
        timeObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] observedPlayer, _ in
            Task { @MainActor in
                guard let self, self.player === observedPlayer else { return }
                self.updatePlaybackLoading()
            }
        }
        frameObservation = surface.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self, weak player] _, _ in
            Task { @MainActor in
                guard let self, let player, self.player === player else { return }
                self.updatePlaybackLoading()
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.mayPlay, self.wantsPlayback else { return }
                self.player?.seek(to: .zero); self.player?.play()
            }
        }
        if mayPlay, wantsPlayback { player.play(); configure(play, title: "Pause", symbol: "pause.fill") }
        updatePlaybackLoading()
    }
    private func updatePlaybackLoading() {
        guard let player, let item = player.currentItem else { return }
        guard mayPlay else { spinner.stopAnimating(); return }
        if item.status == .failed {
            wantsPlayback = false
            if player.timeControlStatus != .paused { player.pause() }
            spinner.stopAnimating(); play.isHidden = true
            errorLabel.text = "Playback couldn't start. Try again."; retry.isHidden = false
            return
        }
        let hasFrame = surface.playerLayer.isReadyForDisplay
        let waiting = wantsPlayback && (item.status != .readyToPlay || !hasFrame || player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
        poster.isHidden = hasFrame
        if waiting { spinner.startAnimating() } else { spinner.stopAnimating() }
        errorLabel.text = waiting ? (hasFrame ? "Buffering…" : "Loading video…") : nil
        retry.isHidden = true; play.isHidden = waiting || item.status != .readyToPlay
    }
    private func stopPlayer() {
        statusObservation?.invalidate(); timeObservation?.invalidate(); frameObservation?.invalidate()
        statusObservation = nil; timeObservation = nil; frameObservation = nil
        player?.pause(); player = nil; surface.playerLayer.player = nil; statusObservation = nil
        poster.load(nil); poster.isHidden = true; spinner.stopAnimating()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver); self.endObserver = nil }
        play.isHidden = true
    }
    private func pausePlayback() { wantsPlayback = false; player?.pause(); configure(play, title: "Play", symbol: "play.fill"); updatePlaybackLoading() }
    private func suspendPlayback() { generation += 1; loadTask?.cancel(); pausePlayback() }
    private func togglePlayback() {
        guard let player, mayPlay else { return }
        if player.rate == 0 { wantsPlayback = true; player.play(); configure(play, title: "Pause", symbol: "pause.fill"); updatePlaybackLoading() } else { pausePlayback() }
    }
    private func toggleMute() {
        guard let player else { return }
        if player.isMuted { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback); try? AVAudioSession.sharedInstance().setActive(true) }
        player.isMuted.toggle(); configure(mute, title: player.isMuted ? "Muted" : "Sound", symbol: player.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
    }
    private func render() {
        gallery.isHidden = video?.isPhoto != true
        surface.isHidden = video?.isPhoto == true
        mute.isHidden = video?.isPhoto == true
        report.isHidden = video == nil || video?.isOwner == true || video?.status != "published"
        caption.text = video?.caption; author.text = video?.author?.displayName; destination.text = video?.destination?.label
        let url = video?.author?.avatarURL.flatMap(URL.init(string:))
        if url != avatarURL { avatarURL = url; avatar.load(url) }
        if url == nil { avatar.image = UIImage(systemName: "person.crop.circle.fill"); avatar.tintColor = .white }
        let rawDate = video?.publishedAt ?? video?.createdAt
        if let rawDate {
            let parser = ISO8601DateFormatter(); parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let date = parser.date(from: rawDate) ?? ISO8601DateFormatter().date(from: rawDate)
            if let date { let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd HH:mm"; timestamp.text = formatter.string(from: date) }
            else { timestamp.text = nil }
        } else { timestamp.text = nil }
        destination.isHidden = destination.text?.isEmpty != false
        status.text = [video?.statusLabel, video?.rejectionReason].compactMap { $0 }.joined(separator: ". ")
        status.isHidden = status.text?.isEmpty != false
        follow.isHidden = video == nil || video?.isOwner == true
        chat.isHidden = video == nil || video?.isOwner == true || onChat == nil
        configure(like, title: "\(video?.likeCount ?? 0)", symbol: video?.isLiked == true ? "heart.fill" : "heart")
        configure(save, title: video?.isSaved == true ? "Saved" : "Save", symbol: video?.isSaved == true ? "bookmark.fill" : "bookmark")
        configure(comments, title: "\(video?.commentCount ?? 0)", symbol: "bubble.right")
        like.accessibilityLabel = "Likes, \(video?.likeCount ?? 0)"
        comments.accessibilityLabel = "Comments, \(video?.commentCount ?? 0)"
        configure(follow, title: video?.isFollowing == true ? "Following" : "Follow", symbol: video?.isFollowing == true ? "checkmark" : "plus")
        let published = video?.status == "published"
        [like, save, comments, follow].forEach { $0.isEnabled = published && !busy }
    }
    private func perform(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }; busy = true; render()
        actionTask = Task { [weak self] in
            guard let self else { return }
            defer { self.busy = false; self.render() }
            do { try await work() } catch { self.communityError(error) }
        }
    }
    private func toggleRelation(_ action: String) {
        guard let video else { return }
        perform { [weak self] in
            guard let self else { return }
            self.video = try await self.service.set(action, id: self.id, value: action == "like" ? !video.isLiked : !video.isSaved)
        }
    }
    private func toggleFollow() {
        guard let video, let author = video.author else { return }
        perform { [weak self] in
            guard let self else { return }
            let following = try await self.service.follow(author.id, value: !video.isFollowing)
            self.video?.isFollowing = following
        }
    }
    private func showComments() {
        suspendPlayback()
        let controller = VideoCommentsViewController(videoID: id, service: service)
        controller.onChange = { [weak self] in self?.refreshMetadata() }
        let navigation = UINavigationController(rootViewController: controller)
        navigation.sheetPresentationController?.detents = [.custom(identifier: .init("discussion")) { $0.maximumDetentValue * 0.62 }, .large()]
        navigation.sheetPresentationController?.preferredCornerRadius = 22
        present(navigation, animated: true)
    }
    private func refreshMetadata() {
        loadTask?.cancel()
        let value = generation
        loadTask = Task { [weak self] in
            guard let self else { return }
            do { let video = try await self.service.detail(self.id); guard value == self.generation, !Task.isCancelled else { return }; self.video = video; self.render() }
            catch { self.communityError(error) }
        }
    }
    private func showMore() {
        guard let video else { return }; suspendPlayback()
        let alert = UIAlertController(title: "Post options", message: nil, preferredStyle: .actionSheet)
        if video.isOwner {
            alert.addAction(UIAlertAction(title: "Edit caption", style: .default) { [weak self] _ in self?.editCaption() })
            alert.addAction(UIAlertAction(title: "Delete post", style: .destructive) { [weak self] _ in self?.confirmDelete() })
        } else {
            alert.addAction(UIAlertAction(title: "Report post", style: .default) { [weak self] _ in
                self?.showReport()
            })
            alert.addAction(UIAlertAction(title: "Block traveler", style: .destructive) { [weak self] _ in self?.confirmBlock() })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.popoverPresentationController?.sourceView = view; alert.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: 70, width: 1, height: 1)
        present(alert, animated: true)
    }
    private func showReport() {
        guard let video, !video.isOwner, video.available else { return }
        suspendPlayback()
        present(UINavigationController(rootViewController: VideoReportViewController(videoID: id, service: service)), animated: true)
    }
    private func editCaption() {
        let alert = UIAlertController(title: "Edit caption", message: "Up to 500 characters. Editing is free.", preferredStyle: .alert)
        alert.addTextField { [weak self] in $0.text = self?.video?.caption }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }; let value = alert?.textFields?.first?.text ?? ""
            self.perform { [weak self] in guard let self else { return }; self.video = try await self.service.edit(self.id, caption: value) }
        })
        present(alert, animated: true)
    }
    private func confirmDelete() {
        let message = video?.status == "published" ? "This removes your post. Diamonds spent on a published post aren't refunded." : "This removes your submission and releases any reserved diamonds."
        confirm("Delete post?", message: message, action: "Delete") { [weak self] in
            guard let self else { return }; try await self.service.delete(self.id); self.stopPlayer(); self.navigationController?.popViewController(animated: true)
        }
    }
    private func confirmBlock() {
        guard let author = video?.author else { return }
        confirm("Block \(author.displayName)?", message: "You won't see each other's posts or comments.", action: "Block") { [weak self] in
            guard let self else { return }; try await self.service.block(author.id); self.stopPlayer(); self.navigationController?.popViewController(animated: true)
        }
    }
    private func confirm(_ title: String, message: String, action: String, work: @escaping () async throws -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); alert.addAction(UIAlertAction(title: action, style: .destructive) { [weak self] _ in self?.perform(work) })
        present(alert, animated: true)
    }
    func refreshCommunityScreen() { if viewIfLoaded?.window != nil { loadVideo(autoplay: wantsPlayback) } }
    func endCommunitySession() { appeared = false; suspendPlayback(); actionTask?.cancel(); stopPlayer(); gallery.setURLs([]); video = nil; avatar.load(nil); avatarURL = nil }
}

private final class VideoBottomShade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false
        (layer as! CAGradientLayer).colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.9).cgColor]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
