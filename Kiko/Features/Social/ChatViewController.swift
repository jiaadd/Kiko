import UIKit

final class ChatViewController: SocialScreen, UITableViewDataSource, UITableViewDelegate {
    var onOpenProfile: ((UUID) -> Void)?
    var onCall: ((SocialPerson, Bool) -> Void)?
    private var conversation: SocialConversation
    private(set) var messages: [SocialMessage] = []
    private var pending: [SocialPendingMessage] = []
    private var sending = Set<UUID>()
    private var failed = Set<UUID>()
    private var cursor: PageCursor?
    private var revision = 0
    private var loading = false
    private var messageRefreshQueued = false
    private var hasLoaded = false
    private var loadedAt = Date.distantPast
    private(set) var ownAvatar: URL?
    private var attachment: Data?
    private var lastRead: SocialMessage?
    private var markingRead = false
    private(set) var imagePreview: SocialImageViewer?
    private var activationObservers: [NSObjectProtocol] = []
    private let table = UITableView(frame: .zero, style: .plain)
    private let composer = UITextView()
    private let send = UIButton(type: .system), photo = UIButton(type: .system)
    private let attachmentButton = UIButton(type: .system)
    private let status = UILabel()
    private let peerAvatar = RemoteImageView()
    private var displayedPeerID: UUID?
    private var displayedPeerAvatar: URL?
    private let peerTitle = UIButton(type: .system)
    private let peerCounts = UILabel()
    private let audioButton = UIButton(type: .system), videoButton = UIButton(type: .system), moderationButton = UIButton(type: .system)
    struct Loads {
        var messages: (UUID, PageCursor?) async throws -> SocialMessagePage
        var ownAvatar: () async throws -> URL?
        var startCall: ((UUID, UUID, Bool) async throws -> SocialMessage)? = nil
        var finishCall: ((UUID, UUID) async throws -> SocialMessage)? = nil
    }
    private let loads: Loads
    private let callPermissions: CallPermissionAccess
    private var pendingCall: (id: UUID, peerID: UUID, video: Bool)?
    private var requestingCallPermission = false
    private var startingCall = false
    private(set) var activeCallID: UUID?
    private var unfinishedCalls = Set<UUID>()
    private var finishingCalls = Set<UUID>()
    init(service: SocialService, conversation: SocialConversation, loads: Loads? = nil, callPermissions: CallPermissionAccess = .system) {
        self.conversation = conversation
        self.callPermissions = callPermissions
        self.loads = loads ?? Loads(messages: { try await service.messages($0, cursor: $1) },
                                   ownAvatar: { try await service.profile(service.userID).avatarURL })
        super.init(service: service)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); table.backgroundColor = .clear; table.separatorStyle = .none; table.keyboardDismissMode = .interactive; table.dataSource = self; table.delegate = self; table.estimatedRowHeight = 100; table.rowHeight = UITableView.automaticDimension
        table.register(SocialMessageCell.self, forCellReuseIdentifier: "message")
        table.refreshControl = UIRefreshControl(); table.refreshControl?.addTarget(self, action: #selector(retry), for: .valueChanged)
        table.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(table)
        composer.font = .preferredFont(forTextStyle: .body); composer.backgroundColor = ClimbUI.field; composer.textColor = .white; composer.layer.cornerRadius = 20; composer.accessibilityLabel = "Message"; composer.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        photo.setImage(UIImage(systemName: "photo"), for: .normal); photo.accessibilityLabel = "Attach photo"
        send.setImage(UIImage(systemName: "paperplane.fill"), for: .normal); send.accessibilityLabel = "Send message"
        [photo, send].forEach { $0.tintColor = .white; $0.widthAnchor.constraint(equalToConstant: 44).isActive = true; $0.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true }
        photo.backgroundColor = ClimbUI.field; photo.tintColor = PrototypeUI.text; photo.layer.cornerRadius = 22
        send.tintColor = PrototypeUI.text
        let input = UIStackView(arrangedSubviews: [composer, send]); input.backgroundColor = ClimbUI.field; input.layer.cornerRadius = 26; input.alignment = .center
        let row = UIStackView(arrangedSubviews: [input, photo]); row.spacing = 6; row.alignment = .center
        let dock = UIStackView(arrangedSubviews: [attachmentButton, row]); dock.axis = .vertical; dock.spacing = 4; dock.backgroundColor = .black; dock.layer.cornerRadius = 22; dock.isLayoutMarginsRelativeArrangement = true; dock.directionalLayoutMargins = .init(top: 8, leading: 8, bottom: 8, trailing: 8); dock.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(dock)
        attachmentButton.setTitle("Photo attached • Tap to remove", for: .normal); attachmentButton.tintColor = .white; attachmentButton.isHidden = true
        NSLayoutConstraint.activate([table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 68), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor), table.bottomAnchor.constraint(equalTo: dock.topAnchor), dock.leadingAnchor.constraint(equalTo: view.leadingAnchor), dock.trailingAnchor.constraint(equalTo: view.trailingAnchor), dock.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor), composer.heightAnchor.constraint(equalToConstant: 52)])
        status.textAlignment = .center; status.numberOfLines = 0; status.textColor = KikoTheme.secondary; status.isUserInteractionEnabled = true; status.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(retry))); table.backgroundView = status
        send.addAction(UIAction { [weak self] _ in self?.enqueue() }, for: .touchUpInside)
        photo.addAction(UIAction { [weak self] _ in self?.pickImage { [weak self] data in guard let self, self.conversation.available else { return }; self.attachment = data; self.attachmentButton.isHidden = false } }, for: .touchUpInside)
        attachmentButton.addAction(UIAction { [weak self] _ in self?.attachment = nil; self?.attachmentButton.isHidden = true }, for: .touchUpInside)
        navigationItem.leftBarButtonItem = nil; navigationItem.rightBarButtonItems = nil
        peerAvatar.contentMode = .scaleAspectFill; peerAvatar.clipsToBounds = true; peerAvatar.layer.cornerRadius = 22; peerAvatar.layer.borderColor = UIColor.white.cgColor; peerAvatar.layer.borderWidth = 1
        peerAvatar.widthAnchor.constraint(equalToConstant: 44).isActive = true; peerAvatar.heightAnchor.constraint(equalToConstant: 44).isActive = true
        peerTitle.accessibilityLabel = "Open profile"
        peerTitle.titleLabel?.font = PrototypeUI.font(18, bold: true); peerTitle.contentHorizontalAlignment = .leading; peerTitle.tintColor = PrototypeUI.text
        peerCounts.font = PrototypeUI.font(13); peerCounts.adjustsFontSizeToFitWidth = true; peerCounts.minimumScaleFactor = 0.7; peerCounts.textColor = PrototypeUI.blue
        let names = UIStackView(arrangedSubviews: [peerTitle, peerCounts]); names.axis = .vertical; names.spacing = 3
        names.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        peerTitle.titleLabel?.lineBreakMode = .byTruncatingTail
        for (button, symbol, label, video) in [(audioButton, "phone.fill", "Audio call", false), (videoButton, "video.fill", "Video call", true)] {
            button.setImage(UIImage(systemName: symbol), for: .normal); button.tintColor = .white
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true; button.heightAnchor.constraint(equalToConstant: 44).isActive = true
            button.accessibilityLabel = label
            button.addAction(UIAction { [weak self] _ in self?.call(video: video) }, for: .touchUpInside)
        }
        moderationButton.setImage(UIImage(systemName: "ellipsis"), for: .normal); moderationButton.tintColor = PrototypeUI.text; moderationButton.accessibilityLabel = "Conversation options"; moderationButton.widthAnchor.constraint(equalToConstant: 32).isActive = true; moderationButton.heightAnchor.constraint(equalToConstant: 44).isActive = true; moderationButton.addTarget(self, action: #selector(options), for: .touchUpInside)
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
        let titleRow = UIStackView(arrangedSubviews: [back, peerAvatar, names, audioButton, videoButton, moderationButton]); titleRow.spacing = 6; titleRow.alignment = .center; titleRow.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(titleRow)
        NSLayoutConstraint.activate([titleRow.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4), titleRow.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 8), titleRow.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8), titleRow.heightAnchor.constraint(equalToConstant: 56)])
        peerTitle.addAction(UIAction { [weak self] _ in guard let self, let id = self.conversation.peer?.id, !self.ended else { return }; self.onOpenProfile?(id) }, for: .touchUpInside)
        updateAvailability()
        for name in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
            activationObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.readVisible(); self?.resumePendingCall() }
            })
        }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: false) }
    override func viewWillDisappear(_ animated: Bool) { pendingCall = nil; requestingCallPermission = false; updateAvailability(); super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    deinit { activationObservers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func handleSocialFailure(_ error: Error) -> Bool {
        guard SocialAuthorization.isDenied(error) else { return false }
        unavailable(); return true
    }
    // A forwarded photo presentation may be owned by Chat, its nav, tab or window root.
    // Every actual presentation chain must end in this chat's live viewer; other modals veto it.
    func isShowingPrivateImageViewer(in root: UIViewController) -> Bool {
        guard !ended, let viewer = imagePreview, viewer.isActive, !viewer.isBeingDismissed,
              navigationController?.topViewController === self else { return false }
        var hierarchy: [UIViewController] = [root]
        var node: UIViewController? = self
        while let current = node { hierarchy.append(current); node = current.parent }
        if let windowRoot = root.viewIfLoaded?.window?.rootViewController { hierarchy.append(windowRoot) }
        var found = false
        for controller in hierarchy {
            guard var top = controller.presentedViewController else { continue }
            while let next = top.presentedViewController { top = next }
            guard top === viewer else { return false }; found = true
        }
        return found && viewer.presentingViewController != nil
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); readVisible() }
    @objc private func retry() { refreshCommunityScreen() }
    func refreshMessages() {
        guard !ended else { return }
        guard !loading else { messageRefreshQueued = true; return }
        guard hasLoaded else { refreshCommunityScreen(); return }
        messageRefreshQueued = false; fetch(older: false)
    }
    @objc private func videoCall() { call(video: true) }
    private func call(video: Bool) {
        guard !ended, hasLoaded, conversation.available, let peer = conversation.peer, pendingCall == nil, activeCallID == nil, !startingCall else { return }
        pendingCall = (UUID(), peer.id, video); updateAvailability(); resumePendingCall()
    }
    private func resumePendingCall() {
        guard let attempt = pendingCall, !requestingCallPermission, !startingCall, activeCallID == nil, callPermissions.isActive() else { return }
        guard !ended else { pendingCall = nil; return }
        // A foreground reload redacts identity temporarily; revalidate after it completes.
        guard hasLoaded else { return }
        guard conversation.available, let peer = conversation.peer, peer.id == attempt.peerID else {
            pendingCall = nil; updateAvailability(); return
        }
        let step = callPermissions.step(attempt.video)
        switch step {
        case .requestMicrophone, .requestCamera:
            requestingCallPermission = true
            callPermissions.request(step) { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.pendingCall?.id == attempt.id else { return }
                    self.requestingCallPermission = false; self.resumePendingCall()
                }
            }
        case .ready:
            startingCall = true
            perform({
                if let start = self.loads.startCall { return try await start(attempt.id, self.conversation.id, attempt.video) }
                return try await self.service.startCall(id: attempt.id, conversationID: self.conversation.id, video: attempt.video)
            }, apply: { [weak self] message in
                guard let self else { return }; self.startingCall = false
                guard self.pendingCall?.id == attempt.id, self.hasLoaded, self.conversation.available, self.conversation.peer?.id == peer.id else {
                    self.pendingCall = nil; self.unfinishedCalls.insert(attempt.id); self.retryCallFinishes(); self.updateAvailability(); return
                }
                self.pendingCall = nil; self.activeCallID = attempt.id
                self.messages.removeAll { $0.id == message.id }; self.messages = SocialOrder.messages(self.messages + [message]); self.table.reloadData(); self.updateAvailability(); self.scrollToBottom()
                self.onCall?(peer, attempt.video)
            }, failure: { [weak self] error in
                guard let self else { return }; self.startingCall = false
                // Keep the attempt UUID on transient failure so retry cannot duplicate a server record.
                self.updateAvailability()
                let alert = UIAlertController(title: "Couldn't start call", message: error.localizedDescription, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in self?.resumePendingCall() })
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.pendingCall = nil; self?.updateAvailability() })
                if self.presentedViewController == nil { self.present(alert, animated: true) }
            })
        case .blocked:
            pendingCall = nil; updateAvailability()
            guard presentedViewController == nil else { return }
            let alert = UIAlertController(title: "Call permissions", message: "Allow microphone access in Settings. Video calls also need camera access.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }; UIApplication.shared.open(url)
            })
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
        }
    }
    func finishCall() {
        guard !ended, let id = activeCallID else { return }
        activeCallID = nil; unfinishedCalls.insert(id); updateAvailability(); retryCallFinishes()
    }
    private func retryCallFinishes() {
        guard !ended, hasLoaded, conversation.available else { return }
        for id in unfinishedCalls where !finishingCalls.contains(id) {
            finishingCalls.insert(id)
            perform({
                if let finish = self.loads.finishCall { return try await finish(id, self.conversation.id) }
                return try await self.service.finishCall(id: id, conversationID: self.conversation.id)
            }, apply: { [weak self] message in
                guard let self else { return }; self.finishingCalls.remove(id); self.unfinishedCalls.remove(id)
                self.messages.removeAll { $0.id == message.id }; self.messages = SocialOrder.messages(self.messages + [message]); self.table.reloadData(); self.scrollToBottom()
            }, failure: { [weak self] error in self?.finishingCalls.remove(id); self?.status.text = "Call history will retry when you reopen this conversation."; self?.communityError(error) })
        }
    }
    private func updateAvailability() {
        let enabled = !ended && hasLoaded && conversation.available && conversation.peer != nil
        [send, photo, audioButton, videoButton, moderationButton, peerTitle].forEach { $0.isEnabled = enabled }; audioButton.isEnabled = enabled && pendingCall == nil && activeCallID == nil; videoButton.isEnabled = enabled && pendingCall == nil && activeCallID == nil; composer.isEditable = enabled; navigationItem.rightBarButtonItems?.forEach { $0.isEnabled = enabled }
        peerTitle.setTitle(conversation.peer?.preferredName ?? (conversation.readOnly ? "Deleted account • Read only" : "Conversation unavailable"), for: .normal)
        if displayedPeerID != conversation.peer?.id || displayedPeerAvatar != conversation.peer?.avatarURL {
            displayedPeerID = conversation.peer?.id; displayedPeerAvatar = conversation.peer?.avatarURL; peerAvatar.load(displayedPeerAvatar)
        }
        peerCounts.text = conversation.peer.map { "Fans \($0.followerCount)    Follow \($0.followingCount)" }
    }
    override func refreshCommunityScreen() {
        guard isViewLoaded, !ended else { return }
        // Foreground/event refresh removes stale peer media and controls before awaiting authorization.
        cancelSocialOperations(); startingCall = false; finishingCalls = []; messageRefreshQueued = false; revision += 1; loading = false; hasLoaded = false
        conversation = conversation.redacted(); messages = []
        failed.formUnion(sending); sending = []
        cursor = nil; lastRead = nil; markingRead = false
        imagePreview?.endCommunitySession(); imagePreview = nil
        table.visibleCells.compactMap { $0 as? SocialMessageCell }.forEach { $0.clear() }
        table.reloadData(); updateAvailability()
        perform({ try await self.loads.ownAvatar() }, apply: { [weak self] avatar in self?.ownAvatar = avatar; self?.table.reloadData() }, failure: { _ in })
        fetch(older: false)
    }
    private func fetch(older: Bool) {
        guard !loading, !ended, !older || cursor != nil else { return }; loading = true
        if messages.isEmpty { status.text = "Loading…" }; let version = revision, cursor = older ? cursor : nil
        let targetCount = messages.count, initialIDs = Set(messages.map(\.id)), requestedAt = Date()
        perform({ () -> SocialMessagePage in
            var page = try await self.loads.messages(self.conversation.id, cursor)
            var items = page.items
            while !older && page.conversation.canOpenHistory && items.count < targetCount, let next = page.nextCursor {
                try Task.checkCancellation()
                page = try await self.loads.messages(self.conversation.id, next); items += page.items
            }
            return SocialMessagePage(conversation: page.conversation, items: items, nextCursor: page.nextCursor)
        }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }
            let previouslyLoaded = self.hasLoaded
            self.conversation = page.conversation; self.hasLoaded = true; self.loading = false; self.table.refreshControl?.endRefreshing()
            if !older { self.loadedAt = requestedAt }
            guard page.conversation.canOpenHistory else { self.unavailable(); return }
            if page.conversation.readOnly {
                self.pending = []; self.sending = []; self.failed = []; self.attachment = nil
                self.composer.text = nil; self.attachmentButton.isHidden = true
            }
            let oldHeight = self.table.contentSize.height, oldOffset = self.table.contentOffset.y
            let wasAtBottom = oldHeight - oldOffset - self.table.bounds.height < 60
            let anchorPath = self.table.indexPathsForVisibleRows?.first
            let anchorIndex = anchorPath.map { $0.row - self.historyOffset } ?? -1
            let anchorID = anchorIndex >= 0 && anchorIndex < self.messages.count ? self.messages[anchorIndex].id : nil
            let anchorDelta = anchorPath.map { self.table.rectForRow(at: $0).minY - oldOffset } ?? 0
            let previousMessages = self.messages, previousRows = self.historyOffset + self.messages.count + self.pending.count
            self.messages = SocialOrder.messages(page.conversation.visibleHistory(page.items + (older ? self.messages : self.messages.filter { !initialIDs.contains($0.id) }), userID: self.service.userID)); self.cursor = page.nextCursor
            let confirmed = Set(page.items.map(\.id)); self.pending.removeAll { confirmed.contains($0.id) }; self.failed.subtract(confirmed); self.sending.subtract(confirmed)
            self.status.text = self.messages.isEmpty && self.pending.isEmpty ? (self.conversation.readOnly ? "Your retained messages are read only." : "Say hi to start your conversation") : nil
            let changed = previousMessages != self.messages || previousRows != self.historyOffset + self.messages.count + self.pending.count
            if changed { self.table.reloadData() }
            self.updateAvailability(); self.resumePendingCall(); self.retryCallFinishes()
            if changed {
                self.table.layoutIfNeeded()
                if older { self.table.contentOffset.y = oldOffset + self.table.contentSize.height - oldHeight }
                else if previouslyLoaded && !wasAtBottom, let anchorID, let index = self.messages.firstIndex(where: { $0.id == anchorID }) {
                    self.table.contentOffset.y = self.table.rectForRow(at: IndexPath(row: index + self.historyOffset, section: 0)).minY - anchorDelta
                } else { self.scrollToBottom() }
            }
            self.readVisible()
            if self.messageRefreshQueued { self.refreshMessages() }
        }, failure: { [weak self] error in
            guard let self, version == self.revision else { return }; self.loading = false; self.table.refreshControl?.endRefreshing()
            self.status.text = self.messages.isEmpty ? "Couldn't load messages. Tap to retry." : nil; self.communityError(error)
        })
    }
    private func unavailable() {
        pendingCall = nil; requestingCallPermission = false; messageRefreshQueued = false
        cancelSocialOperations(); revision += 1; conversation = conversation.redacted(); loading = false; markingRead = false; lastRead = nil; table.refreshControl?.endRefreshing()
        messages = []; pending = []; failed = []; sending = []; attachment = nil; composer.text = nil; attachmentButton.isHidden = true; ownAvatar = nil; cursor = nil; hasLoaded = false
        table.visibleCells.compactMap { $0 as? SocialMessageCell }.forEach { $0.clear() }; table.reloadData(); status.text = "Conversation unavailable"; imagePreview?.endCommunitySession(); imagePreview = nil; updateAvailability()
    }
    private func enqueue() {
        guard !ended, hasLoaded, conversation.available else { return }
        let body = composer.text ?? ""
        guard body.unicodeScalars.count <= 2000 else { communityNotice("Message too long", "Write up to 2,000 characters."); return }
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil else { return }
        let value = SocialPendingMessage(body: body, imageData: attachment); pending.append(value); composer.text = nil; attachment = nil; attachmentButton.isHidden = true; table.reloadData(); scrollToBottom(); transmit(value)
    }
    private func transmit(_ value: SocialPendingMessage) {
        guard !ended, hasLoaded, conversation.available, !sending.contains(value.id), pending.contains(where: { $0.id == value.id }) else { return }
        sending.insert(value.id); failed.remove(value.id); table.reloadData()
        perform({ try await self.service.send(value, conversationID: self.conversation.id) }, apply: { [weak self] message in
            guard let self else { return }; self.sending.remove(value.id); self.failed.remove(value.id); self.pending.removeAll { $0.id == value.id }; self.messages = SocialOrder.messages(self.messages + [message]); self.table.reloadData(); self.scrollToBottom()
        }, failure: { [weak self] error in
            guard let self else { return }; self.sending.remove(value.id)
            if self.pending.contains(where: { $0.id == value.id }) { self.failed.insert(value.id) }; self.table.reloadData()
        })
    }
    private var historyOffset: Int { cursor == nil ? 0 : 1 }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { historyOffset + messages.count + pending.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // Keyboard dismissal can synchronously request an old row while a realtime
        // refresh redacts history. Never index the replacement arrays with it.
        guard !ended, indexPath.section == 0, indexPath.row >= 0,
              indexPath.row < historyOffset + messages.count + pending.count else {
            let cell = UITableViewCell(); cell.backgroundColor = .clear; return cell
        }
        if indexPath.row < historyOffset { let cell = UITableViewCell(); cell.textLabel?.text = loading ? "Loading…" : "Load earlier messages"; cell.backgroundColor = .clear; return cell }
        let cell = tableView.dequeueReusableCell(withIdentifier: "message", for: indexPath) as! SocialMessageCell
        let index = indexPath.row - historyOffset
        if index < messages.count {
            let message = messages[index]
            cell.configure(body: message.body, owner: message.isOwner, avatar: message.isOwner ? ownAvatar : conversation.peer?.avatarURL, image: message.imageURL, local: nil, state: conversation.readOnly ? "" : message.isOwner ? message.readByPeer ? "Read" : "Sent" : "")
        } else {
            let value = pending[index - messages.count]
            cell.configure(body: value.body, owner: true, avatar: ownAvatar, image: nil, local: value.imageData, state: failed.contains(value.id) ? "Not sent • Tap to retry" : "Sending…")
        }
        return cell
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard !ended, indexPath.section == 0, indexPath.row >= 0,
              indexPath.row < historyOffset + messages.count + pending.count else { return }
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row < historyOffset { fetch(older: true); return }
        let index = indexPath.row - historyOffset
        if index >= messages.count { let value = pending[index - messages.count]; if failed.contains(value.id) { transmit(value) }; return }
        let message = messages[index]; if message.imageURL != nil { openImage(message.id) }
    }
    func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        let index = indexPath.row - historyOffset; guard index >= 0, index < messages.count, !messages[index].isOwner else { return nil }; let id = messages[index].id
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in UIMenu(children: [UIAction(title: "Report message", image: UIImage(systemName: "flag")) { [weak self] _ in self?.showReport(target: id, message: true) }]) }
    }
    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.ended else { return }
            if self.hasLoaded, !self.loading, Date().timeIntervalSince(self.loadedAt) > 45 { self.refreshMessages() }
            self.readVisible()
        }
    }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { if !decelerate { readVisible() } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { readVisible() }
    private func scrollToBottom() { let count = table.numberOfRows(inSection: 0); guard count > 0 else { return }; table.scrollToRow(at: IndexPath(row: count - 1, section: 0), at: .bottom, animated: false) }
    private var canMarkMessagesRead: Bool {
        let window = viewIfLoaded?.window
        let selected = tabBarController.map { $0.selectedViewController === navigationController } ?? true
        var unobscured = true
        var node: UIViewController? = self
        while let current = node {
            if current.presentedViewController != nil || current.isBeingDismissed || current.isBeingPresented || current.viewIfLoaded?.isHidden == true { unobscured = false }
            node = current.parent
        }
        if window?.rootViewController?.presentedViewController != nil { unobscured = false }
        return !ended && hasLoaded && conversation.available && SocialReadVisibility(
            applicationActive: UIApplication.shared.applicationState == .active,
            sceneActive: window?.windowScene?.activationState == .foregroundActive,
            attachedToWindow: window != nil,
            selectedTab: selected,
            navigationTop: navigationController?.topViewController === self,
            unobscured: unobscured
        ).canSubmit
    }
    private func isIncomingVisible(_ id: UUID) -> Bool {
        guard canMarkMessagesRead else { return false }
        return (table.indexPathsForVisibleRows ?? []).contains { path in
            let index = path.row - historyOffset
            return index >= 0 && index < messages.count && messages[index].id == id && !messages[index].isOwner && table.rectForRow(at: path).intersects(table.bounds)
        }
    }
    private func readVisible() {
        guard !markingRead, canMarkMessagesRead else { return }
        let candidates = (table.indexPathsForVisibleRows ?? []).compactMap { path -> SocialMessage? in
            let index = path.row - historyOffset
            guard index >= 0, index < messages.count, table.rectForRow(at: path).intersects(table.bounds), !messages[index].isOwner else { return nil }; return messages[index]
        }
        guard let message = candidates.max(by: { SocialOrder.later($1, than: $0) }), lastRead.map({ SocialOrder.later(message, than: $0) }) ?? true else { return }
        markingRead = true
        perform({ try await self.service.read(message, allowRequest: { [weak self] in self?.isIncomingVisible(message.id) == true }) }, apply: { [weak self] in guard let self else { return }; self.markingRead = false; self.lastRead = message; self.readVisible() }, failure: { [weak self] _ in self?.markingRead = false })
    }
    // Never reuse a signed chat URL: retrieve the authorized message again on every open.
    private func openImage(_ messageID: UUID) {
        perform({ () -> URL in
            var cursor: PageCursor?
            repeat {
                try Task.checkCancellation()
                let page = try await self.loads.messages(self.conversation.id, cursor)
                guard page.conversation.canOpenHistory else { throw SocialAccessError.unavailable }
                if let message = page.conversation.visibleHistory(page.items, userID: self.service.userID).first(where: { $0.id == messageID }), let url = message.imageURL { return url }
                cursor = page.nextCursor
            } while cursor != nil
            throw AccountError.validation("Photo unavailable. Refresh the conversation and try again.")
        }, apply: { [weak self] url in guard let self, self.presentedViewController == nil else { return }; let viewer = SocialImageViewer(url: url); self.imagePreview = viewer; self.present(viewer, animated: true) })
    }
    @objc private func options() {
        guard !ended, conversation.available, let peer = conversation.peer else { return }
        let alert = UIAlertController(title: peer.preferredName, message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Report user", style: .default) { [weak self] _ in self?.showReport(target: peer.id, message: false) })
        alert.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak self] _ in guard let self else { return }; self.perform({ try await self.service.block(peer.id, value: true) }, apply: { self.unavailable(); self.navigationController?.popViewController(animated: true) }) })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); alert.popoverPresentationController?.sourceView = moderationButton; alert.popoverPresentationController?.sourceRect = moderationButton.bounds; present(alert, animated: true)
    }
    override func clearSocialState() {
        activationObservers.forEach { NotificationCenter.default.removeObserver($0) }; activationObservers = []
        pendingCall = nil; requestingCallPermission = false; startingCall = false; activeCallID = nil; unfinishedCalls = []; finishingCalls = []; revision += 1; unavailable(); lastRead = nil; peerAvatar.load(nil); peerTitle.setTitle(nil, for: .normal); peerCounts.text = nil; imagePreview?.endCommunitySession(); imagePreview = nil; onCall = nil; onOpenProfile = nil
    }
}

