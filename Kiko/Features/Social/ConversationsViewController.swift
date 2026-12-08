import UIKit

final class ConversationsViewController: SocialActivityTableScreen {
    var onConversation: ((SocialConversation) -> Void)?
    var onOpenNotifications: (() -> Void)?
    var onOpenNotificationFilter: ((String) -> Void)?
    var onNotification: ((SocialNotification) -> Void)?
    var onFriends: (() -> Void)?
    struct Loads {
        var conversations: (PageCursor?) async throws -> SocialPage<SocialConversation>
        var notifications: (PageCursor?) async throws -> SocialPage<SocialNotification>
    }
    private let loads: Loads
    init(service: SocialService, loads: Loads? = nil, activityReader: ActivityReader? = nil) {
        self.loads = loads ?? Loads(conversations: { try await service.conversations(cursor: $0) }, notifications: { try await service.notifications(filter: "all", cursor: $0) })
        super.init(service: service, activityReader: activityReader)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private enum Row: Equatable {
        var key: String { switch self { case .chat(let c): return "chat:" + c.id.uuidString; case .notice(let n): return "notice:" + n.id.uuidString } }
        case chat(SocialConversation), notice(SocialNotification)
        var stamp: String { switch self { case .chat(let c): return c.lastMessage?.createdAt ?? ""; case .notice(let n): return n.createdAt } }
    }
    private var items: [SocialConversation] = []
    private var activities: [SocialNotification] = []
    private var chatCursor: PageCursor?, noticeCursor: PageCursor?
    private let tabs = ClimbMessageFilter()
    private var refreshQueued = false
    private var renderedRows: [Row] = []
    private var renderedMore = false
    private var rows: [Row] {
        let chats = items.map(Row.chat), notices = activities.map(Row.notice)
        if tabs.selectedSegmentIndex == 1 { return chats }; if tabs.selectedSegmentIndex == 2 { return notices }
        let peers = Set(items.compactMap { $0.peer?.id })
        let standalone = MessageInboxActivity.standalone(activities, chatPeers: peers).map(Row.notice)
        return (chats + standalone).sorted { $0.stamp > $1.stamp }
    }
    override func loadView() { view = ClimbMessageBackground() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = nil; navigationItem.leftBarButtonItem = nil
        let banner = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 120))
        let heading = ClimbUI.heading("Message", size: 28); heading.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(heading)
        let friends = ClimbUI.icon("person.2", label: "Friends") { [weak self] in self?.onFriends?() }; friends.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(friends)
        tabs.selectedSegmentIndex = 0
        tabs.addAction(UIAction { [weak self] _ in guard let self else { return }; self.renderRows()
            if self.loading {
                self.status.text = self.rows.isEmpty ? "Loading…" : nil
                self.table.backgroundView = self.rows.isEmpty ? self.status : nil
            } else { self.updateStatus(count: self.rows.count, reload: false) }
            self.readActivitiesIfVisible() }, for: .valueChanged)
        tabs.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(tabs)
        NSLayoutConstraint.activate([heading.topAnchor.constraint(equalTo: banner.topAnchor, constant: 14), heading.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 16), friends.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -14), friends.centerYAnchor.constraint(equalTo: heading.centerYAnchor), tabs.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 18), tabs.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 16), tabs.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -16), tabs.heightAnchor.constraint(equalToConstant: 36)])
        table.tableHeaderView = banner; table.contentInset.top = 0; table.register(NewsRowCell.self, forCellReuseIdentifier: "news")
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: false) }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    // Appearance and message events revalidate the visible, in-memory list without
    // restarting its presentation. Session end and access changes still redact it.
    override func refreshCommunityScreen() {
        guard isViewLoaded, !ended else { return }
        guard !loading else { refreshQueued = true; return }
        refreshQueued = false; fetch(reset: true); readActivitiesIfVisible()
    }
    func refreshAfterAccessChange() {
        guard isViewLoaded, !ended else { return }
        redactRows(); refreshCommunityScreen()
    }
    override func handleSocialFailure(_ error: Error) -> Bool {
        guard SocialAuthorization.isDenied(error) else { return false }
        redactRows(); updateStatus(count: 0, error: true, reload: false); return true
    }
    private func redactRows() {
        revision += 1; loading = false; refreshQueued = false
        table.visibleCells.compactMap { $0 as? NewsRowCell }.forEach { $0.clear() }
        items = []; activities = []; chatCursor = nil; noticeCursor = nil; renderRows()
    }
    private func fetch(reset: Bool) {
        guard !loading, !ended, reset || chatCursor != nil || noticeCursor != nil else { return }
        loading = true
        if rows.isEmpty { showLoading(count: 0) }
        let version = revision, chats = chatCursor, notices = noticeCursor
        let chatTarget = reset ? max(1, items.count) : 1, noticeTarget = reset ? max(1, activities.count) : 1
        let loads = self.loads
        perform({ () -> (SocialPage<SocialConversation>, SocialPage<SocialNotification>) in
            // Fetch the independent streams together; on return, revalidate every
            // previously loaded page rather than dropping older conversations.
            async let chatPage = Self.loadPage(enabled: reset || chats != nil, cursor: reset ? nil : chats, target: chatTarget, load: loads.conversations)
            async let noticePage = Self.loadPage(enabled: reset || notices != nil, cursor: reset ? nil : notices, target: noticeTarget, load: loads.notifications)
            return try await (chatPage, noticePage)
        }, apply: { [weak self] pair in
            guard let self, version == self.revision else { return }; var seenChats = Set<UUID>(), seenNotices = Set<UUID>()
            self.items = ((reset ? [] : self.items) + pair.0.items).filter { $0.canOpenHistory && seenChats.insert($0.id).inserted }
            self.activities = ((reset ? [] : self.activities) + pair.1.items).filter { seenNotices.insert($0.id).inserted }
            self.chatCursor = pair.0.nextCursor; self.noticeCursor = pair.1.nextCursor
            self.renderRows(); self.updateStatus(count: self.rows.count, reload: false)
            if self.rows.isEmpty { self.status.text = "Nothing here"; self.table.backgroundView = ClimbMessageEmptyState() }
            self.runQueuedRefresh()
        }, failure: { [weak self] _ in
            guard let self, version == self.revision else { return }
            self.updateStatus(count: self.rows.count, error: true, reload: false); self.runQueuedRefresh()
        })
    }
    private static func loadPage<Item>(enabled: Bool, cursor: PageCursor?, target: Int,
                                      load: (PageCursor?) async throws -> SocialPage<Item>) async throws -> SocialPage<Item> {
        guard enabled else { return SocialPage(items: [], nextCursor: nil) }
        var page = try await load(cursor), items = page.items, visited: [PageCursor] = []
        while items.count < target, let next = page.nextCursor, !visited.contains(next) {
            try Task.checkCancellation(); visited.append(next)
            page = try await load(next); items += page.items
        }
        return SocialPage(items: items, nextCursor: page.nextCursor)
    }
    private func runQueuedRefresh() {
        if refreshQueued { refreshCommunityScreen() }
    }
    private func configure(_ cell: NewsRowCell, with row: Row) {
        switch row {
        case .chat(let item): cell.configure(name: item.peer?.preferredName ?? (item.readOnly ? "Deleted account" : "Conversation"), preview: item.lastMessage.map { $0.body.isEmpty && $0.imageURL != nil ? "Photo" : $0.body } ?? "Start a conversation", date: item.lastMessage?.createdAt, avatarURL: item.peer?.avatarURL, symbol: nil, unread: item.unreadCount)
        case .notice(let item): cell.configure(name: item.actor?.preferredName ?? "Kiko", preview: item.body, date: item.createdAt, avatarURL: item.actor?.avatarURL, symbol: item.actor == nil ? "bell.fill" : nil, unread: item.isRead ? 0 : -1)
        }
    }
    private func renderRows() {
        let next = rows, more = chatCursor != nil || noticeCursor != nil
        let previous = renderedRows; renderedRows = next
        defer { renderedMore = more }
        if previous.map(\.key) == next.map(\.key), renderedMore == more {
            for (index, row) in next.enumerated() where previous[index] != row {
                if let cell = table.cellForRow(at: IndexPath(row: index, section: 0)) as? NewsRowCell { configure(cell, with: row) }
            }
            return
        }
        let path = table.indexPathsForVisibleRows?.first
        let anchor = path.flatMap { $0.row < previous.count ? previous[$0.row].key : nil }
        let delta = path.map { table.rectForRow(at: $0).minY - table.contentOffset.y } ?? 0
        UIView.performWithoutAnimation {
            table.reloadData(); table.layoutIfNeeded()
            if let anchor, let index = next.firstIndex(where: { $0.key == anchor }) {
                let y = table.rectForRow(at: IndexPath(row: index, section: 0)).minY - delta
                let lower = -table.adjustedContentInset.top
                let upper = max(lower, table.contentSize.height - table.bounds.height + table.adjustedContentInset.bottom)
                table.contentOffset.y = min(upper, max(lower, y))
            }
        }
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count + ((chatCursor != nil || noticeCursor != nil) ? 1 : 0) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "news", for: indexPath) as! NewsRowCell; let visible = rows
        guard indexPath.row < visible.count else { cell.configure(name: "Load more", preview: "", date: nil, avatarURL: nil, symbol: nil, unread: 0); return cell }
        configure(cell, with: visible[indexPath.row]); return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true); let visible = rows; guard indexPath.row < visible.count else { fetch(reset: false); return }
        switch visible[indexPath.row] { case .chat(let c): onConversation?(c); case .notice(let n): if let onNotification { onNotification(n) } else { onOpenNotifications?() } }
    }
    override func clearSocialState() { refreshQueued = false; renderedRows = []; renderedMore = false; table.visibleCells.compactMap { $0 as? NewsRowCell }.forEach { $0.clear() }; items = []; activities = []; chatCursor = nil; noticeCursor = nil; onConversation = nil; onOpenNotifications = nil; onOpenNotificationFilter = nil; onNotification = nil; onFriends = nil; super.clearSocialState() }
}

