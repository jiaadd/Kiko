import UIKit

final class SocialNotificationsViewController: SocialActivityTableScreen {
    var onOpenProfile: ((UUID) -> Void)?
    var onVideo: ((UUID) -> Void)?
    var initialFilter = "all"
    init(service: SocialService, initialFilter: String = "all") { self.initialFilter = initialFilter; super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private var items: [SocialNotification] = []
    private var cursor: PageCursor?
    private var filter: String { initialFilter }
    override func viewDidLoad() {
        super.viewDidLoad(); title = initialFilter == "system" ? "Platform" : initialFilter == "likes" ? "Likes" : "Interactions"
        table.register(PrototypeNotificationCell.self, forCellReuseIdentifier: "notification")
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle.fill"), style: .plain, target: self, action: #selector(readAll))
        navigationItem.rightBarButtonItem?.accessibilityLabel = "Mark all read"
    }
    @objc private func readAll() { readActivitiesIfVisible() }
    override func refreshCommunityScreen() { guard isViewLoaded, !ended else { return }; revision += 1; loading = false; fetch(reset: true); readActivitiesIfVisible() }
    private func fetch(reset: Bool) {
        guard !loading, !ended, reset || cursor != nil else { return }; loading = true; showLoading(count: items.count)
        let version = revision, filter = filter, cursor = reset ? nil : cursor
        perform({ try await self.service.notifications(filter: filter, cursor: cursor) }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }; var seen = Set<UUID>(); self.items = ((reset ? [] : self.items) + page.items).filter { seen.insert($0.id).inserted }; self.cursor = page.nextCursor; self.updateStatus(count: self.items.count)
        }, failure: { [weak self] _ in guard let self, version == self.revision else { return }; self.updateStatus(count: self.items.count, error: true) })
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count + (cursor == nil ? 0 : 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < items.count else { let cell = UITableViewCell(); cell.textLabel?.text = "Load more"; return cell }
        let item = items[indexPath.row], cell = tableView.dequeueReusableCell(withIdentifier: "notification", for: indexPath) as! PrototypeNotificationCell
        cell.configure(item); return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true); guard indexPath.row < items.count else { fetch(reset: false); return }
        let item = items[indexPath.row]
        if let video = item.videoID { onVideo?(video) } else if let actor = item.actor { onOpenProfile?(actor.id) }
    }
    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.row < items.count else { return nil }; let item = items[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, done in
            guard let self, !self.ended else { done(false); return }
            self.perform({ try await self.service.notification("notification_delete", id: item.id) }, apply: { self.items.removeAll { $0.id == item.id }; self.table.reloadData(); self.onActivitiesRead?(); done(true) }, failure: { error in done(false); self.communityError(error) })
        }; return UISwipeActionsConfiguration(actions: [delete])
    }
    override func clearSocialState() { items = []; cursor = nil; onVideo = nil; onOpenProfile = nil; super.clearSocialState() }
}

final class PrototypeNotificationCell: UITableViewCell {
    private let card = UIView()
    private let body = UILabel(), time = UILabel(), dot = UIView()
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier); backgroundColor = .clear; selectionStyle = .none
        card.backgroundColor = ClimbUI.card; card.layer.cornerRadius = 11; card.layer.borderWidth = 0.5; card.layer.borderColor = PrototypeUI.text.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(card)
        body.font = PrototypeUI.font(16, bold: true); body.numberOfLines = 0; time.font = PrototypeUI.font(13); time.textColor = .gray
        let stack = UIStackView(arrangedSubviews: [body, time]); stack.axis = .vertical; stack.spacing = 5; stack.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(stack); dot.layer.cornerRadius = 5; dot.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(dot)
        // Include the card's outer spacing in automatic row sizing; never shrink
        // UITableView's measured contentView after its labels have been laid out.
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 19),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -19),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            dot.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            dot.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            dot.widthAnchor.constraint(equalToConstant: 10), dot.heightAnchor.constraint(equalToConstant: 10)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(_ item: SocialNotification) { body.text = item.actor.map { "\($0.preferredName) · \(item.body)" } ?? item.body; time.text = String(item.createdAt.prefix(16)).replacingOccurrences(of: "T", with: " "); dot.isHidden = item.isRead; dot.backgroundColor = item.kind == "like" ? .systemGreen : .systemOrange }
}
