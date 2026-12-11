import UIKit

@MainActor
final class WEgVEkvf3CwD0w7PjjSf: UIView {
    var onRetry: (() -> Void)?
    var onLogout: (() -> Void)?
    private let mark = UILabel()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let skeleton = UIStackView()
    private let message = UILabel()
    private let retry = UIButton(type: .system)
    private let logout = UIButton(type: .system)
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.055, green: 0.065, blue: 0.085, alpha: 1)
        mark.text = "Kiko"; mark.textColor = .white; mark.font = .systemFont(ofSize: 40, weight: .bold); mark.textAlignment = .center
        spinner.color = .white
        message.numberOfLines = 0; message.textAlignment = .center; message.textColor = .white; message.font = .preferredFont(forTextStyle: .body)
        retry.setTitle("Retry", for: .normal); retry.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)
        logout.setTitle("Log out", for: .normal); logout.addTarget(self, action: #selector(logoutTapped), for: .touchUpInside)
        [retry, logout].forEach { $0.tintColor = .white; $0.backgroundColor = UIColor.white.withAlphaComponent(0.12); $0.layer.cornerRadius = 12; $0.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true }
        skeleton.axis = .vertical; skeleton.spacing = 22; skeleton.distribution = .fillEqually
        for _ in 0..<4 {
            let block = UIView(); block.backgroundColor = UIColor.white.withAlphaComponent(0.10); block.layer.cornerRadius = 14
            skeleton.addArrangedSubview(block)
        }
        let actions = UIStackView(arrangedSubviews: [message, retry, logout]); actions.axis = .vertical; actions.spacing = 16
        [mark, spinner, skeleton, actions].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; addSubview($0) }
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: centerXAnchor), mark.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -65),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor), spinner.topAnchor.constraint(equalTo: mark.bottomAnchor, constant: 24),
            skeleton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22), skeleton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22), skeleton.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 26), skeleton.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -26),
            actions.centerYAnchor.constraint(equalTo: centerYAnchor), actions.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 28), actions.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -28)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(qdO9Tq2fLo01T58uEk), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        qdO9Tq2fLo01T58uEk()
        configure(branded: false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(branded: Bool, error: String? = nil) {
        isHidden = false; mark.isHidden = !branded || error != nil; skeleton.isHidden = branded || error != nil
        message.text = error; message.isHidden = error == nil; retry.isHidden = error == nil; logout.isHidden = error == nil
        retry.isEnabled = true; logout.isEnabled = true
        error == nil && branded ? spinner.startAnimating() : spinner.stopAnimating()
        accessibilityViewIsModal = true
    }
    @objc private func retryTapped() { guard retry.isEnabled else { return }; onRetry?() }
    @objc private func logoutTapped() {
        guard logout.isEnabled else { return }
        logout.isEnabled = false; retry.isEnabled = false
        onLogout?()
    }
    @objc private func qdO9Tq2fLo01T58uEk() {
        for qK2X58lED1sTIOr in skeleton.arrangedSubviews {
            qK2X58lED1sTIOr.layer.removeAnimation(forKey: "entryPulse")
            guard !UIAccessibility.isReduceMotionEnabled else { continue }
            let Qh0FpdvcczuoUqf = CABasicAnimation(keyPath: "opacity")
            Qh0FpdvcczuoUqf.fromValue = 0.35; Qh0FpdvcczuoUqf.toValue = 1; Qh0FpdvcczuoUqf.duration = 1.1
            Qh0FpdvcczuoUqf.autoreverses = true; Qh0FpdvcczuoUqf.repeatCount = .infinity
            qK2X58lED1sTIOr.layer.add(Qh0FpdvcczuoUqf, forKey: "entryPulse")
        }
    }
    deinit { NotificationCenter.default.removeObserver(self) }
}

