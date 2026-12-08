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
    private let storeKit: any WalletStorefront
    private let stack = UIStackView(), rows = UIStackView(), cardRow = UIStackView(), packageTools = UIStackView()
    private let balance = WalletUI.label("—", style: .largeTitle)
    private let details = WalletUI.label("Loading wallet…")
    private let status = WalletUI.label("")
    private var statusPresentation = WalletStatusPresentation()
    private let productStatus = WalletUI.label("")
    private let continueButton = WalletUI.button("Continue")
    private var snapshot: WalletSnapshot?
    private var products: [String: SKProduct] = [:]
    private enum PackageState { case loading, loaded, failed }
    private var packageState = PackageState.loading
    private var selected: String?
    private var checkoutGeneration = 0
    private var operation: Task<Void, Never>?, productOperation: Task<Void, Never>?, checkout: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var generation = 0, productGeneration = 0
    private var loading = false, buying = false, ended = false

    convenience init(service: any WalletServing) {
        self.init(service: service, payments: WalletRuntime.payments, storeKit: WalletStoreKit.shared)
    }
    init(service: any WalletServing, payments: WalletPaymentEngine, storeKit: any WalletStorefront) {
        self.service = service; self.payments = payments; self.storeKit = storeKit
        super.init(nibName: nil, bundle: nil); title = "Diamonds Store"; hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = CompanionBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad()
        balance.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: PrototypeUI.font(36, bold: true))
        let heading = WalletUI.label("Diamonds Store", style: .title2); heading.textAlignment = .center; heading.accessibilityTraits = .header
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
        let body = UIStackView(arrangedSubviews: [status, packageTools, rows, UIView()]); body.axis = .vertical; body.spacing = 12; body.backgroundColor = .white; body.overrideUserInterfaceStyle = .light; body.layer.cornerRadius = 22; body.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]; body.isLayoutMarginsRelativeArrangement = true; body.directionalLayoutMargins = .init(top: 18, leading: 12, bottom: 18, trailing: 12)
        retry.addAction(UIAction { [weak self] _ in self?.payments.retryPending(); self?.refreshCommunityScreen() }, for: .touchUpInside)
        [card, WalletUI.label("Use Diamonds for companion replies and character photos. Each completed reply is 5 Diamonds; each new photo is 11 Diamonds.", style: .footnote)].forEach { child in
            let host = UIView(); child.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(child)
            NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo: host.topAnchor), child.bottomAnchor.constraint(equalTo: host.bottomAnchor), child.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 16), child.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -16)])
            stack.addArrangedSubview(host)
        }
        stack.addArrangedSubview(body)
        continueButton.accessibilityIdentifier = "wallet.continue"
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
        let catalogIDs = Set(catalog.map(\.productID))
        // A balance refresh must not erase still-valid App Store prices or the selection.
        products = products.filter { catalogIDs.contains($0.key) }
        if !catalog.contains(where: { $0.productID == selected && !$0.productID.isEmpty }) {
            selected = catalog.first(where: { !$0.productID.isEmpty })?.productID
        }
        packageState = .loading; render()
        productOperation = Task { [weak self] in
            guard let self else { return }
            do {
                let values = try await self.storeKit.loadProducts(Set(catalog.map(\.productID)))
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.products = Dictionary(values.filter { catalogIDs.contains($0.productIdentifier) }.map { ($0.productIdentifier, $0) }, uniquingKeysWith: { _, latest in latest })
                self.packageState = .loaded
            } catch {
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.packageState = .failed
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
        if !storeKit.canMakePayments {
            productStatus.text = "In-app purchases are restricted on this device."
        } else if snapshot?.products.isEmpty == false {
            productStatus.text = "Apple confirms the final price before payment."
        } else {
            switch packageState {
            case .loading: productStatus.text = "Loading packages…"
            case .failed, .loaded: productStatus.text = "No packages are listed right now."
            }
        }
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in snapshot?.products ?? [] {
            let price = displayedPrice(for: item)
            let amount = WalletUI.label("\(item.diamonds)", style: .title2)
            let localized = WalletUI.label(price, style: .body); localized.textColor = CompanionUI.purple
            let labels = UIStackView(arrangedSubviews: [amount, localized]); labels.axis = .vertical; labels.spacing = 4
            let icon = WalletDiamondArtwork(pile: false); icon.widthAnchor.constraint(equalToConstant: 40).isActive = true; icon.heightAnchor.constraint(equalToConstant: 40).isActive = true
            let get = WalletUI.button(selected == item.productID ? "Selected" : "GET"); get.titleLabel?.font = UIFont.preferredFont(forTextStyle: .headline); get.titleLabel?.adjustsFontForContentSizeCategory = true
            get.contentEdgeInsets = .init(top: 8, left: 10, bottom: 8, right: 10)
            get.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
            get.setContentHuggingPriority(.defaultHigh, for: .horizontal)
            get.setContentCompressionResistancePriority(.required, for: .horizontal)
            get.isEnabled = !item.productID.isEmpty && !buying && !payments.checkoutLocked && !ended
            get.isSelected = selected == item.productID
            get.accessibilityLabel = "Select \(item.diamonds) Diamonds"
            get.accessibilityValue = selected == item.productID ? "Selected, \(price)" : price
            get.addAction(UIAction { [weak self] _ in self?.selected = item.productID; self?.render() }, for: .touchUpInside)
            let spacer = UIView(); spacer.isHidden = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let row = UIStackView(arrangedSubviews: [icon, labels, spacer, get]); row.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal; row.alignment = .center; row.spacing = 12
            row.backgroundColor = UIColor(red: 0.96, green: 0.91, blue: 0.99, alpha: 1); row.layer.cornerRadius = 20; row.isLayoutMarginsRelativeArrangement = true; row.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 12)
            row.layer.borderWidth = selected == item.productID ? 2 : 0; row.layer.borderColor = CompanionUI.purple.cgColor; rows.addArrangedSubview(row)
        }
        continueButton.isEnabled = !ended && !buying && !payments.checkoutLocked && storeKit.canMakePayments && snapshot?.products.contains(where: { $0.productID == selected && !$0.productID.isEmpty }) == true
        continueButton.setTitle(buying ? "Preparing purchase…" : payments.checkoutLocked ? "Purchase pending" : !storeKit.canMakePayments ? "Purchases restricted" : "Continue", for: .normal)
    }
    private func displayedPrice(for item: WalletProduct) -> String {
        if let actual = products[item.productID].flatMap(WalletStoreKit.price) { return actual }
        if let value = item.referenceUSD, value.count <= 12,
           let decimal = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), decimal > 0, decimal <= 999_999.99 {
            let formatter = NumberFormatter(); formatter.numberStyle = .currency
            formatter.locale = Locale(identifier: "en_US"); formatter.currencyCode = "USD"; formatter.currencySymbol = "US$"
            formatter.minimumFractionDigits = 2; formatter.maximumFractionDigits = 2
            if let formatted = formatter.string(from: NSDecimalNumber(decimal: decimal)) { return formatted }
        }
        return "Price confirmed by Apple"
    }
    private func purchase() {
        guard !ended else { return }
        guard storeKit.canMakePayments else {
            statusPresentation.showPageMessage(WalletStorefrontError.paymentsRestricted.localizedDescription, engineRevision: payments.statusRevision); render(); return
        }
        guard !ended, !buying, !payments.checkoutLocked, let selected,
              !selected.isEmpty, let snapshot, let item = snapshot.products.first(where: { $0.productID == selected }) else { return }
        let request = payments.requestID(for: selected)
        statusPresentation.showPageMessage(nil, engineRevision: payments.statusRevision)
        productGeneration += 1; productOperation?.cancel(); productOperation = nil
        buying = true; render(); let epoch = checkoutGeneration
        checkout = Task { [weak self] in
            guard let self else { return }
            defer { if epoch == self.checkoutGeneration { self.buying = false; self.render() } }
            do {
                // Catalog selection is independent of metadata loading. A real
                // selected Apple product is still required before creating an order.
                if self.products[selected].flatMap(WalletStoreKit.price) == nil {
                    let values = try await self.storeKit.loadProducts(Set([selected]))
                    guard !self.ended, epoch == self.checkoutGeneration, !Task.isCancelled else { return }
                    for product in values where product.productIdentifier == selected {
                        self.products[selected] = product
                    }
                    self.render()
                }
                guard self.products[selected].flatMap(WalletStoreKit.price) != nil else { throw WalletStorefrontError.productNotLoaded }
                guard !self.payments.checkoutLocked else { return }
                let order = try await self.service.begin(requestID: request, productID: selected)
                guard !self.ended, epoch == self.checkoutGeneration, !Task.isCancelled else { return }
                self.payments.receivedOrder(for: selected, requestID: request) // Authoritative reply ends UUID reuse.
                guard order.matches(item, catalog: snapshot.catalogVersion) else {
                    self.selected = nil; self.statusPresentation.showPageMessage("Packages changed. Review the refreshed packages before continuing.", engineRevision: self.payments.statusRevision); self.refreshCommunityScreen(); return
                }
                guard !self.payments.checkoutLocked else { return }
                // Use the current verified product after async order creation, never a stale price object.
                guard let product = self.products[selected], WalletStoreKit.price(product) != nil else { throw WalletStorefrontError.productNotLoaded }
                self.payments.track(order)
                do { try self.storeKit.purchase(product: product, order: order) }
                catch { self.payments.abandonCheckout(); throw error }
            } catch {
                guard !self.ended, epoch == self.checkoutGeneration, !Task.isCancelled else { return }
                self.statusPresentation.showPageMessage((error as? WalletStorefrontError)?.localizedDescription ?? "Couldn't start purchase. Tap Continue to retry safely.", engineRevision: self.payments.statusRevision)
            }
        }
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { render() } }
    func endCommunitySession() {
        ended = true; generation += 1; checkoutGeneration += 1; productGeneration += 1; operation?.cancel(); productOperation?.cancel(); checkout?.cancel(); snapshot = nil; products = [:]; selected = nil
        if isViewLoaded { status.text = nil; productStatus.text = nil; render(); status.text = nil }
    }
}
