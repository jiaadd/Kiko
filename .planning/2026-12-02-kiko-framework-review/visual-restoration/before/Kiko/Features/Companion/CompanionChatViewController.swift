import UIKit
import AVFoundation

@MainActor
final class CompanionChatViewController: UIViewController, UITableViewDataSource, UITextViewDelegate, CommunityScreenLifecycle {
    private enum Row { case user(CompanionEntry), reply(CompanionEntry), photo(CompanionEntry), pending(String) }
    private let hero = UIImageView(), shade = UIView(), placeholder = CompanionUI.label("Say something…", size: 16)
    private let state: CompanionState, table = UITableView(frame: .zero, style: .plain), input = UITextView(), footer = UIStackView()
    private let status = CompanionUI.label("5 Diamonds per completed reply · Virtual AI companion", size: 12)
    private let voice = CompanionVoice()
    private let header = CompanionBackgroundView(), avatar = UIImageView()
    private let earlier = CompanionUI.button("Load earlier messages", primary: false) {}
    private var mic: UIButton!, send: UIButton!, retry: UIButton!, diamonds: UIButton!, roleButton: UIButton!, newChatButton: UIButton?
    private var rows: [Row] = [], jobs: [Task<Void, Never>] = [], polling: Task<Void, Never>?
    private var working = false, ended = false, sendingAudio = false
    private var player: AVAudioPlayer?, playback: Task<Void, Never>?
    private var review: CompanionVoiceReviewViewController?
    var onAccount: (() -> Void)?, onRole: (() -> Void)?, onHistory: (() -> Void)?, onPhotos: (() -> Void)?, onWallet: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = CompanionBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad(); navigationItem.hidesBackButton = true
        hero.translatesAutoresizingMaskIntoConstraints = false; hero.contentMode = .scaleAspectFill; hero.clipsToBounds = true
        shade.translatesAutoresizingMaskIntoConstraints = false; shade.backgroundColor = UIColor.black.withAlphaComponent(0.32)
        view.addSubview(hero); view.addSubview(shade)
        for backdrop in [hero, shade] { NSLayoutConstraint.activate([backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor), backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor), backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor)]) }
        placeholder.textColor = CompanionUI.secondary; placeholder.isUserInteractionEnabled = false; placeholder.translatesAutoresizingMaskIntoConstraints = false
        makeHeader()
        hero.topAnchor.constraint(equalTo: header.bottomAnchor, constant: -24).isActive = true; shade.topAnchor.constraint(equalTo: hero.topAnchor).isActive = true
        table.dataSource = self; table.separatorStyle = .none; table.backgroundColor = .clear; table.keyboardDismissMode = .interactive; table.estimatedRowHeight = 110; table.rowHeight = UITableView.automaticDimension
        let refresh = UIRefreshControl(); refresh.addAction(UIAction { [weak self, weak refresh] _ in self?.perform { [weak self] in defer { refresh?.endRefreshing() }; try await self?.state.refresh(older: true) } }, for: .valueChanged); table.refreshControl = refresh
        earlier.addAction(UIAction { [weak self] _ in self?.perform { [weak self] in try await self?.state.refresh(older: true) } }, for: .touchUpInside); earlier.frame = CGRect(x: 0, y: 0, width: 280, height: 48)
        input.font = .preferredFont(forTextStyle: .body); input.adjustsFontForContentSizeCategory = true; input.backgroundColor = CompanionUI.card; input.textColor = CompanionUI.text; input.layer.cornerRadius = 22; input.delegate = self; input.accessibilityLabel = "Message your companion"; input.textContainerInset = .init(top: 13, left: 10, bottom: 13, right: 10); input.heightAnchor.constraint(equalToConstant: 56).isActive = true
        mic = CompanionUI.button("", symbol: "mic.fill", primary: false) { [weak self] in self?.record() }; mic.accessibilityLabel = "Record voice message"
        send = CompanionUI.button("", symbol: "arrow.up") { [weak self] in self?.sendText() }; send.accessibilityLabel = "Send message for 5 Diamonds"
        input.addSubview(placeholder)
        NSLayoutConstraint.activate([placeholder.leadingAnchor.constraint(equalTo: input.leadingAnchor, constant: 14), placeholder.trailingAnchor.constraint(lessThanOrEqualTo: input.trailingAnchor, constant: -8), placeholder.topAnchor.constraint(equalTo: input.topAnchor, constant: 13)])
        let photo = CompanionUI.button("", symbol: "camera", primary: false) { [weak self] in self?.onPhotos?() }; photo.accessibilityLabel = "Ask for a photo"; photo.widthAnchor.constraint(equalToConstant: 46).isActive = true
        let composer = UIStackView(arrangedSubviews: [mic, input, photo, send]); composer.spacing = 6; composer.alignment = .bottom
        mic.widthAnchor.constraint(equalToConstant: 46).isActive = true; send.widthAnchor.constraint(equalToConstant: 46).isActive = true
        retry = CompanionUI.button("Check reply status", symbol: "arrow.clockwise", primary: false) { [weak self] in self?.perform { [weak self] in try await self?.state.resolve() } }; retry.isHidden = true
        footer.axis = .vertical; footer.spacing = 7; footer.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.06, green: 0.065, blue: 0.13, alpha: 0.95) : UIColor.white.withAlphaComponent(0.96) }; footer.layer.cornerRadius = 24; footer.isLayoutMarginsRelativeArrangement = true; footer.layoutMargins = .init(top: 10, left: 10, bottom: 10, right: 10); [retry, status, composer].forEach { footer.addArrangedSubview($0) }
        table.translatesAutoresizingMaskIntoConstraints = false; footer.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(table); view.addSubview(footer)
        NSLayoutConstraint.activate([table.topAnchor.constraint(equalTo: header.bottomAnchor), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor), table.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4), footer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12), footer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12), footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8)])
        state.onChange = { [weak self] in self?.render() }
        voice.onStatus = { [weak self] text in self?.status.text = text; self?.renderControls() }
        voice.onFailure = { [weak self] message in self?.status.text = message; self?.renderControls() }
        voice.onTranscript = { [weak self] text, file, duration in self?.reviewVoice(text, file: file, duration: duration) }
        render(); perform { [weak self] in guard let self else { return }; if self.state.conversation == nil { try await self.state.start() } else { try await self.state.refresh() }; if self.state.pending != nil { try await self.state.resolve() }; self.pollIfNeeded() }
    }
    private func makeHeader() {
        header.translatesAutoresizingMaskIntoConstraints = false; header.layer.cornerRadius = 24; header.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]; header.clipsToBounds = true; view.addSubview(header)
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 22; avatar.isAccessibilityElement = false
        NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 44), avatar.heightAnchor.constraint(equalToConstant: 44)])
        roleButton = CompanionUI.button(state.role?.name ?? "Kiko", symbol: "chevron.down", primary: false) { [weak self] in self?.onRole?() }; roleButton.configuration?.baseBackgroundColor = .clear
        roleButton.accessibilityIdentifier = "companionRole"; roleButton.accessibilityLabel = "Choose companion"
        let switchRole = CompanionUI.button("", symbol: "person.2.fill", primary: false) { [weak self] in self?.onRole?() }; switchRole.configuration?.baseForegroundColor = .cyan; switchRole.accessibilityLabel = "Switch companion"
        let account = CompanionUI.button("", symbol: "person.crop.circle.fill", primary: false) { [weak self] in self?.onAccount?() }; account.configuration?.baseForegroundColor = CompanionUI.pink; account.accessibilityLabel = "Account"; account.accessibilityIdentifier = "companionAccount"
        for b in [switchRole, account] { b.widthAnchor.constraint(equalToConstant: 46).isActive = true }
        let title = UIStackView(arrangedSubviews: [avatar, roleButton, UIView(), switchRole, account]); title.spacing = 6; title.alignment = .center
        let history = CompanionUI.button("History", symbol: "clock.arrow.circlepath", primary: false) { [weak self] in self?.onHistory?() }; history.accessibilityLabel = "Conversation history"; history.accessibilityIdentifier = "companionHistory"
        let new = CompanionUI.button("New chat", symbol: "square.and.pencil", primary: false) { [weak self] in self?.perform { [weak self] in guard let self else { return }; try await self.state.newChat() } }; new.accessibilityLabel = "New conversation"; new.accessibilityIdentifier = "companionNewChat"
        newChatButton = new
        diamonds = CompanionUI.button("—", symbol: "diamond.fill", primary: false) { [weak self] in self?.onWallet?() }; diamonds.accessibilityLabel = "Diamonds Store"
        let tools = UIStackView(arrangedSubviews: [diamonds, UIView(), history, new]); tools.spacing = 6
        for b in [diamonds!, history, new] {
            b.configuration?.contentInsets = .init(top: 8, leading: 9, bottom: 8, trailing: 9)
            b.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var value = attributes; value.font = UIFont.preferredFont(forTextStyle: .footnote); return value }
            b.configuration?.titleLineBreakMode = .byTruncatingTail; b.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let stack = CompanionUI.stack([title, tools], spacing: 8); stack.translatesAutoresizingMaskIntoConstraints = false; header.addSubview(stack)
        NSLayoutConstraint.activate([header.topAnchor.constraint(equalTo: view.topAnchor), header.leadingAnchor.constraint(equalTo: view.leadingAnchor), header.trailingAnchor.constraint(equalTo: view.trailingAnchor), stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), stack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16), stack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16), stack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -12)])
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated); if isViewLoaded { render() } }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); if state.conversation != nil { refreshCommunityScreen() } }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); player?.stop(); playback?.cancel(); if voice.phase != .review { voice.cancel() }; renderControls() }
    func textViewDidChange(_ textView: UITextView) { renderControls() }
    private func renderControls() {
        let available = !ended && !working && !sendingAudio && state.settings?.canChat == true && state.pending == nil && state.unresolved == nil
        send?.isEnabled = available && voice.phase == .idle && !input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        mic?.isEnabled = available; mic?.configuration?.image = UIImage(systemName: voice.phase == .idle ? "mic.fill" : "stop.fill")
        mic?.accessibilityLabel = voice.phase == .idle ? "Record voice message" : voice.phase == .recording ? "Finish voice recording" : "Cancel voice input"
        newChatButton?.isEnabled = available && voice.phase == .idle
        retry?.isHidden = state.pending == nil && state.unresolved == nil
        diamonds?.configuration?.title = "\(state.wallet?.available ?? 0)"
        diamonds?.accessibilityValue = "\(state.wallet?.available ?? 0) Diamonds"
        roleButton?.configuration?.title = state.role?.name ?? "Kiko"
        let image = state.role.flatMap { UIImage(named: $0.heroAsset) }; hero.image = image
        if let source = image?.cgImage {
            let side = min(CGFloat(source.width) * 0.7, CGFloat(source.height))
            let rect = CGRect(x: (CGFloat(source.width) - side) / 2, y: CGFloat(source.height) * 0.02, width: side, height: side)
            avatar.image = source.cropping(to: rect).map { UIImage(cgImage: $0) }
        } else { avatar.image = nil }; placeholder.isHidden = !input.text.isEmpty
        table.tableHeaderView = state.entries.count >= 50 ? earlier : nil
    }
    private func render() {
        guard isViewLoaded, !ended else { return }
        let offset = table.contentOffset; let oldHeight = table.contentSize.height; let follow = oldHeight <= table.bounds.height || offset.y + table.bounds.height > oldHeight - 160
        rows = state.entries.flatMap { entry -> [Row] in entry.kind == "photo" ? [.photo(entry)] : [.user(entry), .reply(entry)] }
        if let text = (state.unresolved?.conversationID == state.conversation?.id ? state.unresolved?.question : nil) ?? (state.pending?.conversationId == state.conversation?.id ? state.pending?.question : nil) { rows.append(.pending(text)) }
        table.reloadData(); table.layoutIfNeeded()
        if follow, !rows.isEmpty { table.scrollToRow(at: IndexPath(row: rows.count - 1, section: 0), at: .bottom, animated: false) } else { table.contentOffset = offset }
        renderControls()
    }
    private func sendText() {
        let question = input.text.trimmingCharacters(in: .whitespacesAndNewlines); guard !question.isEmpty, question.count <= 2000 else { status.text = "Use between 1 and 2,000 characters."; return }
        input.text = ""; perform { [weak self] in guard let self else { return }; do { try await self.state.send(question); self.pollIfNeeded() } catch { if !self.ended, self.state.unresolved == nil { self.input.text = question }; throw error } }
    }
    private func perform(_ action: @escaping () async throws -> Void) {
        guard !ended, !working else { return }; working = true; renderControls()
        let job = Task { [weak self] in
            defer { self?.working = false; self?.renderControls() }
            do { try await action(); guard let self, !self.ended else { return }; if self.voice.phase == .idle { self.status.text = "5 Diamonds per completed reply · Virtual AI companion" } }
            catch is CancellationError {} catch { guard let self, !self.ended else { return }; self.status.text = error.localizedDescription; self.pollIfNeeded() }
        }; jobs.append(job)
    }
    private func pollIfNeeded() {
        polling?.cancel(); guard !ended, state.pending != nil else { return }
        polling = Task { [weak self] in
            for _ in 0..<65 {
                do { try await Task.sleep(nanoseconds: 2_000_000_000); guard let self, !self.ended, self.state.pending != nil else { return }; try await self.state.resolve() }
                catch is CancellationError { return } catch { self?.status.text = error.localizedDescription; return }
            }
        }
    }
    private func record() {
        guard !ended else { return }
        switch voice.phase { case .idle: player?.stop(); status.text = "Preparing microphone…"; voice.start(); renderControls(); case .recording: voice.stop(); case .requesting, .transcribing, .review: voice.cancel(); status.text = "Recording discarded. You can continue with text."; renderControls() }
    }
    private func reviewVoice(_ text: String, file: URL, duration: TimeInterval) {
        guard !ended, viewIfLoaded?.window != nil, presentedViewController == nil else { voice.cancel(); return }
        let vc = CompanionVoiceReviewViewController(text: text, file: file, duration: duration); review = vc
        vc.onCancel = { [weak self, weak vc] in self?.voice.cancel(); vc?.dismiss(animated: true); self?.review = nil; self?.status.text = "Recording discarded."; self?.renderControls() }
        vc.onSend = { [weak self, weak vc] question, url, duration in guard let self, !self.ended else { return }; vc?.dismiss(animated: true); self.review = nil; self.uploadVoice(question, file: url, duration: duration) }
        present(UINavigationController(rootViewController: vc), animated: true)
    }
    private func uploadVoice(_ text: String, file: URL, duration: TimeInterval) {
        guard !sendingAudio, !ended else { return }; sendingAudio = true; renderControls()
        let id = UUID()
        perform { [weak self] in
            guard let self else { return }; var path: String?
            defer { self.voice.cancel(); self.sendingAudio = false; self.renderControls() }
            do {
                let data = try Data(contentsOf: file); let target: CompanionAudioUpload = try await self.state.service.call("prepare_audio", ["request_id": id.uuidString]); path = target.path
                try await self.state.service.upload(data, to: target.uploadUrl); try Task.checkCancellation()
                try await self.state.send(text, id: id, audioPath: target.path, duration: duration); self.pollIfNeeded()
            } catch {
                if self.state.unresolved == nil, !self.ended { self.input.text = text }; if let path, self.state.unresolved?.id != id { let _: CompanionAcknowledgement? = try? await self.state.service.call("discard_audio", ["path": path]) }; throw error
            }
        }
    }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil); cell.selectionStyle = .none; cell.backgroundColor = .clear
        let body: UIView; let isUser: Bool
        switch rows[indexPath.row] {
        case .user(let entry):
            isUser = true; let text = CompanionUI.label(entry.question ?? "", size: 16); text.textColor = .white
            let stack = CompanionUI.stack([text], spacing: 8)
            if entry.audioDuration != nil { stack.addArrangedSubview(CompanionUI.button("Play / stop voice · \(Int((entry.audioDuration ?? 0).rounded()))s", symbol: "play.fill", primary: false) { [weak self] in self?.play(entry) }) }; body = stack
        case .reply(let entry):
            isUser = false; let text = CompanionUI.label(entry.answer ?? "", size: 16); text.textColor = UIColor(red: 0.13, green: 0.09, blue: 0.2, alpha: 1)
            let report = CompanionUI.button("Report", symbol: "flag", primary: false) { [weak self] in self?.report(entry) }; report.configuration?.baseForegroundColor = .darkGray
            body = CompanionUI.stack([text, report], spacing: 4)
        case .photo(let entry):
            isUser = false; let image = CompanionImageView(); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; image.layer.cornerRadius = 16; image.heightAnchor.constraint(equalToConstant: 220).isActive = true
            image.display(entry.photo?.url, placeholder: entry.photo.flatMap { UIImage(named: $0.previewAsset) })
            body = CompanionUI.stack([image, CompanionUI.button("View photo", primary: false) { [weak self] in guard let self, let id = entry.photo?.id else { return }; self.navigationController?.pushViewController(CompanionPhotoViewController(service: self.state.service, id: id), animated: true) }], spacing: 8)
        case .pending(let text): isUser = true; let label = CompanionUI.label(text + "\n\nWaiting for a confirmed reply…", size: 15); label.textColor = .white; body = label
        }
        let bubble = UIView(); bubble.backgroundColor = isUser ? CompanionUI.pink : .white; bubble.layer.cornerRadius = 22; if !isUser { bubble.overrideUserInterfaceStyle = .light }; body.translatesAutoresizingMaskIntoConstraints = false; bubble.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(bubble); bubble.addSubview(body)
        NSLayoutConstraint.activate([bubble.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 7), bubble.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -7), bubble.widthAnchor.constraint(lessThanOrEqualTo: cell.contentView.widthAnchor, multiplier: 0.86), bubble.widthAnchor.constraint(greaterThanOrEqualToConstant: 110), body.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 14), body.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -14), body.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 12), body.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -12)])
        (isUser ? bubble.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -14) : bubble.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 14)).isActive = true; return cell
    }
    private func report(_ entry: CompanionEntry) {
        let alert = UIAlertController(title: "Report reply", message: "Choose a reason. Our support team can review reported content.", preferredStyle: .alert)
        for (key, title) in [("inappropriate", "Inappropriate"), ("incorrect", "Incorrect"), ("harmful", "Harmful"), ("other", "Other")] {
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in self?.perform { [weak self] in guard let self else { return }; let _: CompanionAcknowledgement = try await self.state.service.call("report", ["entry_id": entry.id.uuidString, "reason": key]); let success = UIAlertController(title: "Report received", message: "Thank you. Our support team can review this reply.", preferredStyle: .alert); success.addAction(UIAlertAction(title: "OK", style: .default)); self.present(success, animated: true) } })
        }; alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
    }
    private func play(_ entry: CompanionEntry) {
        guard !ended else { return }
        if player?.isPlaying == true { player?.stop(); return }; playback?.cancel()
        playback = Task { [weak self] in
            guard let self else { return }
            let options = URLSessionConfiguration.ephemeral; options.urlCache = nil; options.httpCookieStorage = nil; let session = URLSession(configuration: options); defer { session.finishTasksAndInvalidate() }
            do {
                let media: CompanionAudioPlayback = try await self.state.service.call("audio", ["entry_id": entry.id.uuidString])
                guard let url = media.audioUrl else { throw CompanionFailure.code("media_unavailable") }
                let (data, response) = try await session.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
                guard let response = response as? HTTPURLResponse, response.statusCode == 200, data.count <= 5_242_880 else { throw CompanionFailure.code("media_unavailable") }
                guard !Task.isCancelled, !self.ended, self.viewIfLoaded?.window != nil else { return }
                try AVAudioSession.sharedInstance().setCategory(.playback); try AVAudioSession.sharedInstance().setActive(true); self.player = try AVAudioPlayer(data: data); self.player?.play()
            } catch is CancellationError {} catch { guard !self.ended else { return }; self.status.text = "Couldn't play the recording. Tap the voice message to retry." }
        }
    }
    func refreshCommunityScreen() { guard !working, !ended else { return }; perform { [weak self] in guard let self else { return }; let boot = try await self.state.service.bootstrap(); self.state.accept(boot); if self.state.conversation == nil && self.state.settings?.canChat == true { try await self.state.start() } else { try await self.state.refresh() }; if self.state.pending != nil || self.state.unresolved != nil { try await self.state.resolve() }; self.pollIfNeeded() } }
    func endCommunitySession() {
        ended = true; hero.image = nil; jobs.forEach { $0.cancel() }; jobs = []; polling?.cancel(); playback?.cancel(); voice.cancel(); review?.endCommunitySession(); review = nil; player?.stop(); player = nil; input.text = ""; rows = []; table.reloadData(); state.onChange = nil
    }
    deinit { jobs.forEach { $0.cancel() }; polling?.cancel(); playback?.cancel() }
}

