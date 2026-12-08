import UIKit

final class ForgotPasswordViewController: AccountCanvasViewController {
    private let store: AccountStore
    private let email = AccountTextField(placeholder: "Email address")
    private let submit = AccountCanvasViewController.capsule("Send reset link")

    init(store: AccountStore) { self.store = store; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addAccountIntro(title: "Forgot password?", message: "Enter your email and we'll send you a link to reset your password.")
        Self.style(email)
        content.addArrangedSubview(email)
        content.addArrangedSubview(submit)
        submit.addAction(UIAction { [weak self] _ in
            guard let self, !self.isBusy else { return }
            let address = self.email.text ?? ""
            self.view.endEditing(true)
            self.setBusy(true, button: self.submit)
            Task { [weak self] in
                guard let self else { return }
                defer { self.setBusy(false, button: self.submit) }
                do {
                    try await self.store.sendRecovery(email: address)
                    self.showMessage(title: "Check your inbox", message: "If an account exists for that email, you'll receive a password reset link.")
                } catch { self.showError(error) }
            }
        }, for: .touchUpInside)
    }
}

final class ResetPasswordViewController: AccountCanvasViewController {
    private let store: AccountStore
    private let password = AccountTextField(placeholder: "New password", password: true)
    private let confirmation = AccountTextField(placeholder: "Confirm new password", password: true)
    private let submit = AccountCanvasViewController.capsule("Save new password")
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?

    init(store: AccountStore) { self.store = store; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        cancelAction = { [weak self] in self?.cancel() }
        super.viewDidLoad()
        addAccountIntro(title: "A fresh start", message: "Choose a new password with at least 8 characters.")
        Self.style(password)
        Self.style(confirmation)
        password.textContentType = .newPassword
        confirmation.textContentType = .newPassword
        content.addArrangedSubview(password)
        content.addArrangedSubview(confirmation)
        content.addArrangedSubview(submit)
        submit.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        isModalInPresentation = true
    }

    @objc private func cancel() {
        guard !isBusy else { return }
        store.cancelRecovery()
        password.text = nil
        confirmation.text = nil
        onCancel?()
    }

    private func save() {
        guard !isBusy else { return }
        let value = password.text ?? ""
        let repeated = confirmation.text ?? ""
        view.endEditing(true)
        setBusy(true, button: submit)
        Task { [weak self] in
            guard let self else { return }
            defer {
                self.setBusy(false, button: self.submit)
            }
            do {
                try await self.store.setRecoveredPassword(value, confirmation: repeated)
                self.password.text = nil
                self.confirmation.text = nil
                self.onFinish?()
            } catch { self.showError(error) }
        }
    }
}