/// Session-owned attempt/readiness state. Ready content has no artificial display delay.
@MainActor
struct jaFOIZ98Y8MsrR2Mvlq3 {
    private(set) var TuHDf9jnc2ioxxuu = false
    private(set) var z2IHTQl5Jd1a = false
    mutating func aYWd0htyOxf0e3X() -> Bool {
        guard !TuHDf9jnc2ioxxuu else { return false }
        TuHDf9jnc2ioxxuu = true; return true
    }
    mutating func NPdDlGg4Ro5Jv3zsKz1() { TuHDf9jnc2ioxxuu = false }
    mutating func pG2n0OEQakgU6dSWGMdi() { z2IHTQl5Jd1a = true }
    func ZPrDse9rG() -> Bool { z2IHTQl5Jd1a }
    mutating func aEqeOjz0jS3XFhK() {
        TuHDf9jnc2ioxxuu = false; z2IHTQl5Jd1a = false
    }
}

@MainActor
final class UMMFk9hsq1ldeue7AB: UIViewController, UIAdaptivePresentationControllerDelegate {
    let identity: ScinXhLy5RmI
    private let account: AccountStore
    private let configuration: AppConfiguration
    private let client: xHS5PkPXq
    private var restored: Bool
    private let loading: WEgVEkvf3CwD0w7PjjSf
    private let canPresent: () -> Bool
    private let logout: () -> Void
    private let Cs0l54Ezb1dfHH9J: () -> Void
    private let socket = pBMmZBS4MgsAp()
    private var adopted: xvgXgL9dC?
    private var pending: xvgXgL9dC?
    private var startup: Task<Void, Never>?
    private var epoch = UUID()
    private var ended = false
    private var began = false
    private var OTq3EFNwx5Fp = jaFOIZ98Y8MsrR2Mvlq3()
    private var firstDocument = false
    private var contentReady = false
    private var socketFailed = false
    private var web: LegalDocumentViewController?
    private var support: LegalDocumentViewController?
    private var supportFromSocket = false
    private var pendingSupport = false
    private var settings: UINavigationController?
    private let content = UIView()
    private let settingsButton = UIButton(type: .system)
    private let connectionNotice = UIStackView()