final class ClimbMessageEmptyState: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame); let art = ClimbEmptyArtwork(); let label = ClimbUI.label("Nothing here...", 15); label.textAlignment = .center
        let column = ClimbUI.stack([art, label], spacing: 8); column.translatesAutoresizingMaskIntoConstraints = false; addSubview(column)
        NSLayoutConstraint.activate([column.centerXAnchor.constraint(equalTo: centerXAnchor), column.centerYAnchor.constraint(equalTo: centerYAnchor), column.widthAnchor.constraint(equalToConstant: 150), art.heightAnchor.constraint(equalToConstant: 120)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class ClimbMessageBackground: UIView {
    private let artwork = UIImageView(image: UIImage(named: "climb_message_wall"))
    private let sky = CAGradientLayer()
    private let edge = CAGradientLayer()
    private let shade = CAGradientLayer()
    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = ClimbUI.background
        sky.colors = [UIColor(red: 0.22, green: 0.36, blue: 0.39, alpha: 1).cgColor, UIColor(red: 0.05, green: 0.09, blue: 0.11, alpha: 1).cgColor]; layer.addSublayer(sky)
        artwork.contentMode = .scaleToFill; artwork.clipsToBounds = true; addSubview(artwork)
        edge.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]; edge.locations = [0, 0.26]; edge.startPoint = .init(x: 0, y: 0.5); edge.endPoint = .init(x: 1, y: 0.5); artwork.layer.mask = edge
        shade.colors = [UIColor.clear.cgColor, UIColor(red: 0.03, green: 0.07, blue: 0.09, alpha: 0.8).cgColor]; layer.addSublayer(shade)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); sky.frame = bounds; artwork.frame = CGRect(x: bounds.width * 0.61, y: 0, width: bounds.width * 0.39, height: bounds.height); edge.frame = artwork.bounds; shade.frame = bounds }
}