private final class SocialMessageCell: UITableViewCell {
    private let avatar = RemoteImageView(), picture = RemoteImageView()
    private let words = UILabel(), state = UILabel()
    private let bubble = UIStackView(), row = UIStackView()
    private let spacer = UIView()
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .clear; selectionStyle = .none
        words.numberOfLines = 0; words.font = .preferredFont(forTextStyle: .body); words.adjustsFontForContentSizeCategory = true
        state.font = .preferredFont(forTextStyle: .caption2); state.numberOfLines = 0
        picture.contentMode = .scaleAspectFit; picture.clipsToBounds = true; picture.layer.cornerRadius = 12
        bubble.axis = .vertical; bubble.spacing = 8; bubble.layer.cornerRadius = 18; bubble.isLayoutMarginsRelativeArrangement = true; bubble.directionalLayoutMargins = .init(top: 12, leading: 14, bottom: 12, trailing: 14)
        [picture, words, state].forEach { bubble.addArrangedSubview($0) }
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 16; avatar.backgroundColor = KikoTheme.cyan.withAlphaComponent(0.2)
        row.spacing = 8; row.alignment = .bottom; row.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(row)
        // The bubble must share the cell hierarchy before its width is constrained to contentView.
        [spacer, bubble].forEach { row.addArrangedSubview($0) }
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12), row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12), row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10), row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10), avatar.widthAnchor.constraint(equalToConstant: 32), avatar.heightAnchor.constraint(equalToConstant: 32), picture.heightAnchor.constraint(equalToConstant: 170), spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 24), bubble.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor, multiplier: 0.78)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(body: String, owner: Bool, avatar: URL?, image: URL?, local: Data?, state: String) {
        row.arrangedSubviews.forEach { row.removeArrangedSubview($0) }
        (owner ? [spacer, bubble] : [bubble, spacer]).forEach { row.addArrangedSubview($0) }
        bubble.backgroundColor = owner ? ClimbUI.lime : .white; words.textColor = .black; self.state.textColor = UIColor.darkGray
        words.text = body; words.isHidden = body.isEmpty; self.state.text = state; self.state.isHidden = state.isEmpty; self.avatar.load(avatar)
        picture.load(image); if let local { picture.image = UIImage(data: local) }; picture.isHidden = image == nil && local == nil
    }
    func clear() { avatar.load(nil); picture.load(nil); words.text = nil; state.text = nil }
    override func prepareForReuse() { super.prepareForReuse(); clear() }
}

