import UIKit

@MainActor
struct RecoveryLifecycle {
    enum Phase: Equatable {
        case idle
        case preparing(UUID)
        case presented(UUID)
    }

    private(set) var phase: Phase = .idle
    private(set) var hasDeferredRootReplacement = false
    var allowsForegroundRefresh: Bool { phase == .idle }

    mutating func begin() -> UUID? {
        guard phase == .idle else { return nil }
        let id = UUID()
        phase = .preparing(id)
        return id
    }

    func isCurrent(_ id: UUID) -> Bool {
        phase == .preparing(id) || phase == .presented(id)
    }

    mutating func markPresented(_ id: UUID) -> Bool {
        guard phase == .preparing(id) else { return false }
        phase = .presented(id)
        return true
    }

    mutating func end(_ id: UUID) -> Bool {
        guard isCurrent(id) else { return false }
        phase = .idle
        return true
    }

    mutating func shouldReplaceRoot() -> Bool {
        if case .presented = phase {
            hasDeferredRootReplacement = true
            return false
        }
        return true
    }

    mutating func takeDeferredRootReplacement() -> Bool {
        let deferred = hasDeferredRootReplacement
        hasDeferredRootReplacement = false
        return deferred
    }

    mutating func invalidateForRootReplacement() -> Bool {
        guard phase != .idle else { return false }
        phase = .idle
        return true
    }
}

@MainActor
final class AppCoordinator {
    private let window: UIWindow
    private let store: AccountStore
    private let configuration: AppConfiguration
    private var pushService: PushService?
    private var pushUserID: UUID?
    private var pushBlocked = false
    private lazy var pushNotice = PushNeutralNotice(
        safe: { [weak self] in self?.pushIsSafe == true },
        show: { [weak self] in self?.community?.pushNewsNotice() })
    private lazy var pushNavigation = PushNavigation(
        resolve: { [weak self] event in
            guard let service = self?.pushService else { throw AccountError.superseded }
            return try await service.resolve(event)
        }, route: { [weak self] target, allowRoute in
            guard let tabs = self?.community, allowRoute() else { throw AccountError.superseded }
            try await tabs.routePush(target, allowRoute: allowRoute)
        }, safe: { [weak self] in self?.pushIsSafe == true },
        unavailable: { [weak self] in self?.community?.pushUnavailable() },
        blocked: { [weak self] in self?.pushNotice.request() })
    private var pushIsSafe: Bool { !pushBlocked && recoveryLifecycle.allowsForegroundRefresh && pushUserID != nil && community?.pushIsSafe == true }
    private func stopPush() {
        pushNotice.clear(); pushService = nil; pushUserID = nil; PushRuntime.shared.suspend(); pushNavigation.attach(nil); pushNavigation.clear()
    }
    func becameInactive() { pushNavigation.clear(); pushNotice.clear() }
    private var navigation = UINavigationController()
    private var recoveryController: UINavigationController?
    private var recoveryOperation: Task<Void, Never>?
    private var recoveryLifecycle = RecoveryLifecycle()
    private var companion: CompanionCoordinator?
    private var initialAdultConfirmation = false
    private var community: CommunityTabBarController?
    private var communityUserID: UUID?
    private var deletionUserID: UUID?
    private(set) var accountDeletionNotice: AccountDeletionNotice?

    func trackAccountDeletion(userID: UUID, active: Bool) {
        if active {
            guard case .signedIn(let profile) = store.state, profile.id == userID else { return }
            stopPush(); pushBlocked = true
            deletionUserID = userID
        } else if deletionUserID == userID { deletionUserID = nil; pushBlocked = false; render(store.state) }
    }
    func finishAccountDeletion(userID: UUID, receipt: AccountDeletionReceipt) {
        guard receipt.isAccepted else { return }
        endAccountDeletionSession(userID: userID, notice: .requested)
    }
    func finishUnconfirmedAccountDeletion(userID: UUID) {
        endAccountDeletionSession(userID: userID, notice: .unknown)
    }
    private func endAccountDeletionSession(userID: UUID, notice: AccountDeletionNotice) {
        switch store.state {
        case .signedIn(let profile): guard profile.id == userID else { return }
        case .deletionRecovery(let current, _): guard current == userID else { return }
        default: return
        }
        deletionUserID = nil
        do {
            try store.signOut()
            accountDeletionNotice = notice
            render(store.state)
        } catch {
            accountDeletionNotice = nil
            render(store.state) // AccountStore's secure-session unavailable state remains locked.
        }
    }

    init(window: UIWindow, store: AccountStore, configuration: AppConfiguration) {
        self.window = window; self.store = store; self.configuration = configuration
        store.onStateChange = { [weak self] state in self?.render(state) }
    }

