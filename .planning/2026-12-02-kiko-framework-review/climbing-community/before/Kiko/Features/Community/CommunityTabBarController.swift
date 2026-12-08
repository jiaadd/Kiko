import SafariServices
import UIKit

final class CommunityTabBarController: PrototypeTabBarController {
    var onDeletionUnconfirmed: ((UUID) -> Void)?
    var onDeletionTracking: ((UUID, Bool) -> Void)?
    var onDeletionAccepted: ((UUID, AccountDeletionReceipt) -> Void)?
    private enum Tab: Int { case home, ai, post, news, me }
    private let configuration: AppConfiguration
    private let walletService: WalletService
    private let tripState: TripPlannerState
    private let support: SupportService
    private let service: CommunityService
    private let social: SocialService
    private let realtime: SocialRealtime
    private let account: AccountStore
    private let userID: UUID
    private let me: CommunityMeViewController
    private let home: VideoFeedViewController
    private let publish: PublishVideoViewController
    private let news: ConversationsViewController
    // UIKit may load the view during UITabBarController initialization.
    private lazy var router = SocialRouter(social: social, community: service, account: account)
    private var meNavigation: UINavigationController!
    private var ended = false
    private var summaryGeneration = 0
    private var summaryTask: Task<Void, Never>?
    private var identityTask: Task<Void, Never>?
    private var invalidationTask: Task<Void, Never>?
    private var queuedKinds: Set<SocialEventKind> = []
    private var observers: [NSObjectProtocol] = []

