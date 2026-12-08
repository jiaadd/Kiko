import UIKit

final class ConversationsViewController: SocialActivityTableScreen {
    var onConversation: ((SocialConversation) -> Void)?
    var onOpenNotifications: (() -> Void)?
    var onOpenNotificationFilter: ((String) -> Void)?
    var onNotification: ((SocialNotification) -> Void)?
    var onFriends: (() -> Void)?
    private enum Row { case chat(SocialConversation), notice(SocialNotification)
        var stamp: String { switch self { case .chat(let c): return c.lastMessage?.createdAt ?? ""; case .notice(let n): return n.createdAt } }
    }
    private var items: [SocialConversation] = []
    private var activities: [SocialNotification] = []
    private var chatCursor: PageCursor?, noticeCursor: PageCursor?
    private let tabs = ClimbMessageFilter()
    private var rows: [Row] {
        let chats = items.map(Row.chat), notices = activities.map(Row.notice)
        if tabs.selectedSegmentIndex == 1 { return chats }; if tabs.selectedSegmentIndex == 2 { return notices }
        return (chats + notices).sorted { $0.stamp > $1.stamp }
    }
    override func loadView() { view = ClimbMessageBackground() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = nil; navigationItem.leftBarButtonItem = nil
        let banner = UIView(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 120))
        let heading = ClimbUI.heading("Message", size: 28); heading.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(heading)
        let friends = ClimbUI.icon("person.2", label: "Friends") { [weak self] in self?.onFriends?() }; friends.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(friends)
        tabs.selectedSegmentIndex = 0
        tabs.addAction(UIAction { [weak self] _ in guard let self else { return }; self.table.reloadData(); self.updateStatus(count: self.rows.count); self.readActivitiesIfVisible() }, for: .valueChanged)
        tabs.translatesAutoresizingMaskIntoConstraints = false; banner.addSubview(tabs)
        NSLayoutConstraint.activate([heading.topAnchor.constraint(equalTo: banner.topAnchor, constant: 14), heading.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 16), friends.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -14), friends.centerYAnchor.constraint(equalTo: heading.centerYAnchor), tabs.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 18), tabs.leadingAnchor.constraint(equalTo: banner.leadingAnchor, constant: 16), tabs.trailingAnchor.constraint(equalTo: banner.trailingAnchor, constant: -16), tabs.heightAnchor.constraint(equalToConstant: 36)])
        table.tableHeaderView = banner; table.contentInset.top = 0; table.register(NewsRowCell.self, forCellReuseIdentifier: "news")
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: false) }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    override func refreshCommunityScreen() { guard isViewLoaded, !ended else { return }; revision += 1; loading = false; fetch(reset: true); readActivitiesIfVisible() }
    private func fetch(reset: Bool) {
        guard !loading, !ended, reset || chatCursor != nil || noticeCursor != nil else { return }; loading = true; showLoading(count: rows.count)
        let version = revision, chats = chatCursor, notices = noticeCursor
        perform({ () -> (SocialPage<SocialConversation>, SocialPage<SocialNotification>) in
            let chatPage = reset || chats != nil ? try await self.service.conversations(cursor: reset ? nil : chats) : SocialPage<SocialConversation>(items: [], nextCursor: nil)
            let noticePage = reset || notices != nil ? try await self.service.notifications(filter: "all", cursor: reset ? nil : notices) : SocialPage<SocialNotification>(items: [], nextCursor: nil)
            return (chatPage, noticePage)
        }, apply: { [weak self] pair in
            guard let self, version == self.revision else { return }; var seenChats = Set<UUID>(), seenNotices = Set<UUID>()
            self.items = ((reset ? [] : self.items) + pair.0.items).filter { $0.canOpenHistory && seenChats.insert($0.id).inserted }
            self.activities = ((reset ? [] : self.activities) + pair.1.items).filter { seenNotices.insert($0.id).inserted }
            self.chatCursor = pair.0.nextCursor; self.noticeCursor = pair.1.nextCursor; self.updateStatus(count: self.rows.count)
            if self.rows.isEmpty { self.status.text = "Nothing here"; self.table.backgroundView = ClimbMessageEmptyState() }
        }, failure: { [weak self] _ in guard let self, version == self.revision else { return }; self.updateStatus(count: self.rows.count, error: true) })
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count + ((chatCursor != nil || noticeCursor != nil) ? 1 : 0) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "news", for: indexPath) as! NewsRowCell; let visible = rows
        guard indexPath.row < visible.count else { cell.configure(name: "Load more", preview: "", date: nil, avatarURL: nil, symbol: nil, unread: 0); return cell }
        switch visible[indexPath.row] {
        case .chat(let item): cell.configure(name: item.peer?.preferredName ?? (item.readOnly ? "Deleted account" : "Conversation"), preview: item.lastMessage.map { $0.body.isEmpty && $0.imageURL != nil ? "Photo" : $0.body } ?? "Start a conversation", date: item.lastMessage?.createdAt, avatarURL: item.peer?.avatarURL, symbol: nil, unread: item.unreadCount)
        case .notice(let item): cell.configure(name: item.actor?.preferredName ?? "Kiko", preview: item.body, date: item.createdAt, avatarURL: item.actor?.avatarURL, symbol: item.actor == nil ? "bell.fill" : nil, unread: item.isRead ? 0 : -1)
        }; return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true); let visible = rows; guard indexPath.row < visible.count else { fetch(reset: false); return }
        switch visible[indexPath.row] { case .chat(let c): onConversation?(c); case .notice(let n): if let onNotification { onNotification(n) } else { onOpenNotifications?() } }
    }
    override func clearSocialState() { items = []; activities = []; chatCursor = nil; noticeCursor = nil; onConversation = nil; onOpenNotifications = nil; onOpenNotificationFilter = nil; onNotification = nil; onFriends = nil; super.clearSocialState() }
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
    func configure(name: String, preview: String, date: String?, avatarURL: URL?, symbol: String?, unread: Int) { self.name.text = name; self.preview.text = preview; self.date.text = date.map { String($0.prefix(16)).replacingOccurrences(of: "T", with: " ") }; badge.text = unread == -1 ? "●" : unread > 0 ? String(unread) : nil; badge.isHidden = unread == 0; avatar.load(avatarURL); if let symbol { avatar.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)); avatar.contentMode = .scaleAspectFit; avatar.tintColor = symbol == "heart.fill" ? .systemPink : symbol == "bell.fill" ? .systemOrange : .systemYellow } else { avatar.contentMode = .scaleAspectFill } }
    override func prepareForReuse() { super.prepareForReuse(); avatar.load(nil); name.text = nil; preview.text = nil; date.text = nil; badge.text = nil }
}