    func start(initialURL: URL?) {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: KikoTheme.ink]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().tintColor = KikoTheme.ink
        PushRuntime.shared.installEventHandler { [weak self] event, received in
            guard let self else { return }; self.pushNavigation.receive(event, receivedAt: received)
            Task { await self.pushNavigation.openPending() }
        }
        PushRuntime.shared.allowsForeground = { [weak self] in self?.pushIsSafe == true }
        render(store.state)
        window.makeKeyAndVisible()
        Task { [weak self] in
            guard let self else { return }
            await self.store.restore()
            if let initialURL { self.open(url: initialURL) }
        }
    }

    func becameActive() {
        PushRuntime.shared.refresh()
        pushNotice.drain()
        Task { await pushNavigation.openPending() }
        WalletRuntime.payments.retryPending()
        guard recoveryLifecycle.allowsForegroundRefresh else { return }
        if case .signedIn = store.state {
            companion?.refreshVisible()
            Task { await store.reloadProfile() }
        }
    }

    private func render(_ state: AccountStore.State) {
        // Fence before deletion recovery or deferred recovery root replacement.
        if case .signedIn = state {} else { pushBlocked = false }
        if case .signedIn(let profile) = state, community != nil, !pushBlocked, recoveryLifecycle.allowsForegroundRefresh {
            if pushUserID != profile.id {
                pushNotice.clear()
                let service = PushService(configuration: configuration, account: store, userID: profile.id)
                pushService = service; pushUserID = profile.id
                PushRuntime.shared.registration.attach(userID: profile.id, service: service)
                pushNavigation.attach(profile.id); PushRuntime.shared.refresh()
            }
        } else if pushUserID != nil { stopPush() }
        if case .signedOut = state, communityUserID != nil { pushNavigation.clear() }
        if case .deletionRecovery(let userID, let receipt) = state {
            if let receipt { finishAccountDeletion(userID: userID, receipt: receipt) }
            else { finishUnconfirmedAccountDeletion(userID: userID) }
            return
        }
        if state == .signedOut, store.sessionEnded { accountDeletionNotice = .sessionEnded }
        // Capture the unresolved operation BEFORE shutdown cancels the old screen.
        if case .signedIn = state { accountDeletionNotice = nil }
        else if deletionUserID != nil {
            if state == .signedOut { accountDeletionNotice = .unknown }
            deletionUserID = nil
        }
        // Identity is invalidated even while recovery defers replacing the root.
        if case .signedIn(let profile) = state {
            if let previous = communityUserID, previous != profile.id {
                companion?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); companion = nil; community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
            }
            WalletRuntime.payments.attach(userID: profile.id, service: WalletService(configuration: configuration, account: store, userID: profile.id))
        } else {
            WalletRuntime.payments.attach(userID: nil, service: nil)
            companion?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); companion = nil; community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
        }
        if case .signedIn(let profile) = state {
            if let companion {
                companion.updateProfile(profile)
                return
            }
        }
        guard recoveryLifecycle.shouldReplaceRoot() else { return }
        invalidateRecoveryForRootReplacement()
        if case .signedIn(let profile) = state {
            let root = CompanionCoordinator(configuration: configuration, account: store, profile: profile, adultConfirmed: initialAdultConfirmation)
            root.onDeletionTracking = { [weak self] userID, active in self?.trackAccountDeletion(userID: userID, active: active) }
            root.onDeletionAccepted = { [weak self] userID, receipt in self?.finishAccountDeletion(userID: userID, receipt: receipt) }
            root.onDeletionUnconfirmed = { [weak self] userID in self?.finishUnconfirmedAccountDeletion(userID: userID) }
            companion = root; communityUserID = profile.id; initialAdultConfirmation = false
            window.rootViewController = root.navigation; root.start()
            return
        }
        companion?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); companion = nil; community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
        let controller: UIViewController
        switch state {
        case .restoring: controller = AccountStatusViewController()
        case .signedOut:
            let welcome = CompanionAgeViewController()
            welcome.loadViewIfNeeded()
            if let notice = accountDeletionNotice { welcome.note(notice.title + "\n" + notice.message, accessibilityIdentifier: "accountDeletionNotice") }
            welcome.row("User Agreement") { [weak self, weak welcome] in guard let self, let welcome else { return }; LegalDocument.terms.present(from: welcome, remoteURL: self.configuration.termsURL) }
            welcome.row("Privacy Policy") { [weak self, weak welcome] in guard let self, let welcome else { return }; LegalDocument.privacy.present(from: welcome, remoteURL: self.configuration.privacyURL) }
            welcome.onDecision = { [weak self] adult in
                guard let self else { return }
                if adult { self.initialAdultConfirmation = true; self.showLogin() }
                else { let blocked = CompanionAgeViewController(blocked: true); blocked.onDecision = { [weak self] _ in self?.navigation.popViewController(animated: true) }; self.navigation.pushViewController(blocked, animated: true) }
            }
            controller = welcome
        case .signedIn, .deletionRecovery: return
        case .unavailable(let message):
            let status = AccountStatusViewController(message: message)
            status.onRetry = { [weak self] in
                guard let self else { return }
                Task { await self.store.restore() }
            }
            status.onLogout = { [weak self, weak status] in
                self?.stopPush()
                do { try self?.store.signOut() } catch { status?.showError(error) }
            }
            controller = status
        }
        if window.rootViewController !== navigation {
            navigation = UINavigationController(rootViewController: controller)
            window.rootViewController = navigation
        } else { navigation.setViewControllers([controller], animated: false) }
    }

    private func showLogin(notice: String? = nil) {
        let login = LoginViewController(store: store, notice: notice)
        login.onRegistration = { [weak self] challenge, password in
            guard let self else { return }
            let registration = RegistrationViewController(store: self.store, challenge: challenge, password: password)
            self.navigation.pushViewController(registration, animated: true)
        }
        login.onForgotPassword = { [weak self] in
            guard let self else { return }
            self.navigation.pushViewController(ForgotPasswordViewController(store: self.store), animated: true)
        }
        navigation.pushViewController(login, animated: true)
    }

    func open(url: URL) {
        guard let attempt = recoveryLifecycle.begin() else { return }
        stopPush()
        recoveryOperation = Task { [weak self] in
            guard let self else { return }
            do {
                _ = try RecoveryLink(url: url)
                if self.store.state == .signedOut { self.store.cancelPendingAuthentication() }
                try await self.store.prepareRecovery(url: url)
                guard self.recoveryLifecycle.isCurrent(attempt) else { return }
                guard let presenter = self.activePresenter else {
                    self.closeRecovery(attempt)
                    return
                }
                let reset = ResetPasswordViewController(store: self.store)
                let modal = UINavigationController(rootViewController: reset)
                modal.modalPresentationStyle = .fullScreen
                reset.onFinish = { [weak self] in self?.finishRecovery(attempt) }
                reset.onCancel = { [weak self] in self?.closeRecovery(attempt) }
                guard self.recoveryLifecycle.markPresented(attempt) else { return }
                self.recoveryController = modal
                presenter.present(modal, animated: true)
            } catch {
                guard self.recoveryLifecycle.isCurrent(attempt) else { return }
                self.closeRecovery(attempt)
                self.activePresenter?.communityError(error)
            }
        }
    }

    private var activePresenter: UIViewController? {
        func visible(_ controller: UIViewController?) -> UIViewController? {
            guard let controller else { return nil }
            if let presented = controller.presentedViewController { return visible(presented) }
            if let tabs = controller as? UITabBarController { return visible(tabs.selectedViewController) }
            if let navigation = controller as? UINavigationController { return visible(navigation.topViewController) }
            return controller
        }
        return visible(window.rootViewController)
    }

    private func closeRecovery(_ attempt: UUID) {
        guard recoveryLifecycle.end(attempt) else { return }
        let flushRoot = recoveryLifecycle.takeDeferredRootReplacement()
        recoveryOperation?.cancel()
        store.cancelRecovery()
        recoveryController?.dismiss(animated: !flushRoot)
        recoveryController = nil
        recoveryOperation = nil
        render(store.state)
    }

    private func invalidateRecoveryForRootReplacement() {
        guard recoveryLifecycle.invalidateForRootReplacement() else { return }
        recoveryOperation?.cancel()
        recoveryOperation = nil
        store.cancelRecovery()
        recoveryController?.dismiss(animated: false)
        recoveryController = nil
    }

    private func finishRecovery(_ attempt: UUID) {
        guard recoveryLifecycle.end(attempt) else { return }
        _ = recoveryLifecycle.takeDeferredRootReplacement()
        recoveryController?.dismiss(animated: false)
        recoveryController = nil
        recoveryOperation = nil
        do {
            try store.signOut()
            // signOut can leave an already-signed-out state unchanged, without a render callback.
            render(store.state)
            showLogin(notice: "Your password has been updated. Log in with your new password.")
        } catch {
            render(store.state)
            (navigation.topViewController as? FormViewController)?.showMessage(title: "Password updated", message: "Your password was saved. Please try logging out again before logging in with your new password.")
        }
    }
}
