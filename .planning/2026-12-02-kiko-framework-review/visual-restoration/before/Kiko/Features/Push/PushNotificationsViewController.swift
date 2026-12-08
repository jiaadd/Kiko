import UIKit

final class PushNotificationsViewController: FormViewController {
    private let permissionLabel = UILabel()
    private let setupLabel = UILabel()
    private let enableButton = UIButton(type: .system)
    private var observer: NSObjectProtocol?
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Notifications"
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) }))
        for label in [permissionLabel, setupLabel] { label.numberOfLines = 0; label.textColor = PrototypeUI.text; label.font = PrototypeUI.font(16); content.addArrangedSubview(label) }
        enableButton.addAction(UIAction { _ in Task { await PushRuntime.shared.enable() } }, for: .touchUpInside); content.addArrangedSubview(enableButton)
        let retry = UIButton(type: .system); retry.setTitle("Retry", for: .normal); retry.addAction(UIAction { _ in PushRuntime.shared.refresh() }, for: .touchUpInside); content.addArrangedSubview(retry)
        observer = NotificationCenter.default.addObserver(forName: PushRuntime.changed, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.update() } }
        update()
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); PushRuntime.shared.refresh(); update() }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    private func update() {
        let runtime = PushRuntime.shared
        switch runtime.permission {
        case .unknown: permissionLabel.text = "Checking notification permission…"
        case .notDetermined: permissionLabel.text = "Notifications haven't been enabled."
        case .denied: permissionLabel.text = "Notifications are disabled in Settings."
        case .allowed: permissionLabel.text = "Notifications are allowed by iOS."
        }
        enableButton.setTitle(runtime.permission == .notDetermined ? "Enable notifications" : "Open Settings", for: .normal)
        enableButton.isEnabled = runtime.permission != .unknown
        let registration = runtime.registration
        if runtime.apnsFailed || registration.failed || registration.configured == false { setupLabel.text = "Notifications are currently unavailable. Please try again later." }
        else if registration.registered { setupLabel.text = "This device is registered for notifications. Delivery depends on your connection and iOS settings." }
        else { setupLabel.text = "Notifications aren't registered on this device yet." }
    }
}
