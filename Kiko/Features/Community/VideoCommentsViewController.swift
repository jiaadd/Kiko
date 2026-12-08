import UIKit

@MainActor
protocol CommunityCommentServing {
    var support: SupportService? { get }
    func call<T: Decodable>(_ action: String, fields: [String: Any]) async throws -> T
    func block(_ authorID: UUID) async throws
}
extension CommunityService: CommunityCommentServing {}

final class VideoCommentsViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextViewDelegate, CommunityScreenLifecycle {
    private let videoID: UUID
    private let service: any CommunityCommentServing
    private let table = UITableView(frame: .zero, style: .plain)
    private let input = UITextView()
    private let send = PrototypeUI.gradientButton("SEND")
    private let placeholder = UILabel()
    private let loadMore = PrototypeUI.gradientButton("Load more comments")
    private let pagingFooter = UIView()
    private var items: [VideoComment] = []
    private var cursor: PageCursor?
    private var loading = false
    private var hasLoaded = false
    private var generation = 0
    private var ended = false
    private var manualContinuation = false
    private var loadFailed = false
    private var acceptedCursors: [PageCursor] = []
    private var loadTask: Task<Void, Never>?
    private var sendTask: Task<Void, Never>?
    private var safetyTask: Task<Void, Never>?
    private var pendingComment: (id: UUID, body: String)?
    var onChange: (() -> Void)?
    var onOpenProfile: ((UUID) -> Void)?

