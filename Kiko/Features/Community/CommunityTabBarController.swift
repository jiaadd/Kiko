import SafariServices
import UIKit

final class CommunityTabBarController: PrototypeTabBarController {
    var onDeletionUnconfirmed: ((UUID) -> Void)?
    var onDeletionTracking: ((UUID, Bool) -> Void)?
    var onDeletionAccepted: ((UUID, AccountDeletionReceipt) -> Void)?
    private enum Tab: Int { case home, news, me }
    private let configuration: AppConfiguration
    private let walletService: WalletService
    private let climbing: ClimbService
    private let support: SupportService
    private let service: CommunityService
    private let social: SocialService
    private let realtime: SocialRealtime
    private let account: AccountStore
    private let userID: UUID
    private let me: ClimbProfileViewController
    private let home: ClimbHomeViewController
    private var publish: PublishVideoViewController?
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
        let climbing = ClimbService(community: service); self.climbing = climbing
        self.configuration = configuration
        self.service = service; self.social = social; self.account = account; userID = profile.id
        realtime = SocialRealtime(configuration: configuration, account: account, userID: profile.id)
        me = ClimbProfileViewController(service: social, climbing: climbing, authorID: profile.id)
        home = ClimbHomeViewController(service: climbing)
        news = ConversationsViewController(service: social)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); overrideUserInterfaceStyle = .dark
        let homeNavigation = UINavigationController(rootViewController: home)
        let newsNavigation = UINavigationController(rootViewController: news)
        meNavigation = UINavigationController(rootViewController: me)
        for (navigation, title) in [(homeNavigation, "Home"), (newsNavigation, "Message"), (meNavigation!, "Me")] {
            ClimbUI.configureNavigation(navigation); navigation.tabBarItem = UITabBarItem(title: title, image: nil, selectedImage: nil)
        }
        viewControllers = [homeNavigation, newsNavigation, meNavigation]
        wire(home)
        home.onGuides = { [weak self, weak homeNavigation] videos in guard let self, !self.ended, let navigation = homeNavigation else { return }; let page = ClimbGuideViewController(service: self.climbing, videoList: videos); page.hidesBottomBarWhenPushed = true; navigation.pushViewController(page, animated: true) }
        home.onTopics = { [weak self, weak homeNavigation] in
            guard let self, !self.ended, let navigation = homeNavigation else { return }
            let page = ClimbTopicsViewController(service: self.climbing); page.hidesBottomBarWhenPushed = true
            page.onTopic = { [weak self, weak page] topic in guard let self, let page else { return }; self.openTopic(topic, from: page) }; navigation.pushViewController(page, animated: true)
        }
        home.onTopic = { [weak self, weak home] topic in if let home { self?.openTopic(topic, from: home) } }
        me.onRecharge = { [weak self] in self?.showWallet() }
        me.onSaved = { [weak self] in self?.showCollection(.saved) }
        me.onEdit = { [weak self] in guard let self else { return }; self.router.showProfileEditor(from: self.me) }
        me.onPeople = { [weak self] kind in guard let self else { return }; self.router.showPeople(kind, from: self.me) }
        me.onVideo = { [weak self] id in guard let self else { return }; self.router.showVideo(id, from: self.me) }
        me.onSettings = { [weak self] in self?.showSettings() }
        news.onConversation = { [weak self, weak news] value in if let news { self?.router.showChat(value, from: news) } }
        news.onOpenNotifications = { [weak self, weak news] in if let news { self?.router.showNotifications(from: news) } }
        news.onOpenNotificationFilter = { [weak self, weak news] filter in if let news { self?.router.showNotifications(from: news, filter: filter) } }
        news.onActivitiesRead = { [weak self] in self?.refreshSummary() }
        news.onFriends = { [weak self, weak news] in if let news { self?.router.showPeople(.friends, from: news) } }
        news.onNotification = { [weak self, weak news] item in
            guard let self, let news, !self.ended else { return }
            if let id = item.videoID { self.router.showVideo(id, from: news) }
            else if let actor = item.actor { self.router.showProfile(actor.id, from: news) }
            else { self.router.showNotifications(from: news, filter: "system") }
        }
        router.onProfileUpdated = { [weak self] in self?.refreshIdentity() }
        router.onOpenSelfProfile = { [weak self] in guard let self, !self.ended else { return }; self.selectedIndex = Tab.me.rawValue; self.meNavigation.popToRootViewController(animated: false); self.me.refreshCommunityScreen() }
        router.onActivitiesRead = { [weak self] in self?.refreshSummary() }
        realtime.onEvent = { [weak self] kinds in self?.invalidate(kinds) }
        realtime.onConnected = { [weak self] in self?.invalidate(Set(SocialEventKind.allCases)) }
        observers.append(NotificationCenter.default.addObserver(forName: WalletPaymentEngine.confirmed, object: WalletRuntime.payments, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self, !self.ended else { return }; self.me.refreshCommunityScreen(); self.refreshVisible() }
        })
        observeLifecycle(); realtime.setActive(UIApplication.shared.applicationState == .active)
        refreshSummary(); refreshIdentity()
    }
    private func wire(_ feed: ClimbHomeViewController) {
        feed.onPublish = { [weak self, weak feed] topic in if let feed { self?.showPublisher(topic: topic, from: feed) } }
        feed.onPost = { [weak self, weak feed] id in if let feed { self?.router.showVideo(id, from: feed) } }
        feed.onProfile = { [weak self, weak feed] id in if let feed { self?.router.showProfile(id, from: feed) } }
    }
    private func openTopic(_ topic: ClimbTopic, from source: UIViewController) {
        guard !ended else { return }; let page = ClimbHomeViewController(service: climbing, topic: topic); page.hidesBottomBarWhenPushed = true; wire(page); source.navigationController?.pushViewController(page, animated: true)
    }
    private func showPublisher(topic: String?, from source: UIViewController) {
        guard !ended, let navigation = source.navigationController else { return }
        let page = PublishVideoViewController(service: service); page.topicID = topic; page.hidesBottomBarWhenPushed = true; publish = page
        page.onNeedsDiamonds = { [weak self] in self?.showWallet() }
        page.onSubmitted = { [weak self, weak navigation] in guard let self, !self.ended else { return }; navigation?.popToRootViewController(animated: false); self.home.refreshCommunityScreen(); self.me.refreshCommunityScreen(); self.showCollection(.mine) }
        navigation.pushViewController(page, animated: true)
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
            if let chat = top as? ChatViewController {
                let privacyChange = !kinds.isDisjoint(with: [.social, .profile])
                if chat.isShowingPrivateImageViewer(in: self) || (self.presentedViewController == nil && navigation.presentedViewController == nil) {
                    if privacyChange { chat.refreshCommunityScreen() }
                    else if kinds.contains(.messages) { chat.refreshMessages() }
                }
                return
            }
            guard self.presentedViewController == nil, navigation.presentedViewController == nil else { return }
            if let inbox = top as? ConversationsViewController {
                if !kinds.isDisjoint(with: [.social, .profile]) { inbox.refreshAfterAccessChange() }
                else if !kinds.isDisjoint(with: [.messages, .notifications]) { inbox.refreshCommunityScreen() }
                return
            }
            if let feed = top as? ClimbHomeViewController, kinds.contains(.community), kinds.isDisjoint(with: [.social, .profile]) {
                feed.refreshVisiblePosts(); return
            }
            let businessChange = !kinds.isDisjoint(with: [.community, .social, .profile])
            let isCommunity = top is ClimbHomeViewController || top is ClimbPostDetailViewController || top is ClimbProfileViewController || top is VideoCommentsViewController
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
                
            } catch { /* Profile page offers retry. */ }
        }
    }
    private func showCollection(_ source: VideoCollectionSource) {
        guard !ended else { return }; selectedIndex = Tab.me.rawValue
        let list = ClimbHomeViewController(service: climbing, source: source == .mine ? "mine" : "saved"); list.hidesBottomBarWhenPushed = true; wire(list)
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
        settings.onBlacklist = { [weak self, weak settings] in if let settings { self?.router.showPeople(.blocked, from: settings) } }
        settings.onLogout = { [weak self, weak settings] in
            guard let self, !self.ended, let settings, settings.presentedViewController == nil else { return }
            let alert = UIAlertController(title: "Log out of Kiko?", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Log out", style: .destructive) { [weak self, weak settings] _ in
                guard let self, !self.ended, self.account.entryAuthenticatedUserID == self.userID else { return }
                do { try self.account.signOut() } catch { settings?.communityError(error) }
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
        navigation.topViewController?.communityNotice("Notifications", "Open Message to view your notifications.")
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
        clear(self); publish?.endCommunitySession(); news.endCommunitySession(); me.endCommunitySession()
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
    var contentHeight: CGFloat { traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 76 : 52 }
    private let stack = UIStackView()
    private var lastRenderKey: String?
    override init(frame: CGRect) {
        super.init(frame: frame); backgroundColor = UIColor(white: 0.065, alpha: 1)
        let titles = ["Home", "Message", "Me"]
        for index in titles.indices {
            let button = UIButton(type: .custom)
            button.accessibilityLabel = titles[index]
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
        let titles = ["Home", "Message", "Me"]
        for (index, button) in buttons.enumerated() {
            let selected = index == selectedIndex
            var config = UIButton.Configuration.plain()
            config.title = nil; config.image = ClimbTabIcon.image(index, selected: selected)
            config.imagePlacement = .top; config.imagePadding = 2
            // iOS 26 gives selected plain buttons a tinted plate by default.
            // Selection belongs to the original icon/text on this black band.
            config.background = UIBackgroundConfiguration.clear()
            config.background.backgroundColor = .clear
            config.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in .clear }
            config.contentInsets = .init(top: 6, leading: 0, bottom: 4, trailing: 0)
            config.baseForegroundColor = selected ? ClimbUI.lime : ClimbUI.secondary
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