    init(account: AccountStore, configuration: AppConfiguration, identity: ScinXhLy5RmI,
         restored: Bool, loading: WEgVEkvf3CwD0w7PjjSf, zB4URs8TJJsTHBZVLYNV: xvgXgL9dC,
         Cs0l54Ezb1dfHH9J: @escaping () -> Void, canPresent: @escaping () -> Bool, logout: @escaping () -> Void) {
        self.account = account; self.configuration = configuration; self.identity = identity; self.restored = restored
        self.loading = loading; self.canPresent = canPresent; self.logout = logout
        self.pending = zB4URs8TJJsTHBZVLYNV; self.Cs0l54Ezb1dfHH9J = Cs0l54Ezb1dfHH9J
        client = xHS5PkPXq(account: account, configuration: configuration, identity: identity)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private var current: Bool { !ended && account.entryIdentity == identity }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.055, green: 0.065, blue: 0.085, alpha: 1)
        content.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(content)
        NSLayoutConstraint.activate([content.topAnchor.constraint(equalTo: view.topAnchor), content.bottomAnchor.constraint(equalTo: view.bottomAnchor), content.leadingAnchor.constraint(equalTo: view.leadingAnchor), content.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        settingsButton.setImage(UIImage(systemName: "gearshape.fill"), for: .normal); settingsButton.tintColor = .white
        settingsButton.backgroundColor = UIColor.black.withAlphaComponent(0.55); settingsButton.layer.cornerRadius = 22
        settingsButton.accessibilityLabel = "Settings"; settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside); view.addSubview(settingsButton)
        NSLayoutConstraint.activate([settingsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), settingsButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14), settingsButton.widthAnchor.constraint(equalToConstant: 44), settingsButton.heightAnchor.constraint(equalToConstant: 44)])
        loading.removeFromSuperview(); loading.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(loading)
        NSLayoutConstraint.activate([loading.topAnchor.constraint(equalTo: view.topAnchor), loading.bottomAnchor.constraint(equalTo: view.bottomAnchor), loading.leadingAnchor.constraint(equalTo: view.leadingAnchor), loading.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        loading.onRetry = { [weak self] in self?.retry() }; loading.onLogout = logout
        let connectionMessage = UILabel(); connectionMessage.text = "Reconnecting…"; connectionMessage.textColor = .white
        let reconnect = UIButton(type: .system); reconnect.setTitle("Retry", for: .normal)
        reconnect.addAction(UIAction { [weak self] _ in self?.retry() }, for: .touchUpInside)
        connectionNotice.axis = .horizontal; connectionNotice.spacing = 16
        connectionNotice.backgroundColor = UIColor(white: 0.08, alpha: 0.96)
        connectionNotice.isLayoutMarginsRelativeArrangement = true
        connectionNotice.layoutMargins = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        connectionNotice.addArrangedSubview(connectionMessage); connectionNotice.addArrangedSubview(reconnect)
        connectionNotice.translatesAutoresizingMaskIntoConstraints = false; connectionNotice.isHidden = true
        view.addSubview(connectionNotice)
        NSLayoutConstraint.activate([
            connectionNotice.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 56),
            connectionNotice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            connectionNotice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16)
        ])
        socket.onReady = { [weak self] in self?.subscribed() }
        socket.onFailure = { [weak self] message in
            guard let self, self.current else { return }
            self.OTq3EFNwx5Fp.NPdDlGg4Ro5Jv3zsKz1()
            self.socketFailed = true
            if self.contentReady, self.loading.isHidden {
                connectionMessage.text = message
                self.connectionNotice.isHidden = false
            } else { self.showLoading(branded: self.adopted?.supportURL != nil, error: message) }
        }
        socket.onEvent = { [weak self] event in self?.receive(event) }
        begin()
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); activeChanged() }
    func activeChanged() { guard current else { return }; drainSupport() }
    private func begin() {
        guard !began else { return }; began = true
        requestConfiguration()
    }
    private func adopt(_ snapshot: xvgXgL9dC, restored: Bool) {
        guard current, snapshot.identity == identity else { return }
        OTq3EFNwx5Fp.aEqeOjz0jS3XFhK()
        _ = OTq3EFNwx5Fp.aYWd0htyOxf0e3X()
        adopted = snapshot; socketFailed = false; showLoading(branded: snapshot.supportURL != nil)
        socket.start(snapshot, restored: restored)
    }
    private func requestConfiguration() {
        guard current, startup == nil else { return }
        _ = OTq3EFNwx5Fp.aYWd0htyOxf0e3X()
        let attempt = epoch
        showLoading(branded: adopted?.supportURL != nil)
        startup = Task { [weak self] in
            guard let self else { return }
            defer { if self.epoch == attempt { self.startup = nil } }
            do {
                let value: xvgXgL9dC?
                if let saved = self.pending { value = saved } else { value = try await self.client.startup() }
                guard self.current, self.epoch == attempt, !Task.isCancelled else { return }
                guard let value else {
                    try MW2Hcfz9ku.shared.clear(self.identity)
                    guard self.current, self.epoch == attempt else { return }
                    self.Cs0l54Ezb1dfHH9J(); return
                }
                guard value.identity == self.identity else { throw AccountError.invalidResponse }
                self.pending = value
                try MW2Hcfz9ku.shared.save(value)
                guard self.current, self.epoch == attempt else { return }
                self.pending = nil; self.adopt(value, restored: self.restored)
            } catch {
                guard self.current, self.epoch == attempt, !Task.isCancelled else { return }
                self.OTq3EFNwx5Fp.NPdDlGg4Ro5Jv3zsKz1()
                self.showLoading(branded: self.adopted?.supportURL != nil, error: "Unable to load this page. Tap Retry to continue.")
            }
        }
    }
    private func subscribed() {
        guard current, let adopted else { return }
        #if DEBUG
        NSLog("Kiko entry milestone=socket_subscribed uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        #endif
        restored = true
        OTq3EFNwx5Fp.NPdDlGg4Ro5Jv3zsKz1()
        if socketFailed {
            socketFailed = false
            connectionNotice.isHidden = true
            if contentReady {
                if !loading.isHidden { showLoading(branded: adopted.supportURL != nil) }
                cW99uMAytkbZpF()
            }
            else { showLoading(branded: adopted.supportURL != nil) }
        }
        guard !firstDocument else { return }; firstDocument = true
        if adopted.supportURL == nil {
            let welcome = UILabel(); welcome.text = "Welcome to Kiko"; welcome.font = .preferredFont(forTextStyle: .title1); welcome.textColor = .white
            welcome.textAlignment = .center; welcome.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(welcome)
            NSLayoutConstraint.activate([welcome.centerXAnchor.constraint(equalTo: content.centerXAnchor), welcome.centerYAnchor.constraint(equalTo: content.centerYAnchor)])
            documentReady(); return
        }
        let adapter = rP18uoIqb4ypRlW(supportURL: adopted.supportURL, allowsClose: false, isCurrent: { [weak self] in self?.current == true })
        adapter.showsOwnLoading = false
        adapter.onReady = { [weak self] in self?.documentReady() }
        adapter.onFailure = { [weak self] in
            guard let self, self.current else { return }
            self.OTq3EFNwx5Fp.aEqeOjz0jS3XFhK()
            self.contentReady = false
            self.socketFailed = false; self.connectionNotice.isHidden = true
            self.showLoading(branded: true, error: "Unable to load this page. Tap Retry to try again.")
        }
        let host = LegalDocumentViewController(entrySupport: adapter); web = host
        addChild(host); host.view.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(host.view)
        NSLayoutConstraint.activate([host.view.topAnchor.constraint(equalTo: content.topAnchor), host.view.bottomAnchor.constraint(equalTo: content.bottomAnchor), host.view.leadingAnchor.constraint(equalTo: content.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: content.trailingAnchor)])
        host.didMove(toParent: self)
    }
    private func documentReady() {
        guard current, !contentReady else { return }; contentReady = true
        OTq3EFNwx5Fp.NPdDlGg4Ro5Jv3zsKz1()
        OTq3EFNwx5Fp.pG2n0OEQakgU6dSWGMdi()
        cW99uMAytkbZpF()
    }
    private func showLoading(branded: Bool, error: String? = nil) {
        content.accessibilityElementsHidden = true
        loading.configure(branded: branded, error: error)
        loading.accessibilityViewIsModal = false
        view.bringSubviewToFront(settingsButton)
    }
    private func cW99uMAytkbZpF() {
        guard current, contentReady, !socketFailed, !loading.isHidden,
              OTq3EFNwx5Fp.ZPrDse9rG() else { return }
        finishLoading()
    }
    private func finishLoading() {
        content.accessibilityElementsHidden = false; loading.isHidden = true; loading.accessibilityViewIsModal = false
        #if DEBUG
        NSLog("Kiko entry milestone=b_content_shown uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        #endif
        web?.entrySupport?.underlyingLoadingEnded(); support?.entrySupport?.underlyingLoadingEnded(); drainSupport()
    }
    private func retry() {
        guard current, !OTq3EFNwx5Fp.TuHDf9jnc2ioxxuu else { return }
        // A user-requested retry rechecks this launch's platform decision; background reconnects do not.
        startup?.cancel(); startup = nil; epoch = UUID(); pending = nil; firstDocument = false; contentReady = false
        socketFailed = false; connectionNotice.isHidden = true
        OTq3EFNwx5Fp.aEqeOjz0jS3XFhK()
        web?.entrySupport?.stop(); web?.willMove(toParent: nil); web?.view.removeFromSuperview(); web?.removeFromParent(); web = nil
        content.subviews.forEach { $0.removeFromSuperview() }
        socket.stop(); requestConfiguration()
    }
    private func receive(_ event: nlXo2oJbifp5H8uWn9T) {
        guard current else { return }
        switch event {
        case .ECb8ceo19uTV:
            guard support == nil else { return }
            pendingSupport = true; drainSupport()
        case .VoiawV1P7Ob(let order, let product): gNzx13S5p9kTlbN.shared.receive(orderCode: order, productID: product)
        case .rAE2AXXI828cy: logout()
        case .kokfLpZ2kWyOs(let url): UIApplication.shared.open(url)
        }
    }
    @objc private func openSettings() {
        guard current, settings == nil, presentedViewController == nil else { return }
        web?.entrySupport?.suspendMedia()
        let controller = gbqMJiq5cowRW4()
        controller.onSupport = { [weak self] in self?.showSupport(fromSocket: false) }
        controller.onLogout = logout
        controller.onClose = { [weak self] in
            guard let self, self.current else { return }
            self.settings?.dismiss(animated: true) { [weak self] in self?.settings = nil; self?.drainSupport() }
        }
        let nav = UINavigationController(rootViewController: controller); settings = nav; nav.presentationController?.delegate = self
        present(nav, animated: true) { [weak self] in self?.drainSupport() }
    }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if presentationController.presentedViewController === settings { settings = nil; drainSupport() }
    }
    private func drainSupport() {
        guard pendingSupport, current, canPresent(), UIApplication.shared.applicationState == .active, viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive else { return }
        showSupport(fromSocket: true)
    }
    private func showSupport(fromSocket: Bool) {
        guard current, support == nil, canPresent(), viewIfLoaded?.window != nil else { return }
        var presenter: UIViewController = self
        while let shown = presenter.presentedViewController { presenter = shown }
        guard !presenter.isBeingPresented, !presenter.isBeingDismissed else { return }
        web?.entrySupport?.suspendMedia()
        let adapter = rP18uoIqb4ypRlW(supportURL: adopted?.supportURL, isCurrent: { [weak self] in self?.current == true })
        adapter.showsOwnLoading = loading.isHidden
        let host = LegalDocumentViewController(entrySupport: adapter)
        support = host; supportFromSocket = fromSocket; pendingSupport = false
        adapter.onClose = { [weak self, weak host] in
            guard let self, self.current else { return }
            host?.dismiss(animated: !self.supportFromSocket); self.support = nil
        }
        presenter.present(host, animated: !fromSocket)
    }
    func shutdown() {
        guard !ended else { return }; ended = true; epoch = UUID()
        OTq3EFNwx5Fp.aEqeOjz0jS3XFhK()
        startup?.cancel(); socket.stop(); pendingSupport = false
        web?.entrySupport?.stop(); support?.entrySupport?.stop(); support = nil; settings = nil
        pending = nil; adopted = nil
    }
}