private final class ClimbMessageFilter: UIControl {
    var selectedSegmentIndex = 0 { didSet { render() } }
    private let row = UIStackView()
    private var buttons: [UIButton] = []
    override init(frame: CGRect) {
        super.init(frame: frame); row.spacing = 14; row.distribution = .fillProportionally; addSubview(row)
        for (index, title) in ["All", "Chats", "Notification"].enumerated() {
            let button = UIButton(type: .system); button.setTitle(title, for: .normal); button.titleLabel?.font = ClimbUI.font(15)
            button.contentEdgeInsets = .init(top: 6, left: 14, bottom: 6, right: 14); button.layer.cornerRadius = 18
            button.addAction(UIAction { [weak self] _ in self?.selectedSegmentIndex = index; self?.sendActions(for: .valueChanged) }, for: .touchUpInside)
            buttons.append(button); row.addArrangedSubview(button)
        }
        render()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); row.frame = bounds }
    private func render() {
        for (index, button) in buttons.enumerated() {
            let active = index == selectedSegmentIndex; button.backgroundColor = active ? ClimbUI.lime : UIColor.black.withAlphaComponent(0.22)
            button.setTitleColor(active ? .black : .white, for: .normal); button.accessibilityTraits = active ? [.button, .selected] : .button
        }
    }
}

