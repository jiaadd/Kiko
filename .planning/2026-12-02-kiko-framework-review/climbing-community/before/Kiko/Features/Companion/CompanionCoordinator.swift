import UIKit

@MainActor
final class CompanionCoordinator {
    let navigation = UINavigationController()
    let state: CompanionState
    private let configuration: AppConfiguration
    private let account: AccountStore
    private var profileValue: Profile
    private var operation: Task<Void, Never>?
    private var ended = false
    private let initialAdultConfirmation: Bool
    var onDeletionTracking: ((UUID, Bool) -> Void)?
    var onDeletionAccepted: ((UUID, AccountDeletionReceipt) -> Void)?
    var onDeletionUnconfirmed: ((UUID) -> Void)?
    init(configuration: AppConfiguration, account: AccountStore, profile: Profile, adultConfirmed: Bool = false) {
        self.configuration = configuration; self.account = account; profileValue = profile; initialAdultConfirmation = adultConfirmed
        state = CompanionState(service: CompanionService(configuration: configuration, account: account, userID: profile.id))
        navigation.navigationBar.tintColor = CompanionUI.text
        let appearance = UINavigationBarAppearance(); appearance.configureWithTransparentBackground(); appearance.titleTextAttributes = [.foregroundColor: CompanionUI.text]
        navigation.navigationBar.standardAppearance = appearance; navigation.navigationBar.scrollEdgeAppearance = appearance
        state.onSettings = { [weak self] value in guard let self, !self.ended else { return }; CompanionUI.style(value.appearance, on: self.navigation.viewIfLoaded?.window) }
    }
    func start() { bootstrap() }
    func updateProfile(_ profile: Profile) { guard profile.id == profileValue.id else { return }; profileValue = profile }
    private func loading(_ text: String) -> CompanionScreen {
        let screen = CompanionScreen(); screen.title = "Kiko"; screen.loadViewIfNeeded(); screen.content.addArrangedSubview(CompanionUI.label(text, size: 24, bold: true)); navigation.setViewControllers([screen], animated: false); return screen
    }
    private func bootstrap() {
        operation?.cancel(); let screen = loading("Getting your companion ready…")
        operation = Task { [weak self, weak screen] in
            guard let self else { return }
            do {
                self.state.accept(try await self.state.service.bootstrap()); guard !self.ended else { return }
                if self.state.settings?.ageState == nil, self.state.settings?.appearance == "system" {
                    try await self.state.save(["appearance": "dark"]); guard !self.ended else { return }
                }
                if self.state.settings?.ageState == nil && self.initialAdultConfirmation {
                    let value: CompanionSettingsResult = try await self.state.service.call("age", ["is_adult": true]); self.state.acceptSettings(value.settings)
                }
                self.routeEntry()
            } catch is CancellationError {} catch {
                guard !self.ended, let screen, self.navigation.topViewController === screen else { return }
                screen.content.addArrangedSubview(CompanionUI.label(error.localizedDescription))
                screen.row("Try again", symbol: "arrow.clockwise") { [weak self] in self?.bootstrap() }
                screen.row("Account", symbol: "person") { [weak self] in self?.showAccount() }
                screen.row("Log out") { [weak self] in self?.logout() }
            }
        }
    }
    private func routeEntry() {
        guard !ended, let settings = state.settings else { return }
        CompanionUI.style(settings.appearance, on: navigation.viewIfLoaded?.window)
        if settings.ageState != true {
            let age = CompanionAgeViewController(blocked: settings.ageState == false)
            age.onTerms = { [weak self] in self?.legal(.terms) }; age.onPrivacy = { [weak self] in self?.legal(.privacy) }
            age.onDecision = { [weak self, weak age] adult in
                guard let self, !self.ended else { return }
                if settings.ageState == false { self.logout(); return }
                age?.task {
                    let value: CompanionSettingsResult = try await self.state.service.call("age", ["is_adult": adult]); self.state.acceptSettings(value.settings); self.routeEntry()
                }
            }; navigation.setViewControllers([age], animated: false)
        } else if settings.consentVersion != "companion-v1" { consent(initial: true) }
        else if settings.roleId == nil { chooseRole(initial: true) }
        else { openChatRoot() }
    }
    func consent(initial: Bool = false) {
        guard !ended else { return }
        let screen = CompanionConsentViewController()
        screen.onPrivacy = { [weak self] in self?.legal(.privacy) }
        screen.onDecision = { [weak self, weak screen] accept in
            guard let self else { return }
            if !accept { if initial { self.navigation.setViewControllers([CompanionAccountViewController(coordinator: self)], animated: true) } else { self.navigation.popViewController(animated: true) }; return }
            screen?.task {
                let value: CompanionSettingsResult = try await self.state.service.call("consent", ["accept": true, "version": "companion-v1"])
                self.state.acceptSettings(value.settings); guard !self.ended else { return }
                if CompanionNavigationDecision.requiresEntryRouting(initial: initial, hasRole: self.state.settings?.roleId != nil, hasChatRoot: self.navigation.viewControllers.contains { $0 is CompanionChatViewController }) { self.routeEntry() } else { self.navigation.popViewController(animated: true) }
            }
        }
        if initial { navigation.setViewControllers([screen], animated: false) } else { navigation.pushViewController(screen, animated: true) }
    }
    func chooseRole(initial: Bool = false) {
        guard !ended, !state.roles.isEmpty else { return }
        let screen = CompanionRoleViewController(roles: state.roles, selected: state.settings?.roleId)
        screen.onBack = { [weak self] in guard let self else { return }; if initial { self.consent(initial: true) } else { self.navigation.popViewController(animated: true) } }
        screen.onSelect = { [weak self, weak screen] role, finish in
            guard let self, !self.ended else { finish(false); return }
            self.operation = Task { [weak self, weak screen] in
                guard let self else { return }
                do {
                    var changes: [String: Any] = ["role_id": role.id]
                    if self.state.settings?.displayName.isEmpty == true { changes["display_name"] = self.profileValue.displayName; changes["time_zone"] = TimeZone.current.identifier }
                    try await self.state.save(changes); guard !self.ended else { return }; finish(true)
                    if CompanionNavigationDecision.requiresEntryRouting(initial: initial, hasRole: self.state.settings?.roleId != nil, hasChatRoot: self.navigation.viewControllers.contains { $0 is CompanionChatViewController }) { self.routeEntry() }
                    else { self.navigation.popViewController(animated: true) }
                } catch { finish(false); guard !self.ended, let screen else { return }; let a = UIAlertController(title: "Couldn't choose companion", message: error.localizedDescription, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); screen.present(a, animated: true) }
            }
        }
        if initial { navigation.setViewControllers([screen], animated: true) } else { navigation.pushViewController(screen, animated: true) }
    }
    private func openChatRoot() {
        guard !ended else { return }; let chat = CompanionChatViewController(state: state)
        chat.onAccount = { [weak self] in self?.showAccount() }; chat.onRole = { [weak self] in self?.chooseRole() }
        chat.onHistory = { [weak self] in self?.history() }; chat.onPhotos = { [weak self] in self?.photos(ask: true) }; chat.onWallet = { [weak self] in self?.wallet() }
        navigation.setViewControllers([chat], animated: true)
    }
    func showAccount() { guard !ended else { return }; navigation.pushViewController(CompanionAccountViewController(coordinator: self), animated: true) }
    func guide() { guard !ended else { return }; navigation.pushViewController(CompanionGuideViewController(), animated: true) }
    func looks() {
        guard !ended else { return }; let screen = CompanionLooksViewController(state: state)
        screen.onFace = { [weak self] in self?.chooseRole() }; screen.onManner = { [weak self] in self?.personality() }
        navigation.pushViewController(screen, animated: true)
    }
    func personality() {
        guard !ended else { return }; let screen = CompanionPersonalityViewController(state: state)
        screen.onFace = { [weak self] in self?.chooseRole() }; navigation.pushViewController(screen, animated: true)
    }
    func profile() { guard !ended else { return }; navigation.pushViewController(CompanionProfileViewController(state: state), animated: true) }
    func appearance() { guard !ended else { return }; navigation.pushViewController(CompanionAppearanceViewController(state: state), animated: true) }
    func memories() { guard !ended else { return }; navigation.pushViewController(CompanionMemoriesViewController(state: state), animated: true) }
    func history() { guard !ended else { return }; let vc = CompanionHistoryViewController(state: state); vc.onOpen = { [weak self] in guard let self else { return }; if let chat = self.navigation.viewControllers.first(where: { $0 is CompanionChatViewController }) { self.navigation.popToViewController(chat, animated: true) } else { self.openChatRoot() } }; navigation.pushViewController(vc, animated: true) }
    func photos(ask: Bool = false) {
        guard !ended else { return }; let screen = CompanionPhotosViewController(state: state, ask: ask)
        if ask {
            let sheet = CompanionSheetNavigationController(rootViewController: screen); sheet.overrideUserInterfaceStyle = .light
            sheet.modalPresentationStyle = .pageSheet; sheet.sheetPresentationController?.detents = [.large()]; sheet.sheetPresentationController?.prefersGrabberVisible = true
            screen.onWallet = { [weak self, weak sheet] in sheet?.dismiss(animated: true) { [weak self] in self?.wallet() } }
            navigation.present(sheet, animated: true)
        } else {
            screen.onWallet = { [weak self] in self?.wallet() }; navigation.pushViewController(screen, animated: true)
        }
    }
    func wallet() {
        guard !ended else { return }; let service = WalletService(configuration: configuration, account: account, userID: profileValue.id)
        navigation.pushViewController(WalletViewController(service: service), animated: true)
    }
    func privacy() {
        guard !ended else { return }; let vc = CompanionPrivacyViewController(state: state)
        vc.onReview = { [weak self] in self?.consent() }; vc.onHistory = { [weak self] in self?.history() }; vc.onMemories = { [weak self] in self?.memories() }; vc.onPolicy = { [weak self] in self?.legal(.privacy) }; navigation.pushViewController(vc, animated: true)
    }
    func legal(_ document: LegalDocument) { guard !ended, let top = navigation.topViewController else { return }; document.present(from: top, remoteURL: document == .privacy ? configuration.privacyURL : configuration.termsURL) }
    func support() {
        guard !ended else { return }; let vc = CompanionScreen(); vc.title = "Help & Support"; vc.loadViewIfNeeded()
        vc.content.addArrangedSubview(CompanionUI.label("We're here to help", size: 28, bold: true)); vc.note("Contact yhxy@kiko.com for account, billing, privacy or content concerns. Include a short description and your account ID, and avoid sending your password or private chat content.")
        vc.row("Email yhxy@kiko.com", symbol: "envelope") { UIApplication.shared.open(URL(string: "mailto:yhxy@kiko.com")!) }
        vc.row("How to use Kiko", symbol: "sparkles") { [weak self] in self?.guide() }
        vc.row("Privacy & Data", symbol: "hand.raised") { [weak self] in self?.privacy() }; navigation.pushViewController(vc, animated: true)
    }
    func signInInfo() {
        guard !ended else { return }; let vc = CompanionScreen(); vc.title = "Sign-in information"; vc.loadViewIfNeeded(); let text = CompanionUI.label("Loading sign-in information…"); vc.content.addArrangedSubview(text)
        vc.note("Kiko uses email and password. New email addresses continue to registration, where you confirm your password.")
        vc.row("Reset password", symbol: "key") { [weak self, weak vc] in guard let self, let vc else { return }; vc.navigationController?.pushViewController(ForgotPasswordViewController(store: self.account), animated: true) }
        vc.task { [weak self, weak vc] in guard let self, let vc else { return }; let user = try await self.account.authorized { try await AccountAPI(configuration: self.configuration).user(accessToken: $0) }; guard !vc.ended else { return }; text.text = "Email: \(user.email ?? "Unavailable")\nAccount ID: \(self.profileValue.id.uuidString.lowercased())" }
        navigation.pushViewController(vc, animated: true)
    }
    func deleteAccount() {
        guard !ended else { return }; let id = profileValue.id
        let service = AccountDeletionService(configuration: configuration, account: account, userID: id)
        let vc = AccountDeletionViewController(service: service, track: { [weak self] active in self?.onDeletionTracking?(id, active) }, accepted: { [weak self] receipt in self?.onDeletionAccepted?(id, receipt) }, unconfirmed: { [weak self] in self?.onDeletionUnconfirmed?(id) }); navigation.pushViewController(vc, animated: true)
    }
    func logout() { guard !ended else { return }; do { try account.signOut() } catch { (navigation.topViewController as? CompanionScreen)?.fail(error) } }
    func refreshVisible() {
        guard !ended else { return }; (navigation.topViewController as? CommunityScreenLifecycle)?.refreshCommunityScreen()
    }
    func shutdown(dismissPresented: Bool = true) {
        guard !ended else { return }; ended = true; operation?.cancel(); operation = nil
        for vc in navigation.viewControllers { (vc as? CommunityScreenLifecycle)?.endCommunitySession() }
        if dismissPresented { navigation.dismiss(animated: false) }; state.shutdown(); navigation.viewIfLoaded?.window?.overrideUserInterfaceStyle = .unspecified
    }
    deinit { operation?.cancel() }
}
