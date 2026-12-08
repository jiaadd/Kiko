import UIKit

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