    init(videoID: UUID, service: any CommunityCommentServing) { self.videoID = videoID; self.service = service; super.init(nibName: nil, bundle: nil); title = "DISCUSS" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = DiscussionBackgroundView() }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = UILabel(); heading.text = "Comment"; heading.font = PrototypeUI.font(20, bold: true); heading.textColor = PrototypeUI.text
        let done = UIButton(type: .system); done.setImage(UIImage(systemName: "xmark"), for: .normal); done.tintColor = .white; done.accessibilityLabel = "Close comments"
        done.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        let refresh = UIButton(type: .system); refresh.setImage(UIImage(systemName: "arrow.clockwise"), for: .normal); refresh.tintColor = .white; refresh.accessibilityLabel = "Refresh comments"
        refresh.addAction(UIAction { [weak self] _ in self?.reloadComments() }, for: .touchUpInside)
        [done, refresh].forEach { $0.widthAnchor.constraint(equalToConstant: 44).isActive = true; $0.heightAnchor.constraint(equalToConstant: 44).isActive = true }
        let header = UIStackView(arrangedSubviews: [heading, UIView(), refresh, done]); header.alignment = .center
        table.dataSource = self; table.delegate = self; table.backgroundColor = .clear; table.keyboardDismissMode = .interactive
        table.separatorStyle = .none; table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 76
        table.register(DiscussionCommentCell.self, forCellReuseIdentifier: "comment")
        pagingFooter.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 64)
        loadMore.translatesAutoresizingMaskIntoConstraints = false; pagingFooter.addSubview(loadMore)
        NSLayoutConstraint.activate([
            loadMore.leadingAnchor.constraint(equalTo: pagingFooter.leadingAnchor, constant: 24),
            loadMore.trailingAnchor.constraint(equalTo: pagingFooter.trailingAnchor, constant: -24),
            loadMore.centerYAnchor.constraint(equalTo: pagingFooter.centerYAnchor), loadMore.heightAnchor.constraint(equalToConstant: 44)
        ])
        loadMore.addAction(UIAction { [weak self] _ in self?.loadComments() }, for: .touchUpInside)
        input.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: PrototypeUI.font(16)); input.adjustsFontForContentSizeCategory = true; input.backgroundColor = .clear; input.textColor = .white
        input.textContainerInset = UIEdgeInsets(top: 14, left: 16, bottom: 10, right: 4)
        input.accessibilityLabel = "Write a comment, up to 500 characters"; input.delegate = self
        placeholder.text = "Tell me your opinion..."; placeholder.textColor = .lightGray; placeholder.font = PrototypeUI.font(15); placeholder.isUserInteractionEnabled = false
        send.titleLabel?.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: UIFont(name: "Georgia-Bold", size: 17) ?? .boldSystemFont(ofSize: 17), maximumPointSize: 22)
        send.titleLabel?.adjustsFontForContentSizeCategory = true
        send.contentEdgeInsets = .init(top: 6, left: 6, bottom: 6, right: 6)
        send.setContentCompressionResistancePriority(.required, for: .horizontal)
        send.addAction(UIAction { [weak self] _ in self?.sendComment() }, for: .touchUpInside)
        let composer = UIView(); composer.backgroundColor = .black; composer.layer.cornerRadius = 28
        [input, placeholder, send].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; composer.addSubview($0) }
        [header, table, composer].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12), header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20), header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            table.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: composer.topAnchor, constant: -8), composer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28), composer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            composer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -14), composer.heightAnchor.constraint(equalToConstant: 56),
            input.leadingAnchor.constraint(equalTo: composer.leadingAnchor, constant: 6), input.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -4), input.topAnchor.constraint(equalTo: composer.topAnchor, constant: 2), input.bottomAnchor.constraint(equalTo: composer.bottomAnchor, constant: -2),
            placeholder.leadingAnchor.constraint(equalTo: input.leadingAnchor, constant: 20), placeholder.centerYAnchor.constraint(equalTo: input.centerYAnchor), placeholder.trailingAnchor.constraint(lessThanOrEqualTo: send.leadingAnchor, constant: -8),
            send.trailingAnchor.constraint(equalTo: composer.trailingAnchor, constant: -8), send.centerYAnchor.constraint(equalTo: composer.centerYAnchor), send.widthAnchor.constraint(equalToConstant: 104), send.heightAnchor.constraint(greaterThanOrEqualToConstant: 44), send.topAnchor.constraint(greaterThanOrEqualTo: composer.topAnchor, constant: 6), send.bottomAnchor.constraint(lessThanOrEqualTo: composer.bottomAnchor, constant: -6), input.widthAnchor.constraint(greaterThanOrEqualToConstant: 80)
        ])
        reloadComments()
    }
    @objc private func close() { dismiss(animated: true) }
    @objc private func reloadComments() {
        guard !ended else { return }
        generation += 1; loadTask?.cancel(); items = []; cursor = nil; hasLoaded = false; loading = false
        manualContinuation = false; loadFailed = false; acceptedCursors = []
        table.reloadData(); table.backgroundView = nil; updatePagingFooter(); loadComments()
    }
    private func updatePagingFooter() {
        let title = loading ? "Loading comments…" : loadFailed ? "Retry loading comments" : "Load more comments"
        loadMore.setTitle(title, for: .normal); loadMore.accessibilityLabel = title; loadMore.isEnabled = !loading && !ended
        table.tableFooterView = !ended && (cursor != nil || loadFailed) ? pagingFooter : nil
    }
    private func loadComments() {
        guard !ended, !loading, !hasLoaded || cursor != nil else { return }
        loading = true; updatePagingFooter(); let value = generation; let requestedCursor = cursor
        var fields: [String: Any] = ["id": videoID.uuidString, "limit": 20]; if let requestedCursor { fields["cursor"] = requestedCursor.json }
        loadTask = Task { [weak self] in
            guard let self, value == self.generation, !self.ended, !Task.isCancelled else { return }
            defer { if value == self.generation, !self.ended { self.loading = false; self.updatePagingFooter() } }
            do {
                let page: CommentPage = try await self.service.call("comments", fields: fields)
                guard value == self.generation, !self.ended, !Task.isCancelled else { return }
                // Keep server cursors opaque; reject repeats/cycles before committing a page.
                if let next = page.nextCursor {
                    guard next != requestedCursor, !self.acceptedCursors.contains(next)
                    else { throw AccountError.validation("Couldn't load more comments. Please retry.") }
                    self.acceptedCursors.append(next)
                }
                var ids = Set(self.items.map(\.id)); let newItems = page.items.filter { ids.insert($0.id).inserted }
                self.items += newItems
                self.cursor = page.nextCursor; self.hasLoaded = true; self.loadFailed = false
                self.manualContinuation = newItems.isEmpty && page.nextCursor != nil
                self.table.reloadData()
                let label = UILabel(); label.text = "Be the first to share a thought."; label.textAlignment = .center; label.textColor = KikoTheme.secondary
                self.table.backgroundView = self.items.isEmpty && self.cursor == nil ? label : nil
            } catch {
                guard value == self.generation, !self.ended, !Task.isCancelled else { return }
                self.loadFailed = true; self.manualContinuation = true; self.communityError(error)
            }
        }
    }
    private func sendComment() {
        guard !ended, send.isEnabled else { return }
        do {
            let body = try CommunityValidation.comment(input.text)
            let pending = pendingComment?.body == body ? pendingComment! : (id: UUID(), body: body)
            pendingComment = pending; input.isEditable = false; send.isEnabled = false; placeholder.isHidden = true; send.setTitle("Sending…", for: .normal)
            sendTask = Task { [weak self] in
                guard let self, !self.ended, !Task.isCancelled else { return }
                defer { if !self.ended { self.input.isEditable = true; self.send.isEnabled = true; self.send.setTitle("SEND", for: .normal); self.placeholder.isHidden = !self.input.text.isEmpty } }
                do {
                    let _: CommentEnvelope = try await self.service.call("create_comment", fields: ["id": self.videoID.uuidString, "comment_id": pending.id.uuidString, "body": pending.body])
                    guard !self.ended, !Task.isCancelled else { return }
                    self.input.text = ""; self.pendingComment = nil; self.reloadComments(); self.onChange?()
                } catch { if !self.ended, !Task.isCancelled { self.communityError(error) } }
            }
        } catch { communityError(error) }
    }
    func textViewDidChange(_ textView: UITextView) { placeholder.isHidden = !textView.text.isEmpty; if pendingComment?.body != textView.text.trimmingCharacters(in: .whitespacesAndNewlines) { pendingComment = nil } }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !ended, items.indices.contains(indexPath.row) else { return }
        onOpenProfile?(items[indexPath.row].author.id)
    }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "comment", for: indexPath) as! DiscussionCommentCell
        let comment = items[indexPath.row]
        cell.configure(comment)
        cell.options.menu = comment.isOwner ? UIMenu(children: [UIAction(title: "Delete comment", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            guard let self, !self.ended else { return }
            Task {
                guard !self.ended, !Task.isCancelled else { return }
                do { let _: CommunityOK = try await self.service.call("delete_comment", fields: ["comment_id": comment.id.uuidString]); guard !self.ended, !Task.isCancelled else { return }; self.reloadComments(); self.onChange?() }
                catch { if !self.ended, !Task.isCancelled { self.communityError(error) } }
            }
        }]) : UIMenu(children: [
            UIAction(title: "Report comment", image: UIImage(systemName: "flag")) { [weak self] _ in
                guard let self, !self.ended, self.items.contains(where: { $0.id == comment.id && !$0.isOwner }) else { return }
                self.present(UINavigationController(rootViewController: VideoReportViewController(commentID: comment.id, service: self.service)), animated: true)
            },
            UIAction(title: "Block user", image: UIImage(systemName: "hand.raised"), attributes: .destructive) { [weak self] _ in self?.confirmBlock(comment) }
        ])
        return cell
    }

    private func confirmBlock(_ comment: VideoComment) {
        guard !ended, !comment.isOwner, items.contains(where: { $0.id == comment.id }) else { return }
        let alert = UIAlertController(title: "Block \(comment.author.displayName)?", message: "You won't see each other's posts or comments.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Block", style: .destructive) { [weak self] _ in
            guard let self, !self.ended, self.items.contains(where: { $0.id == comment.id }), self.safetyTask == nil else { return }
            self.safetyTask = Task { [weak self] in
                guard let self, !self.ended, !Task.isCancelled else { return }
                defer { self.safetyTask = nil }
                do {
                    try await self.service.block(comment.author.id)
                    guard !self.ended, !Task.isCancelled else { return }
                    self.items.removeAll { $0.author.id == comment.author.id }
                    self.table.reloadData(); self.reloadComments(); self.onChange?()
                } catch { if !self.ended, !Task.isCancelled { self.communityError(error) } }
            }
        })
        present(alert, animated: true)
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) { if !manualContinuation, indexPath.row >= items.count - 3 { loadComments() } }
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let comment = items[indexPath.row]; guard comment.isOwner else { return nil }
        let action = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            guard let self, !self.ended else { done(false); return }
            Task { guard !self.ended, !Task.isCancelled else { done(false); return }; do { let _: CommunityOK = try await self.service.call("delete_comment", fields: ["comment_id": comment.id.uuidString]); guard !self.ended, !Task.isCancelled else { done(false); return }; done(true); self.reloadComments(); self.onChange?() } catch { done(false); if !self.ended, !Task.isCancelled { self.communityError(error) } } }
        }
        return UISwipeActionsConfiguration(actions: [action])
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isBeingDismissed || navigationController?.isBeingDismissed == true { endCommunitySession() } }
    func refreshCommunityScreen() { if isViewLoaded, view.window != nil { reloadComments() } }
    func endCommunitySession() { ended = true; generation += 1; loadTask?.cancel(); sendTask?.cancel(); safetyTask?.cancel(); safetyTask = nil; loading = false; hasLoaded = false; manualContinuation = false; loadFailed = false; acceptedCursors = []; input.text = ""; items = []; cursor = nil; pendingComment = nil; if isViewLoaded { table.backgroundView = nil; table.reloadData(); updatePagingFooter() } }
}

