import UIKit

@MainActor
class SupportScreen: FormViewController, CommunityScreenLifecycle {
    let service: any SupportServing
    private(set) var ended = false
    private(set) var generation = 0
    private var task: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    init(service: any SupportServing) { self.service = service; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); content.spacing = 13
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) }))
        for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    guard let self, !self.ended else { return }
                    if notification.name == UIApplication.willResignActiveNotification { self.cancelAndScrub() }
                    else if self.viewIfLoaded?.window != nil { self.refreshCommunityScreen() }
                }
            })
        }
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: animated); if !ended { refreshCommunityScreen() } }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); cancelAndScrub() }
    func clearSupport() { content.arrangedSubviews.forEach { content.removeArrangedSubview($0); $0.removeFromSuperview() } }
    func cancelAndScrub() { generation += 1; task?.cancel(); task = nil; clearSupport() }
    func refreshCommunityScreen() {}
    func endCommunitySession() { ended = true; cancelAndScrub(); dismiss(animated: false); viewIfLoaded?.isUserInteractionEnabled = false }
    func request<T>(_ work: @escaping () async throws -> T, apply: @escaping (T) -> Void) {
        guard !ended else { return }; cancelAndScrub(); let epoch = generation
        content.addArrangedSubview(KikoTheme.body("Loading…"))
        task = Task { [weak self] in
            do {
                let value = try await work()
                guard let self, !self.ended, self.generation == epoch, !Task.isCancelled else { return }; self.clearSupport(); apply(value)
            } catch {
                guard let self, !self.ended, self.generation == epoch, !Task.isCancelled else { return }; self.clearSupport()
                self.content.addArrangedSubview(KikoTheme.body("Couldn't load. Please try again.")); self.row("Retry") { [weak self] in self?.refreshCommunityScreen() }
            }
        }
    }
    @discardableResult func row(_ title: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setTitle(title, for: .normal); b.setTitleColor(PrototypeUI.text, for: .normal); b.titleLabel?.font = PrototypeUI.font(16, bold: true); b.titleLabel?.numberOfLines = 0; b.contentHorizontalAlignment = .leading
        b.contentEdgeInsets = .init(top: 18, left: 24, bottom: 18, right: 18); b.backgroundColor = ClimbUI.card; b.layer.cornerRadius = 11; b.layer.borderWidth = 0.5; b.layer.borderColor = PrototypeUI.text.cgColor
        b.addAction(UIAction { _ in action() }, for: .touchUpInside); content.addArrangedSubview(b); return b
    }
}