    init(configuration: AppConfiguration, account: AccountStore, profile: Profile) {
        let support = SupportService(configuration: configuration, account: account, userID: profile.id)
        self.support = support
        let service = CommunityService(configuration: configuration, account: account, support: support)
        let social = SocialService(configuration: configuration, account: account, userID: profile.id, support: support)
        walletService = WalletService(configuration: configuration, account: account, userID: profile.id)
        tripState = TripPlannerState(service: TripService(configuration: configuration, account: account, userID: profile.id))
        self.configuration = configuration
        self.service = service; self.social = social; self.account = account; userID = profile.id
        realtime = SocialRealtime(configuration: configuration, account: account, userID: profile.id)
        me = CommunityMeViewController(profile: profile, store: account, service: service)
        home = VideoFeedViewController(service: service); publish = PublishVideoViewController(service: service)
        news = ConversationsViewController(service: social)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        let homeNavigation = UINavigationController(rootViewController: home)
        let publishNavigation = UINavigationController(rootViewController: publish)
        let assistant = TravelAssistantViewController(service: AIService(configuration: configuration, account: account, userID: userID))
        assistant.onNeedsDiamonds = { [weak self] in self?.showWallet() }
        let aiNavigation = UINavigationController(rootViewController: assistant)
        assistant.onTripPlanner = { [weak self, weak aiNavigation] in guard let navigation = aiNavigation else { return }; self?.showTripPlanner(in: navigation) }
        let newsNavigation = UINavigationController(rootViewController: news)
        meNavigation = UINavigationController(rootViewController: me)
        for (navigation, title, icon) in [(homeNavigation, "Home", PrototypeTabIcon.Kind.home), (aiNavigation, "Ai", .ai), (publishNavigation, "", .post), (newsNavigation, "News", .news), (meNavigation!, "Me", .me)] {
            navigation.tabBarItem = UITabBarItem(title: title, image: PrototypeTabIcon.image(icon, selected: false), selectedImage: PrototypeTabIcon.image(icon, selected: true))
            if icon == .post { navigation.tabBarItem.accessibilityLabel = "Create a post"; navigation.tabBarItem.imageInsets = UIEdgeInsets(top: 0, left: 0, bottom: -4, right: 0) }
        }
        viewControllers = [homeNavigation, aiNavigation, publishNavigation, newsNavigation, meNavigation]
        let appearance = UITabBarAppearance(); appearance.configureWithOpaqueBackground(); appearance.backgroundColor = .black
        for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
            layout.normal.iconColor = .lightGray; layout.normal.titleTextAttributes = [.foregroundColor: UIColor.lightGray, .font: PrototypeUI.font(12, bold: true)]
            layout.selected.iconColor = PrototypeUI.sky; layout.selected.titleTextAttributes = [.foregroundColor: UIColor(red: 1, green: 0.95, blue: 0.82, alpha: 1), .font: PrototypeUI.font(12, bold: true)]
        }
        tabBar.standardAppearance = appearance; tabBar.scrollEdgeAppearance = appearance
        home.onPublish = { [weak self] in self?.selectedIndex = Tab.post.rawValue }
        home.onOpenVideo = { [weak self, weak home] id in if let home { self?.router.showVideo(id, from: home) } }
        home.onOpenProfile = { [weak self, weak home] in guard let self, let home else { return }; self.router.showProfile(self.userID, from: home) }
        publish.onNeedsDiamonds = { [weak self] in self?.showWallet() }
        publish.onSubmitted = { [weak self] in self?.showCollection(.mine) }
        me.onRecharge = { [weak self] in self?.showWallet() }
        me.onCollection = { [weak self] in self?.showCollection($0) }
        me.onProfile = { [weak self] in guard let self else { return }; self.router.showProfileEditor(from: self.me) }
        me.onFollowers = { [weak self] in guard let self else { return }; self.router.showPeople(.followers(self.userID), from: self.me) }
        me.onFollowing = { [weak self] in guard let self else { return }; self.router.showPeople(.following(self.userID), from: self.me) }
        me.onFriends = { [weak self] in guard let self else { return }; self.router.showPeople(.friends, from: self.me) }
        me.onRefreshIdentity = { [weak self] in self?.refreshIdentity() }
        me.onVideo = { [weak self] id in guard let self else { return }; self.router.showVideo(id, from: self.me) }
        me.onSettings = { [weak self] in self?.showSettings() }
        me.onMyTrips = { [weak self] in guard let self else { return }; self.showMyTrips(in: self.meNavigation) }
        news.onConversation = { [weak self, weak news] value in if let news { self?.router.showChat(value, from: news) } }
        news.onOpenNotifications = { [weak self, weak news] in if let news { self?.router.showNotifications(from: news) } }
        news.onOpenNotificationFilter = { [weak self, weak news] filter in if let news { self?.router.showNotifications(from: news, filter: filter) } }
        news.onActivitiesRead = { [weak self] in self?.refreshSummary() }
        router.onProfileUpdated = { [weak self] in self?.refreshIdentity() }
        router.onActivitiesRead = { [weak self] in self?.refreshSummary() }
        realtime.onEvent = { [weak self] kinds in self?.invalidate(kinds) }
        realtime.onConnected = { [weak self] in self?.invalidate(Set(SocialEventKind.allCases)) }
        observers.append(NotificationCenter.default.addObserver(forName: WalletPaymentEngine.confirmed, object: WalletRuntime.payments, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self, !self.ended else { return }; self.me.refreshCommunityScreen(); self.refreshVisible() }
        })
        observeLifecycle(); realtime.setActive(UIApplication.shared.applicationState == .active)
        refreshSummary(); refreshIdentity()
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    private func observeLifecycle() {
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.ended else { return }; self.realtime.setActive(false)
                self.invalidationTask?.cancel(); self.invalidationTask = nil
                self.summaryGeneration += 1; self.summaryTask?.cancel(); self.summaryTask = nil
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.ended else { return }
                self.realtime.setActive(true); self.refreshSummary(); self.refreshIdentity()
            }
        })
    }
    private func showTripPlanner(in navigation: UINavigationController) {
        guard !ended else { return }
        let controller = TripPlannerViewController(state: tripState)
        controller.onNeedsDiamonds = { [weak self] in self?.showWallet() }
        controller.onMyTrips = { [weak self, weak navigation] in guard let navigation else { return }; self?.showMyTrips(in: navigation) }
        controller.onOpenTrip = { [weak self, weak navigation] id in guard let self, let navigation, !self.ended else { return }; navigation.pushViewController(TripDetailViewController(service: self.tripState.service, tripID: id), animated: true) }
        navigation.pushViewController(controller, animated: true)
    }
    private func showMyTrips(in navigation: UINavigationController) {
        guard !ended else { return }
        let controller = MyTripsViewController(service: tripState.service)
        controller.onCreate = { [weak self, weak navigation] in guard let navigation else { return }; self?.showTripPlanner(in: navigation) }
        controller.onOpen = { [weak self, weak navigation] id in guard let self, let navigation, !self.ended else { return }; navigation.pushViewController(TripDetailViewController(service: self.tripState.service, tripID: id), animated: true) }
        navigation.pushViewController(controller, animated: true)
    }
    func updateProfile(_ profile: Profile) { guard !ended else { return }; me.updateProfile(profile); if isViewLoaded { refreshIdentity() } }
    func refreshVisible() {
        guard !ended else { return }; refreshSummary()
        guard let navigation = selectedViewController as? UINavigationController else { return }
        if let chat = navigation.topViewController as? ChatViewController, chat.isShowingPrivateImageViewer(in: self) {
            chat.refreshCommunityScreen(); return
        }
        guard presentedViewController == nil, navigation.presentedViewController == nil else { return }
        (navigation.topViewController as? CommunityScreenLifecycle)?.refreshCommunityScreen()
        if navigation.topViewController === me { refreshIdentity() }
    }
    private func invalidate(_ kinds: Set<SocialEventKind>) {
        guard !ended else { return }; queuedKinds.formUnion(kinds)
        guard invalidationTask == nil else { return }
        invalidationTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 400_000_000) } catch { return }
            guard let self, !self.ended else { return }
            let kinds = self.queuedKinds; self.queuedKinds = []; self.invalidationTask = nil
            self.refreshSummary()
            if kinds.contains(.profile) || kinds.contains(.social) { self.refreshIdentity() }
            guard UIApplication.shared.applicationState == .active,
                  let navigation = self.selectedViewController as? UINavigationController,
                  let top = navigation.topViewController, top !== self.publish else { return }
            if let chat = top as? ChatViewController, chat.isShowingPrivateImageViewer(in: self) {
                chat.refreshCommunityScreen(); return
            }
            guard self.presentedViewController == nil, navigation.presentedViewController == nil else { return }
            let businessChange = !kinds.isDisjoint(with: [.community, .social, .profile])
            let isCommunity = top is VideoFeedViewController || top is VideoDetailViewController || top is VideoCommentsViewController
            if !isCommunity || businessChange { (top as? CommunityScreenLifecycle)?.refreshCommunityScreen() }
        }
    }
    private func refreshSummary() {
        guard !ended, isViewLoaded else { return }; summaryGeneration += 1
        let epoch = summaryGeneration; summaryTask?.cancel()
        summaryTask = Task { [weak self] in
            guard let self else { return }
            do {
                let unread = try await self.social.unread()
                guard !self.ended, epoch == self.summaryGeneration, !Task.isCancelled else { return }
                let count = max(0, unread.messages) + max(0, unread.notifications)
                self.news.navigationController?.tabBarItem.badgeValue = count == 0 ? nil : count > 99 ? "99+" : String(count)
                self.synchronizePrototypeBar()
            } catch { /* Don't manufacture zero unread on a failed refresh. */ }
        }
    }
    private func refreshIdentity() {
        guard !ended else { return }; identityTask?.cancel()
        identityTask = Task { [weak self] in
            guard let self else { return }
            do {
                let profile = try await self.social.profile(self.userID)
                guard !self.ended, !Task.isCancelled else { return }
                self.me.updateSocialProfile(profile)
                self.home.updateIdentity(avatarURL: profile.avatarURL)
            } catch { /* Profile page offers retry. */ }
        }
    }
    private func showCollection(_ source: VideoCollectionSource) {
        guard !ended else { return }; selectedIndex = Tab.me.rawValue; meNavigation.popToRootViewController(animated: false)
        let list = VideoFeedViewController(service: service, source: source)
        list.onPublish = { [weak self] in self?.selectedIndex = Tab.post.rawValue }
        list.onOpenVideo = { [weak self, weak list] id in if let list { self?.router.showVideo(id, from: list) } }
        meNavigation.pushViewController(list, animated: true)
    }
    private func showWallet() {
        guard !ended else { return }; selectedIndex = Tab.me.rawValue
        meNavigation.popToRootViewController(animated: false)
        meNavigation.pushViewController(WalletViewController(service: walletService), animated: true)
    }
    private func showSettings() {
        guard !ended else { return }; let settings = SettingsViewController()
        settings.hidesBottomBarWhenPushed = true
        settings.onNotifications = { [weak settings] in settings?.navigationController?.pushViewController(PushNotificationsViewController(), animated: true) }
        settings.onProfile = { [weak self, weak settings] in guard let self, let settings else { return }; self.router.showProfileEditor(from: settings) }
        settings.onBlacklist = { [weak self, weak settings] in if let settings { self?.router.showPeople(.blocked, from: settings) } }
        settings.onLogout = { [weak self, weak settings] in
            guard let self, let settings else { return }
            let alert = UIAlertController(title: "Log out of Kiko?", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Log out", style: .destructive) { [weak self, weak settings] _ in
                do { try self?.account.signOut() } catch { settings?.communityError(error) }
            })
            settings.present(alert, animated: true)
        }
        settings.onSupport = { [weak self] in guard let self, !self.ended else { return }; self.meNavigation.pushViewController(HelpSupportViewController(service: self.support), animated: true) }
        settings.onPrivacy = { [weak self, weak settings] in if let settings { self?.showLegal(.privacy, url: self?.configuration.privacyURL, from: settings) } }
        settings.onTerms = { [weak self, weak settings] in if let settings { self?.showLegal(.terms, url: self?.configuration.termsURL, from: settings) } }
        settings.onDeleteAccount = { [weak self] in
            guard let self, !self.ended else { return }
            let deletion = AccountDeletionService(configuration: self.configuration, account: self.account, userID: self.userID)
            let screen = AccountDeletionViewController(service: deletion, track: { [weak self] active in
                guard let self else { return }; self.onDeletionTracking?(self.userID, active)
            }, accepted: { [weak self] receipt in
                guard let self, !self.ended else { return }; self.onDeletionAccepted?(self.userID, receipt)
            }, unconfirmed: { [weak self] in
                guard let self, !self.ended else { return }; self.onDeletionUnconfirmed?(self.userID)
            })
            screen.hidesBottomBarWhenPushed = true
            self.meNavigation.pushViewController(screen, animated: true)
        }
        meNavigation.pushViewController(settings, animated: true)
    }
    var pushIsSafe: Bool {
        guard !ended, UIApplication.shared.applicationState == .active,
              isViewLoaded, let window = view.window, !window.isHidden,
              window.rootViewController === self, presentedViewController == nil,
              let navigation = selectedViewController as? UINavigationController,
              navigation.presentedViewController == nil, let top = navigation.topViewController,
              top.presentedViewController == nil, top.viewIfLoaded?.window === window,
              !top.isBeingDismissed, navigation.transitionCoordinator == nil else { return false }
        return true
    }
    func routePush(_ target: PushTarget, allowRoute: @escaping () -> Bool) async throws {
        guard pushIsSafe, allowRoute(), let navigation = selectedViewController as? UINavigationController,
              let source = navigation.topViewController else { throw AccountError.superseded }
        try await PushNavigation.route(target, navigation: navigation, router: router,
            conversation: { [social] id in try await social.messages(id, cursor: nil).conversation },
            allowRoute: { [weak self, weak navigation, weak source] in
                allowRoute() && self?.pushIsSafe == true && self?.selectedViewController === navigation && navigation?.topViewController === source
            })
    }

    func pushNewsNotice() {
        guard pushIsSafe, let navigation = selectedViewController as? UINavigationController else { return }
        navigation.topViewController?.communityNotice("Notifications", "Open News to view your notifications.")
    }
    func pushUnavailable() {
        guard pushIsSafe, let navigation = selectedViewController as? UINavigationController else { return }
        navigation.topViewController?.communityNotice("Notification unavailable", "This notification is no longer available.")
    }
    private func showLegal(_ document: LegalDocument, url: URL?, from source: UIViewController) {
        guard !ended else { return }
        document.present(from: source, remoteURL: url)
    }
    func shutdown(dismissPresented: Bool = true) {
        guard !ended else { return }; ended = true; prototypeNavigationEnabled = false; support.end(); realtime.end(); router.end(); summaryGeneration += 1
        summaryTask?.cancel(); identityTask?.cancel(); invalidationTask?.cancel()
        summaryTask = nil; identityTask = nil; invalidationTask = nil; queuedKinds = []
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = []
        func clear(_ controller: UIViewController) {
            if let presented = controller.presentedViewController { clear(presented) }
            controller.children.forEach(clear); (controller as? CommunityScreenLifecycle)?.endCommunitySession()
        }
        clear(self); tripState.end(); publish.endCommunitySession(); news.endCommunitySession(); me.endCommunitySession()
        news.navigationController?.tabBarItem.badgeValue = nil; synchronizePrototypeBar(); if dismissPresented { dismiss(animated: false) }
    }
}

