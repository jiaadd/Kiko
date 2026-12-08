import UIKit

final class SocialPeopleViewController: SocialTableScreen {
    let source: SocialPeopleSource
    var onOpenProfile: ((UUID) -> Void)?
    var onChat: ((UUID) -> Void)?
    private var items: [SocialPerson] = []
    private var cursor: PageCursor?
    private var changing = Set<UUID>()
    init(service: SocialService, source: SocialPeopleSource) { self.source = source; super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); switch source { case .blocked: title = "Blacklist"; case .friends: title = "Friends"; case .followers: title = "Followers"; case .following: title = "Following" }
        table.register(SocialIdentityCell.self, forCellReuseIdentifier: "person")
    }
    override func refreshCommunityScreen() { guard isViewLoaded, !ended else { return }; revision += 1; loading = false; fetch(reset: true) }
    private func fetch(reset: Bool) {
        guard !loading, !ended, reset || cursor != nil else { return }; loading = true
        showLoading(count: items.count); let version = revision, cursor = reset ? nil : cursor
        perform({ try await self.service.people(self.source, cursor: cursor) }, apply: { [weak self] page in
            guard let self, version == self.revision else { return }
            var seen = Set<UUID>(); self.items = ((reset ? [] : self.items) + page.items).filter { seen.insert($0.id).inserted }
            self.cursor = page.nextCursor; self.updateStatus(count: self.items.count)
        }, failure: { [weak self] _ in guard let self, version == self.revision else { return }; self.updateStatus(count: self.items.count, error: true) })
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count + (cursor == nil ? 0 : 1) }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < items.count else { let cell = UITableViewCell(); cell.textLabel?.text = "Load more"; return cell }
        let person = items[indexPath.row], cell = tableView.dequeueReusableCell(withIdentifier: "person", for: indexPath) as! SocialIdentityCell
        let blocked: Bool; if case .blocked = source { blocked = true } else { blocked = false }
        cell.configure(name: person.preferredName, detail: person.remark == nil ? "" : person.displayName, avatarURL: person.avatarURL, actionTitle: person.isSelf ? nil : blocked ? "Unblock" : person.isFollowing ? "Following" : "Follow")
        cell.actionIcon(blocked ? "trash" : "bubble.left.and.bubble.right", label: blocked ? "Unblock" : "Chat", color: blocked ? .systemOrange : PrototypeUI.blue)
        cell.action.isEnabled = !changing.contains(person.id)
        cell.onAction = { [weak self] in
            guard let self, !self.changing.contains(person.id), !self.ended else { return }; if !blocked { self.onChat?(person.id); return }; self.changing.insert(person.id); self.table.reloadData()
            self.perform({ () -> Void in
                if blocked { try await self.service.block(person.id, value: false) } else { _ = try await self.service.follow(person.id, value: !person.isFollowing) }
            }, apply: { self.changing.remove(person.id); self.refreshCommunityScreen() }, failure: { error in self.changing.remove(person.id); self.table.reloadData(); self.communityError(error) })
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.row == items.count { fetch(reset: false); return }
        if case .blocked = source { return }; onOpenProfile?(items[indexPath.row].id)
    }
    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.row < items.count, items[indexPath.row].isFriend else { return nil }
        let person = items[indexPath.row]
        let remark = UIContextualAction(style: .normal, title: "Remark") { [weak self] _, _, done in
            guard let self, !self.ended else { done(false); return }
            self.editFriendRemark(person) { [weak self] _ in self?.refreshCommunityScreen() }; done(true)
        }
        let configuration = UISwipeActionsConfiguration(actions: [remark]); configuration.performsFirstActionWithFullSwipe = false; return configuration
    }
    override func handleSocialFailure(_ error: Error) -> Bool {
        guard SocialAuthorization.isDenied(error) else { return false }
        revision += 1; items = []; cursor = nil; changing = []; updateStatus(count: 0, error: true); return true
    }
    override func clearSocialState() { items = []; cursor = nil; changing = []; onOpenProfile = nil; onChat = nil; super.clearSocialState() }
}
