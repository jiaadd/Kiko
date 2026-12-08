import UIKit

final class SettingsViewController: FormViewController {
    var onNotifications: (() -> Void)?
    private let notificationIndicator = UISwitch()
    private var pushObserver: NSObjectProtocol?
    var onSupport: (() -> Void)?
    var onProfile: (() -> Void)?
    var onBlacklist: (() -> Void)?
    var onLogout: (() -> Void)?
    var onDeleteAccount: (() -> Void)?
    var onPrivacy: (() -> Void)?
    var onTerms: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Settings"; content.spacing = 13
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) }))
        for (label, action) in [("Blacklist", 0), ("Privacy agreement", 1), ("User agreement", 2), ("Deletion of account", 3), ("Log Out", 4)] {
            let row = settingsRow(label)
            row.addAction(UIAction { [weak self] _ in
                switch action { case 0: self?.onBlacklist?(); case 1: self?.onPrivacy?(); case 2: self?.onTerms?(); case 3: self?.onDeleteAccount?(); default: self?.onLogout?() }
            }, for: .touchUpInside); content.addArrangedSubview(row)
        }
        let help = settingsRow("Help & Support"); help.addAction(UIAction { [weak self] _ in self?.onSupport?() }, for: .touchUpInside); content.addArrangedSubview(help)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let versionRow = settingsRow("App Version    " + version); versionRow.isUserInteractionEnabled = false; content.addArrangedSubview(versionRow)
        let notifications = settingsRow("Notifications")
        notificationIndicator.isUserInteractionEnabled = false; notificationIndicator.onTintColor = PrototypeUI.blue
        notificationIndicator.isAccessibilityElement = false
        notificationIndicator.translatesAutoresizingMaskIntoConstraints = false
        notifications.addSubview(notificationIndicator)
        NSLayoutConstraint.activate([notificationIndicator.trailingAnchor.constraint(equalTo: notifications.trailingAnchor, constant: -16), notificationIndicator.centerYAnchor.constraint(equalTo: notifications.centerYAnchor)])
        notifications.addAction(UIAction { [weak self] _ in self?.onNotifications?() }, for: .touchUpInside); content.addArrangedSubview(notifications)
        pushObserver = NotificationCenter.default.addObserver(forName: PushRuntime.changed, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.updateNotificationIndicator() } }
        updateNotificationIndicator()
        let profile = settingsRow("Edit profile"); profile.addAction(UIAction { [weak self] _ in self?.onProfile?() }, for: .touchUpInside); content.addArrangedSubview(profile)
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); PushRuntime.shared.refresh(); updateNotificationIndicator() }
    deinit { if let pushObserver { NotificationCenter.default.removeObserver(pushObserver) } }
    private func updateNotificationIndicator() {
        notificationIndicator.setOn(PushRuntime.shared.permission == .allowed, animated: false)
        switch PushRuntime.shared.permission {
        case .unknown: notificationIndicator.superview?.accessibilityValue = "Checking iOS permission"
        case .notDetermined: notificationIndicator.superview?.accessibilityValue = "Not enabled yet"
        case .denied: notificationIndicator.superview?.accessibilityValue = "Disabled in iOS Settings"
        case .allowed: notificationIndicator.superview?.accessibilityValue = "Allowed by iOS"
        }
    }
    private func settingsRow(_ title: String) -> UIButton {
        let button = UIButton(type: .system); button.setTitle(title, for: .normal); button.setTitleColor(PrototypeUI.text, for: .normal); button.titleLabel?.font = PrototypeUI.font(16, bold: true); button.contentHorizontalAlignment = .leading; button.contentEdgeInsets = .init(top: 15, left: 24, bottom: 15, right: 15); button.backgroundColor = .white; button.layer.cornerRadius = 11; button.layer.borderColor = PrototypeUI.text.cgColor; button.layer.borderWidth = 0.5; button.heightAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true; return button
    }
}