final class VideoReportViewController: FormViewController, CommunityScreenLifecycle {
    private let targetID: UUID
    private let targetsComment: Bool
    private let service: any CommunityCommentServing
    private let reportID = UUID()
    private var frozenFields: [String: Any]?
    private var generation = 0
    private var ended = false
    private let reason = KikoTheme.button("Spam", primary: false)
    private let details = UITextView()
    private let submit = KikoTheme.button("Send report")
    private var selectedReason = "spam"
    private var operation: Task<Void, Never>?
    init(videoID: UUID, service: any CommunityCommentServing) { self.targetID = videoID; self.targetsComment = false; self.service = service; super.init(nibName: nil, bundle: nil); title = "Report post" }
    init(commentID: UUID, service: any CommunityCommentServing) { self.targetID = commentID; self.targetsComment = true; self.service = service; super.init(nibName: nil, bundle: nil); title = "Report comment" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Cancel", style: .plain, target: self, action: #selector(close))
        content.addArrangedSubview(KikoTheme.title("Tell us what happened"))
        content.addArrangedSubview(KikoTheme.body("Choose a reason. You can add more details below."))
        reason.showsMenuAsPrimaryAction = true
        reason.menu = UIMenu(children: [("spam", "Spam"), ("nudity", "Nudity"), ("violence", "Violence"), ("harassment", "Harassment"), ("misinformation", "Misinformation"), ("other", "Other")].map { code, title in
            UIAction(title: title) { [weak self] _ in self?.selectedReason = code; self?.reason.configuration?.title = title }
        })
        content.addArrangedSubview(reason)
        details.font = .preferredFont(forTextStyle: .body); details.layer.cornerRadius = 16; details.accessibilityLabel = "More details, optional, up to 1000 characters"
        details.heightAnchor.constraint(equalToConstant: 150).isActive = true
        content.addArrangedSubview(details); content.addArrangedSubview(submit)
        submit.addAction(UIAction { [weak self] _ in self?.sendReport() }, for: .touchUpInside)
    }
    @objc private func close() { guard !isBusy else { return }; dismiss(animated: true) }
    private func sendReport() {
        guard !ended, !isBusy else { return }
        guard details.text.unicodeScalars.count <= 1000 else { showError(AccountError.validation("Keep report details to 1000 characters.")); return }
        if frozenFields == nil { frozenFields = [targetsComment ? "comment_id" : "id": targetID.uuidString, "report_id": reportID.uuidString, "reason": selectedReason, "details": details.text ?? ""] }
        guard let fields = frozenFields else { return }
        reason.isEnabled = false; details.isEditable = false
        let epoch = generation
        view.endEditing(true); setBusy(true, button: submit); navigationItem.leftBarButtonItem?.isEnabled = false
        operation = Task { [weak self] in
            guard let self else { return }

            do {
                let _: CommunityOK = try await self.service.call(self.targetsComment ? "report_comment" : "report", fields: fields)
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                self.setBusy(false, button: self.submit); self.navigationItem.leftBarButtonItem?.isEnabled = true
                let alert = UIAlertController(title: "Report received", message: "Thank you for helping keep Kiko welcoming.", preferredStyle: .alert)
                if let support = self.service.support, support.active {
                    alert.addAction(UIAlertAction(title: "My Reports", style: .default) { [weak self] _ in
                        guard let self, !self.ended, support.active else { return }
                        // Resolve the presenting navigation before dismissing the report modal.
                        let presenter = self.navigationController?.presentingViewController ?? self.presentingViewController
                        let navigation = (presenter as? UINavigationController) ?? presenter?.navigationController ?? ((presenter as? UITabBarController)?.selectedViewController as? UINavigationController)
                        let modal: UIViewController = self.navigationController ?? self
                        modal.dismiss(animated: true) { guard support.active else { return }; navigation?.pushViewController(MyReportsViewController(service: support), animated: true) }
                    })
                }
                alert.addAction(UIAlertAction(title: "Done", style: .default) { [weak self] _ in guard let self else { return }; (self.navigationController ?? self).dismiss(animated: true) })
                self.present(alert, animated: true)
            } catch {
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                self.setBusy(false, button: self.submit); self.navigationItem.leftBarButtonItem?.isEnabled = true; self.showError(error)
            }
        }
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isBeingDismissed || navigationController?.isBeingDismissed == true { endCommunitySession() } }
    func refreshCommunityScreen() {}
    func endCommunitySession() { ended = true; generation += 1; operation?.cancel(); operation = nil; frozenFields = nil; details.text = ""; setBusy(false, button: submit); viewIfLoaded?.isUserInteractionEnabled = false }
}