/// Keeps UIKit tab ownership, selectedIndex routes and each navigation stack intact.
/// Only the visible bar is custom; no private UIKit subviews or compatibility flags.
class PrototypeTabBarController: UITabBarController, UINavigationControllerDelegate {
    let prototypeBar = PrototypeBottomBar()
    var prototypeNavigationEnabled = true {
        didSet { prototypeBar.isUserInteractionEnabled = prototypeNavigationEnabled }
    }
    private var installedPrototypeBar = false
    override var selectedIndex: Int { didSet { synchronizePrototypeBar() } }
    override var selectedViewController: UIViewController? { didSet { synchronizePrototypeBar() } }
    override var viewControllers: [UIViewController]? {
        didSet {
            guard installedPrototypeBar else { return }
            viewControllers?.compactMap { $0 as? UINavigationController }.forEach { $0.delegate = self }
            synchronizePrototypeBar()
        }
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        installedPrototypeBar = true
        if #available(iOS 18.0, *) { setTabBarHidden(true, animated: false) }
        else { tabBar.isHidden = true }
        view.addSubview(prototypeBar)
        prototypeBar.onSelect = { [weak self] index in
            guard let self, self.prototypeNavigationEnabled, index < (self.viewControllers?.count ?? 0) else { return }
            self.selectedIndex = index
        }
        viewControllers?.compactMap { $0 as? UINavigationController }.forEach { $0.delegate = self }
        synchronizePrototypeBar()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        synchronizePrototypeBar()
        let height = prototypeBar.contentHeight + view.safeAreaInsets.bottom
        prototypeBar.frame = CGRect(x: 0, y: view.bounds.height - height, width: view.bounds.width, height: height)
        view.bringSubviewToFront(prototypeBar)
    }
    func synchronizePrototypeBar() {
        // UIKit can invoke selection setters before subclass initialization is finished.
        guard installedPrototypeBar else { return }
        let navigation = selectedViewController as? UINavigationController
        let hidden = navigation?.viewControllers.dropFirst().contains(where: { $0.hidesBottomBarWhenPushed }) ?? false
        prototypeBar.isHidden = hidden
        for case let child as UINavigationController in viewControllers ?? [] {
            let inset: CGFloat = child === navigation && !hidden ? prototypeBar.contentHeight : 0
            if child.additionalSafeAreaInsets.bottom != inset { child.additionalSafeAreaInsets.bottom = inset }
        }
        prototypeBar.render(selectedIndex: selectedIndex, badges: (viewControllers ?? []).map { $0.tabBarItem.badgeValue })
    }
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        synchronizePrototypeBar()
    }
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        synchronizePrototypeBar()
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { synchronizePrototypeBar() }
    }
}