final class SocialImageViewer: UIViewController, CommunityScreenLifecycle, UIScrollViewDelegate {
    private let image = RemoteImageView()
    private let url: URL
    private let scroll = UIScrollView()
    private let status = UILabel()
    private var operation: Task<Void, Never>?
    private var ended = false
    var isActive: Bool { !ended }
    init(url: URL) { self.url = url; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black; scroll.delegate = self; scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 4; scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll)
        image.contentMode = .scaleAspectFit; image.translatesAutoresizingMaskIntoConstraints = false; scroll.addSubview(image)
        let close = UIButton(type: .system); close.setTitle("Done", for: .normal); close.tintColor = .white; close.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(close); close.addAction(UIAction { [weak self] _ in self?.endCommunitySession() }, for: .touchUpInside)
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), image.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), image.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor), image.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), image.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor), image.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor), image.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor), close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), close.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20), close.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)])
        status.text = "Loading photo…"; status.textColor = .white; status.numberOfLines = 0; status.textAlignment = .center
        status.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(status)
        NSLayoutConstraint.activate([status.centerYAnchor.constraint(equalTo: view.centerYAnchor), status.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), status.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)])
        let options = URLSessionConfiguration.ephemeral; options.urlCache = nil; options.httpCookieStorage = nil; options.httpShouldSetCookies = false; options.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: options)
        let requestedURL = url
        operation = Task { [weak self] in
            defer { session.invalidateAndCancel() }
            do {
                let (data, response) = try await session.data(for: URLRequest(url: requestedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
                guard let self, !self.ended, !Task.isCancelled else { return }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= 2 * 1024 * 1024, let picture = UIImage(data: data) else { throw AccountError.invalidResponse }
                self.image.image = picture; self.status.text = nil
            } catch {
                guard let self, !self.ended, !Task.isCancelled else { return }
                self.status.text = "Photo unavailable. Close and tap the photo again to retry."
            }
        }
    }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { image }
    func refreshCommunityScreen() { endCommunitySession() }
    func endCommunitySession() { ended = true; operation?.cancel(); operation = nil; image.load(nil); status.text = nil; dismiss(animated: false) }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); endCommunitySession() }
}
