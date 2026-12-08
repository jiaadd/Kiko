import UIKit

final class LoginViewController: AccountCanvasViewController {
    private let store: AccountStore
    private let notice: String?
    private let email = AccountTextField(placeholder: "Email address")
    private let password = AccountTextField(placeholder: "Password", password: true)
    private let submit = AccountCanvasViewController.capsule("Log in")
    private var operation: Task<Void, Never>?
    var onRegistration: ((RegistrationChallenge, String) -> Void)?
    var onForgotPassword: (() -> Void)?

    init(store: AccountStore, notice: String? = nil) { self.store = store; self.notice = notice; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addAccountIntro(title: "Log in", message: "Welcome to Kiko. New here? Continue with your email to create an account.")
        if let notice { content.addArrangedSubview(Self.caption(notice)) }
        Self.style(email)
        Self.style(password)
        content.addArrangedSubview(CompanionUI.label("Email", size: 14))
        content.addArrangedSubview(email)
        content.addArrangedSubview(CompanionUI.label("Password", size: 14))
        content.addArrangedSubview(password)
        content.setCustomSpacing(32, after: password)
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
                    if let challenge = try await self.store.login(input) {
                        self.password.text = nil
                        self.onRegistration?(challenge, input.password)
                    } else { self.password.text = nil }
                } catch { self.showError(error) }
            }
        } catch { showError(error) }
    }
}

final class RegistrationViewController: AccountCanvasViewController {
    private let store: AccountStore
    private let challenge: RegistrationChallenge
    private var originalPassword: String?
    private let confirmation = AccountTextField(placeholder: "Confirm password", password: true)
    private let submit = AccountCanvasViewController.capsule("Create account")
    private var operation: Task<Void, Never>?

    init(store: AccountStore, challenge: RegistrationChallenge, password: String) {
        self.store = store; self.challenge = challenge; originalPassword = password
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addAccountIntro(title: "Join Kiko", message: "No account was found for \(challenge.email). Confirm your password to create one.")
        Self.style(confirmation)
        confirmation.textContentType = .newPassword
        content.addArrangedSubview(confirmation)
        content.addArrangedSubview(Self.caption("Your password needs at least 8 characters."))
        content.addArrangedSubview(submit)
        submit.addAction(UIAction { [weak self] _ in self?.register() }, for: .touchUpInside)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent { originalPassword = nil; confirmation.text = nil; operation?.cancel(); store.cancelPendingAuthentication() }
    }

    private func register() {
        guard !isBusy else { return }
        do {
            guard let password = originalPassword else { throw AccountError.validation("Please go back and enter your password again.") }
            let input = try RegistrationInput(email: challenge.email, password: password, confirmation: confirmation.text ?? "", ticket: challenge.token)
            view.endEditing(true)
            setBusy(true, button: submit)
            operation = Task { [weak self] in
                guard let self else { return }
                defer { self.setBusy(false, button: self.submit) }
                do { try await self.store.register(input); self.originalPassword = nil; self.confirmation.text = nil }
                catch {
                    if let accountError = error as? AccountError,
                       case .server(let code, let message, _) = accountError,
                       ["account_exists", "invalid_registration_token", "retry_login"].contains(code) {
                        self.originalPassword = nil
                        self.confirmation.text = nil
                        let alert = UIAlertController(title: "Log in to continue", message: message, preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: "Back to log in", style: .default) { [weak self] _ in
                            self?.navigationController?.popViewController(animated: true)
                        })
                        self.present(alert, animated: true)
                    } else { self.showError(error) }
                }
            }
        } catch { showError(error) }
    }
}
