import UIKit

@MainActor
final class WalletHistoryViewController: UITableViewController, CommunityScreenLifecycle {
    private let service: any WalletServing
    private var items: [WalletHistoryItem] = []
    private var cursor: WalletCursor?
    private var chain = WalletCursorChain()
    private var operation: Task<Void, Never>?
    private var generation = 0
    private var loading = false, ended = false, loaded = false
    private var error: String?
    private let footer = UIButton(type: .system)
    init(service: any WalletServing) { self.service = service; super.init(style: .insetGrouped); title = "Wallet history"; hidesBottomBarWhenPushed = true }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); tableView.backgroundView = TravelBackgroundView(); tableView.backgroundColor = .clear; tableView.rowHeight = UITableView.automaticDimension; tableView.estimatedRowHeight = 90
        footer.setTitleColor(ScreenControls.secondary, for: .normal)
        refreshControl = UIRefreshControl(); refreshControl?.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .valueChanged)
        footer.titleLabel?.numberOfLines = 0; footer.titleLabel?.font = .preferredFont(forTextStyle: .body); footer.titleLabel?.adjustsFontForContentSizeCategory = true
        footer.addAction(UIAction { [weak self] _ in guard let self else { return }; self.fetch(reset: !self.loaded || self.cursor == nil) }, for: .touchUpInside)
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: false); ScreenControls.configureNavigation(navigationController)
        navigationItem.leftBarButtonItem = ScreenControls.barItem(ScreenControls.icon("arrow.uturn.backward", label: "Back", color: ScreenControls.text) { [weak self] in self?.navigationController?.popViewController(animated: true) })
        if !loaded { refreshCommunityScreen() } else { render() }
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); generation += 1; operation?.cancel(); loading = false }
    func refreshCommunityScreen() { fetch(reset: true) }
    private func fetch(reset: Bool) {
        guard !ended, !loading || reset, reset || cursor != nil || error != nil else { return }
        generation += 1; let epoch = generation; operation?.cancel(); loading = true; error = nil
        if reset { items = []; cursor = nil; chain = WalletCursorChain(); loaded = false }
        render()
        let requested = cursor
        operation = Task { [weak self] in
            guard let self else { return }
            defer { if epoch == self.generation { self.loading = false; self.refreshControl?.endRefreshing(); self.render() } }
            do {
                let page = try await self.service.history(cursor: requested)
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                let existing = Set(self.items.map(\.eventKey))
                self.items.append(contentsOf: page.items.filter { !existing.contains($0.eventKey) })
                self.loaded = true
                if let next = page.nextCursor, !self.chain.accept(next) {
                    self.cursor = nil; self.error = "History continuation unavailable. Pull down to reload."
                } else { self.cursor = page.nextCursor }
            } catch {
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                self.error = "Couldn't load history. Tap to retry."
            }
        }
    }
    private func render() {
        guard isViewLoaded else { return }; tableView.reloadData()
        let text = loading ? "Loading history…" : error ?? (cursor != nil ? "Load more" : items.isEmpty ? "No wallet activity yet." : "All activity loaded.")
        footer.setTitle(text, for: .normal); footer.isEnabled = !ended && !loading && (cursor != nil || error != nil)
        // Explicit footer even for short/empty pages carrying a cursor or error.
        footer.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: max(70, footer.sizeThatFits(CGSize(width: max(100, tableView.bounds.width - 32), height: .greatestFiniteMagnitude)).height + 24)); tableView.tableFooterView = footer
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil), item = items[indexPath.row]
        cell.textLabel?.text = "\(item.explanation) · \(item.amount) diamonds"; cell.textLabel?.numberOfLines = 0; cell.textLabel?.font = .preferredFont(forTextStyle: .body); cell.textLabel?.adjustsFontForContentSizeCategory = true
        cell.detailTextLabel?.text = formattedTimestamp(item.createdAt); cell.detailTextLabel?.numberOfLines = 0; cell.detailTextLabel?.font = .preferredFont(forTextStyle: .caption1); cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
        cell.backgroundColor = ScreenControls.card; cell.textLabel?.textColor = ScreenControls.text; cell.detailTextLabel?.textColor = ScreenControls.secondary; cell.selectionStyle = .none; return cell
    }
    private func formattedTimestamp(_ raw: String) -> String? {
        let parser = ISO8601DateFormatter(); parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) else { return nil }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        return formatter.string(from: date)
    }
    func endCommunitySession() { ended = true; generation += 1; operation?.cancel(); items = []; cursor = nil; error = nil; loaded = false; if isViewLoaded { render(); footer.setTitle(nil, for: .normal) } }
}
