import UIKit

final class AccountDeletionViewController: FormViewController, CommunityScreenLifecycle {
    private let service: AccountDeletionService
    private let track: (Bool) -> Void
    private let unconfirmed: () -> Void
    private let accepted: (AccountDeletionReceipt) -> Void
    private let confirmation = AccountTextField(placeholder: "Type DELETE")
    private let submit = AccountCanvasViewController.capsule("Request account deletion")
    private let checkStatus = CompanionUI.button("Check request status", primary: false) {}
    private let status = UILabel()
    private var operation: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var epoch = 0
    private var ended = false
    init(service: AccountDeletionService, track: @escaping (Bool) -> Void, accepted: @escaping (AccountDeletionReceipt) -> Void, unconfirmed: @escaping () -> Void) {
        self.service = service; self.track = track; self.accepted = accepted; self.unconfirmed = unconfirmed
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Deletion of account"; content.spacing = 16
        CompanionUI.configureNavigation(navigationController)
        navigationItem.leftBarButtonItem = CompanionUI.barItem(CompanionUI.icon("arrow.uturn.backward", label: "Back", color: CompanionUI.text) { [weak self] in
            guard let self, !self.isBusy else { return }; self.navigationController?.popViewController(animated: true)
        })
        let explanation = UILabel(); explanation.numberOfLines = 0; explanation.font = .preferredFont(forTextStyle: .body); explanation.adjustsFontForContentSizeCategory = true; explanation.textColor = CompanionUI.secondary
        explanation.text = "Deleting your account is irreversible. Your profile, AI conversations, voice recordings, memories, photo unlocks, personal reports and remaining Diamonds will be removed.\n\nThere is no automatic Apple refund. Data already shared with an AI provider cannot be recalled.\n\nAccount access closes when your request is accepted. Private file cleanup continues in the background and may be delayed during service failures. Accepted requests cannot be cancelled."
        confirmation.keyboardType = .default; confirmation.textContentType = nil; confirmation.autocapitalizationType = .allCharacters
        AccountCanvasViewController.style(confirmation)
        status.numberOfLines = 0; status.font = .preferredFont(forTextStyle: .footnote); status.adjustsFontForContentSizeCategory = true; status.textColor = CompanionUI.secondary
        [explanation, confirmation, submit, checkStatus, status].forEach { content.addArrangedSubview($0) }
        confirmation.addTarget(self, action: #selector(updateControls), for: .editingChanged)
        submit.addAction(UIAction { [weak self] _ in self?.confirm() }, for: .touchUpInside)
        checkStatus.addAction(UIAction { [weak self] _ in self?.request(submitting: false) }, for: .touchUpInside)
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.suspend() } })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.refreshCommunityScreen() } })
        updateControls()
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); refreshCommunityScreen() }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent || navigationController == nil { endCommunitySession() }
    }
    deinit { operation?.cancel(); observers.forEach { NotificationCenter.default.removeObserver($0) } }
    @objc private func updateControls() {
        submit.isEnabled = !isBusy && (service.attemptID != nil || confirmation.text == "DELETE")
        confirmation.isEnabled = !isBusy && service.attemptID == nil
        submit.setTitle(service.attemptID == nil ? "Request account deletion" : "Retry same request", for: .normal)
    }
    private func confirm() {
        guard !ended, !isBusy, service.attemptID != nil || confirmation.text == "DELETE" else { return }
        let alert = UIAlertController(title: "Delete your account?", message: "This is irreversible. Once accepted, your request cannot be cancelled.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Request deletion", style: .destructive) { [weak self] _ in self?.request(submitting: true) })
        present(alert, animated: true)
    }
    private func request(submitting: Bool) {
        guard !ended, !isBusy, viewIfLoaded?.window != nil else { return }
        epoch += 1; let version = epoch
        setBusy(true, button: submit); status.text = submitting ? "Requesting deletion…" : "Checking request status…"; track(true)
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let value = try await (submitting ? self.service.submit() : self.service.status())
                guard !self.ended, self.epoch == version, !Task.isCancelled else { return }
                if value.isAccepted { self.accepted(value); return }
                self.status.text = self.service.attemptID == nil ? "No account deletion request has been accepted." : "No request is recorded yet. Retry the same request to confirm."
            } catch {
                guard !self.ended, self.epoch == version, !Task.isCancelled else { return }
                if (error as? AccountError) == .sessionExpired { self.unconfirmed(); return }
                self.status.text = "We couldn't confirm the request. Check status or retry safely."
                self.showError(error)
            }
            guard !self.ended, self.epoch == version else { return }
            self.track(false); self.operation = nil; self.setBusy(false, button: self.submit); self.updateControls()
        }
    }
    private func suspend() {
        epoch += 1; operation?.cancel(); operation = nil; service.suspend(); confirmation.text = nil; status.text = nil
        if presentedViewController is UIAlertController { dismiss(animated: false) }
        if isViewLoaded { setBusy(false, button: submit); updateControls() }
        track(false)
    }
    func refreshCommunityScreen() { guard !ended, isViewLoaded, view.window != nil, navigationController?.topViewController === self else { return }; request(submitting: false) }
    func endCommunitySession() { guard !ended else { return }; ended = true; suspend(); service.end(); observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = [] }
}
