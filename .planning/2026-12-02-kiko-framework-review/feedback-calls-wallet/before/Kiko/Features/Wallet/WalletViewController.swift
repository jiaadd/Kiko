import UIKit
import StoreKit

/// Page/preflight messages consume the engine revision visible when they occur.
/// Only a later actual payment-status transition may replace that message.
struct WalletStatusPresentation {
    private var observedEngineRevision: Int?
    private var message: String?
    mutating func showPageMessage(_ message: String?, engineRevision: Int) {
        self.message = message; observedEngineRevision = engineRevision
    }
    mutating func clearPageMessage() { message = nil; observedEngineRevision = nil }
    mutating func render(engineStatus: String, revision: Int) -> String? {
        if observedEngineRevision != revision {
            observedEngineRevision = revision
            message = engineStatus.isEmpty ? nil : engineStatus
        }
        return message
    }
}

@MainActor
final class WalletViewController: UIViewController, CommunityScreenLifecycle {
    private let service: any WalletServing
    private let payments: WalletPaymentEngine
    private let storeKit: WalletStoreKit
    private let stack = UIStackView(), rows = UIStackView(), cardRow = UIStackView(), packageTools = UIStackView()
    private let balance = WalletUI.label("—", style: .largeTitle)
    private let details = WalletUI.label("Loading wallet…")
    private let status = WalletUI.label("")
    private var statusPresentation = WalletStatusPresentation()
    private let productStatus = WalletUI.label("")
    private let continueButton = WalletUI.button("Continue")
    private var snapshot: WalletSnapshot?
    private var products: [String: SKProduct] = [:]
    private var selected: String?
    private var checkoutGeneration = 0
    private var operation: Task<Void, Never>?, productOperation: Task<Void, Never>?, checkout: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var generation = 0, productGeneration = 0
    private var loading = false, buying = false, ended = false

