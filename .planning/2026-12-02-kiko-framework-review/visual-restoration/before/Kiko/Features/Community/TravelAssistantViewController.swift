import UIKit

final class TravelAssistantViewController: UIViewController, CommunityScreenLifecycle, UITextViewDelegate, UIScrollViewDelegate {
    var onNeedsDiamonds: (() -> Void)?
    var onTripPlanner: (() -> Void)?
    private let state: AIConversationState
    private let input = UITextView()
    private let scroll = UIScrollView()
    private let recovery = UIStackView()
    private let controls = UIStackView()
    private var collapsedLatest: NSLayoutConstraint!
    private var latest: UIButton!
    private var scrollSnapshot: AIChatScrollSnapshot?
    private struct ReadingAnchor { let key: String; let offset: CGFloat }
    private var anchors: [(key: String, view: UIView)] = []
    private var readingAnchor: ReadingAnchor?
    private var followingLatest = false
    private var hasNewContent = false
    private var rendering = false
    private var adjustingScroll = false
    private var layingOutViewport = false
    private var viewportSize = CGSize.zero
    private var laidOutContentSize = CGSize.zero
    private var laidOutInsets = UIEdgeInsets.zero
    private var pendingScroll: AIChatScrollSnapshot.Action?
    private let content = UIStackView()
    private let messages = UIStackView()
    private let balance = AIChatUI.label(style: .footnote)
    private let status = AIChatUI.label(style: .callout)
    private let examples = UIStackView()
    private var inputHeight: NSLayoutConstraint!
    private var send: UIButton!
    private var older: UIButton!
    private var check: UIButton!
    private var retry: UIButton!
    private var reload: UIButton!
    private var recharge: UIButton!
    private var newChat: UIButton!
    private var sharing: UIButton!
    private var observers: [NSObjectProtocol] = []
    private var active = false
    convenience init(service: AIService) { self.init(state: AIConversationState(service: service)) }
    init(state: AIConversationState) { self.state = state; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = TravelBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad()
        scroll.keyboardDismissMode = .interactive; scroll.delegate = self
        content.axis = .vertical; content.spacing = 4
        let heading = PrototypeUI.heading("Kiko", size: 44, outlined: true)
        let introduction = AIChatUI.label("Hi, I'm your AI\nTravel Planner", style: .title3)
        let copy = UIStackView(arrangedSubviews: [heading, introduction]); copy.axis = .vertical; copy.spacing = 4
        let artwork = UIImageView(image: UIImage(named: "AIPrototype")); artwork.contentMode = .scaleToFill
        artwork.layer.contentsRect = CGRect(x: 0.71, y: 0.075, width: 0.27, height: 0.145); artwork.isAccessibilityElement = false
        artwork.widthAnchor.constraint(equalToConstant: 88).isActive = true; artwork.heightAnchor.constraint(equalToConstant: 112).isActive = true
        let header = UIStackView(arrangedSubviews: [copy, artwork]); header.spacing = 8; header.alignment = .center
        header.isLayoutMarginsRelativeArrangement = true; header.directionalLayoutMargins = .init(top: 0, leading: 16, bottom: 0, trailing: 16)
        content.addArrangedSubview(header)
        let planner = AIChatUI.button("Trip Planner") { [weak self] in self?.onTripPlanner?() }
        planner.backgroundColor = UIColor(red: 1, green: 0.94, blue: 0.83, alpha: 1); planner.layer.cornerRadius = 14
        planner.accessibilityHint = "Create a saved day-by-day trip for 20 Diamonds. Viewing and editing are free."
        content.addArrangedSubview(planner)
        anchors = [("header", header)]
        let history = AIChatUI.button("History") { [weak self] in self?.showHistory() }
        newChat = AIChatUI.button("New chat") { [weak self] in self?.state.newChat() }
        sharing = AIChatUI.button("Data sharing") { [weak self] in self?.showSharing() }
        // Vertical at accessibility sizes so all three controls remain legible.
        [history, newChat!, sharing!].forEach { controls.addArrangedSubview($0) }; controls.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal; controls.distribution = .fillEqually; controls.spacing = 0
        controls.backgroundColor = .white; controls.layer.cornerRadius = 18
        controls.isLayoutMarginsRelativeArrangement = true
        controls.directionalLayoutMargins = .init(top: 4, leading: 4, bottom: 4, trailing: 4)
        let card = UIView(); card.backgroundColor = .white; card.layer.cornerRadius = 22; card.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        let body = UIStackView(); body.axis = .vertical; body.spacing = 10
        [balance, AIChatUI.label("Travel ideas from AI may be inaccurate. Check official details before booking.", style: .footnote)].forEach { body.addArrangedSubview($0) }
        examples.axis = .vertical; examples.spacing = 10
        examples.addArrangedSubview(AIChatUI.label("You can ask about your trip. Here are some examples:"))
        for question in ["How to find hidden travel spots?", "How to pack light for a trip?", "How to take great travel photos?"] {
            let button = AIChatUI.button(question) { [weak self] in
                guard let self, !self.state.ended else { return }; self.input.text = question; self.state.draft = question
                self.resizeInput(); self.input.becomeFirstResponder()
            }
            button.backgroundColor = UIColor(red: 1, green: 0.94, blue: 0.83, alpha: 1); button.layer.cornerRadius = 11
            button.contentHorizontalAlignment = .leading; examples.addArrangedSubview(button)
        }
        body.addArrangedSubview(examples)
        older = AIChatUI.button("Load older replies (free)") { [weak self] in self?.state.loadOlder() }
        body.addArrangedSubview(older)
        messages.axis = .vertical; messages.spacing = 14; body.addArrangedSubview(messages)
        recovery.axis = .vertical; recovery.spacing = 4
        recovery.addArrangedSubview(status)
        check = AIChatUI.button("Check status (free)") { [weak self] in self?.state.checkStatus() }
        retry = AIChatUI.button("Retry original request (same ID)") { [weak self] in self?.state.retryUnknown() }
        reload = AIChatUI.button("Refresh chat (free)") { [weak self] in self?.state.refresh() }
        recharge = AIChatUI.button("Recharge") { [weak self] in self?.onNeedsDiamonds?() }
        [check!, retry!, reload!, recharge!].forEach { recovery.addArrangedSubview($0) }
        body.addArrangedSubview(recovery)
        card.addSubview(body); body.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([body.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16), body.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16), body.topAnchor.constraint(equalTo: card.topAnchor, constant: 18), body.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -18)])
        content.addArrangedSubview(card)
        let tray = UIView(); tray.backgroundColor = .black; tray.layer.cornerRadius = 18
        input.delegate = self; input.font = .preferredFont(forTextStyle: .body); input.adjustsFontForContentSizeCategory = true
        input.backgroundColor = .white; input.textColor = .black; input.layer.cornerRadius = 16
        input.textContainerInset = .init(top: 10, left: 10, bottom: 10, right: 10)
        input.accessibilityLabel = "Ask about your trip"; input.accessibilityHint = "1 to 2,000 characters. Use Send for a paid saved reply."
        send = AIChatUI.button("Send") { [weak self] in self?.submit() }; send.tintColor = .white
        send.configurationUpdateHandler = { button in
            var config = button.configuration
            config?.baseForegroundColor = .white
            config?.background.backgroundColor = button.isEnabled ? UIColor(white: 0.18, alpha: 1) : UIColor(white: 0.30, alpha: 1)
            config?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var result = attributes; result.foregroundColor = .white; return result
            }
            button.configuration = config
        }
        latest = AIChatUI.button("Latest") { [weak self] in self?.showLatest() }
        collapsedLatest = latest.heightAnchor.constraint(equalToConstant: 0)
        latest.backgroundColor = .white
        latest.accessibilityHint = "Show the latest reply and status controls. Free; does not send a question."
        [controls, scroll, latest!, tray].forEach { view.addSubview($0); $0.translatesAutoresizingMaskIntoConstraints = false }
        scroll.addSubview(content); content.translatesAutoresizingMaskIntoConstraints = false
        [input, send!].forEach { tray.addSubview($0); $0.translatesAutoresizingMaskIntoConstraints = false }
        inputHeight = input.heightAnchor.constraint(equalToConstant: 48)
        NSLayoutConstraint.activate([
            controls.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4), controls.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16), controls.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 8), scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: latest.topAnchor),
            content.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor), content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor), content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            latest.topAnchor.constraint(greaterThanOrEqualTo: controls.bottomAnchor, constant: 8), latest.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), latest.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), latest.bottomAnchor.constraint(equalTo: tray.topAnchor),
            tray.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), tray.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), tray.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            input.leadingAnchor.constraint(equalTo: tray.leadingAnchor, constant: 12), input.topAnchor.constraint(equalTo: tray.topAnchor, constant: 10), input.bottomAnchor.constraint(equalTo: tray.bottomAnchor, constant: -10), input.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -8), inputHeight,
            send.trailingAnchor.constraint(equalTo: tray.trailingAnchor, constant: -8), send.centerYAnchor.constraint(equalTo: input.centerYAnchor), send.widthAnchor.constraint(greaterThanOrEqualToConstant: 58)
        ])
        state.onChange = { [weak self] in self?.render() }
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.state.pause() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self, self.active else { return }; self.state.refresh() }
        })
        render()
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); active = true; navigationController?.setNavigationBarHidden(true, animated: animated)
        state.refresh()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated); active = false; state.pause(); input.resignFirstResponder()
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
    override func viewWillLayoutSubviews() {
        layingOutViewport = true
        super.viewWillLayoutSubviews()
    }
    override func viewDidLayoutSubviews() {
        layingOutViewport = true
        defer { layingOutViewport = false }
        super.viewDidLayoutSubviews(); resizeInput(); scroll.layoutIfNeeded()
        guard scroll.bounds.height > 0, !adjustingScroll else { return }
        let viewportChanged = viewportSize != scroll.bounds.size || laidOutInsets != scroll.adjustedContentInset
        if let action = pendingScroll {
            pendingScroll = nil
            if action == .revealLatest { moveToLatest() }
            else { restoreReadingAnchor() }
        } else if viewportChanged {
            // Keyboard/composer/rotation: retain reading ownership across viewport changes.
            if followingLatest { moveToLatest() } else { restoreReadingAnchor() }
        } else if laidOutContentSize != scroll.contentSize {
            // A text/balance/layout-only change preserves position, even while following.
            restoreReadingAnchor()
        }
        viewportSize = scroll.bounds.size
        laidOutContentSize = scroll.contentSize; laidOutInsets = scroll.adjustedContentInset
        rememberViewport()
        // Scroll callbacks intentionally ignore unsettled geometry. Reconcile the
        // affordance after that geometry and the reading anchor have settled too.
        updateLatestTitle()
    }
    private var bottomOffset: CGFloat {
        max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
    }
    private func rememberViewport() {
        let top = scroll.contentOffset.y + scroll.adjustedContentInset.top
        let bottom = scroll.contentOffset.y + scroll.bounds.height - scroll.adjustedContentInset.bottom
        // Prefer a visible turn over the older-page button above it: inserted history
        // must keep the turn being read at the same relative viewport position.
        let turns = anchors.filter { UUID(uuidString: $0.key) != nil }
        let controls = anchors.filter { UUID(uuidString: $0.key) == nil }
        readingAnchor = (turns + controls).first(where: { entry in
            guard !entry.view.isHidden else { return false }
            let frame = entry.view.convert(entry.view.bounds, to: scroll)
            return frame.maxY > top && frame.minY < bottom
        }).map { ReadingAnchor(key: $0.key, offset: $0.view.convert($0.view.bounds, to: scroll).minY - top) }
    }
    private func restoreReadingAnchor() {
        guard let anchor = readingAnchor, let target = anchors.first(where: { $0.key == anchor.key }), !target.view.isHidden else { return }
        let y = target.view.convert(target.view.bounds, to: scroll).minY - anchor.offset - scroll.adjustedContentInset.top
        setScrollOffset(y)
    }
    private func setScrollOffset(_ y: CGFloat) {
        adjustingScroll = true
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: max(-scroll.adjustedContentInset.top, min(bottomOffset, y))), animated: false)
        adjustingScroll = false
    }
    private func moveToLatest() { setScrollOffset(bottomOffset); followingLatest = true; hasNewContent = false; updateLatestTitle() }
    private func showLatest() {
        view.layoutIfNeeded(); moveToLatest(); rememberViewport()
        let focus: UIView = check.isHidden ? status : check
        UIAccessibility.post(notification: .layoutChanged, argument: focus)
    }
    private func updateLatestTitle() {
        let visible = scrollSnapshot?.shouldShowLatest(awayFromLatest: !followingLatest, hasNewContent: hasNewContent) == true
        let title = hasNewContent && visible ? "New reply or update · Latest" : "Latest"
        // This also runs after layout: only change presentation when it differs,
        // otherwise setting the configuration would request another layout pass.
        if latest?.configuration?.title != title { latest?.configuration?.title = title }
        if latest?.isHidden != !visible { latest?.isHidden = !visible }
        if collapsedLatest?.isActive != !visible { collapsedLatest?.isActive = !visible }
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Cached sizes are layout-change detectors, not evidence of who moved
        // the viewport. UIKit can finish content sizing after our last cache
        // capture; rejecting that mismatch discards real reader scrolls too.
        // Fence the actual mutations instead, including UIKit layout offsets.
        guard scrollView === scroll, !rendering, !adjustingScroll, !layingOutViewport else { return }
        followingLatest = bottomOffset - scroll.contentOffset.y <= 44
        if followingLatest { hasNewContent = false }; updateLatestTitle()
        rememberViewport()
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        controls.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
    }
    func textViewDidChange(_ textView: UITextView) { state.draft = input.text; resizeInput() }
    private func resizeInput() {
        guard inputHeight != nil, input.bounds.width > 0 else { return }
        let height = input.sizeThatFits(CGSize(width: input.bounds.width, height: .greatestFiniteMagnitude)).height
        let capped = max(48, min(120, height)); if inputHeight.constant != capped { inputHeight.constant = capped }
    }
    private func render() {
        guard isViewLoaded else { return }
        view.layoutIfNeeded()
        rememberViewport()
        rendering = true
        defer { rendering = false }
        let nextScroll = AIChatScrollSnapshot(conversationID: state.conversation?.id,
            turns: state.requests.map { .init(id: $0.id, status: $0.status) },
            pending: Set(state.pendingRequests.map { $0.id }), recovery: state.busy ? scrollSnapshot?.recovery : state.message)
        let action = nextScroll.action(after: scrollSnapshot, atLatest: followingLatest)
        scrollSnapshot = nextScroll
        if action == .offerLatest && (!nextScroll.turns.isEmpty || !nextScroll.pending.isEmpty) { hasNewContent = true }
        if state.ended { hasNewContent = false; readingAnchor = nil; scrollSnapshot = nil }
        updateLatestTitle()
        anchors = anchors.filter { $0.key == "header" }
        anchors.append(("balance", balance)); anchors.append(("examples", examples)); anchors.append(("older", older))
        let boot = state.snapshot
        balance.text = boot.map { "\($0.wallet.available) available · \($0.wallet.reserved) reserved Diamonds\n\($0.price) Diamonds per saved valid reply. History and status are free." } ?? "Loading balance and reply cost…"
        status.text = state.busy ? "Updating your chat…" : state.message
        status.isHidden = status.text == nil
        messages.arrangedSubviews.forEach { messages.removeArrangedSubview($0); $0.removeFromSuperview() }
        for request in state.requests {
            let turn = UIStackView(); turn.axis = .vertical; turn.spacing = 14
            messages.addArrangedSubview(turn); anchors.append((request.id.uuidString, turn))
            turn.addArrangedSubview(AIChatUI.bubble(request.question, user: true))
            switch request.status {
            case .completed:
                if let answer = request.answer { turn.addArrangedSubview(AIChatUI.bubble(answer, user: false)) }
            case .pending: turn.addArrangedSubview(AIChatUI.label("Reply in progress. Check status for free.", style: .footnote))
            case .failed:
                turn.addArrangedSubview(AIChatUI.label(AIServiceError(code: request.errorCode ?? "generation_failed").localizedDescription, style: .footnote))
                let retryFailed = AIChatUI.button("Use this question again · 5 Diamonds per saved reply") { [weak self] in
                    guard let self, !self.state.ended else { return }
                    self.state.draft = request.question; self.input.text = request.question; self.resizeInput(); self.input.becomeFirstResponder()
                }
                retryFailed.isEnabled = state.unresolved == nil && !state.busy; turn.addArrangedSubview(retryFailed)
            }
        }
        for pending in state.pendingRequests where !state.requests.contains(where: { $0.id == pending.id }) {
            let turn = UIStackView(); turn.axis = .vertical; turn.spacing = 14
            messages.addArrangedSubview(turn); anchors.append((pending.id.uuidString, turn))
            let context = pending.conversationID == state.conversation?.id ? "This chat" : "Another chat"
            turn.addArrangedSubview(AIChatUI.label(context + ": result unconfirmed. Check status for free before sending again.", style: .footnote))
            turn.addArrangedSubview(AIChatUI.bubble(pending.question, user: true))
        }
        examples.isHidden = !state.requests.isEmpty || state.unresolved != nil
        older.isHidden = state.nextCursor == nil; older.isEnabled = !state.busy
        check.isHidden = state.unresolved == nil; check.isEnabled = !state.busy
        retry.isHidden = !state.canRetryUnknown; retry.isEnabled = !state.busy
        recharge.isHidden = !state.needsDiamonds
        reload.isEnabled = !state.busy; newChat.isEnabled = !state.busy && state.unresolved == nil
        sharing.isEnabled = boot != nil && !state.ended
        send.isEnabled = !state.ended && !state.busy && state.unresolved == nil && boot?.supportsSharingConsent == true && boot?.providerReady == true && !state.hasUnresolvedCreation
        input.isEditable = !state.ended && !state.busy && state.unresolved == nil
        if input.text != state.draft { input.text = state.draft }; resizeInput()
        anchors.append(("recovery", recovery))
        pendingScroll = action
        view.setNeedsLayout(); view.layoutIfNeeded()
    }
    private func submit() {
        guard !state.ended else { return }
        state.draft = input.text
        guard state.snapshot?.supportsSharingConsent == true else { showConsent(); return }
        guard state.snapshot?.consentAccepted == true else { showConsent(); return }
        state.send(input.text)
    }
    private func showConsent() {
        guard !state.ended, let snapshot = state.snapshot else { return }
        guard snapshot.supportsSharingConsent else {
            let alert = UIAlertController(title: "AI sharing unavailable", message: AIServiceError(code: "provider_changed").localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel)); present(alert, animated: true); return
        }
        let alert = UIAlertController(title: "Share with SiliconFlow?", message: "You must be 18 or older to use this AI feature.\n\nYour question and up to six recent completed question/reply pairs are sent through Kiko's server to SiliconFlow for processing in China to answer your travel question. Kiko does not add your profile, email, social data, media or device location; details you type are included.\n\nA saved valid completed reply costs 5 Diamonds. Trip Planner separately sends your city, duration, USD budget, travel style and optional preferences to SiliconFlow in China; chat history is not included. Each complete saved trip costs 20 Diamonds. Viewing and manual editing are free. AI replies and plans may be inaccurate.\n\nChoose I'm 18+ and agree to confirm your age and allow sharing, then tap Send when ready. You can stop future sharing in Data sharing. Saved chats stay readable. Already shared information cannot be recalled.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Not now", style: .cancel))
        alert.addAction(UIAlertAction(title: "I'm 18+ and agree", style: .default) { [weak self] _ in guard let self, self.active, !self.state.ended else { return }; self.state.setConsent(accepted: true) })
        present(alert, animated: true)
    }
    private func showSharing() {
        guard !state.ended else { return }
        if state.snapshot?.consentAccepted != true { showConsent(); return }
        let details = state.snapshot?.supportsSharingConsent == true
            ? "Your question and up to six recent completed question/reply pairs are shared through Kiko's server with SiliconFlow for processing in China to provide replies. Trip Planner sends only your city, duration, USD budget, travel style and optional preferences to the same provider in China. It does not include chat history."
            : "The service's sharing details have changed. New AI requests are disabled until the app and service use matching sharing terms."
        let alert = UIAlertController(title: "Data sharing", message: details + "\n\nStop sharing to prevent future sends and release any unfinished reply. Saved chats stay readable. This cannot recall information already sent to an AI provider.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Keep sharing", style: .cancel))
        alert.addAction(UIAlertAction(title: "Stop sharing", style: .destructive) { [weak self] _ in guard let self, self.active, !self.state.ended else { return }; self.state.setConsent(accepted: false) })
        present(alert, animated: true)
    }
    private func showHistory() {
        guard !state.ended else { return }
        input.resignFirstResponder()
        let history = AIHistoryViewController(service: state.service)
        history.onSelect = { [weak self] value in self?.state.open(value) }
        navigationController?.pushViewController(history, animated: true)
    }
    func refreshCommunityScreen() { guard active else { return }; state.refresh() }
    func endCommunitySession() { active = false; state.end(); input.text = nil; observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = [] }
}
