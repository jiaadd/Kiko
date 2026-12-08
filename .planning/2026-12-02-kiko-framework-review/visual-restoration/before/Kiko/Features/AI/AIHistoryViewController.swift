import UIKit

final class AIHistoryViewController: UITableViewController, CommunityScreenLifecycle {
    var onSelect: ((AIConversation) -> Void)?
    private let service: AIServing
    private var pages = AIPagination<AIConversation>()
    private var task: Task<Void, Never>?
    private var epoch = 0
    private var ended = false
    private var busy = false
    private var active = false
    private var message: String?
    private var failedReset: Bool?
    private var observers: [NSObjectProtocol] = []
    init(service: AIServing) { self.service = service; super.init(style: .insetGrouped); hidesBottomBarWhenPushed = true }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Private chats"
        tableView.rowHeight = UITableView.automaticDimension; tableView.estimatedRowHeight = 72
        refreshControl = UIRefreshControl(); refreshControl?.addTarget(self, action: #selector(reloadHistory), for: .valueChanged)
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Refresh", style: .plain, target: self, action: #selector(reloadHistory))
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.pause() } })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in guard let self, self.active else { return }; self.load(reset: true) } })
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); active = true; navigationController?.setNavigationBarHidden(false, animated: animated); load(reset: true)
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); active = false; pause() }
    private func pause() { epoch += 1; task?.cancel(); task = nil; busy = false; refreshControl?.endRefreshing() }
    @objc private func reloadHistory() { load(reset: true) }
    private func load(reset: Bool) {
        guard !ended, !busy else { return }; busy = true; epoch += 1; let generation = epoch
        let cursor = reset ? nil : pages.nextCursor
        message = nil; tableView.reloadData()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.service.conversations(cursor: cursor)
                guard !self.ended, generation == self.epoch, !Task.isCancelled else { return }
                self.failedReset = nil
                if reset { self.pages.reset() }; self.pages.merge(page)
                if self.pages.cycleDetected { self.message = "Pagination stopped. Refresh to reload chats." }
            } catch {
                guard !self.ended, generation == self.epoch, !Task.isCancelled else { return }
                self.failedReset = reset
                self.message = AIServiceError(code: AIServiceError.code(error)).localizedDescription
            }
            guard !self.ended, generation == self.epoch, !Task.isCancelled else { return }
            self.busy = false; self.task = nil; self.refreshControl?.endRefreshing(); self.tableView.reloadData()
        }
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? pages.items.count : 1 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0; cell.textLabel?.font = .preferredFont(forTextStyle: .body); cell.textLabel?.adjustsFontForContentSizeCategory = true
        if indexPath.section == 0 {
            cell.textLabel?.text = pages.items[indexPath.row].title; cell.accessoryType = .disclosureIndicator
            cell.detailTextLabel?.text = "Private travel chat"; cell.detailTextLabel?.font = .preferredFont(forTextStyle: .footnote); cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
        } else {
            cell.textLabel?.text = busy ? "Loading chats…" : message.map { $0 + "\nTap to retry (free)" } ?? (pages.nextCursor != nil ? "Load older chats (free)" : pages.items.isEmpty ? "No saved chats. Tap to refresh (free)." : "All chats loaded. Tap to refresh (free).")
            cell.accessibilityTraits.insert(.button)
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard !ended, !busy else { return }
        if indexPath.section == 0 { onSelect?(pages.items[indexPath.row]); navigationController?.popViewController(animated: true) }
        else { load(reset: failedReset ?? (pages.nextCursor == nil)) }
    }
    func refreshCommunityScreen() { guard active else { return }; load(reset: true) }
    func endCommunitySession() {
        ended = true; active = false; pause(); pages.reset(); message = nil; onSelect = nil
        if isViewLoaded { tableView.reloadData() }
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = []
    }
}