    convenience init(service: any WalletServing) {
        self.init(service: service, payments: WalletRuntime.payments, storeKit: WalletStoreKit.shared)
    }
    init(service: any WalletServing, payments: WalletPaymentEngine, storeKit: WalletStoreKit) {
        self.service = service; self.payments = payments; self.storeKit = storeKit
        super.init(nibName: nil, bundle: nil); title = "Recharge"; hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = TravelBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad()
        balance.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: PrototypeUI.font(36, bold: true))
        let heading = WalletUI.label("Recharge", style: .title2); heading.textAlignment = .center; heading.accessibilityTraits = .header
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
        let history = WalletUI.button("History", primary: false)
        history.addAction(UIAction { [weak self] _ in guard let self else { return }; self.navigationController?.pushViewController(WalletHistoryViewController(service: self.service), animated: true) }, for: .touchUpInside)
        history.configuration?.contentInsets = .init(top: 6, leading: 6, bottom: 6, trailing: 6)
        history.setContentHuggingPriority(.required, for: .horizontal)
        history.setContentCompressionResistancePriority(.required, for: .horizontal)
        let header = UIView()
        [back, heading, history].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; header.addSubview($0) }
        let compactHeader = header.heightAnchor.constraint(equalToConstant: 44); compactHeader.priority = .defaultLow
        NSLayoutConstraint.activate([
            compactHeader, header.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            back.leadingAnchor.constraint(equalTo: header.leadingAnchor), back.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            heading.centerXAnchor.constraint(equalTo: header.centerXAnchor), heading.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            heading.topAnchor.constraint(greaterThanOrEqualTo: header.topAnchor), heading.bottomAnchor.constraint(lessThanOrEqualTo: header.bottomAnchor),
            heading.leadingAnchor.constraint(greaterThanOrEqualTo: back.trailingAnchor, constant: 4), heading.trailingAnchor.constraint(lessThanOrEqualTo: history.leadingAnchor, constant: -4),
            history.trailingAnchor.constraint(equalTo: header.trailingAnchor), history.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            history.topAnchor.constraint(greaterThanOrEqualTo: header.topAnchor), history.bottomAnchor.constraint(lessThanOrEqualTo: header.bottomAnchor)
        ])
        let scroll = UIScrollView(); scroll.alwaysBounceVertical = true
        let refresh = UIRefreshControl(); refresh.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .valueChanged); scroll.refreshControl = refresh
        stack.axis = .vertical; stack.spacing = 12; stack.translatesAutoresizingMaskIntoConstraints = false
        let text = UIStackView(arrangedSubviews: [WalletUI.label("My diamonds:", style: .title2), balance, details]); text.axis = .vertical; text.spacing = 8
        let art = WalletDiamondArtwork(pile: true); art.widthAnchor.constraint(equalToConstant: 104).isActive = true; art.heightAnchor.constraint(equalToConstant: 80).isActive = true
        let card = WalletGradientCard(); cardRow.addArrangedSubview(text); cardRow.addArrangedSubview(art); cardRow.spacing = 10; cardRow.alignment = .center; WalletUI.pin(cardRow, to: card, inset: 12)
        rows.axis = .vertical; rows.spacing = 10
        productStatus.font = .preferredFont(forTextStyle: .footnote)
        details.font = .preferredFont(forTextStyle: .footnote)
        let retry = WalletUI.button("Refresh / retry", primary: false)
        retry.accessibilityLabel = "Refresh packages and retry pending confirmation"
        retry.configuration?.contentInsets = .init(top: 4, leading: 4, bottom: 4, trailing: 4)
        retry.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes; result.font = UIFont.preferredFont(forTextStyle: .footnote); return result
        }
        retry.setContentHuggingPriority(.required, for: .horizontal)
        retry.setContentCompressionResistancePriority(.required, for: .horizontal)
        [productStatus, retry].forEach { packageTools.addArrangedSubview($0) }; packageTools.spacing = 8; packageTools.alignment = .center
        let body = UIStackView(arrangedSubviews: [status, packageTools, rows, UIView()]); body.axis = .vertical; body.spacing = 12; body.backgroundColor = .white; body.layer.cornerRadius = 22; body.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]; body.isLayoutMarginsRelativeArrangement = true; body.directionalLayoutMargins = .init(top: 18, leading: 12, bottom: 18, trailing: 12)
        retry.addAction(UIAction { [weak self] _ in self?.payments.retryPending(); self?.refreshCommunityScreen() }, for: .touchUpInside)
        [card, WalletUI.label("Diamonds can be used to post videos and pay for saved AI replies.", style: .footnote)].forEach { child in
            let host = UIView(); child.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(child)
            NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo: host.topAnchor), child.bottomAnchor.constraint(equalTo: host.bottomAnchor), child.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 16), child.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -16)])
            stack.addArrangedSubview(host)
        }
        stack.addArrangedSubview(body)
        continueButton.addAction(UIAction { [weak self] _ in self?.purchase() }, for: .touchUpInside)
        let footer = UIView(); footer.backgroundColor = .white; footer.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(footer)
        [header, scroll, continueButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }; scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            footer.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -12), footer.leadingAnchor.constraint(equalTo: view.leadingAnchor), footer.trailingAnchor.constraint(equalTo: view.trailingAnchor), footer.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), header.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12), header.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: continueButton.topAnchor, constant: -12),
            stack.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor), stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            continueButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 18), continueButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -18), continueButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12)
        ])
        observers.append(NotificationCenter.default.addObserver(forName: WalletPaymentEngine.changed, object: payments, queue: .main) { [weak self] _ in Task { @MainActor in self?.render() } })
        observers.append(NotificationCenter.default.addObserver(forName: WalletPaymentEngine.confirmed, object: payments, queue: .main) { [weak self] _ in Task { @MainActor in self?.refreshCommunityScreen() } })
        render()
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: false); refreshCommunityScreen() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: false) }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Checkout is app-queue owned after addPayment. A canceled preflight cannot add later.
        generation += 1; checkoutGeneration += 1; productGeneration += 1; operation?.cancel(); productOperation?.cancel(); checkout?.cancel(); loading = false; buying = false
    }
    func refreshCommunityScreen() {
        guard !ended, isViewLoaded else { return }
        generation += 1; let epoch = generation; operation?.cancel(); loading = true; render()
        operation = Task { [weak self] in
            guard let self else { return }
            defer { if epoch == self.generation { self.loading = false; self.render(); (self.stack.superview as? UIScrollView)?.refreshControl?.endRefreshing() } }
            do {
                let value = try await self.service.snapshot()
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                self.snapshot = value; self.statusPresentation.clearPageMessage(); self.loadProducts(value.products)
            } catch {
                guard !self.ended, epoch == self.generation, !Task.isCancelled else { return }
                self.statusPresentation.showPageMessage("Couldn't refresh wallet. Pull down to retry.", engineRevision: self.payments.statusRevision)
            }
        }
    }
    private func loadProducts(_ catalog: [WalletProduct]) {
        productGeneration += 1; let epoch = productGeneration; productOperation?.cancel()
        products = [:]; productStatus.text = catalog.isEmpty ? "No packages available." : "Loading App Store prices…"; render()
        productOperation = Task { [weak self] in
            guard let self else { return }
            do {
                let values = try await self.storeKit.loadProducts(Set(catalog.map(\.productID)))
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.products = Dictionary(values.map { ($0.productIdentifier, $0) }, uniquingKeysWith: { _, latest in latest })
                self.productStatus.text = catalog.isEmpty ? "No packages available." : values.count < catalog.count ? "Some packages are unavailable in the App Store. Refresh to retry." : "Select a package, then Continue."
            } catch {
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.productStatus.text = "App Store prices unavailable. Refresh packages to retry."
            }
            self.render()
        }
    }
    private func render() {
        guard isViewLoaded else { return }
        guard !ended else {
            balance.text = nil; details.text = nil; status.text = nil; productStatus.text = nil
            rows.arrangedSubviews.forEach { $0.removeFromSuperview() }; continueButton.isEnabled = false
            return
        }
        cardRow.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        packageTools.axis = cardRow.axis
        balance.text = snapshot.map { String($0.wallet.available) } ?? "—"
        details.text = snapshot.map { "\($0.wallet.reserved) reserved · \($0.wallet.refundDebt ?? 0) refund debt" } ?? (loading ? "Loading wallet…" : "Wallet unavailable")
        details.isHidden = snapshot.map { $0.wallet.reserved == 0 && ($0.wallet.refundDebt ?? 0) == 0 } ?? false
        status.text = statusPresentation.render(engineStatus: payments.status, revision: payments.statusRevision)
        status.isHidden = status.text?.isEmpty != false
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in snapshot?.products ?? [] {
            let price = products[item.productID].flatMap(WalletStoreKit.price)
            let amount = WalletUI.label("\(item.diamonds)", style: .title2)
            let localized = WalletUI.label(price ?? "Unavailable", style: .body); localized.textColor = PrototypeUI.blue
            let labels = UIStackView(arrangedSubviews: [amount, localized]); labels.axis = .vertical; labels.spacing = 4
            let icon = WalletDiamondArtwork(pile: false); icon.widthAnchor.constraint(equalToConstant: 40).isActive = true; icon.heightAnchor.constraint(equalToConstant: 40).isActive = true
            let get = PrototypeUI.gradientButton(selected == item.productID ? "Selected" : "GET"); get.titleLabel?.font = UIFont.preferredFont(forTextStyle: .headline); get.titleLabel?.adjustsFontForContentSizeCategory = true
            get.contentEdgeInsets = .init(top: 8, left: 10, bottom: 8, right: 10)
            get.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
            get.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            get.setContentCompressionResistancePriority(.required, for: .horizontal)
            get.isEnabled = price != nil && !buying && !payments.checkoutLocked && !ended
            get.addAction(UIAction { [weak self] _ in self?.selected = item.productID; self?.render() }, for: .touchUpInside)
            let spacer = UIView(); spacer.isHidden = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let row = UIStackView(arrangedSubviews: [icon, labels, spacer, get]); row.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal; row.alignment = .center; row.spacing = 12
            row.backgroundColor = UIColor(red: 0.99, green: 0.92, blue: 0.80, alpha: 1); row.layer.cornerRadius = 20; row.isLayoutMarginsRelativeArrangement = true; row.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 12)
            row.layer.borderWidth = selected == item.productID ? 2 : 0; row.layer.borderColor = PrototypeUI.blue.cgColor; rows.addArrangedSubview(row)
        }
        continueButton.isEnabled = !ended && !buying && !payments.checkoutLocked && selected.flatMap { products[$0] }.flatMap(WalletStoreKit.price) != nil
        continueButton.setTitle(buying ? "Preparing purchase…" : payments.checkoutLocked ? "Purchase pending" : "Continue", for: .normal)
    }
    private func purchase() {
        guard !ended, !buying, !payments.checkoutLocked, let selected,
              let snapshot, let item = snapshot.products.first(where: { $0.productID == selected }),
              let product = products[selected], WalletStoreKit.price(product) != nil else { return }
        let request = payments.requestID(for: selected)
        statusPresentation.showPageMessage(nil, engineRevision: payments.statusRevision)
        buying = true; render(); let epoch = checkoutGeneration
        checkout = Task { [weak self] in
            guard let self else { return }
            defer { if epoch == self.checkoutGeneration { self.buying = false; self.render() } }
            do {
                let order = try await self.service.begin(requestID: request, productID: selected)
                guard !self.ended, epoch == self.checkoutGeneration, !Task.isCancelled else { return }
                self.payments.receivedOrder(for: selected, requestID: request) // Authoritative reply ends UUID reuse.
                guard order.matches(item, catalog: snapshot.catalogVersion) else {
                    self.selected = nil; self.statusPresentation.showPageMessage("Packages changed. Review the refreshed packages before continuing.", engineRevision: self.payments.statusRevision); self.refreshCommunityScreen(); return
                }
                guard !self.payments.checkoutLocked else { return }
                self.payments.track(order)
                do { try self.storeKit.purchase(product: product, order: order) }
                catch { self.payments.abandonCheckout(); throw error }
            } catch {
                guard !self.ended, epoch == self.checkoutGeneration, !Task.isCancelled else { return }
                self.statusPresentation.showPageMessage("Couldn't start purchase. Tap Continue to retry safely.", engineRevision: self.payments.statusRevision)
            }
        }
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { render() } }
    func endCommunitySession() {
        ended = true; generation += 1; checkoutGeneration += 1; productGeneration += 1; operation?.cancel(); productOperation?.cancel(); checkout?.cancel(); snapshot = nil; products = [:]; selected = nil
        if isViewLoaded { status.text = nil; productStatus.text = nil; render(); status.text = nil }
    }
}
