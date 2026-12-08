import XCTest
import UIKit
@testable import Kiko

/// Climbing regressions, executed under the user's iOS acceptance authorization.
@MainActor
final class ClimbingFlowTests: XCTestCase {
    func testLikeUpdatesKeepExistingPostArtworkAndDisableOnlyPendingHeart() throws {
        var post = try JSONDecoder().decode(CommunityVideo.self, from: Data("""
        {"id":"00000000-0000-4000-8000-000000000007","available":true,"status":"published","media_type":"image","caption":"Boulder","is_owner":false,"like_count":2,"comment_count":1,"is_liked":false}
        """.utf8))
        let card = ClimbPostCard(post: post, open: {}, profile: {}, like: {}, options: {})
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        let cover = try XCTUnwrap(all(card).first { $0.accessibilityLabel == "Open photos" })
        let heart = try XCTUnwrap(all(card).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Like, 2 likes" })
        card.updateEngagements(post, busy: true); XCTAssertFalse(heart.isEnabled)
        post.isLiked = true; post.likeCount = 3; card.updateEngagements(post)
        XCTAssertTrue(cover === all(card).first { $0.accessibilityLabel == "Open photos" })
        XCTAssertTrue(heart.isEnabled); XCTAssertEqual(heart.accessibilityLabel, "Unlike, 3 likes")
        XCTAssertTrue(all(card).contains { $0.accessibilityLabel == "1 comments" })
    }
    func testPostQuickActionsDismissBeforeCallbacksAndFenceEndedSession() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene); let root = UIViewController(); root.view.backgroundColor = ClimbUI.background
        window.rootViewController = root; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        func buttons(_ v: UIView) -> [UIButton] { v.subviews.flatMap { ($0 as? UIButton).map { [$0] } ?? buttons($0) } }
        for title in ["Report", "Block", "Save"] {
            let sheet = ClimbPostQuickActions(saved: false, canBlock: true)
            let called = expectation(description: "\(title) after dismissal"); var count = 0
            let action = { XCTAssertNil(root.presentedViewController); count += 1; called.fulfill() }
            sheet.onReport = action; sheet.onBlock = action; sheet.onSave = action
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in root.present(sheet, animated: false) { continuation.resume() } }
            root.view.layoutIfNeeded(); sheet.view.layoutIfNeeded()
            XCTAssertLessThanOrEqual(sheet.view.bounds.height, 240, "Post safety actions must remain a compact bottom sheet")
            if title == "Report" {
                let image = UIGraphicsImageRenderer(bounds: sheet.view.bounds).image { context in sheet.view.layer.render(in: context.cgContext) }
                let attachment = XCTAttachment(image: image); attachment.name = "Climbing post safety sheet"; attachment.lifetime = .keepAlways; add(attachment)
            }
            try XCTUnwrap(buttons(sheet.view).first { $0.accessibilityLabel == title }).sendActions(for: .touchUpInside)
            await fulfillment(of: [called], timeout: 2); XCTAssertEqual(count, 1)
        }
        let ended = ClimbPostQuickActions(saved: false, canBlock: true); var calledAfterEnd = false
        ended.onReport = { calledAfterEnd = true }; root.present(ended, animated: false); ended.loadViewIfNeeded(); ended.endCommunitySession()
        try XCTUnwrap(buttons(ended.view).first { $0.accessibilityLabel == "Report" }).sendActions(for: .touchUpInside)
        XCTAssertFalse(calledAfterEnd); root.dismiss(animated: false)
        let background = ClimbMessageBackground(); root.view = background
        let empty = ClimbMessageEmptyState(); empty.translatesAutoresizingMaskIntoConstraints = false; background.addSubview(empty)
        NSLayoutConstraint.activate([empty.leadingAnchor.constraint(equalTo: background.leadingAnchor), empty.trailingAnchor.constraint(equalTo: background.trailingAnchor), empty.topAnchor.constraint(equalTo: background.topAnchor), empty.bottomAnchor.constraint(equalTo: background.bottomAnchor)])
        root.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let attachment = XCTAttachment(image: image); attachment.name = "Climbing empty state component"; attachment.lifetime = .keepAlways; add(attachment)
        let launch = try XCTUnwrap(UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController())
        window.rootViewController = launch; launch.loadViewIfNeeded(); window.layoutIfNeeded(); launch.view.layoutIfNeeded()
        let launchImage = UIGraphicsImageRenderer(bounds: launch.view.bounds).image { context in launch.view.layer.render(in: context.cgContext) }
        let launchAttachment = XCTAttachment(image: launchImage); launchAttachment.name = "Climbing launch storyboard"; launchAttachment.lifetime = .keepAlways; add(launchAttachment)
    }
    func testPhotoRetryKeepsIdentityAndDifferentBytesGetNewIdentity() {
        var selection = ClimbMediaSelection()
        let first = Data([1, 2, 3]); selection.select(first); let firstID = selection.id
        selection.select(first)
        XCTAssertEqual(selection.id, firstID)
        selection.select(Data([4, 5, 6]))
        XCTAssertNotEqual(selection.id, firstID)
        selection.didUpload(id: firstID)
        XCTAssertEqual(selection.data, Data([4, 5, 6]))
    }

    func testSelectionAfterPartialSaveHasFreshIdentity() {
        var selection = ClimbMediaSelection(); let bytes = Data([1])
        selection.select(bytes); let old = selection.id; selection.didUpload(id: old)
        XCTAssertNil(selection.data)
        selection.select(bytes)
        XCTAssertNotEqual(selection.id, old)
    }

    func testCursorHistorySupportsReturningToFirstPageWithoutPostStorage() {
        var pages = ClimbPageWindow()
        let first = PageCursor(timestamp: "2026-12-07T00:00:00Z", id: UUID())
        let second = PageCursor(timestamp: "2026-12-06T00:00:00Z", id: UUID())
        pages.advance(to: first); pages.advance(to: second)
        XCTAssertEqual(pages.index, 2); XCTAssertEqual(pages.previousStart, first)
        pages.retreat(); XCTAssertNil(pages.previousStart)
        pages.retreat(); XCTAssertFalse(pages.hasPrevious)
        pages.reset(); XCTAssertEqual(pages.index, 0)
    }

    func testContentCancellationPreservesCommentAndPlaybackOperations() async {
        let screen = ClimbScreen()
        var release: [() -> Void] = []
        let started = expectation(description: "three requests started"); started.expectedFulfillmentCount = 3
        let operationsApplied = expectation(description: "both operations complete"); operationsApplied.expectedFulfillmentCount = 2
        let oldContentApplied = expectation(description: "old content is discarded"); oldContentApplied.isInverted = true
        for content in [false, false, true] {
            screen.perform({
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    release.append { continuation.resume() }; started.fulfill()
                }
                return true
            }, contentLoad: content, apply: { _ in
                (content ? oldContentApplied : operationsApplied).fulfill()
            })
        }
        await fulfillment(of: [started], timeout: 1)
        screen.cancelContentRequests(); release.forEach { $0() }
        await fulfillment(of: [operationsApplied, oldContentApplied], timeout: 0.2)
        screen.endCommunitySession()
    }

    func testAvatarDecodeHonorsExplicitSmallSizeBeforeLayout() async throws {
        let url = URL(string: "https://example.com/avatar.jpg")!
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 1600))
        let bytes = renderer.jpegData(withCompressionQuality: 0.7) { context in
            UIColor.gray.setFill(); context.cgContext.fill(CGRect(x: 0, y: 0, width: 1600, height: 1600))
        }
        let image = RemoteImageView(loader: { _ in (bytes, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!) })
        image.load(url, maximumPixelSize: 128)
        await image.activeRequest?.value
        XCTAssertNotNil(image.image)
        XCTAssertLessThanOrEqual(max(image.image!.size.width, image.image!.size.height), 128)
    }
}
