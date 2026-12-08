import UIKit
import PhotosUI
import ImageIO

@MainActor
class SocialScreen: UIViewController, CommunityScreenLifecycle, PHPickerViewControllerDelegate {
    let service: SocialService
    private(set) var ended = false
    private var generation = 0
    private(set) var operations: [UUID: Task<Void, Never>] = [:]
    private var imageHandler: ((Data) -> Void)?
    init(service: SocialService) { self.service = service; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = TravelBackgroundView() }
    override func viewDidLoad() { super.viewDidLoad(); navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in
            guard let self else { return }
            if self.navigationController?.viewControllers.first === self { self.dismiss(animated: true) }
            else { self.navigationController?.popViewController(animated: true) }
        })) }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: animated); if !ended { refreshCommunityScreen() } }
    func refreshCommunityScreen() {}
    func clearSocialState() {}
    func handleSocialFailure(_ error: Error) -> Bool { false }
    func cancelSocialOperations() {
        generation += 1; operations.values.forEach { $0.cancel() }; operations.removeAll(); imageHandler = nil
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent || isBeingDismissed || navigationController?.isBeingDismissed == true { endCommunitySession() }
    }
    func endCommunitySession() {
        guard !ended else { return }; ended = true; cancelSocialOperations()
        if let nav = presentedViewController as? UINavigationController {
            nav.viewControllers.compactMap { $0 as? CommunityScreenLifecycle }.forEach { $0.endCommunitySession() }
        } else if let child = presentedViewController as? CommunityScreenLifecycle { child.endCommunitySession() }
        clearSocialState(); dismiss(animated: false)
        navigationItem.rightBarButtonItems = nil; viewIfLoaded?.isUserInteractionEnabled = false
    }
    func perform<Value>(_ work: @escaping () async throws -> Value, apply: @escaping (Value) -> Void, failure: ((Error) -> Void)? = nil) {
        guard !ended else { return }; let epoch = generation, id = UUID()
        operations[id] = Task { [weak self] in
            do {
                let value = try await work()
                guard let self, !self.ended, self.generation == epoch, !Task.isCancelled else { return }
                apply(value); self.operations[id] = nil
            } catch {
                guard let self, !self.ended, self.generation == epoch, !Task.isCancelled else { return }
                self.operations[id] = nil
                if self.handleSocialFailure(error) { return }
                if let failure { failure(error) } else { self.communityError(error) }
            }
        }
    }
    func pickImage(_ completion: @escaping (Data) -> Void) {
        guard !ended else { return }; imageHandler = completion
        var configuration = PHPickerConfiguration(); configuration.filter = .images; configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration); picker.delegate = self; present(picker, animated: true)
    }
    func editFriendRemark(_ person: SocialPerson, saved: @escaping (SocialPerson) -> Void) {
        guard !ended, person.isFriend, !person.isSelf else { return }
        let alert = UIAlertController(title: person.remark == nil ? "Set remark" : "Edit remark", message: "Only you can see this name. Use up to 40 characters.", preferredStyle: .alert)
        alert.addTextField { field in field.text = person.remark; field.placeholder = "Private remark"; field.autocapitalizationType = .words; field.clearButtonMode = .whileEditing; field.accessibilityLabel = "Private remark" }
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            guard let text = alert?.textFields?.first?.text else { return }; self?.saveFriendRemark(person, text: text, saved: saved)
        })
        if person.remark != nil { alert.addAction(UIAlertAction(title: "Clear remark", style: .destructive) { [weak self] _ in self?.saveFriendRemark(person, text: "", saved: saved) }) }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
    }
    private func saveFriendRemark(_ person: SocialPerson, text: String, saved: @escaping (SocialPerson) -> Void) {
        perform({ try await self.service.friendRemark(person.id, remark: text) }, apply: saved, failure: { [weak self] error in
            guard let self, !self.ended else { return }
            let alert = UIAlertController(title: "Couldn't save remark", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in self?.saveFriendRemark(person, text: text, saved: saved) })
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); self.present(alert, animated: true)
        })
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard !ended, let provider = results.first?.itemProvider else { imageHandler = nil; return }
        let epoch = generation
        provider.loadDataRepresentation(forTypeIdentifier: "public.image") { [weak self] data, _ in
            let prepared = data.flatMap { SocialImagePreparation.jpeg($0) }
            Task { @MainActor [weak self] in
                guard let self, !self.ended, self.generation == epoch else { return }
                let callback = self.imageHandler; self.imageHandler = nil
                if let prepared { callback?(prepared) } else { self.communityNotice("Photo unavailable", "Choose a different photo.") }
            }
        }
    }
    func showReport(target: UUID, message: Bool) {
        guard !ended else { return }
        let reasons = ["spam", "nudity", "violence", "harassment", "misinformation", "other"]
        let sheet = UIAlertController(title: "Report", message: "Choose a reason", preferredStyle: .actionSheet)
        for reason in reasons { sheet.addAction(UIAlertAction(title: reason.capitalized, style: .default) { [weak self] _ in self?.reportDetails(target: target, message: message, reason: reason) }) }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel)); sheet.popoverPresentationController?.sourceView = view; sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true)
    }
    private func reportDetails(target: UUID, message: Bool, reason: String) {
        let alert = UIAlertController(title: "Report", message: "Optional details (up to 1,000 characters)", preferredStyle: .alert)
        alert.addTextField(); let reportID = UUID()
        alert.addAction(UIAlertAction(title: "Send", style: .default) { [weak self, weak alert] _ in
            guard let self, !self.ended else { return }; let details = alert?.textFields?.first?.text ?? ""
            guard details.unicodeScalars.count <= 1000 else { self.communityNotice("Details too long", "Keep details to 1,000 characters."); return }
            self.submitReport(id: reportID, target: target, message: message, reason: reason, details: details)
        }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
    }
    private func reportReceived() {
        guard !ended else { return }
        let alert = UIAlertController(title: "Report received", message: "You can follow its progress in My Reports.", preferredStyle: .alert)
        if let support = service.support, support.active {
            alert.addAction(UIAlertAction(title: "My Reports", style: .default) { [weak self] _ in
                guard let self, !self.ended, support.active else { return }
                self.navigationController?.pushViewController(MyReportsViewController(service: support), animated: true)
            })
        }
        alert.addAction(UIAlertAction(title: "Done", style: .cancel)); present(alert, animated: true)
    }
    private func submitReport(id: UUID, target: UUID, message: Bool, reason: String, details: String) {
        perform({ try await self.service.report(id: id, target: target, message: message, reason: reason, details: details) }, apply: { [weak self] in self?.reportReceived() }, failure: { [weak self] _ in
            guard let self else { return }
            let alert = UIAlertController(title: "Couldn't send report", message: "Try sending it again.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in self?.submitReport(id: id, target: target, message: message, reason: reason, details: details) }); alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); self.present(alert, animated: true)
        })
    }
}

enum SocialImagePreparation {
    static func jpeg(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1600, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let value = UIImage(cgImage: image)
        for quality in [CGFloat(0.85), 0.65, 0.45, 0.25, 0.1] {
            if let jpeg = value.jpegData(compressionQuality: quality), jpeg.count <= 1_048_576 { return jpeg }
        }
        return nil
    }
}

@MainActor
class SocialTableScreen: SocialScreen, UITableViewDataSource, UITableViewDelegate {
    let table = UITableView(frame: .zero, style: .plain)
    let status = UILabel()
    private let loadingPlaceholder = ContentLoadingView()
    private let loadingProgress = UIActivityIndicatorView(style: .medium)
    var loading = false
    var revision = 0
    override func viewDidLoad() {
        super.viewDidLoad(); table.separatorStyle = .none; table.contentInset.top = 32; table.backgroundColor = .clear; table.dataSource = self; table.delegate = self
        table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 88
        table.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(table)
        NSLayoutConstraint.activate([table.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor), table.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        status.numberOfLines = 0; status.textAlignment = .center; status.textColor = KikoTheme.secondary
        let retry = UITapGestureRecognizer(target: self, action: #selector(retryLoad)); status.addGestureRecognizer(retry); status.isUserInteractionEnabled = true
        table.backgroundView = status
        table.refreshControl = UIRefreshControl(); table.refreshControl?.addTarget(self, action: #selector(retryLoad), for: .valueChanged)
    }
    @objc private func retryLoad() { refreshCommunityScreen() }
    func showLoading(count: Int) {
        status.text = nil
        table.backgroundView = count == 0 ? loadingPlaceholder : status
        if count > 0 {
            let footer = UIView(frame: CGRect(x: 0, y: 0, width: table.bounds.width, height: 44))
            loadingProgress.color = PrototypeUI.blue; loadingProgress.center = CGPoint(x: footer.bounds.midX, y: 22)
            loadingProgress.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
            footer.addSubview(loadingProgress); table.tableFooterView = footer; loadingProgress.startAnimating()
        }
    }
    func updateStatus(count: Int, error: Bool = false, reload: Bool = true) {
        loading = false; table.refreshControl?.endRefreshing(); loadingProgress.stopAnimating(); table.tableFooterView = nil
        table.backgroundView = status
        status.text = error ? "Couldn't load. Tap to retry." : count == 0 ? "Nothing here yet" : nil; if reload { table.reloadData() }
    }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 0 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { UITableViewCell() }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {}
    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {}
    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? { nil }
    override func clearSocialState() { revision += 1; loadingProgress.stopAnimating(); table.tableFooterView = nil; table.backgroundView = status; table.visibleCells.compactMap { $0 as? SocialIdentityCell }.forEach { $0.clear() }; table.reloadData(); status.text = nil }
}

/// A visible News/activity screen acknowledges existing notifications in one server batch.
/// Private conversation reads remain owned by ChatViewController's visible-message policy.
@MainActor
class SocialActivityTableScreen: SocialTableScreen {
    typealias ActivityReader = (@escaping () -> Bool) async throws -> SocialActivityReadResult
    var onActivitiesRead: (() -> Void)?
    private let activityReader: ActivityReader
    private var activityReadInFlight = false
    private var activityReadQueued = false
    private var applyingActivityRead = false
    private var activityAppeared = false
    private var activityObservers: [NSObjectProtocol] = []
    init(service: SocialService, activityReader: ActivityReader? = nil) {
        self.activityReader = activityReader ?? { allow in try await service.readActivities(allowRequest: allow) }
        super.init(service: service)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        for name in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
            activityObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.readActivitiesIfVisible() }
            })
        }
    }
    deinit { activityObservers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); activityAppeared = true; readActivitiesIfVisible() }
    override func viewWillDisappear(_ animated: Bool) { activityAppeared = false; super.viewWillDisappear(animated) }
    var canMarkActivitiesRead: Bool {
        let window = viewIfLoaded?.window
        var unobscured = activityAppeared
        var node: UIViewController? = self
        while let current = node {
            if current.presentedViewController != nil || current.isBeingDismissed || current.isBeingPresented || current.viewIfLoaded?.isHidden == true { unobscured = false }
            node = current.parent
        }
        if window?.rootViewController?.presentedViewController != nil { unobscured = false }
        return !ended && SocialReadVisibility(applicationActive: UIApplication.shared.applicationState == .active,
            sceneActive: window?.windowScene?.activationState == .foregroundActive, attachedToWindow: window != nil,
            selectedTab: tabBarController.map { $0.selectedViewController === navigationController } ?? true,
            navigationTop: navigationController?.topViewController === self, unobscured: unobscured).canSubmit
    }
    @objc func readActivitiesIfVisible() {
        guard !applyingActivityRead, canMarkActivitiesRead else { return }
        guard !activityReadInFlight else { activityReadQueued = true; return }
        activityReadInFlight = true
        perform({ try await self.activityReader { [weak self] in self?.canMarkActivitiesRead == true } }, apply: { [weak self] result in
            guard let self else { return }; self.activityReadInFlight = false; self.table.tableFooterView = nil
            self.onActivitiesRead?()
            if result.updatedCount > 0 { self.applyingActivityRead = true; self.activityReadDidComplete(); self.applyingActivityRead = false }
            let queued = self.activityReadQueued; self.activityReadQueued = false
            if queued { self.readActivitiesIfVisible() }
        }, failure: { [weak self] error in
            guard let self else { return }; self.activityReadInFlight = false; self.activityReadQueued = false
            guard !(error is CancellationError) else { return }
            let retry = UIButton(type: .system); retry.setTitle("Couldn't mark notifications read. Tap to retry.", for: .normal); retry.titleLabel?.numberOfLines = 0; retry.titleLabel?.textAlignment = .center
            retry.frame = CGRect(x: 0, y: 0, width: self.table.bounds.width, height: 64); retry.addTarget(self, action: #selector(self.readActivitiesIfVisible), for: .touchUpInside); self.table.tableFooterView = retry
        })
    }
    func activityReadDidComplete() { refreshCommunityScreen() }
    override func clearSocialState() {
        activityReadInFlight = false; activityReadQueued = false; activityAppeared = false; onActivitiesRead = nil
        table.tableFooterView = nil; super.clearSocialState()
    }
}

