import UIKit

final class MyReportsViewController: SupportScreen {
    private let state: SupportReportsState
    private let refresh = UIRefreshControl()
    override init(service: any SupportServing) { state = SupportReportsState(service: service); super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "My Reports"
        state.onChange = { [weak self] in self?.render() }
        // Form's scroll view owns the pull gesture; footer remains usable for short pages.
        if let scroll = content.superview as? UIScrollView { scroll.refreshControl = refresh; scroll.alwaysBounceVertical = true }
        refresh.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .valueChanged)
    }
    override func clearSupport() { super.clearSupport() }
    override func cancelAndScrub() { state.onChange = nil; state.clear(); super.cancelAndScrub(); refresh.endRefreshing(); state.onChange = { [weak self] in self?.render() } }
    override func refreshCommunityScreen() { guard !ended else { return }; state.reload() }
    private func render() {
        super.clearSupport(); refresh.endRefreshing()
        for value in state.items {
            row("\(value.targetType.capitalized) report · \(value.status.capitalized)\n\(value.reason.capitalized) · \(value.createdAt)") { [weak self] in
                guard let self, !self.ended else { return }; self.navigationController?.pushViewController(ReportDetailViewController(service: self.service, id: value.id, source: value.source), animated: true)
            }
        }
        if state.loading { content.addArrangedSubview(KikoTheme.body("Loading…")); return }
        if state.error != nil {
            content.addArrangedSubview(KikoTheme.body("Couldn't load reports."))
            row("Retry") { [weak self] in guard let self else { return }; if self.state.canLoadMore { self.state.loadMore() } else { self.state.reload() } }
        } else {
            if state.items.isEmpty { content.addArrangedSubview(KikoTheme.body("No reports yet.")) }
            if state.canLoadMore { row("Load older reports") { [weak self] in self?.state.loadMore() } }
            else { row("Refresh reports") { [weak self] in self?.refreshCommunityScreen() } }
        }
    }
}
