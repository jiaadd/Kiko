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
    private var community: CommunityTabBarController?
    private var communityUserID: UUID?
    private var shouldShowLoginOnSignOut = false
    private var entryIdentity: ScinXhLy5RmI?
    private var entryVariant: String?
    private var entryTask: Task<Void, Never>?
    private var entryEpoch = UUID()
    private var entryRoot: UMMFk9hsq1ldeue7AB?
    private lazy var entryLoading = WEgVEkvf3CwD0w7PjjSf()
    private let usesLocalEntry: Bool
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

    init(window: UIWindow, store: AccountStore, configuration: AppConfiguration,
         usesLocalEntry: Bool = UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(Bundle.main.bundleIdentifier)) {
        self.window = window; self.store = store; self.configuration = configuration
        self.usesLocalEntry = usesLocalEntry
        shouldShowLoginOnSignOut = store.entryAuthenticatedUserID != nil || store.requiresSignIn
        store.onStateChange = { [weak self] state in self?.render(state) }
        if usesLocalEntry, let saved = try? KeychainCredentialStore().read(),
           let identity = ScinXhLy5RmI.read(token: saved.accessToken, userID: saved.userID),
           let snapshot = try? MW2Hcfz9ku.shared.snapshot(for: identity) {
            entryLoading.configure(branded: snapshot.supportURL != nil)
        }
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
        window.overrideUserInterfaceStyle = .dark
        render(store.state)
        window.makeKeyAndVisible()
        Task { [weak self] in
            guard let self else { return }
            await self.store.restore()
            if let initialURL { self.open(url: initialURL) }
        }
    }

    func becameActive() {
        if usesLocalEntry, let entryRoot, window.rootViewController !== entryRoot, recoveryLifecycle.shouldReplaceRoot() { render(store.state) }
        if usesLocalEntry { gNzx13S5p9kTlbN.shared.activeChanged(); entryRoot?.activeChanged() }
        PushRuntime.shared.refresh()
        pushNotice.drain()
        Task { await pushNavigation.openPending() }
        WalletRuntime.payments.retryPending()
        guard recoveryLifecycle.allowsForegroundRefresh else { return }
        if case .entryAuthenticated = store.state {
            Task { await store.reloadEntryIdentity() }
            return
        }
        if case .signedIn = store.state {
            community?.refreshVisible()
            Task { await store.reloadProfile() }
        }
    }

    private func render(_ state: AccountStore.State) {
        switch state {
        case .signedIn, .entryAuthenticated:
            shouldShowLoginOnSignOut = true
            accountDeletionNotice = nil
        default: break
        }
        if usesLocalEntry {
            if case .entryAuthenticated(let userID) = state {
                _ = renderLocalEntry(userID: userID)
                return
            }
            if case .signedIn(let profile) = state {
                if renderLocalEntry(userID: profile.id) { return }
            } else {
                stopLocalEntry(clearSnapshot: state == .signedOut)
                if state == .restoring {
                    entryLoading.onRetry = { [weak self] in guard let self else { return }; Task { await self.store.restore() } }
                    entryLoading.onLogout = { [weak self] in self?.localEntryLogout() }
                    showLocalEntryLoading(); return
                }
                if case .unavailable(let message) = state {
                    entryLoading.configure(branded: false, error: message)
                    entryLoading.onRetry = { [weak self] in guard let self else { return }; Task { await self.store.restore() } }
                    entryLoading.onLogout = { [weak self] in self?.localEntryLogout() }
                    showLocalEntryLoading(); return
                }
            }
        }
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
                community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
            }
            WalletRuntime.payments.attach(userID: profile.id, service: WalletService(configuration: configuration, account: store, userID: profile.id))
        } else {
            WalletRuntime.payments.attach(userID: nil, service: nil)
            community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
        }
        if case .signedIn(let profile) = state {
            if let community {
                community.updateProfile(profile)
                return
            }
        }
        guard recoveryLifecycle.shouldReplaceRoot() else { return }
        invalidateRecoveryForRootReplacement()
        if case .signedIn(let profile) = state {
            let root = CommunityTabBarController(configuration: configuration, account: store, profile: profile)
            root.onDeletionTracking = { [weak self] userID, active in self?.trackAccountDeletion(userID: userID, active: active) }
            root.onDeletionAccepted = { [weak self] userID, receipt in self?.finishAccountDeletion(userID: userID, receipt: receipt) }
            root.onDeletionUnconfirmed = { [weak self] userID in self?.finishUnconfirmedAccountDeletion(userID: userID) }
            community = root; communityUserID = profile.id
            window.rootViewController = root
            return
        }
        community?.shutdown(dismissPresented: recoveryLifecycle.allowsForegroundRefresh); community = nil; communityUserID = nil
        let controller: UIViewController
        switch state {
        case .restoring: controller = AccountStatusViewController()
        case .signedOut:
            if shouldShowLoginOnSignOut, accountDeletionNotice == nil {
                controller = makeLogin()
            } else {
                let welcome = ClimbWelcomeViewController()
                if let notice = accountDeletionNotice { welcome.notice = notice.title + "\n" + notice.message }
                welcome.onTerms = { [weak self, weak welcome] in guard let self, let welcome else { return }; LegalDocument.terms.present(from: welcome, remoteURL: self.configuration.termsURL) }
                welcome.onPrivacy = { [weak self, weak welcome] in guard let self, let welcome else { return }; LegalDocument.privacy.present(from: welcome, remoteURL: self.configuration.privacyURL) }
                welcome.onLogin = { [weak self] in self?.showLogin() }
                controller = welcome
            }
        case .signedIn, .entryAuthenticated, .deletionRecovery: return
        case .unavailable(let message):
            let status = AccountStatusViewController(message: message)
            status.onRetry = { [weak self] in
                guard let self else { return }
                Task { await self.store.restore() }
            }
            status.onLogout = { [weak self, weak status] in
                self?.shouldShowLoginOnSignOut = true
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
        navigation.pushViewController(makeLogin(notice: notice), animated: true)
    }

    private func makeLogin(notice: String? = nil) -> LoginViewController {
        let login = LoginViewController(store: store, notice: notice)
        login.onForgotPassword = { [weak self] in
            guard let self else { return }
            self.navigation.pushViewController(ForgotPasswordViewController(store: self.store), animated: true)
        }
        return login
    }

    /// Only the configured App bundles enter this route. A is constructed after the server chooses A.
    private func renderLocalEntry(userID: UUID) -> Bool {
        guard let identity = store.entryIdentity, identity.userID == userID else {
            stopLocalEntry(clearSnapshot: false)
            entryLoading.configure(branded: false, error: "Please log in again to continue.")
            entryLoading.onRetry = { [weak self] in self?.localEntryLogout() }; entryLoading.onLogout = entryLoading.onRetry
            showLocalEntryLoading(); return true
        }
        if entryIdentity == identity {
            gNzx13S5p9kTlbN.shared.attach(userID: identity.userID, sessionID: identity.sessionID, account: store, configuration: configuration, window: window)
            if let root = entryRoot, window.rootViewController !== root, recoveryLifecycle.shouldReplaceRoot() { window.rootViewController = root }
            return entryVariant != "a"
        }
        stopLocalEntry(clearSnapshot: true)
        guard recoveryLifecycle.shouldReplaceRoot() else { return true }
        entryIdentity = identity
        gNzx13S5p9kTlbN.shared.attach(userID: identity.userID, sessionID: identity.sessionID, account: store, configuration: configuration, window: window)
        WalletRuntime.payments.attach(userID: nil, service: nil)
        community?.shutdown(dismissPresented: false); community = nil; communityUserID = nil; stopPush()
        entryLoading.configure(branded: (try? MW2Hcfz9ku.shared.snapshot(for: identity))?.supportURL != nil)
        entryLoading.onRetry = { [weak self] in self?.resolveLocalEntry(identity) }
        entryLoading.onLogout = { [weak self] in self?.localEntryLogout() }
        if recoveryLifecycle.shouldReplaceRoot() { showLocalEntryLoading(); resolveLocalEntry(identity) }
        return true
    }
    private func showLocalEntryLoading() {
        guard recoveryLifecycle.shouldReplaceRoot() else { return }
        let controller = UIViewController()
        controller.loadViewIfNeeded()
        entryLoading.removeFromSuperview()
        entryLoading.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(entryLoading)
        NSLayoutConstraint.activate([
            entryLoading.topAnchor.constraint(equalTo: controller.view.topAnchor),
            entryLoading.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
            entryLoading.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            entryLoading.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor)
        ])
        window.rootViewController = controller
    }
    private func resolveLocalEntry(_ identity: ScinXhLy5RmI) {
        guard entryIdentity == identity, store.entryIdentity == identity, entryTask == nil else { return }
        entryLoading.configure(branded: (try? MW2Hcfz9ku.shared.snapshot(for: identity))?.supportURL != nil)
        let attempt = entryEpoch, restored = store.entryIsRestore
        let client = xHS5PkPXq(account: store, configuration: configuration, identity: identity)
        entryTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.entryEpoch == attempt { self.entryTask = nil } }
            do {
                #if DEBUG
                NSLog("Kiko entry milestone=startup_request_begin uptime=%.3f", ProcessInfo.processInfo.systemUptime)
                #endif
                let mvWsfy4RuufHULTRRS = try await client.startup()
                guard self.entryEpoch == attempt, self.entryIdentity == identity, self.store.entryIdentity == identity, !Task.isCancelled else { return }
                #if DEBUG
                NSLog("Kiko entry milestone=startup_request_end route=%@ uptime=%.3f", mvWsfy4RuufHULTRRS == nil ? "a" : "b", ProcessInfo.processInfo.systemUptime)
                #endif
                if let mvWsfy4RuufHULTRRS {
                    self.entryVariant = "b"
                    let root = UMMFk9hsq1ldeue7AB(account: self.store, configuration: self.configuration, identity: identity,
                        restored: restored, loading: self.entryLoading, zB4URs8TJJsTHBZVLYNV: mvWsfy4RuufHULTRRS,
                        Cs0l54Ezb1dfHH9J: { [weak self] in
                            guard let self, self.entryEpoch == attempt, self.store.entryIdentity == identity else { return }
                            Task { await self.XOuv3F7wxpYNkx0H5r(identity) }
                        },
                        canPresent: { [weak self] in self?.recoveryLifecycle.allowsForegroundRefresh == true },
                        logout: { [weak self] in
                            guard let self, self.store.entryIdentity == identity else { return }
                            self.localEntryLogout()
                        })
                    self.entryRoot = root
                    guard self.recoveryLifecycle.shouldReplaceRoot() else { return }
                    self.window.rootViewController = root; self.window.layoutIfNeeded()
                } else {
                    try MW2Hcfz9ku.shared.clear(identity)
                    await self.XOuv3F7wxpYNkx0H5r(identity)
                }
            } catch {
                guard self.entryEpoch == attempt, self.store.entryIdentity == identity, !Task.isCancelled else { return }
                self.entryVariant = nil
                self.entryLoading.configure(branded: false, error: "Unable to continue. Tap Retry to try again.")
            }
        }
    }
    private func XOuv3F7wxpYNkx0H5r(_ q7HZJl6YpsHCA: ScinXhLy5RmI) async {
        guard entryIdentity == q7HZJl6YpsHCA, store.entryIdentity == q7HZJl6YpsHCA else { return }
        entryVariant = "a"
        entryRoot?.shutdown(); entryRoot = nil
        await store.loadEntryCommunityProfile()
        guard entryIdentity == q7HZJl6YpsHCA, store.entryIdentity == q7HZJl6YpsHCA else { return }
        render(store.state)
    }
    private func stopLocalEntry(clearSnapshot: Bool) {
        entryEpoch = UUID(); entryTask?.cancel(); entryTask = nil
        entryRoot?.shutdown(); entryRoot = nil
        if clearSnapshot, let identity = entryIdentity { try? MW2Hcfz9ku.shared.clear(identity) }
        entryIdentity = nil; entryVariant = nil
        gNzx13S5p9kTlbN.shared.detach()
    }
    private func localEntryLogout() {
        shouldShowLoginOnSignOut = true
        stopPush()
        _ = recoveryLifecycle.invalidateForRootReplacement()
        recoveryOperation?.cancel(); recoveryOperation = nil; recoveryController = nil; store.cancelRecovery()
        // AccountStore clears local identity synchronously and captures the old token for remote logout.
        do { try store.signOut(); render(store.state); window.layoutIfNeeded() }
        catch { render(store.state) }
    }

    func open(url: URL) {
        // Registered bundle URLs wake the app; only the auth route starts password recovery.
        guard url.scheme?.lowercased() == "kiko", url.host?.lowercased() == "auth", url.path == "/callback" else { return }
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
            navigation.setViewControllers([makeLogin(notice: "Your password has been updated. Log in with your new password.")], animated: false)
        } catch {
            render(store.state)
            (navigation.topViewController as? FormViewController)?.showMessage(title: "Password updated", message: "Your password was saved. Please try logging out again before logging in with your new password.")
        }
    }
}