final class SocialIdentityCell: UITableViewCell {
    private let card = UIView()
    private let avatar = RemoteImageView()
    let heading = UILabel()
    let detail = UILabel()
    let action = UIButton(type: .system)
    var onAction: (() -> Void)?
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear; selectionStyle = .none
        card.backgroundColor = .clear; card.layer.cornerRadius = 11; card.layer.borderWidth = 0; card.layer.borderColor = PrototypeUI.text.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(card)
        heading.font = PrototypeUI.font(16, bold: true); heading.textColor = .white; detail.font = PrototypeUI.font(13); detail.numberOfLines = 1; detail.textColor = KikoTheme.secondary
        avatar.contentMode = .scaleAspectFill; avatar.clipsToBounds = true; avatar.layer.cornerRadius = 26; avatar.backgroundColor = KikoTheme.cyan.withAlphaComponent(0.2)
        let words = UIStackView(arrangedSubviews: [heading, detail]); words.axis = .vertical; words.spacing = 6
        let row = UIStackView(arrangedSubviews: [avatar, words, action]); row.spacing = 12; row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(row)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 25), card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -25),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 7), card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -7),
            avatar.widthAnchor.constraint(equalToConstant: 52), avatar.heightAnchor.constraint(equalTo: avatar.widthAnchor),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14), row.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            row.topAnchor.constraint(equalTo: card.topAnchor, constant: 14), row.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        action.setContentCompressionResistancePriority(.required, for: .horizontal); action.addAction(UIAction { [weak self] _ in self?.onAction?() }, for: .touchUpInside)
        action.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(name: String, detail: String, avatarURL: URL?, actionTitle: String? = nil) { heading.text = name; self.detail.text = detail; self.detail.isHidden = detail.isEmpty; avatar.load(avatarURL); action.setImage(nil, for: .normal); action.setTitle(actionTitle, for: .normal); action.setTitleColor(.black, for: .normal); action.backgroundColor = ClimbUI.lime; action.layer.cornerRadius = 18; action.contentEdgeInsets = .init(top: 8, left: 18, bottom: 8, right: 18); action.isHidden = actionTitle == nil; action.isEnabled = true }
    func actionIcon(_ symbol: String, label: String, color: UIColor) { action.setTitle(nil, for: .normal); action.setImage(UIImage(systemName: symbol), for: .normal); action.tintColor = color; action.accessibilityLabel = label }

    func clear() { avatar.load(nil); heading.text = nil; detail.text = nil; onAction = nil }
    override func prepareForReuse() { super.prepareForReuse(); clear() }
}
