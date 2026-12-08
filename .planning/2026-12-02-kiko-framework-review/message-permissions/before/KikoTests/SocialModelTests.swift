import XCTest
import UIKit
@testable import Kiko

final class SocialModelTests: XCTestCase {
    private let first = "00000000-0000-4000-8000-000000000001"
    private let second = "00000000-0000-4000-8000-000000000002"
    func testUnavailableConversationDiscardsEvenSuppliedIdentityAndPreview() throws {
        let json = """
        {"id":"\(first)","available":false,"peer":{"private":"discard"},"last_message":{"body":"private"},"unread_count":23,"updated_at":"2026-12-03T00:00:00Z"}
        """
        let item = try JSONDecoder().decode(SocialConversation.self, from: Data(json.utf8))
        XCTAssertFalse(item.available); XCTAssertNil(item.peer); XCTAssertNil(item.lastMessage); XCTAssertEqual(item.unreadCount, 0)
    }
    // SOURCE ONLY — legacy and exact retained-history contract; no backend/UI execution.
    func testMissingReadOnlyIsLegacyInaccessible() throws {
        let item = try JSONDecoder().decode(SocialConversation.self, from: Data("{\"id\":\"\(first)\",\"available\":false,\"peer\":null,\"updated_at\":\"now\"}".utf8))
        XCTAssertFalse(item.readOnly); XCTAssertFalse(item.canOpenHistory)
    }
    func testReadOnlyRetainsOnlySurvivorOwnHistoryAndImages() throws {
        let raw = """
        {"id":"\(first)","available":false,"read_only":true,"peer":null,"last_message":null,"updated_at":"now"}
        """
        let item = try JSONDecoder().decode(SocialConversation.self, from: Data(raw.utf8))
        let owner = UUID(uuidString: second)!
        let own = SocialMessage(id: UUID(), conversationID: item.id, senderID: owner, body: "My retained text", imageURL: URL(string: "https://example.invalid/own"), createdAt: "now", isOwner: true, readByPeer: false)
        let incoming = try message(first)
        XCTAssertTrue(item.readOnly); XCTAssertTrue(item.canOpenHistory); XCTAssertNil(item.peer)
        XCTAssertEqual(item.visibleHistory([incoming, own], userID: owner), [own])
        XCTAssertEqual(item.visibleHistory([own], userID: UUID()), [])
        XCTAssertNotNil(item.visibleHistory([own], userID: owner).first?.imageURL)
        XCTAssertFalse(item.redacted().canOpenHistory)
    }
    @MainActor
    func testActualRouterAdmitsReadOnlyAndRejectsUnavailableConversation() throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: SocialRouteCredentials())
        let social = SocialService(configuration: configuration, account: account, userID: UUID(uuidString: second)!)
        let community = CommunityService(configuration: configuration, account: account)
        let router = SocialRouter(social: social, community: community, account: account)
        let source = UIViewController(), navigation = UINavigationController(rootViewController: source)
        let raw = """
        {"id":"\(first)","available":false,"read_only":true,"peer":null,"updated_at":"now"}
        """
        let retained = try JSONDecoder().decode(SocialConversation.self, from: Data(raw.utf8))
        router.showChat(retained.redacted(), from: source)
        XCTAssertTrue(navigation.topViewController === source)
        router.showChat(retained, from: source)
        XCTAssertTrue(navigation.topViewController is ChatViewController)
        XCTAssertEqual(navigation.viewControllers.count, 2)
        router.end()
    }
    func testBlockedOrBannedPresentPeerNeverAdmitsRetainedHistory() throws {
        for reason in ["blocked", "banned"] {
            let raw = """
            {"id":"\(first)","available":false,"peer":{"reason":"\(reason)"},"read_only":false,"updated_at":"now"}
            """
            let item = try JSONDecoder().decode(SocialConversation.self, from: Data(raw.utf8))
            XCTAssertFalse(item.canOpenHistory); XCTAssertNil(item.lastMessage)
        }
    }
    func testPublicPersonDecodesOnlyContractFields() throws {
        let json = """
        {"id":"\(first)","display_name":"Traveler","avatar_url":"https://example.com/avatar.jpg","bio":"Hello","follower_count":3,"following_count":2,"is_following":true,"is_self":false}
        """
        let person = try JSONDecoder().decode(SocialPerson.self, from: Data(json.utf8))
        XCTAssertNil(person.coverURL); XCTAssertEqual(person.friendCount, 0)
        XCTAssertEqual(person.displayName, "Traveler"); XCTAssertEqual(person.avatarURL?.scheme, "https"); XCTAssertTrue(person.isFollowing); XCTAssertEqual(person.followerCount, 3)
    }
    func testPrivateRemarkOnlyChangesTheOwnersPreferredNameWhileFriendshipIsActive() throws {
        let base: [String: Any] = ["id": first, "display_name": "Public traveler", "bio": "", "follower_count": 1, "following_count": 1, "is_following": true, "is_self": false]
        func person(_ fields: [String: Any]) throws -> SocialPerson {
            try JSONDecoder().decode(SocialPerson.self, from: JSONSerialization.data(withJSONObject: base.merging(fields) { _, fresh in fresh }))
        }
        let legacy = try person([:]); XCTAssertNil(legacy.remark); XCTAssertFalse(legacy.isFriend); XCTAssertEqual(legacy.preferredName, "Public traveler")
        let friend = try person(["is_friend": true, "remark": "Kyoto buddy"])
        XCTAssertEqual(friend.preferredName, "Kyoto buddy"); XCTAssertEqual(friend.displayName, "Public traveler")
        XCTAssertEqual(try person(["is_friend": false, "remark": "Stale private name"]).preferredName, "Public traveler")
        XCTAssertNil(try person(["is_friend": true, "is_self": true, "remark": "Incorrect own remark"]).remark)
        XCTAssertEqual(try person(["is_friend": true, "remark": ""]).preferredName, "Public traveler")
    }
    @MainActor
    func testProfileHeaderShowsPrivateRemarkAlongsideUnchangedPublicIdentity() throws {
        let raw = """
        {"id":"\(first)","display_name":"Public traveler","bio":"A bio","follower_count":1,"following_count":1,"is_following":true,"is_self":false,"is_friend":true,"remark":"Kyoto buddy"}
        """
        let person = try JSONDecoder().decode(SocialPerson.self, from: Data(raw.utf8))
        let header = SocialProfileHeader(); header.configure(person)
        XCTAssertEqual(header.name.text, "Kyoto buddy"); XCTAssertTrue(header.identity.text?.contains("Public traveler") == true)
        header.clear(); XCTAssertNil(header.name.text); XCTAssertNil(header.identity.text)
    }
    @MainActor
    func testMeFriendsCountIsARealButtonAndSessionEndInvalidatesItsAction() throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: SocialRouteCredentials())
        let me = CommunityMeViewController(profile: Profile(id: UUID(uuidString: first)!, displayName: "Me", avatarURL: nil), store: account, service: CommunityService(configuration: configuration, account: account))
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else { window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)) }
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844); window.rootViewController = me; window.isHidden = false
        defer { me.endCommunitySession(); window.isHidden = true; window.rootViewController = nil }
        me.loadViewIfNeeded(); window.layoutIfNeeded(); me.view.layoutIfNeeded()
        let collection = try XCTUnwrap(me.view.subviews.compactMap { $0 as? UICollectionView }.first)
        collection.reloadData(); collection.layoutIfNeeded()
        XCTAssertEqual(collection.numberOfSections, 1, "The profile header must exist when the post list is empty")
        XCTAssertEqual(collection.numberOfItems(inSection: 0), 0)
        let header = try XCTUnwrap(collection.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: 0)))
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let friends = try XCTUnwrap(descendants(header).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Friends" })
        var opened = 0; me.onFriends = { opened += 1 }; friends.sendActions(for: .touchUpInside)
        XCTAssertEqual(opened, 1); XCTAssertTrue(friends.isUserInteractionEnabled)
        me.endCommunitySession(); friends.sendActions(for: .touchUpInside); XCTAssertEqual(opened, 1)
    }
    func testPendingRetryPreservesIdentifierAndExactPayload() {
        let pending = SocialPendingMessage(body: "  Exact body  ", imageData: Data([0xff, 0xd8, 0xff, 0xd9]))
        let retry = pending
        XCTAssertEqual(retry.id, pending.id); XCTAssertEqual(retry.body, "  Exact body  "); XCTAssertEqual(retry.imageData, pending.imageData)
        XCTAssertNotEqual(SocialPendingMessage(body: pending.body, imageData: pending.imageData).id, pending.id)
    }
    func testHistoryPrependDeduplicatesAndKeepsChronologicalTieOrder() throws {
        let a = try message(first, timestamp: "2026-12-03T00:00:00.000001+00:00")
        let b = try message(second, timestamp: "2026-12-03T00:00:00.000001+00:00")
        XCTAssertEqual(SocialOrder.messages([b, a, b]).map(\.id), [a.id, b.id])
        XCTAssertTrue(SocialOrder.later(b, than: a)); XCTAssertFalse(SocialOrder.later(a, than: b)); XCTAssertFalse(SocialOrder.later(a, than: a))
    }
    func testSignedMediaAndReadStateAreReplacedByFreshServerMessage() throws {
        let old = try message(first, image: "https://example.com/photo?token=old", read: false)
        let fresh = try message(first, image: "https://example.com/photo?token=fresh", read: true)
        let items = SocialOrder.messages([fresh, old])
        XCTAssertEqual(items.count, 1); XCTAssertTrue(items[0].readByPeer); XCTAssertEqual(items[0].imageURL?.query, "token=fresh")
    }
    func testPageCursorPreservesServerPrecisionAndNullEnd() throws {
        let json = """
        {"items":[],"next_cursor":{"timestamp":"2026-12-03T00:00:00.123456+00:00","id":"\(first)"}}
        """
        let page = try JSONDecoder().decode(SocialPage<SocialMessage>.self, from: Data(json.utf8))
        XCTAssertEqual(page.nextCursor?.timestamp, "2026-12-03T00:00:00.123456+00:00")
        let end = try JSONDecoder().decode(SocialPage<SocialMessage>.self, from: Data(#"{"items":[],"next_cursor":null}"#.utf8))
        XCTAssertNil(end.nextCursor)
    }
    @MainActor
    func testNotificationRowsKeepCompleteBodyTextAtNarrowAndWideWidths() throws {
        let rows = NotificationLayoutRows()
        for width in [CGFloat(320), CGFloat(430)] {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: width, height: 900), style: .plain)
            table.register(PrototypeNotificationCell.self, forCellReuseIdentifier: "notification")
            table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 88
            table.dataSource = rows
            let controller = UIViewController(); controller.view = table
            let window: UIWindow
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                window = UIWindow(windowScene: scene)
            } else { window = UIWindow(frame: table.frame) }
            window.frame = table.frame; window.rootViewController = controller; window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            table.reloadData(); window.layoutIfNeeded(); table.layoutIfNeeded()
            func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
            for (index, text) in rows.bodies.enumerated() {
                let cell = try XCTUnwrap(table.cellForRow(at: IndexPath(row: index, section: 0)))
                cell.setNeedsLayout(); cell.layoutIfNeeded()
                let body = try XCTUnwrap(descendants(cell.contentView).compactMap { $0 as? UILabel }.first { $0.text == text })
                XCTAssertGreaterThan(body.bounds.width, 0)
                let needed = body.sizeThatFits(CGSize(width: body.bounds.width, height: .greatestFiniteMagnitude)).height
                XCTAssertGreaterThanOrEqual(body.bounds.height, needed - 0.5, "A self-sized notification must display every line at width \(width)")
                let visibleFrame = body.convert(body.bounds, to: cell.contentView)
                XCTAssertGreaterThanOrEqual(visibleFrame.minY, 0)
                XCTAssertLessThanOrEqual(visibleFrame.maxY, cell.contentView.bounds.maxY)
            }
        }
    }
    @MainActor
    func testPeopleRowsKeepCircularAvatarsVisibleAtNarrowAndWideWidths() throws {
        let rows = IdentityLayoutRows()
        for width in [CGFloat(320), CGFloat(430)] {
            let table = UITableView(frame: CGRect(x: 0, y: 0, width: width, height: 900), style: .plain)
            table.register(SocialIdentityCell.self, forCellReuseIdentifier: "person")
            table.rowHeight = UITableView.automaticDimension; table.estimatedRowHeight = 88
            table.dataSource = rows
            let controller = UIViewController(); controller.view = table
            let window: UIWindow
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                window = UIWindow(windowScene: scene)
            } else { window = UIWindow(frame: table.frame) }
            window.frame = table.frame; window.rootViewController = controller; window.isHidden = false
            defer { window.isHidden = true; window.rootViewController = nil }
            table.reloadData(); window.layoutIfNeeded(); table.layoutIfNeeded()
            func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
            for index in rows.names.indices {
                let cell = try XCTUnwrap(table.cellForRow(at: IndexPath(row: index, section: 0)))
                let avatar = try XCTUnwrap(descendants(cell.contentView).compactMap { $0 as? RemoteImageView }.first)
                XCTAssertGreaterThan(avatar.bounds.width, 0)
                XCTAssertEqual(avatar.bounds.width, avatar.bounds.height, accuracy: 0.5, "An avatar must remain circular with a long name at width \(width)")
                XCTAssertEqual(avatar.layer.cornerRadius, avatar.bounds.height / 2, accuracy: 0.5)
                XCTAssertTrue(avatar.clipsToBounds)
                let visibleFrame = avatar.convert(avatar.bounds, to: cell.contentView)
                XCTAssertGreaterThanOrEqual(visibleFrame.minX, 0)
                XCTAssertGreaterThanOrEqual(visibleFrame.minY, 0)
                XCTAssertLessThanOrEqual(visibleFrame.maxX, cell.contentView.bounds.maxX)
                XCTAssertLessThanOrEqual(visibleFrame.maxY, cell.contentView.bounds.maxY)
            }
        }
    }
    // Real controller events/operation fencing; remote loads injected.
    @MainActor
    func testChatRefreshEndsViewerRejectsDelayedNormalHistoryAndReloadsOwnAvatar() async throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let store = AccountStore(api: AccountAPI(configuration: configuration), storage: SocialRouteCredentials())
        let owner = UUID(uuidString: second)!, id = UUID(uuidString: first)!
        let peer = "{\"id\":\"\(UUID().uuidString)\",\"display_name\":\"Peer\",\"bio\":\"\",\"follower_count\":0,\"following_count\":0,\"is_following\":false,\"is_self\":false}"
        let normal = try JSONDecoder().decode(SocialConversation.self, from: Data("{\"id\":\"\(first)\",\"available\":true,\"peer\":\(peer),\"unread_count\":0,\"updated_at\":\"now\"}".utf8))
        let readonly = try JSONDecoder().decode(SocialConversation.self, from: Data("{\"id\":\"\(first)\",\"available\":false,\"read_only\":true,\"peer\":null,\"updated_at\":\"now\"}".utf8))
        let own = SocialMessage(id: UUID(), conversationID: id, senderID: owner, body: "Mine", imageURL: URL(string: "https://example.invalid/photo"), createdAt: "now", isOwner: true, readByPeer: false)
        let incoming = try message(first, image: "https://example.invalid/incoming")
        var delayed: CheckedContinuation<SocialMessagePage, Error>?
        let suspended = expectation(description: "old normal history suspended")
        var delay = false, readOnly = false
        let avatar = URL(string: "https://example.invalid/owner-avatar")!
        let loads = ChatViewController.Loads(messages: { _, _ in
            if delay { return try await withCheckedThrowingContinuation { delayed = $0; suspended.fulfill() } }
            return SocialMessagePage(conversation: readOnly ? readonly : normal, items: [own, incoming], nextCursor: nil)
        }, ownAvatar: { avatar })
        let service = SocialService(configuration: configuration, account: store, userID: owner)
        let chat = ChatViewController(service: service, conversation: normal, loads: loads)
        let appeared = expectation(description: "chat navigation appeared")
        let navigation = SocialTestNavigationController(rootViewController: chat)
        navigation.onAppear = { appeared.fulfill() }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); window.frame = scene.coordinateSpace.bounds
        window.rootViewController = navigation; window.makeKeyAndVisible(); window.layoutIfNeeded()
        await fulfillment(of: [appeared], timeout: 2)
        chat.loadViewIfNeeded()
        XCTAssertFalse(chat.ended)
        XCTAssertTrue(navigation.topViewController === chat)
        XCTAssertTrue(chat.view.window === window)
        chat.refreshCommunityScreen() // Drive the same refresh event as the scenario under test.
        for operation in Array(chat.operations.values) { await operation.value }
        XCTAssertEqual(chat.ownAvatar, avatar)
        let table = try XCTUnwrap(chat.view.subviews.compactMap { $0 as? UITableView }.first)
        window.layoutIfNeeded(); table.layoutIfNeeded()
        XCTAssertEqual(table.numberOfRows(inSection: 0), 2)
        XCTAssertFalse(table.visibleCells.isEmpty, "Actual cell construction must succeed")
        let ownIndex = try XCTUnwrap(chat.messages.firstIndex(where: { $0.id == own.id }))
        chat.tableView(table, didSelectRowAt: IndexPath(row: ownIndex, section: 0))
        for operation in Array(chat.operations.values) { await operation.value }
        let viewer = try XCTUnwrap(chat.imagePreview)
        if let transition = viewer.transitionCoordinator {
            let presented = expectation(description: "photo presentation completed")
            if transition.animate(alongsideTransition: nil, completion: { _ in presented.fulfill() }) {
                await fulfillment(of: [presented], timeout: 2)
            }
        }
        XCTAssertTrue(viewer.isActive)
        XCTAssertTrue(chat.presentedViewController === viewer)
        XCTAssertNotNil(viewer.presentingViewController)
        delay = true; chat.refreshCommunityScreen()
        await fulfillment(of: [suspended], timeout: 1)
        let staleOperations = Array(chat.operations.values)
        XCTAssertFalse(viewer.isActive); XCTAssertNil(chat.imagePreview)
        delay = false; readOnly = true; chat.refreshCommunityScreen()
        for operation in Array(chat.operations.values) { await operation.value }
        delayed?.resume(returning: SocialMessagePage(conversation: normal, items: [incoming], nextCursor: nil))
        for operation in staleOperations { await operation.value }
        XCTAssertEqual(chat.messages.map(\.id), [own.id]); XCTAssertEqual(chat.ownAvatar, avatar)
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(chat.view)
        for label in ["Send message", "Attach photo", "Audio call", "Video call", "Open profile", "Conversation options"] {
            let control = try XCTUnwrap(views.compactMap { $0 as? UIControl }.first { $0.accessibilityLabel == label })
            XCTAssertFalse(control.isEnabled, label)
        }
        XCTAssertFalse(try XCTUnwrap(views.compactMap { $0 as? UITextView }.first).isEditable)
        chat.endCommunitySession(); window.isHidden = true
    }
    private func message(_ id: String, timestamp: String = "2026-12-03T00:00:00.000001+00:00", image: String = "https://example.com/photo", read: Bool = false) throws -> SocialMessage {
        let json = """
        {"id":"\(id)","conversation_id":"\(first)","sender_id":"\(second)","body":"Hello","image_url":"\(image)","created_at":"\(timestamp)","is_owner":false,"read_by_peer":\(read)}
        """
        return try JSONDecoder().decode(SocialMessage.self, from: Data(json.utf8))
    }
}

