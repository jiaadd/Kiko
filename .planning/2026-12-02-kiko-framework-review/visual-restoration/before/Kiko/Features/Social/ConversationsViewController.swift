import UIKit

final class ConversationsViewController: SocialActivityTableScreen {
    var onConversation: ((SocialConversation) -> Void)?
    var onOpenNotifications: (() -> Void)?
    var onOpenNotificationFilter: ((String) -> Void)?
    private var items: [SocialConversation] = []
    private var cursor: PageCursor?
    private var categories: [String: SocialNotification] = [:]
    override func viewDidLoad() {
        super.viewDidLoad(); title = nil; navigationItem.leftBarButtonItem = nil
        let banner = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 76))
        let heading = PrototypeUI.heading("Chat", size: 40, outlined: true); heading.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(heading)
        let clear = UIButton(type: .system); clear.setImage(UIImage(systemName: "paintbrush.pointed"), for: .normal); clear.tintColor = PrototypeUI.text; clear.accessibilityLabel = "Mark all notifications read"; clear.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(clear); clear.addTarget(self, action: #selector(readAll), for: .touchUpInside)
        NSLayoutConstraint.activate([heading.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 18), heading.centerYAnchor.constraint(equalTo: banner.centerYAnchor), clear.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -16), clear.centerYAnchor.constraint(equalTo: banner.centerYAnchor), clear.widthAnchor.constraint(equalToConstant: 44), clear.heightAnchor.constraint(equalToConstant: 44)])
        table.tableHeaderView = banner
        table.contentInset.top = 0
        table.register(NewsRowCell.self, forCellReuseIdentifier: "news")
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "paintbrush.pointed"), style: .plain, target: self, action: #selector(readAll))
        navigationItem.rightBarButtonItem?.accessibilityLabel = "Mark all notifications read"
    }
    override func viewWillAppear(_ animated: Bool) { navigationController?.setNavigationBarHidden(true, animated: false); super.viewWillAppear(animated) }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    @objc private func readAll() { readActivitiesIfVisible() }
    private func openFilter(_ filter: String) {
        guard !ended else { return }
        if let callback = onOpenNotificationFilter { callback(filter); return }
        if let callback = onOpenNotifications { callback(); return }
        let screen = SocialNotificationsViewController(service: service, initialFilter: filter); navigationController?.pushViewController(screen, animated: true)
    }
    @objc private func openNotifications() { guard !ended else { return }; onOpenNotifications?() }
    override func refreshCommunityScreen() { guard isViewLoaded, !ended else { return }; revision += 1; loading = false; fetch(reset: true)
        let version = revision
        for (row, filter) in ["all", "system", "likes"].enumerated() { perform({ try await self.service.notifications(filter: filter, cursor: nil) }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }; self.categories[filter] = page.items.first
            if self.table.numberOfSections > 0, self.table.numberOfRows(inSection: 0) > row { self.table.reloadRows(at: [IndexPath(row: row, section: 0)], with: .none) }
            else { self.table.reloadData() }
        }) }
        readActivitiesIfVisible()
    }
    private func fetch(reset: Bool) {
        guard !loading, !ended, reset || cursor != nil else { return }; loading = true; showLoading(count: items.count + 3)
        let version = revision, cursor = reset ? nil : cursor
        perform({ try await self.service.conversations(cursor: cursor) }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }
            var seen = Set<UUID>(); self.items = ((reset ? [] : self.items) + page.items).filter { $0.canOpenHistory && seen.insert($0.id).inserted }
            self.cursor = page.nextCursor; self.updateStatus(count: self.items.count + 3)
        }, failure: { [weak self] _ in guard let self, version == self.revision else { return }; self.updateStatus(count: self.items.count, error: true) })
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 + items.count + (cursor == nil ? 0 : 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "news", for: indexPath) as! NewsRowCell
        if indexPath.row < 3 {
            let filters = ["all", "system", "likes"], labels = ["Interactions", "System notifications", "Like notifications"], icons = ["message.fill", "bell.fill", "heart.fill"]
            let item = categories[filters[indexPath.row]]
            cell.configure(name: labels[indexPath.row], preview: item?.body ?? "", date: item?.createdAt, avatarURL: nil, symbol: icons[indexPath.row], unread: item?.isRead == false ? -1 : 0)
        } else if indexPath.row - 3 < items.count {
            let item = items[indexPath.row - 3]
            let preview = item.lastMessage.map { $0.body.isEmpty && $0.imageURL != nil ? "Photo" : $0.body } ?? "Start a conversation"
            cell.configure(name: item.peer?.preferredName ?? (item.readOnly ? "Deleted account" : "Conversation"), preview: preview, date: item.lastMessage?.createdAt, avatarURL: item.peer?.avatarURL, symbol: nil, unread: item.unreadCount)
        } else { cell.configure(name: "Load more", preview: "", date: nil, avatarURL: nil, symbol: nil, unread: 0) }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) { tableView.deselectRow(at: indexPath, animated: true); if indexPath.row < 3 { openFilter(["all", "system", "likes"][indexPath.row]) } else if indexPath.row - 3 == items.count { fetch(reset: false) } else { onConversation?(items[indexPath.row - 3]) } }
    override func clearSocialState() { categories = [:]; items = []; cursor = nil; onConversation = nil; onOpenNotifications = nil; onOpenNotificationFilter = nil; super.clearSocialState() }
}

private final class NewsRowCell: UITableViewCell {
    let avatar = RemoteImageView(), name = UILabel(), preview = UILabel(), date = UILabel(), badge = UILabel()
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .clear; selectionStyle = .none
        name.font = PrototypeUI.font(16, bold: true); preview.font = PrototypeUI.font(13); preview.textColor = .gray; date.font = PrototypeUI.font(12); badge.font = PrototypeUI.font(12); badge.textColor = .white; badge.backgroundColor = .systemOrange; badge.layer.cornerRadius = 8; badge.clipsToBounds = true; badge.textAlignment = .center
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 22
        let words = UIStackView(arrangedSubviews: [name, preview]); words.axis = .vertical; words.spacing = 8
        let right = UIStackView(arrangedSubviews: [date, badge]); right.axis = .vertical; right.spacing = 8; right.alignment = .trailing
        let row = UIStackView(arrangedSubviews: [avatar, words, right]); row.spacing = 14; row.alignment = .center; row.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(row)
        NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 44), avatar.heightAnchor.constraint(equalToConstant: 44), row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14), row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14), row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18), row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18), badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 16)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(name: String, preview: String, date: String?, avatarURL: URL?, symbol: String?, unread: Int) { self.name.text = name; self.preview.text = preview; self.date.text = date.map { String($0.prefix(16)).replacingOccurrences(of: "T", with: " ") }; badge.text = unread == -1 ? "●" : unread > 0 ? String(unread) : nil; badge.isHidden = unread == 0; avatar.load(avatarURL); if let symbol { avatar.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)); avatar.contentMode = .scaleAspectFit; avatar.tintColor = symbol == "heart.fill" ? .systemPink : symbol == "bell.fill" ? .systemOrange : .systemYellow } else { avatar.contentMode = .scaleAspectFill } }
    override func prepareForReuse() { super.prepareForReuse(); avatar.load(nil); name.text = nil; preview.text = nil; date.text = nil; badge.text = nil }
}
