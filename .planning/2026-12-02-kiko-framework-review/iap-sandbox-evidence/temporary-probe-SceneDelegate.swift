import UIKit
import StoreKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var coordinator: AppCoordinator?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        MediaPreparer.removeAbandonedExports()
        let window = UIWindow(windowScene: scene)
        self.window = window
        window.rootViewController = UINavigationController(rootViewController: IAPSandboxProbeViewController())
        window.makeKeyAndVisible()
        return
        do {
            let configuration = try AppConfiguration.load()
            let store = AccountStore(api: AccountAPI(configuration: configuration), storage: KeychainCredentialStore())
            let coordinator = AppCoordinator(window: window, store: store, configuration: configuration)
            self.coordinator = coordinator
            coordinator.start(initialURL: connectionOptions.urlContexts.first?.url)
            if let response = connectionOptions.notificationResponse { PushRuntime.shared.consume(response) }
        } catch {
            window.rootViewController = AccountStatusViewController(message: "Kiko couldn't start. Please try again later.")
            window.makeKeyAndVisible()
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url { coordinator?.open(url: url) }
    }

    func sceneWillResignActive(_ scene: UIScene) { coordinator?.becameInactive() }

    func sceneDidBecomeActive(_ scene: UIScene) { coordinator?.becameActive() }
}


// Temporary sandbox diagnostic only. This copy never attaches a wallet service.
@MainActor
final class IAPSandboxProbeViewController: UIViewController {
    private let report = UITextView()
    private let buy = UIButton(type: .system)
    private var loadedProduct: SKProduct?
    private var events: [[String: Any]] = []
    private let sku = "neiku_30"
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Kiko Sandbox Check"
        view.backgroundColor = .systemBackground
        report.isEditable = false
        report.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        report.accessibilityIdentifier = "iap-probe-report"
        buy.setTitle("Request Apple purchase sheet", for: .normal)
        buy.isEnabled = false
        buy.addAction(UIAction { [weak self] _ in self?.purchase() }, for: .touchUpInside)
        [report, buy].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            report.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            report.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            report.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            report.bottomAnchor.constraint(equalTo: buy.topAnchor, constant: -16),
            buy.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            buy.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            buy.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            buy.heightAnchor.constraint(equalToConstant: 48)
        ])
        record(["event": "started", "bundle": Bundle.main.bundleIdentifier ?? "", "requested_product": sku,
                "local_storekit_configuration": false, "wallet_backend_attached": false,
                "can_make_payments": SKPaymentQueue.canMakePayments()])
        WalletStoreKit.shared.onEvent = { [weak self] event in
            self?.record(["event": "transaction_callback", "state": String(describing: event.state),
                          "verified_credit": false])
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                let products = try await WalletStoreKit.shared.loadProducts([sku])
                record(["event": "products_response", "count": products.count,
                        "products": products.map { ["id": $0.productIdentifier,
                                                     "title": $0.localizedTitle,
                                                     "price": WalletStoreKit.price($0) ?? ""] }])
                loadedProduct = products.first { $0.productIdentifier == sku }
                buy.isEnabled = loadedProduct != nil
            } catch {
                let value = error as NSError
                record(["event": "products_error", "domain": value.domain, "code": value.code])
            }
        }
    }
    private func purchase() {
        guard let loadedProduct else { return }
        let id = UUID()
        let diagnostic = WalletOrder(orderID: id, appAccountToken: id, productID: sku,
                                     diamonds: 0, catalogVersion: "diagnostic-no-credit")
        do {
            try WalletStoreKit.shared.purchase(product: loadedProduct, order: diagnostic)
            record(["event": "payment_added", "verified_credit": false])
        } catch {
            let value = error as NSError
            record(["event": "purchase_error", "domain": value.domain, "code": value.code])
        }
    }
    private func record(_ value: [String: Any]) {
        var event = value
        event["time"] = ISO8601DateFormatter().string(from: Date())
        events.append(event)
        guard let data = try? JSONSerialization.data(withJSONObject: events, options: [.prettyPrinted, .sortedKeys]) else { return }
        report.text = "Diagnostic copy only. No Diamond credit.\n\n" + (String(data: data, encoding: .utf8) ?? "")
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("iap-probe.json")
        try? data.write(to: url, options: .atomic)
    }
}
