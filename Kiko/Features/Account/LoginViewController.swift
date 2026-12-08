import UIKit

final class LoginViewController: AccountCanvasViewController {
    private let store: AccountStore
    private let notice: String?
    private let email = AccountTextField(placeholder: "Email address")
    private let password = AccountTextField(placeholder: "Password", password: true)
    private let submit = AccountCanvasViewController.capsule("Continue")
    private var operation: Task<Void, Never>?
    var onForgotPassword: (() -> Void)?

    init(store: AccountStore, notice: String? = nil) { self.store = store; self.notice = notice; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addAccountIntro(title: "Log in", message: "Welcome to Kiko. New here? Continue with your email to create an account.")
        if let notice { content.addArrangedSubview(Self.caption(notice)) }
        Self.style(email)
        Self.style(password)
        content.addArrangedSubview(ClimbUI.label("Email", 15, heavy: true))
        content.addArrangedSubview(email)
        content.addArrangedSubview(ClimbUI.label("Password", 15, heavy: true))
        content.addArrangedSubview(password)
        content.setCustomSpacing(84, after: password)
        content.addArrangedSubview(submit)
        let forgot = Self.textButton("Forgot password?")
        forgot.addAction(UIAction { [weak self] _ in self?.onForgotPassword?() }, for: .touchUpInside)
        content.addArrangedSubview(forgot)
        submit.addAction(UIAction { [weak self] _ in self?.continueLogin() }, for: .touchUpInside)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent { operation?.cancel(); store.cancelPendingAuthentication(); password.text = nil }
    }

    private func continueLogin() {
        guard !isBusy else { return }
        do {
            let input = try LoginInput(email: email.text ?? "", password: password.text ?? "")
            view.endEditing(true)
            setBusy(true, button: submit)
            operation = Task { [weak self] in
                guard let self else { return }
                defer { self.setBusy(false, button: self.submit) }
                do {
                    try await self.store.continueWithEmail(input)
                    self.password.text = nil
                } catch { self.showError(error) }
            }
        } catch { showError(error) }
    }
}