private final class DiscussionBackgroundView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        (layer as! CAGradientLayer).colors = [ClimbUI.background.cgColor, ClimbUI.background.cgColor]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class DiscussionCommentCell: UITableViewCell {
    private let avatar = RemoteImageView()
    private let name = UILabel(), body = UILabel()
    let options = UIButton(type: .system)
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 30; avatar.backgroundColor = .white.withAlphaComponent(0.5)
        name.font = PrototypeUI.font(17, bold: true); name.textColor = PrototypeUI.text
        body.font = PrototypeUI.font(14); body.textColor = PrototypeUI.text; body.numberOfLines = 0
        options.setImage(UIImage(systemName: "ellipsis"), for: .normal); options.transform = CGAffineTransform(rotationAngle: .pi / 2); options.tintColor = PrototypeUI.text
        options.showsMenuAsPrimaryAction = true; options.accessibilityLabel = "Comment options"
        let text = UIStackView(arrangedSubviews: [name, body]); text.axis = .vertical; text.spacing = 7
        [avatar, text, options].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview($0) }
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24), avatar.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6), avatar.widthAnchor.constraint(equalToConstant: 60), avatar.heightAnchor.constraint(equalToConstant: 60), avatar.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -6),
            text.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12), text.trailingAnchor.constraint(equalTo: options.leadingAnchor, constant: -6), text.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12), text.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            options.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12), options.topAnchor.constraint(equalTo: contentView.topAnchor), options.widthAnchor.constraint(equalToConstant: 44), options.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(_ value: VideoComment) {
        name.text = value.author.displayName; body.text = value.body
        let url = value.author.avatarURL.flatMap(URL.init(string:)); avatar.load(url)
        if url == nil { avatar.image = UIImage(systemName: "person.crop.circle.fill"); avatar.tintColor = .gray }
        options.isHidden = false
    }
    override func prepareForReuse() { super.prepareForReuse(); avatar.load(nil); options.menu = nil }
}
