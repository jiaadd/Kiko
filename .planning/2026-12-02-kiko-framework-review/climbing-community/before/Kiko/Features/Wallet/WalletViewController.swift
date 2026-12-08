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
        super.init(nibName: nil, bundle: nil); title = "Coins Store"; hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = CompanionBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad()
        balance.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 15))
        let heading = CompanionUI.label("Coins Store", size: 16, bold: true); heading.textAlignment = .center; heading.accessibilityTraits = .header
        let back = CompanionUI.icon("arrow.uturn.backward", label: "Back", color: CompanionUI.text) { [weak self] in self?.navigationController?.popViewController(animated: true) }
        let history = WalletUI.button("History", primary: false)
        history.addAction(UIAction { [weak self] _ in guard let self else { return }; self.navigationController?.pushViewController(WalletHistoryViewController(service: self.service), animated: true) }, for: .touchUpInside)
        history.configuration?.contentInsets = .init(top: 6, leading: 2, bottom: 6, trailing: 2)
        history.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var result = attributes; result.font = UIFont.systemFont(ofSize: 12); return result }
        let header = UIView()
        [back, heading, history].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; header.addSubview($0) }
        NSLayoutConstraint.activate([header.heightAnchor.constraint(greaterThanOrEqualToConstant: 44), back.leadingAnchor.constraint(equalTo: header.leadingAnchor), back.topAnchor.constraint(equalTo: header.topAnchor), back.bottomAnchor.constraint(equalTo: header.bottomAnchor), heading.centerXAnchor.constraint(equalTo: header.centerXAnchor), heading.centerYAnchor.constraint(equalTo: header.centerYAnchor), heading.leadingAnchor.constraint(greaterThanOrEqualTo: back.trailingAnchor, constant: 4), heading.trailingAnchor.constraint(lessThanOrEqualTo: history.leadingAnchor, constant: -4), history.trailingAnchor.constraint(equalTo: header.trailingAnchor), history.centerYAnchor.constraint(equalTo: header.centerYAnchor)])
        let scroll = UIScrollView(); scroll.alwaysBounceVertical = true
        let refresh = UIRefreshControl(); refresh.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .valueChanged); scroll.refreshControl = refresh
        stack.axis = .vertical; stack.spacing = 18; stack.translatesAutoresizingMaskIntoConstraints = false
        cardRow.axis = .vertical; cardRow.spacing = 6; cardRow.addArrangedSubview(balance); cardRow.addArrangedSubview(details)
        rows.axis = .vertical; rows.spacing = 13
        productStatus.font = .preferredFont(forTextStyle: .caption1); productStatus.textColor = CompanionUI.secondary
        details.font = .preferredFont(forTextStyle: .footnote); details.textColor = CompanionUI.secondary
        status.font = .preferredFont(forTextStyle: .footnote); status.textColor = CompanionUI.secondary
        let retry = WalletUI.button("Refresh / retry", primary: false); retry.accessibilityLabel = "Refresh packages and retry pending confirmation"
        retry.configuration?.contentInsets = .init(top: 4, leading: 2, bottom: 4, trailing: 2)
        retry.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var result = attributes; result.font = UIFont.preferredFont(forTextStyle: .caption1); return result }
        retry.setContentHuggingPriority(.required, for: .horizontal); retry.setContentCompressionResistancePriority(.required, for: .horizontal)
        retry.addAction(UIAction { [weak self] _ in self?.payments.retryPending(); self?.refreshCommunityScreen() }, for: .touchUpInside)
        [productStatus, retry].forEach { packageTools.addArrangedSubview($0) }; packageTools.spacing = 8; packageTools.alignment = .center
        let explanation = CompanionUI.label("Use Diamonds for companion replies and photos. Each completed reply costs 5 Diamonds; each new photo costs 11.", size: 12); explanation.textColor = CompanionUI.secondary
        [cardRow, rows, packageTools, status, explanation].forEach { stack.addArrangedSubview($0) }
        continueButton.accessibilityIdentifier = "wallet.continue"; continueButton.addAction(UIAction { [weak self] _ in self?.purchase() }, for: .touchUpInside)
        [header, scroll, continueButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }; scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), header.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12), header.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 16), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: continueButton.topAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -18), stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16), stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16), stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
            continueButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16), continueButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16), continueButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -14)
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
        packageTools.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        balance.text = "Balance :  " + (snapshot.map { String($0.wallet.available) } ?? "—")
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
            let amount = CompanionUI.label("\(item.diamonds)", size: 15)
            let localized = CompanionUI.label(price, size: 15)
            let icon = WalletDiamondArtwork(pile: false); icon.widthAnchor.constraint(equalToConstant: 22).isActive = true; icon.heightAnchor.constraint(equalToConstant: 22).isActive = true
            let get = UIButton(type: .system); get.backgroundColor = CompanionUI.card; get.layer.cornerRadius = 10
            get.isEnabled = !item.productID.isEmpty && !buying && !payments.checkoutLocked && !ended; get.isSelected = selected == item.productID
            get.accessibilityLabel = "Select \(item.diamonds) Diamonds"; get.accessibilityValue = selected == item.productID ? "Selected, \(price)" : price
            get.accessibilityIdentifier = "wallet.package.\(item.productID)"
            get.addAction(UIAction { [weak self] _ in self?.selected = item.productID; self?.render() }, for: .touchUpInside)
            let row = UIStackView(arrangedSubviews: [icon, amount, UIView(), localized]); row.alignment = .center; row.spacing = 8; row.isUserInteractionEnabled = false
            CompanionUI.inset(row, in: get, padding: .init(top: 15, left: 12, bottom: 15, right: 14))
            get.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
            get.layer.borderWidth = selected == item.productID ? 1.5 : 0; get.layer.borderColor = CompanionUI.pink.cgColor; rows.addArrangedSubview(get)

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
