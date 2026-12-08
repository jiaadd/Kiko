import UIKit

final class ProfileViewController: FormViewController {
    private let profile: Profile
    private let store: AccountStore

    init(profile: Profile, store: AccountStore) {
        self.profile = profile; self.store = store
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Kiko"
        let avatar = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
        avatar.tintColor = KikoTheme.ink
        avatar.contentMode = .scaleAspectFit
        avatar.heightAnchor.constraint(equalToConstant: 96).isActive = true
        avatar.isAccessibilityElement = false
        content.addArrangedSubview(avatar)
        content.addArrangedSubview(KikoTheme.title(profile.displayName))
        content.addArrangedSubview(KikoTheme.body("Your next adventure starts here."))
        let refresh = KikoTheme.button("Refresh profile")
        refresh.addAction(UIAction { [weak self, weak refresh] _ in
            guard let self, let refresh, !self.isBusy else { return }
            self.setBusy(true, button: refresh)
            Task { [weak self] in
                guard let self else { return }
                await self.store.reloadProfile()
                self.setBusy(false, button: refresh)
            }
        }, for: .touchUpInside)
        content.addArrangedSubview(refresh)
        let logout = KikoTheme.button("Log out", primary: false)
        logout.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let alert = UIAlertController(title: "Log out of Kiko?", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Log out", style: .destructive) { [weak self] _ in
                do { try self?.store.signOut() } catch { self?.showError(error) }
            })
            self.present(alert, animated: true)
        }, for: .touchUpInside)
        content.addArrangedSubview(logout)
    }
}

final class AccountStatusViewController: AccountCanvasViewController {
    private let message: String?
    var onRetry: (() -> Void)?
    var onLogout: (() -> Void)?

    init(message: String? = nil) { self.message = message; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addAccountIntro(title: "Kiko", message: message ?? "Loading your account…")
        if message != nil {
            let retry = Self.capsule("Try again")
            retry.addAction(UIAction { [weak self] _ in self?.onRetry?() }, for: .touchUpInside)
            content.addArrangedSubview(retry)
            let logout = Self.textButton("Log out")
            logout.addAction(UIAction { [weak self] _ in self?.onLogout?() }, for: .touchUpInside)
            content.addArrangedSubview(logout)
        } else {
            let spinner = UIActivityIndicatorView(style: .large)
            spinner.startAnimating()
            spinner.accessibilityLabel = "Loading account"
            content.addArrangedSubview(spinner)
        }
    }
}
