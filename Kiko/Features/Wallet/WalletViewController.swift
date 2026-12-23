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
    private let continueButton = WalletUI.button("Refresh packages")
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
        super.init(nibName: nil, bundle: nil); title = "Coin store"; hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = UIView(); view.backgroundColor = ClimbUI.background; overrideUserInterfaceStyle = .dark }
    override func viewDidLoad() {
        super.viewDidLoad()
        balance.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 15))
        let heading = ClimbUI.label("Coin store", 16, heavy: true); heading.textAlignment = .center; heading.accessibilityTraits = .header
        let back = ClimbUI.icon("arrow.backward", label: "Back") { [weak self] in self?.navigationController?.popViewController(animated: true) }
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
        cardRow.axis = .vertical; cardRow.spacing = 10; cardRow.alignment = .center
        let coin = UIImageView(image: UIImage(named: "climb_coin")); coin.contentMode = .scaleAspectFit; coin.widthAnchor.constraint(equalToConstant: 108).isActive = true; coin.heightAnchor.constraint(equalToConstant: 108).isActive = true
        balance.backgroundColor = ClimbUI.field; balance.layer.cornerRadius = 20; balance.clipsToBounds = true; balance.textAlignment = .center; balance.heightAnchor.constraint(equalToConstant: 40).isActive = true; balance.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        cardRow.addArrangedSubview(coin); cardRow.addArrangedSubview(balance); cardRow.addArrangedSubview(details)
        rows.axis = .vertical; rows.spacing = 13
        productStatus.font = .preferredFont(forTextStyle: .caption1); productStatus.textColor = ClimbUI.secondary
        details.font = .preferredFont(forTextStyle: .footnote); details.textColor = ClimbUI.secondary
        status.textAlignment = .center
        status.font = .preferredFont(forTextStyle: .footnote); status.textColor = ClimbUI.secondary
        let retry = WalletUI.button("Refresh / retry", primary: false); retry.accessibilityLabel = "Refresh packages and retry pending confirmation"
        retry.configuration?.contentInsets = .init(top: 4, leading: 2, bottom: 4, trailing: 2)
        retry.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in var result = attributes; result.font = UIFont.preferredFont(forTextStyle: .caption1); return result }
        retry.setContentHuggingPriority(.required, for: .horizontal); retry.setContentCompressionResistancePriority(.required, for: .horizontal)
        retry.addAction(UIAction { [weak self] _ in self?.payments.retryPending(); self?.refreshCommunityScreen() }, for: .touchUpInside)
        [productStatus, retry].forEach { packageTools.addArrangedSubview($0) }; packageTools.spacing = 8; packageTools.alignment = .center
        let explanation = ClimbUI.label("Coins can be used to publish posts. Each published post costs 99 Coins.", 12); explanation.textColor = ClimbUI.secondary
        [cardRow, rows, packageTools, explanation].forEach { stack.addArrangedSubview($0) }
        continueButton.accessibilityIdentifier = "wallet.continue"
        continueButton.addAction(UIAction { [weak self] _ in
            guard let self, !self.ended, !self.buying else { return }
            if self.payments.pendingCount > 0 {
                guard !self.payments.verifyingPurchase else { return }
                self.statusPresentation.clearPageMessage()
                self.payments.retryPending()
                self.render()
                return
            }
            self.purchase()
        }, for: .touchUpInside)
        [header, scroll, status, continueButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }; scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), header.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12), header.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 16), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: status.topAnchor, constant: -8),
            status.leadingAnchor.constraint(equalTo: continueButton.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: continueButton.trailingAnchor),
            status.bottomAnchor.constraint(equalTo: continueButton.topAnchor, constant: -8),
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
                if self.snapshot == nil || self.productOperation?.isCancelled == true { self.packageState = .failed }
                self.statusPresentation.showPageMessage("Couldn't refresh wallet. Pull down to retry.", engineRevision: self.payments.statusRevision)
            }
        }
    }
    private func loadProducts(_ catalog: [WalletProduct]) {
        productGeneration += 1; let epoch = productGeneration; productOperation?.cancel()
        let catalogIDs = Set(catalog.map(\.productID).filter { !$0.isEmpty })
        // A balance refresh must not erase still-valid App Store prices or the selection.
        products = products.filter { catalogIDs.contains($0.key) }
        if !catalog.contains(where: { $0.productID == selected && !$0.productID.isEmpty }) {
            selected = nil
        }
        packageState = .loading; render()
        productOperation = Task { [weak self] in
            guard let self else { return }
            do {
                let identifiers = catalogIDs.map { WalletStoreIdentifiers.appleID(for: $0) }
                let values = try await self.storeKit.loadProducts(Set(identifiers))
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.products = [:]
                for id in catalogIDs {
                    let identifier = WalletStoreIdentifiers.appleID(for: id)
                    self.products[id] = values.first { $0.productIdentifier == identifier }
                }
                if self.selected == nil {
                    self.selected = catalog.first { self.products[$0.productID] != nil }?.productID
                }
                self.packageState = .loaded
            } catch {
                guard !self.ended, epoch == self.productGeneration, !Task.isCancelled else { return }
                self.products.removeAll()
                self.packageState = .failed
            }
            if !self.buying {
                self.statusPresentation.clearPageMessage()
                if self.selected.flatMap({ self.products[$0] }) == nil && !self.payments.checkoutLocked {
                    self.statusPresentation.showPageMessage("Price unavailable. Tap Retry packages or choose another package.", engineRevision: self.payments.statusRevision)
                }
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
        balance.text =  (snapshot.map { String($0.wallet.available) } ?? "—")
        details.text = snapshot.map { "\($0.wallet.reserved) reserved · \($0.wallet.refundDebt ?? 0) refund debt" } ?? (loading ? "Loading wallet…" : "Wallet unavailable")
        details.isHidden = snapshot.map { $0.wallet.reserved == 0 && ($0.wallet.refundDebt ?? 0) == 0 } ?? false
        status.text = statusPresentation.render(engineStatus: payments.status, revision: payments.statusRevision)
        if payments.pendingCount > 0 {
            status.text = payments.verifyingPurchase ? "Checking your previous purchase…" : "Confirmation pending. Retrying won't charge you again."
        }
        status.isHidden = status.text?.isEmpty != false
        if !storeKit.canMakePayments {
            productStatus.text = "In-app purchases are restricted on this device."
        } else if snapshot?.products.isEmpty == false {
            if packageState == .loading {
                productStatus.text = "Loading App Store prices…"
            } else if products.isEmpty {
                productStatus.text = "Packages unavailable. Tap to retry."
            } else {
                productStatus.text = "Select a package, then tap Buy below."
            }
        } else {
            switch packageState {
            case .loading: productStatus.text = "Loading packages…"
            case .failed, .loaded: productStatus.text = "No packages are listed right now."
            }
        }
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let catalog = snapshot?.products ?? []
        let columnCount = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 2 : 3
        for start in stride(from: 0, to: catalog.count, by: columnCount) {
            let line = UIStackView(); line.axis = .horizontal; line.spacing = 10; line.distribution = .fillEqually
            for offset in 0..<columnCount {
                guard start + offset < catalog.count else { line.addArrangedSubview(UIView()); continue }
                let item = catalog[start + offset], price = displayedPrice(for: catalog[start + offset])
                let amount = ClimbUI.label(item.diamonds.formatted(), 16, heavy: true); amount.textAlignment = .center; amount.adjustsFontSizeToFitWidth = true; amount.minimumScaleFactor = 0.7
                let localized = ClimbUI.label(price, 13, color: ClimbUI.gold, heavy: true); localized.textAlignment = .center; localized.adjustsFontSizeToFitWidth = true; localized.minimumScaleFactor = 0.65
                let icon = UIImageView(image: UIImage(named: "climb_coin")); icon.contentMode = .scaleAspectFit; icon.heightAnchor.constraint(equalToConstant: 32).isActive = true
                let get = UIButton(type: .system); ClimbUI.rounded(get, radius: 18)
                get.isEnabled = !buying && !payments.checkoutLocked && storeKit.canMakePayments
                get.isSelected = selected == item.productID; get.accessibilityLabel = (products[item.productID] == nil ? "Reload price for " : "Select ") + "\(item.diamonds) Coins"; get.accessibilityValue = selected == item.productID ? "Selected, \(price)" : price; get.accessibilityIdentifier = "wallet.package.\(item.productID)"
                get.addAction(UIAction { [weak self] _ in
                    guard let self, !self.buying, !self.payments.checkoutLocked else { return }
                    self.selected = item.productID
                    if self.products[item.productID] == nil {
                        if !self.loading && self.packageState != .loading {
                            self.refreshCommunityScreen()
                        } else {
                            self.render()
                        }
                        return
                    }
                    self.statusPresentation.showPageMessage("\(item.diamonds.formatted()) Coins selected. Tap Buy to continue.", engineRevision: self.payments.statusRevision)
                    self.render()
                }, for: .touchUpInside)
                let column = ClimbUI.stack([icon, amount, localized], spacing: 10); column.isUserInteractionEnabled = false; WalletUI.pin(column, to: get, inset: 12)
                get.heightAnchor.constraint(greaterThanOrEqualToConstant: 126).isActive = true; get.layer.borderWidth = selected == item.productID ? 1.5 : 0.5; get.layer.borderColor = (selected == item.productID ? ClimbUI.lime : ClimbUI.field).cgColor; line.addArrangedSubview(get)
            }
            rows.addArrangedSubview(line)
        }
        let waiting = loading || (packageState == .loading && snapshot != nil)
        let price = selected.flatMap { products[$0] }.flatMap(WalletStoreKit.price)
        let title: String
        if buying { title = "Preparing purchase…" }
        else if payments.pendingCount > 0 {
            title = payments.verifyingPurchase ? "Confirming purchase…" : "Retry confirmation"
        }
        else if payments.checkoutLocked { title = "Purchase pending" }
        else if !storeKit.canMakePayments { title = "Purchases restricted" }
        else if let price, let item = snapshot?.products.first(where: { $0.productID == selected }) {
            title = "Buy \(item.diamonds.formatted()) Coins · " + price
        }
        else { title = waiting ? "Loading packages…" : "Retry packages" }
        continueButton.configuration?.title = title
        if payments.pendingCount > 0 {
            continueButton.configuration?.showsActivityIndicator = buying || payments.verifyingPurchase
            continueButton.isEnabled = !buying && !payments.verifyingPurchase
        } else {
            continueButton.configuration?.showsActivityIndicator = buying || (waiting && price == nil)
            continueButton.isEnabled = !buying && !payments.checkoutLocked && storeKit.canMakePayments && (!waiting || price != nil)
        }
    }
    private func displayedPrice(for item: WalletProduct) -> String {
        if let actual = products[item.productID].flatMap(WalletStoreKit.price) { return actual }
        return packageState == .loading ? "Loading…" : "Retry price"
    }
    private func purchase() {
        guard !ended, !buying, !payments.checkoutLocked else { return }
        guard let id = selected, products[id].flatMap(WalletStoreKit.price) != nil else {
            if packageState == .loading && snapshot != nil {
                statusPresentation.showPageMessage("Loading prices…", engineRevision: payments.statusRevision)
                render()
            } else if !loading {
                refreshCommunityScreen()
            }
            return
        }
        guard storeKit.canMakePayments else {
            statusPresentation.showPageMessage(WalletStorefrontError.paymentsRestricted.localizedDescription, engineRevision: payments.statusRevision); render(); return
        }
        guard !ended, !buying, !payments.checkoutLocked, let selected,
              !selected.isEmpty, let snapshot, let item = snapshot.products.first(where: { $0.productID == selected }) else { return }
        let request = payments.requestID(for: selected)
        statusPresentation.showPageMessage(nil, engineRevision: payments.statusRevision)
        productGeneration += 1; productOperation?.cancel(); productOperation = nil; packageState = .loaded
        buying = true; render(); let epoch = checkoutGeneration
        checkout = Task { [weak self] in
            guard let self else { return }
            defer { if epoch == self.checkoutGeneration { self.buying = false; self.render() } }
            do {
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
                self.statusPresentation.showPageMessage((error as? WalletStorefrontError)?.localizedDescription ?? "Couldn't start purchase. Tap Buy to retry.", engineRevision: self.payments.statusRevision)
            }
        }
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) { super.traitCollectionDidChange(previousTraitCollection); if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { render() } }
    func endCommunitySession() {
        ended = true; generation += 1; checkoutGeneration += 1; productGeneration += 1; operation?.cancel(); productOperation?.cancel(); checkout?.cancel(); snapshot = nil; products = [:]; selected = nil
        if isViewLoaded { status.text = nil; productStatus.text = nil; render(); status.text = nil }
    }
}