@MainActor
final class CompanionHistoryViewController: CompanionScreen {
    private let state: CompanionState, list = UIStackView()
    private var chats: [CompanionConversation] = [], nextBefore: UUID?, loadRevision = 0
    var onOpen: (() -> Void)?
    init(state: CompanionState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Conversations" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); note("Deleting a conversation removes its messages and recordings. Saved memories and purchased photos are managed separately."); list.axis = .vertical; list.spacing = 12; content.addArrangedSubview(list); row("Refresh", symbol: "arrow.clockwise") { [weak self] in guard let self else { return }; self.task { try await self.load() } }; task { try await self.load() } }
    private func load(reset: Bool = true) async throws {
        var fields: [String: Any] = [:]; if !reset, let nextBefore { fields["before"] = nextBefore.uuidString }
        loadRevision += 1; let revision = loadRevision
        let value: CompanionConversationPage = try await state.service.call("conversations", fields); guard !ended, revision == loadRevision else { return }
        nextBefore = value.nextBefore
        if reset { chats = value.items } else { let existing = Set(chats.map(\.id)); chats += value.items.filter { !existing.contains($0.id) } }
        list.arrangedSubviews.forEach { list.removeArrangedSubview($0); $0.removeFromSuperview() }
        if chats.isEmpty { list.addArrangedSubview(CompanionUI.label("No conversations yet.")) }
        for chat in chats {
            let open = CompanionUI.button(chat.title, symbol: "text.bubble", primary: false) { [weak self] in guard let self else { return }; self.task { try await self.state.open(id: chat.id); guard !self.ended else { return }; self.onOpen?() } }
            let remove = CompanionUI.button("Delete conversation", symbol: "trash", primary: false) { [weak self] in guard let self else { return }; self.confirm("Delete conversation?", "Its messages and recordings will be deleted. Saved memories and purchased photos stay available.", actionTitle: "Delete", destructive: true) { [weak self] in guard let self else { return }; self.task { let _: CompanionAcknowledgement = try await self.state.service.call("delete_chat", ["conversation_id": chat.id.uuidString]); if self.state.conversation?.id == chat.id { self.state.deletedCurrentChat(); if self.state.settings?.canChat == true { try await self.state.newChat() } }; try await self.load() } } }
            list.addArrangedSubview(CompanionUI.stack([open, remove], spacing: 3))
        }
        if nextBefore != nil { list.addArrangedSubview(CompanionUI.button("Load more conversations", primary: false) { [weak self] in guard let self else { return }; self.task { try await self.load(reset: false) } }) }
    }
}