@MainActor
final class gbqMJiq5cowRW4: UITableViewController {
    var onSupport: (() -> Void)?
    var onLogout: (() -> Void)?
    var onClose: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Settings"
        view.backgroundColor = UIColor(red: 0.055, green: 0.065, blue: 0.085, alpha: 1)
        tableView.backgroundColor = view.backgroundColor; tableView.rowHeight = 60
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closeSettings))
        let appearance = UINavigationBarAppearance(); appearance.configureWithOpaqueBackground(); appearance.backgroundColor = view.backgroundColor
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationController?.navigationBar.standardAppearance = appearance; navigationController?.navigationBar.scrollEdgeAppearance = appearance; navigationController?.navigationBar.tintColor = .white
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil); cell.backgroundColor = .clear; cell.textLabel?.textColor = .white
        cell.textLabel?.text = indexPath.row == 0 ? "Support & feedback" : "Log out"; cell.accessoryType = .disclosureIndicator
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard view.isUserInteractionEnabled else { return }
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == 0 { onSupport?() }
        else {
            view.isUserInteractionEnabled = false
            navigationItem.rightBarButtonItem?.isEnabled = false
            onLogout?()
        }
    }
    @objc private func closeSettings() { guard view.isUserInteractionEnabled else { return }; onClose?() }
}