private final class NewsRowCell: UITableViewCell {
    let avatar = RemoteImageView(), name = UILabel(), preview = UILabel(), date = UILabel(), badge = UILabel()
    private var avatarConfigured = false
    private var displayedAvatar: URL?
    private var displayedSymbol: String?
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .clear; selectionStyle = .none
        name.font = PrototypeUI.font(16, bold: true); preview.font = PrototypeUI.font(13); name.textColor = .white; preview.textColor = ClimbUI.secondary; date.font = PrototypeUI.font(12); badge.font = PrototypeUI.font(12); badge.textColor = .white; badge.backgroundColor = ClimbUI.lime; badge.textColor = .black; badge.layer.cornerRadius = 8; badge.clipsToBounds = true; badge.textAlignment = .center
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 22
        let words = UIStackView(arrangedSubviews: [name, preview]); words.axis = .vertical; words.spacing = 8
        let right = UIStackView(arrangedSubviews: [date, badge]); right.axis = .vertical; right.spacing = 8; right.alignment = .trailing
        let row = UIStackView(arrangedSubviews: [avatar, words, right]); row.backgroundColor = UIColor.black.withAlphaComponent(0.18); row.layer.cornerRadius = 18; row.isLayoutMarginsRelativeArrangement = true; row.layoutMargins = .init(top: 12, left: 12, bottom: 12, right: 12); row.spacing = 12; row.alignment = .center; row.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(row)
        NSLayoutConstraint.activate([avatar.widthAnchor.constraint(equalToConstant: 44), avatar.heightAnchor.constraint(equalToConstant: 44), row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6), row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6), row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18), row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18), badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 16)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(name: String, preview: String, date: String?, avatarURL: URL?, symbol: String?, unread: Int) { self.name.text = name; self.preview.text = preview; self.date.text = date.map { String($0.prefix(16)).replacingOccurrences(of: "T", with: " ") }; badge.text = unread == -1 ? "●" : unread > 0 ? String(unread) : nil; badge.isHidden = unread == 0; if !avatarConfigured || displayedAvatar != avatarURL || displayedSymbol != symbol {
        avatarConfigured = true; displayedAvatar = avatarURL; displayedSymbol = symbol; avatar.load(avatarURL)
    }; if let symbol { avatar.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)); avatar.contentMode = .scaleAspectFit; avatar.tintColor = symbol == "heart.fill" ? .systemPink : symbol == "bell.fill" ? .systemOrange : .systemYellow } else { avatar.contentMode = .scaleAspectFill } }
    func clear() { avatarConfigured = false; displayedAvatar = nil; displayedSymbol = nil; avatar.load(nil); name.text = nil; preview.text = nil; date.text = nil; badge.text = nil; badge.isHidden = true }
    override func prepareForReuse() { super.prepareForReuse(); clear() }
}
