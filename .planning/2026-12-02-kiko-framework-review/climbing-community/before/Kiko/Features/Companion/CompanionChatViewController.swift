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
        shade.translatesAutoresizingMaskIntoConstraints = false; shade.backgroundColor = UIColor.black.withAlphaComponent(0.10)
        view.addSubview(hero); view.addSubview(shade)
        for backdrop in [hero, shade] { NSLayoutConstraint.activate([backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor), backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor), backdrop.bottomAnchor.constraint(equalTo: view.bottomAnchor)]) }
        placeholder.textColor = CompanionUI.secondary; placeholder.isUserInteractionEnabled = false; placeholder.translatesAutoresizingMaskIntoConstraints = false
        makeHeader()
        hero.topAnchor.constraint(equalTo: header.bottomAnchor, constant: -24).isActive = true; shade.topAnchor.constraint(equalTo: hero.topAnchor).isActive = true
        table.dataSource = self; table.separatorStyle = .none; table.backgroundColor = .clear; table.keyboardDismissMode = .interactive; table.estimatedRowHeight = 110; table.rowHeight = UITableView.automaticDimension
        let refresh = UIRefreshControl(); refresh.addAction(UIAction { [weak self, weak refresh] _ in self?.perform { [weak self] in defer { refresh?.endRefreshing() }; try await self?.state.refresh(older: true) } }, for: .valueChanged); table.refreshControl = refresh
        earlier.addAction(UIAction { [weak self] _ in self?.perform { [weak self] in try await self?.state.refresh(older: true) } }, for: .touchUpInside); earlier.frame = CGRect(x: 0, y: 0, width: 280, height: 48)
        input.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 15)); input.adjustsFontForContentSizeCategory = true; input.backgroundColor = .clear; input.textColor = .white; input.delegate = self; input.accessibilityLabel = "Message your companion"; input.textContainerInset = .init(top: 12, left: 0, bottom: 10, right: 6); input.heightAnchor.constraint(equalToConstant: 44).isActive = true
        mic = CompanionUI.button("", symbol: "mic", primary: false) { [weak self] in self?.record() }; mic.accessibilityLabel = "Record voice message"; mic.configuration?.baseBackgroundColor = .clear
        send = CompanionUI.button("", symbol: "arrow.up") { [weak self] in self?.sendText() }; send.accessibilityLabel = "Send message for 5 Diamonds"
        input.addSubview(placeholder)
        NSLayoutConstraint.activate([placeholder.leadingAnchor.constraint(equalTo: input.leadingAnchor, constant: 4), placeholder.trailingAnchor.constraint(lessThanOrEqualTo: input.trailingAnchor, constant: -4), placeholder.topAnchor.constraint(equalTo: input.topAnchor, constant: 12)])
        let photo = CompanionUI.icon("camera.fill", label: "Ask for a photo", color: CompanionUI.pink, background: CompanionUI.card) { [weak self] in self?.onPhotos?() }
        let pill = UIStackView(arrangedSubviews: [mic, input]); pill.alignment = .center; pill.spacing = 0; pill.backgroundColor = UIColor.white.withAlphaComponent(0.11); pill.layer.cornerRadius = 22
        let composer = UIStackView(arrangedSubviews: [pill, photo, send]); composer.spacing = 9; composer.alignment = .center
        mic.widthAnchor.constraint(equalToConstant: 38).isActive = true; send.widthAnchor.constraint(equalToConstant: 44).isActive = true
        retry = CompanionUI.button("Check reply status", symbol: "arrow.clockwise", primary: false) { [weak self] in self?.perform { [weak self] in try await self?.state.resolve() } }; retry.isHidden = true
        footer.overrideUserInterfaceStyle = .dark
        footer.axis = .vertical; footer.spacing = 6; footer.backgroundColor = UIColor(red: 0.035, green: 0.025, blue: 0.09, alpha: 1); footer.isLayoutMarginsRelativeArrangement = true; footer.layoutMargins = .init(top: 6, left: 16, bottom: 8, right: 16)
        status.font = .systemFont(ofSize: 11); status.textColor = .white.withAlphaComponent(0.55)
        [retry, status, composer].forEach { footer.addArrangedSubview($0) }
        table.translatesAutoresizingMaskIntoConstraints = false; footer.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(table)
        let bottomFill = UIView(); bottomFill.backgroundColor = footer.backgroundColor; bottomFill.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(bottomFill); view.addSubview(footer)
        NSLayoutConstraint.activate([table.topAnchor.constraint(equalTo: header.bottomAnchor), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor), table.bottomAnchor.constraint(equalTo: footer.topAnchor), footer.leadingAnchor.constraint(equalTo: view.leadingAnchor), footer.trailingAnchor.constraint(equalTo: view.trailingAnchor), footer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor), bottomFill.topAnchor.constraint(equalTo: footer.topAnchor), bottomFill.leadingAnchor.constraint(equalTo: view.leadingAnchor), bottomFill.trailingAnchor.constraint(equalTo: view.trailingAnchor), bottomFill.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        state.onChange = { [weak self] in self?.render() }
        voice.onStatus = { [weak self] text in self?.status.text = text; self?.renderControls() }
        voice.onFailure = { [weak self] message in self?.status.text = message; self?.renderControls() }
        voice.onTranscript = { [weak self] text, file, duration in self?.reviewVoice(text, file: file, duration: duration) }
        render(); perform { [weak self] in guard let self else { return }; if self.state.conversation == nil { try await self.state.start() } else { try await self.state.refresh() }; if self.state.pending != nil { try await self.state.resolve() }; self.pollIfNeeded() }
    }
    private func makeHeader() {
        header.translatesAutoresizingMaskIntoConstraints = false; header.layer.cornerRadius = 24; header.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]; header.clipsToBounds = true; view.addSubview(header)
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 18; avatar.isAccessibilityElement = false
        NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 36), avatar.heightAnchor.constraint(equalToConstant: 36)])
        roleButton = CompanionUI.button(state.role?.name ?? "Kiko", primary: false) { [weak self] in self?.onRole?() }; roleButton.configuration?.baseBackgroundColor = .clear; roleButton.configuration?.contentInsets = .init(top: 0, leading: 0, bottom: 0, trailing: 0); roleButton.contentHorizontalAlignment = .leading
        roleButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let switchRole = CompanionUI.icon("person.2.fill", label: "Switch companion", color: .cyan, background: .clear) { [weak self] in self?.onRole?() }; switchRole.accessibilityIdentifier = "companionRole"
        let account = CompanionUI.icon("person.crop.circle.fill", label: "Account", color: CompanionUI.pink, background: .clear) { [weak self] in self?.onAccount?() }; account.accessibilityIdentifier = "companionAccount"
        let history = CompanionUI.icon("clock.arrow.circlepath", label: "Conversation history", color: CompanionUI.secondary, background: .clear) { [weak self] in self?.onHistory?() }; history.accessibilityIdentifier = "companionHistory"
        let new = CompanionUI.icon("square.and.pencil", label: "New conversation", color: CompanionUI.secondary, background: .clear) { [weak self] in self?.perform { [weak self] in guard let self else { return }; try await self.state.newChat() } }; new.accessibilityIdentifier = "companionNewChat"; newChatButton = new
        let line = UIStackView(arrangedSubviews: [avatar, roleButton, UIView(), history, new, switchRole, account]); line.spacing = 2; line.alignment = .center
        line.translatesAutoresizingMaskIntoConstraints = false; header.addSubview(line)
        NSLayoutConstraint.activate([header.topAnchor.constraint(equalTo: view.topAnchor), header.leadingAnchor.constraint(equalTo: view.leadingAnchor), header.trailingAnchor.constraint(equalTo: view.trailingAnchor), line.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 5), line.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16), line.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10), line.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -9)])
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated); if isViewLoaded { render() } }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); if state.conversation != nil { refreshCommunityScreen() } }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); player?.stop(); playback?.cancel(); if voice.phase != .review { voice.cancel() }; renderControls() }
    func textViewDidChange(_ textView: UITextView) { renderControls() }
    private func renderControls() {
        let available = !ended && !working && !sendingAudio && state.settings?.canChat == true && state.pending == nil && state.unresolved == nil
        send?.isEnabled = available && voice.phase == .idle && !input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        mic?.isEnabled = available; mic?.configuration?.image = UIImage(systemName: voice.phase == .idle ? "mic" : "stop.circle.fill")
        mic?.configuration?.baseForegroundColor = voice.phase == .idle ? .white.withAlphaComponent(0.7) : .systemBlue
        send?.isHidden = input.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        placeholder.text = voice.phase == .recording ? "Listening…" : voice.phase == .transcribing ? "Transcribing…" : "Say something…"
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
        let body: UIView; let isUser: Bool; var isPhoto = false
        switch rows[indexPath.row] {
        case .user(let entry):
            isUser = true
            if let duration = entry.audioDuration {
                let play = CompanionUI.button("\(Int(duration.rounded()))″", symbol: "play.circle.fill", primary: false) { [weak self] in self?.play(entry) }
                play.configuration?.baseBackgroundColor = .clear; play.configuration?.baseForegroundColor = .white; play.configuration?.contentInsets = .zero
                play.accessibilityLabel = "Play voice message, \(Int(duration.rounded())) seconds"; play.accessibilityValue = entry.question; body = play
            } else { let text = CompanionUI.label(entry.question ?? "", size: 15); text.textColor = .white; body = text }
        case .reply(let entry):
            isUser = false; let text = CompanionUI.label(entry.answer ?? "", size: 15); text.textColor = UIColor(red: 0.08, green: 0.07, blue: 0.11, alpha: 1); text.isAccessibilityElement = true; text.accessibilityIdentifier = "companionReply.\(entry.id.uuidString)"
            let report = UIButton(type: .system); report.setImage(UIImage(systemName: "ellipsis"), for: .normal); report.tintColor = .gray; report.accessibilityLabel = "Report reply"; report.addAction(UIAction { [weak self] _ in self?.report(entry) }, for: .touchUpInside)
            report.heightAnchor.constraint(equalToConstant: 24).isActive = true; report.widthAnchor.constraint(equalToConstant: 44).isActive = true
            let tools = UIStackView(arrangedSubviews: [UIView(), report]); tools.alignment = .trailing
            body = CompanionUI.stack([text, tools], spacing: 0)
        case .photo(let entry):
            isUser = false; isPhoto = true
            let image = CompanionImageView(); image.contentMode = .scaleAspectFill; image.clipsToBounds = true; image.layer.cornerRadius = 15
            image.heightAnchor.constraint(equalToConstant: 210).isActive = true; image.widthAnchor.constraint(equalToConstant: 150).isActive = true
            image.display(entry.photo?.url, placeholder: entry.photo.flatMap { UIImage(named: $0.previewAsset) })
            let open = UIButton(type: .system); open.accessibilityLabel = "View photo"; open.addAction(UIAction { [weak self] _ in guard let self, let id = entry.photo?.id else { return }; self.navigationController?.pushViewController(CompanionPhotoViewController(service: self.state.service, id: id), animated: true) }, for: .touchUpInside)
            CompanionUI.inset(image, in: open, padding: .zero); body = open
        case .pending(let text): isUser = true; let label = CompanionUI.label(text + "\n\nWaiting for a confirmed reply…", size: 15); label.textColor = .white; body = label
        }
        let bubble = UIView(); bubble.backgroundColor = isPhoto ? .clear : isUser ? CompanionUI.pink : .white; bubble.layer.cornerRadius = 12; if !isUser { bubble.overrideUserInterfaceStyle = .light }; body.translatesAutoresizingMaskIntoConstraints = false; bubble.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView.addSubview(bubble); bubble.addSubview(body)
        let padding: CGFloat = isPhoto ? 0 : 12
        NSLayoutConstraint.activate([bubble.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: 10), bubble.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -10), bubble.widthAnchor.constraint(lessThanOrEqualTo: cell.contentView.widthAnchor, multiplier: 0.80), bubble.widthAnchor.constraint(greaterThanOrEqualToConstant: 72), body.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: padding), body.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -padding), body.topAnchor.constraint(equalTo: bubble.topAnchor, constant: padding), body.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -padding)])
        (isUser ? bubble.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -16) : bubble.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16)).isActive = true; return cell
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
