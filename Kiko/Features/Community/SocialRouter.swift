import UIKit

/// Routes share a single session's services; shutdown invalidates pending navigation.
@MainActor
final class SocialRouter {
    private let social: SocialService
    private let community: CommunityService
    private let account: AccountStore
    private var ended = false
    private var generation = 0
    private var operation: Task<Void, Never>?
    private var profileOperation: Task<Void, Never>?
    var onProfileUpdated: (() -> Void)?
    var onOpenSelfProfile: (() -> Void)?
    var onActivitiesRead: (() -> Void)?

    init(social: SocialService, community: CommunityService, account: AccountStore) {
        self.social = social; self.community = community; self.account = account
    }
    func showVideo(_ id: UUID, from source: UIViewController) {
        guard !ended else { return }
        let detail = ClimbPostDetailViewController(id: id, service: community)
        detail.hidesBottomBarWhenPushed = true
        detail.onOpenProfile = { [weak self, weak detail] id in if let detail { self?.showProfile(id, from: detail) } }
        detail.onChat = { [weak self, weak detail] id in if let detail { self?.openChat(id, from: detail) } }
        source.navigationController?.pushViewController(detail, animated: true)
    }
    func showProfile(_ id: UUID, from source: UIViewController) {
        guard !ended else { return }
        if id == social.userID, let onOpenSelfProfile { onOpenSelfProfile(); return }
        let profile = ClimbProfileViewController(service: social, climbing: ClimbService(community: community), authorID: id)
        profile.hidesBottomBarWhenPushed = true
        profile.onOpenProfile = { [weak self, weak profile] id in if let profile { self?.showProfile(id, from: profile) } }
        profile.onPeople = { [weak self, weak profile] kind in if let profile { self?.showPeople(kind, from: profile) } }
        profile.onChat = { [weak self, weak profile] person in if let profile { self?.openChat(person.id, from: profile) } }
        profile.onVideo = { [weak self, weak profile] id in if let profile { self?.showVideo(id, from: profile) } }
        profile.onEdit = { [weak self, weak profile] in if let profile { self?.showProfileEditor(from: profile) } }
        profile.onProfileUpdated = { [weak self] in
            guard let self, !self.ended else { return }; self.onProfileUpdated?()
            self.profileOperation?.cancel()
            self.profileOperation = Task { [weak self] in
                guard let self, !self.ended else { return }; await self.account.reloadProfile()
            }
        }
        source.navigationController?.pushViewController(profile, animated: true)
    }
    func showProfileEditor(from source: UIViewController) {
        guard !ended else { return }; generation += 1
        let epoch = generation; operation?.cancel()
        operation = Task { [weak self, weak source] in
            guard let self else { return }
            do {
                let person = try await self.social.profile(self.social.userID)
                guard !self.ended, !Task.isCancelled, epoch == self.generation,
                      let source, self.isActiveRoute(source) else { return }
                let editor = ClimbProfileEditor(service: self.social, climbing: ClimbService(community: self.community), person: person)
                editor.onSaved = { [weak self] in
                    guard let self, !self.ended else { return }; self.onProfileUpdated?()
                    self.profileOperation?.cancel()
                    self.profileOperation = Task { [weak self] in
                        guard let self, !self.ended else { return }; await self.account.reloadProfile()
                    }
                }
                let navigation = UINavigationController(rootViewController: editor); ClimbUI.configureNavigation(navigation)
                source.present(navigation, animated: true)
            } catch {
                guard !self.ended, !Task.isCancelled, epoch == self.generation,
                      let source, self.isActiveRoute(source) else { return }
                source.communityError(error)
            }
        }
    }
    func showPeople(_ kind: SocialPeopleSource, from source: UIViewController) {
        guard !ended else { return }
        let list = SocialPeopleViewController(service: social, source: kind)
        list.hidesBottomBarWhenPushed = true
        list.onOpenProfile = { [weak self, weak list] id in if let list { self?.showProfile(id, from: list) } }
        list.onChat = { [weak self, weak list] id in if let list { self?.openChat(id, from: list) } }
        source.navigationController?.pushViewController(list, animated: true)
    }
    func openChat(_ id: UUID, from source: UIViewController) {
        guard !ended, id != social.userID else { return }; generation += 1
        let epoch = generation; operation?.cancel()
        operation = Task { [weak self, weak source] in
            guard let self else { return }
            do {
                let conversation = try await self.social.open(id)
                guard !self.ended, !Task.isCancelled, epoch == self.generation,
                      let source, self.isActiveRoute(source) else { return }
                self.showChat(conversation, from: source)
            } catch {
                guard !self.ended, !Task.isCancelled, epoch == self.generation,
                      let source, self.isActiveRoute(source) else { return }
                source.communityError(error)
            }
        }
    }
    private func isActiveRoute(_ source: UIViewController) -> Bool {
        guard source.isViewLoaded, let window = source.view.window, !window.isHidden, window.alpha > 0,
              let navigation = source.navigationController,
              navigation.topViewController === source,
              let tabs = navigation.tabBarController,
              tabs.selectedViewController === navigation,
              navigation.view.window === window, tabs.view.window === window,
              source.presentedViewController == nil,
              navigation.presentedViewController == nil,
              tabs.presentedViewController == nil,
              window.rootViewController?.presentedViewController == nil else { return false }
        return true
    }
    func showChat(_ conversation: SocialConversation, from source: UIViewController) {
        guard !ended, conversation.canOpenHistory else { return }
        let chat = ChatViewController(service: social, conversation: conversation)
        chat.hidesBottomBarWhenPushed = true
        chat.onOpenProfile = { [weak self, weak chat] id in if let chat { self?.showProfile(id, from: chat) } }
        chat.onCall = { [weak self, weak chat] peer, video in
            guard let self, !self.ended, let chat, chat.presentedViewController == nil else { return }
            let call = CallViewController(peer: peer, video: video); call.modalPresentationStyle = .fullScreen
            call.onEnd = { [weak chat] in chat?.finishCall() }
            chat.present(call, animated: true)
        }
        source.navigationController?.pushViewController(chat, animated: true)
    }
    func showNotifications(from source: UIViewController, filter: String = "all") {
        guard !ended else { return }
        let list = SocialNotificationsViewController(service: social, initialFilter: filter)
        list.onActivitiesRead = { [weak self] in self?.onActivitiesRead?() }
        list.hidesBottomBarWhenPushed = true
        list.onOpenProfile = { [weak self, weak list] id in if let list { self?.showProfile(id, from: list) } }
        list.onVideo = { [weak self, weak list] id in if let list { self?.showVideo(id, from: list) } }
        source.navigationController?.pushViewController(list, animated: true)
    }
    func end() {
        ended = true; generation += 1; operation?.cancel(); profileOperation?.cancel()
        operation = nil; profileOperation = nil; onProfileUpdated = nil; onActivitiesRead = nil; onOpenSelfProfile = nil
    }
}