final class PrototypeBottomBar: UIView {
    private(set) var buttons: [UIButton] = []
    var onSelect: ((Int) -> Void)?
    var contentHeight: CGFloat { traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 80 : 64 }
    private let stack = UIStackView()
    private var lastRenderKey: String?
    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = .black
        let titles = ["Home", "Ai", "", "News", "Me"]
        for index in titles.indices {
            let button = UIButton(type: .custom)
            button.accessibilityLabel = index == 2 ? "Create a post" : titles[index]
            button.accessibilityIdentifier = "kiko.tab.\(index)"
            button.addAction(UIAction { [weak self] _ in self?.onSelect?(index) }, for: .touchUpInside)
            buttons.append(button); stack.addArrangedSubview(button)
        }
        stack.distribution = .fillEqually; stack.alignment = .fill
        addSubview(stack)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        stack.frame = CGRect(x: safeAreaInsets.left, y: 0, width: bounds.width - safeAreaInsets.left - safeAreaInsets.right, height: contentHeight)
        stack.layoutIfNeeded()
        for button in buttons {
            if let badge = button.viewWithTag(901) { badge.frame.origin.x = max(0, button.bounds.midX + 6) }
        }
    }
    func render(selectedIndex: Int, badges: [String?]) {
        let key = "\(selectedIndex)|\(badges)|\(traitCollection.preferredContentSizeCategory.rawValue)"
        guard key != lastRenderKey else { return }; lastRenderKey = key
        let kinds: [PrototypeTabIcon.Kind] = [.home, .ai, .post, .news, .me]
        let titles = ["Home", "Ai", "", "News", "Me"]
        for (index, button) in buttons.enumerated() {
            let selected = index == selectedIndex
            var config = UIButton.Configuration.plain()
            config.title = titles[index]; config.image = PrototypeTabIcon.image(kinds[index], selected: selected)
            config.imagePlacement = .top; config.imagePadding = 2
            // iOS 26 gives selected plain buttons a tinted plate by default.
            // Selection belongs to the original icon/text on this black band.
            config.background = UIBackgroundConfiguration.clear()
            config.background.backgroundColor = .clear
            config.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in .clear }
            config.contentInsets = .init(top: 6, leading: 0, bottom: 4, trailing: 0)
            config.baseForegroundColor = selected ? UIColor(red: 1, green: 0.95, blue: 0.82, alpha: 1) : .lightGray
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var result = attributes
                result.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: PrototypeUI.font(12, bold: true), maximumPointSize: 18)
                return result
            }
            button.configuration = config; button.isSelected = selected
            button.accessibilityTraits = selected ? [.button, .selected] : [.button]
            let badge = index < badges.count ? badges[index] : nil
            button.accessibilityValue = badge.map { "\($0) unread" }
            // Badge is native text, never inferred from displayed feed contents.
            button.viewWithTag(901)?.removeFromSuperview()
            if let badge {
                let label = UILabel(); label.tag = 901; label.text = badge; label.font = .boldSystemFont(ofSize: 11)
                label.textColor = .white; label.backgroundColor = .systemRed; label.textAlignment = .center
                label.layer.cornerRadius = 9; label.clipsToBounds = true; label.isAccessibilityElement = false
                label.frame = CGRect(x: max(0, button.bounds.midX + 6), y: 2, width: max(20, CGFloat(badge.count) * 8), height: 18)
                button.addSubview(label)
            }
        }
    }
}