@MainActor
private final class NotificationLayoutRows: NSObject, UITableViewDataSource {
    let bodies = ["Started following you.", "A traveler liked your video and started following your adventures. Open their profile to explore the places and travel moments they have shared with the community."]
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { bodies.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "notification", for: indexPath) as! PrototypeNotificationCell
        cell.configure(SocialNotification(id: UUID(), kind: "follow", actor: nil, videoID: nil, body: bodies[indexPath.row], createdAt: "2026-12-04T03:09:00Z", isRead: false))
        return cell
    }
}

@MainActor
private final class IdentityLayoutRows: NSObject, UITableViewDataSource {
    let names = ["Traveler", "A traveler with a very long display name that must not compress the avatar"]
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { names.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "person", for: indexPath) as! SocialIdentityCell
        cell.configure(name: names[indexPath.row], detail: "", avatarURL: nil, actionTitle: "Chat")
        cell.actionIcon("bubble.left.and.bubble.right", label: "Chat", color: .systemBlue)
        return cell
    }
}

@MainActor
private final class SocialTestNavigationController: UINavigationController {
    var onAppear: (() -> Void)?
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let callback = onAppear; onAppear = nil; callback?()
    }
}

@MainActor
private final class SocialRouteCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ credentials: SessionCredentials) throws {}
    func clear() throws {}
}
