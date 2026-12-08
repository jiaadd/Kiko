import XCTest
import UIKit
@testable import Kiko

final class LoadingExperienceTests: XCTestCase {
    @MainActor
    func testRepeatedPendingImageConfigurationUsesOneLiveRequest() async {
        let server = LoadingImageServer(first: Self.png(width: 8), later: Self.png(width: 8))
        let started = expectation(description: "First image request")
        server.onFirst = { started.fulfill() }
        let image = RemoteImageView(loader: server.load)
        let url = URL(string: "https://media.example.invalid/one.png")!
        image.load(url)
        await fulfillment(of: [started], timeout: 2)
        let first = image.activeRequest
        image.load(url)
        let current = image.activeRequest
        server.finishFirst()
        await first?.value; await current?.value
        XCTAssertEqual(server.requests.count, 1, "A redundant visible-row render must not cancel/restart its pending image")
        XCTAssertNotNil(image.image)
    }

    @MainActor
    func testRepeatedDisplayedImageDoesNotBlankOrDownloadAgain() async {
        var requests = 0
        let data = Self.png(width: 8)
        let image = RemoteImageView(loader: { request in requests += 1; return (data, Self.response(request)) })
        let url = URL(string: "https://media.example.invalid/one.png")!
        image.load(url); await image.activeRequest?.value
        let displayed = image.image
        XCTAssertNotNil(displayed)
        image.load(url)
        XCTAssertTrue(image.image === displayed, "An already displayed image should not flash empty during a redundant render")
        await image.activeRequest?.value
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func testCancelledLateImageCannotReplaceNewImageOrRestoreClearedView() async {
        let server = LoadingImageServer(first: Self.png(width: 8), later: Self.png(width: 12))
        let started = expectation(description: "Old image started")
        server.onFirst = { started.fulfill() }
        let image = RemoteImageView(loader: server.load)
        image.load(URL(string: "https://media.example.invalid/old.png"))
        await fulfillment(of: [started], timeout: 2)
        let old = image.activeRequest
        image.load(URL(string: "https://media.example.invalid/new.png")); await image.activeRequest?.value
        XCTAssertEqual(image.image?.cgImage?.width, 12)
        image.load(nil)
        server.finishFirst(); await old?.value
        XCTAssertNil(image.image, "Logout/reuse clearing must fence the old response")
    }

    @MainActor
    func testSeparateViewsAndClearedViewFetchAgainWithNoStorePolicy() async {
        var requests: [URLRequest] = []
        let data = Self.png(width: 8)
        let loader: RemoteImageView.Loader = { request in requests.append(request); return (data, Self.response(request)) }
        let first = RemoteImageView(loader: loader), second = RemoteImageView(loader: loader)
        let url = URL(string: "https://media.example.invalid/one.png")!
        first.load(url); await first.activeRequest?.value
        second.load(url); await second.activeRequest?.value
        first.load(nil); first.load(url); await first.activeRequest?.value
        XCTAssertEqual(requests.count, 3, "Completed responses must not be cached across views or explicit clearing")
        XCTAssertTrue(requests.allSatisfy { $0.cachePolicy == .reloadIgnoringLocalCacheData })
        XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Cache-Control") == "no-store" })
    }

    @MainActor
    func testImageFailureCanRetrySameURLWithoutKeepingFailedResult() async {
        var attempts = 0
        let data = Self.png(width: 8)
        let image = RemoteImageView(loader: { request in
            attempts += 1
            if attempts == 1 { throw URLError(.notConnectedToInternet) }
            return (data, Self.response(request))
        })
        let url = URL(string: "https://media.example.invalid/one.png")!
        image.load(url); await image.activeRequest?.value
        XCTAssertNil(image.image)
        image.load(url); await image.activeRequest?.value
        XCTAssertEqual(attempts, 2); XCTAssertNotNil(image.image)
    }

    @MainActor
    func testLargeImageIsDecodedToBoundedDisplayDimensions() async {
        let data = Self.png(width: 2048)
        let image = RemoteImageView(loader: { request in (data, Self.response(request)) })
        image.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        image.load(URL(string: "https://media.example.invalid/large.png")); await image.activeRequest?.value
        XCTAssertGreaterThan(image.image?.cgImage?.width ?? 0, 0)
        XCTAssertLessThanOrEqual(image.image?.cgImage?.width ?? Int.max, 600, "A small card must not retain the full-size decoded image")
    }

    @MainActor
    func testDuplicateActiveFeedRefreshCoalescesButCompletedRefreshAlwaysRefetches() async {
        let server = LoadingPageServer()
        let started = expectation(description: "First feed request")
        server.onFirst = { started.fulfill() }
        let model = VideoFeedModel(service: server, source: .home)
        model.reload(); await fulfillment(of: [started], timeout: 2)
        let first = model.activeRequest
        model.reload(); let current = model.activeRequest
        server.finishFirst(); await first?.value; await current?.value
        XCTAssertEqual(server.requests, 1, "Duplicate hints during a first-page request should share the in-flight work")
        model.reload(); await model.activeRequest?.value
        XCTAssertEqual(server.requests, 2, "A new completed-page refresh must still fetch from the server")
    }

    @MainActor private static func png(width: Int) -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: width), format: format).pngData { context in
            UIColor.systemBlue.setFill(); context.fill(CGRect(x: 0, y: 0, width: width, height: width))
        }
    }
    private static func response(_ request: URLRequest) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "image/png"])!
    }
}

@MainActor private final class LoadingImageServer {
    let first: Data, later: Data
    var requests: [URLRequest] = []
    var onFirst: (() -> Void)?
    private var continuation: CheckedContinuation<(Data, URLResponse), Error>?
    init(first: Data, later: Data) { self.first = first; self.later = later }
    func load(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        if requests.count == 1 { return try await withCheckedThrowingContinuation { continuation = $0; onFirst?() } }
        return (later, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
    func finishFirst() {
        continuation?.resume(returning: (first, HTTPURLResponse(url: requests[0].url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)); continuation = nil
    }
}

@MainActor private final class LoadingPageServer: VideoPageServing {
    var requests = 0
    var onFirst: (() -> Void)?
    private var continuation: CheckedContinuation<VideoPage, Error>?
    func page(source: VideoCollectionSource, query: VideoFeedQuery, cursor: PageCursor?) async throws -> VideoPage {
        requests += 1
        if requests == 1 { return try await withCheckedThrowingContinuation { continuation = $0; onFirst?() } }
        return VideoPage(items: [], nextCursor: nil)
    }
    func finishFirst() { continuation?.resume(returning: VideoPage(items: [], nextCursor: nil)); continuation = nil }
}

final class CommunityFlowTests: XCTestCase {
    @MainActor
    func testProfileHeaderFittingKeepsCreditsBelowCoverAtNarrowWidth() {
        let header = SocialProfileHeader()
        header.name.text = "Kiko Alps"
        header.identity.text = "@919F773C-1712-4F5C-8726-4B2766F634F1"
        header.bio.text = "Alps by jendall · CC BY 3.0. Source: https://commons.wikimedia.org/"
        let fitted = header.systemLayoutSizeFitting(CGSize(width: 320, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        header.frame = CGRect(origin: .zero, size: fitted); header.layoutIfNeeded()
        let nameFrame = header.name.convert(header.name.bounds, to: header)
        let bioFrame = header.bio.convert(header.bio.bounds, to: header)
        XCTAssertGreaterThanOrEqual(nameFrame.minY, header.cover.frame.maxY)
        XCTAssertGreaterThan(bioFrame.height, 20)
        XCTAssertGreaterThan(bioFrame.minY, nameFrame.maxY)
        XCTAssertGreaterThan(fitted.height, bioFrame.maxY)
        XCTAssertTrue(header.bio.text?.contains("CC BY 3.0") == true)
    }

    @MainActor
    func testPrototypeTabSelectionProgrammaticRoutesAndHiddenDescendants() {
        let tabs = PrototypeTabBarController()
        let navigations = (0..<5).map { _ in UINavigationController(rootViewController: UIViewController()) }
        tabs.viewControllers = navigations
        tabs.loadViewIfNeeded()
        tabs.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        tabs.view.layoutIfNeeded()
        tabs.prototypeBar.buttons[2].sendActions(for: .touchUpInside)
        XCTAssertEqual(tabs.selectedIndex, 2)
        XCTAssertTrue(tabs.prototypeBar.buttons[2].isSelected)
        tabs.selectedIndex = 4
        XCTAssertTrue(tabs.prototypeBar.buttons[4].isSelected)
        XCTAssertFalse(tabs.prototypeBar.buttons[2].isSelected)
        let hidden = UIViewController(); hidden.hidesBottomBarWhenPushed = true
        navigations[4].pushViewController(hidden, animated: false)
        tabs.view.layoutIfNeeded()
        XCTAssertTrue(tabs.prototypeBar.isHidden)
        XCTAssertEqual(navigations[4].additionalSafeAreaInsets.bottom, 0)
        navigations[4].pushViewController(UIViewController(), animated: false)
        tabs.view.layoutIfNeeded()
        XCTAssertTrue(tabs.prototypeBar.isHidden)
        navigations[4].popToRootViewController(animated: false)
        tabs.view.layoutIfNeeded()
        XCTAssertFalse(tabs.prototypeBar.isHidden)
        XCTAssertEqual(navigations[4].additionalSafeAreaInsets.bottom, tabs.prototypeBar.contentHeight)
        tabs.selectedViewController = navigations[0]
        XCTAssertTrue(tabs.prototypeBar.buttons[0].isSelected)
        tabs.prototypeNavigationEnabled = false
        tabs.prototypeBar.buttons[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(tabs.selectedIndex, 0)
    }

    @MainActor
    func testStalePageAfterQueryResetCannotChangeNewLoadingItemsOrCursor() async throws {
        let server = SuspendedPageServer()
        let firstStarted = expectation(description: "First page started")
        let secondStarted = expectation(description: "New query started")
        server.onRequest = { index in (index == 0 ? firstStarted : secondStarted).fulfill() }
        let model = VideoFeedModel(service: server, source: .home)
        model.reload()
        await fulfillment(of: [firstStarted], timeout: 1)
        let oldRequest = try XCTUnwrap(model.activeRequest)
        model.query.text = "Tokyo"
        model.reload()
        await fulfillment(of: [secondStarted], timeout: 1)
        let newCursor = PageCursor(timestamp: "2026-12-02T10:00:00.123456+00:00", id: UUID())
        server.finish(0, page: VideoPage(items: [try video("01234567-89ab-4def-8123-456789abcdef")], nextCursor: newCursor))
        await oldRequest.value
        XCTAssertTrue(model.loading)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.canLoadMore)
        XCTAssertEqual(server.requests.map(\.query.text), ["", "Tokyo"])
        let newest = try video("11234567-89ab-4def-8123-456789abcdef")
        server.finish(1, page: VideoPage(items: [newest], nextCursor: nil))
        await model.activeRequest?.value
        XCTAssertEqual(model.items.map(\.id), [newest.id])
        XCTAssertFalse(model.loading)
        XCTAssertFalse(model.canLoadMore)
    }

    @MainActor
    func testSessionClearDropsLatePageWithoutRestoringCursorOrItems() async throws {
        let server = SuspendedPageServer()
        let started = expectation(description: "Page started")
        server.onRequest = { _ in started.fulfill() }
        let model = VideoFeedModel(service: server, source: .saved)
        model.reload()
        await fulfillment(of: [started], timeout: 1)
        let oldRequest = try XCTUnwrap(model.activeRequest)
        model.clear()
        server.finish(0, page: VideoPage(items: [try video("01234567-89ab-4def-8123-456789abcdef")],
                                         nextCursor: PageCursor(timestamp: "2026-12-02T10:00:00Z", id: UUID())))
        await oldRequest.value
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.loading)
        XCTAssertFalse(model.canLoadMore)
        XCTAssertNil(model.error)
    }

    @MainActor
    func testLostSubmitResponseRetriesSameManifestWithoutPreparingOrUploadingAgain() async throws {
        let id = UUID()
        let media = dummyMedia()
        let manifest = PublishVideoManifest(id: id, caption: "A day in Paris", destinationID: "paris", media: media)
        let server = StubPublishServer()
        server.preparations = [preparation(id: id, videoUploaded: false, coverUploaded: false)]
        server.submissions = [.lostResponse, .receipt(try receipt(id: id))]
        let uploader = StubFileUploader()
        let flow = VideoPublishOperation(manifest: manifest, service: server, uploader: uploader)
        do { _ = try await flow.run(); XCTFail("The first submit response must be lost") }
        catch { XCTAssertTrue(error is URLError) }
        XCTAssertTrue(flow.uploadComplete)
        let accepted = try await flow.run()
        XCTAssertEqual(accepted.video.id, id)
        XCTAssertEqual(server.preparedFields.count, 1)
        XCTAssertEqual(server.preparedFields[0]["id"] as? String, id.uuidString.lowercased())
        XCTAssertEqual(server.preparedFields[0]["caption"] as? String, manifest.caption)
        XCTAssertEqual(server.preparedFields[0]["destination_id"] as? String, manifest.destinationID)
        XCTAssertEqual(server.acceptedIDs, [id, id])
        XCTAssertEqual(uploader.files, [media.videoURL, media.coverURL])
    }

    @MainActor
    func testPartialCoverFailureRetriesOnlyMissingCoverWithSameManifest() async throws {
        let id = UUID()
        let media = dummyMedia()
        let manifest = PublishVideoManifest(id: id, caption: "At the coast", destinationID: nil, media: media)
        let server = StubPublishServer()
        server.preparations = [preparation(id: id, videoUploaded: false, coverUploaded: false),
                               preparation(id: id, videoUploaded: true, coverUploaded: false)]
        server.submissions = [.receipt(try receipt(id: id))]
        let uploader = StubFileUploader()
        uploader.failFirstCover = true
        let flow = VideoPublishOperation(manifest: manifest, service: server, uploader: uploader)
        do { _ = try await flow.run(); XCTFail("First cover upload must fail") }
        catch { XCTAssertTrue(error is URLError) }
        XCTAssertFalse(flow.uploadComplete)
        _ = try await flow.run()
        XCTAssertEqual(server.preparedFields.count, 2)
        XCTAssertEqual(server.preparedFields.compactMap { $0["id"] as? String },
                       [id.uuidString.lowercased(), id.uuidString.lowercased()])
        XCTAssertEqual(server.preparedFields.compactMap { $0["caption"] as? String }, [manifest.caption, manifest.caption])
        XCTAssertEqual(server.preparedFields.compactMap { $0["duration_seconds"] as? Double }, [media.duration, media.duration])
        XCTAssertEqual(server.preparedFields.compactMap { $0["video_bytes"] as? Int }, [media.videoBytes, media.videoBytes])
        XCTAssertEqual(server.preparedFields.compactMap { $0["cover_bytes"] as? Int }, [media.coverBytes, media.coverBytes])
        XCTAssertEqual(uploader.files, [media.videoURL, media.coverURL, media.coverURL])
        XCTAssertEqual(server.acceptedIDs, [id])
    }

    @MainActor
    func testCancellationDuringUploadDiscardsWorkspaceAndRejectsLateProgressAndSubmit() async throws {
        let id = UUID()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KikoPublishFlowTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let media = dummyMedia(folder: folder)
        try Data([1]).write(to: media.videoURL)
        try Data([2]).write(to: media.coverURL)
        let server = StubPublishServer()
        server.preparations = [preparation(id: id, videoUploaded: false, coverUploaded: false)]
        let uploader = StubFileUploader()
        uploader.suspendFirstUpload = true
        let uploadStarted = expectation(description: "Video upload started")
        uploader.onSuspension = { uploadStarted.fulfill() }
        let flow = VideoPublishOperation(manifest: PublishVideoManifest(id: id, caption: "Travel", destinationID: nil, media: media),
                                         service: server, uploader: uploader)
        var progress: [Float] = []
        flow.onProgress = { progress.append($0) }
        let task = Task { try await flow.run() }
        await fulfillment(of: [uploadStarted], timeout: 1)
        let countBeforeCancel = progress.count
        flow.invalidate()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        uploader.lateProgress?(0.9)
        XCTAssertEqual(progress.count, countBeforeCancel)
        uploader.resumeFirstUpload()
        do { _ = try await task.value; XCTFail("Invalidated flow must not deliver a receipt") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(uploader.files, [media.videoURL])
        XCTAssertTrue(server.acceptedIDs.isEmpty)
    }

    @MainActor
    func testReplacementBeforeLatePrepareResponseKeepsNewFlowAndRemovesOldWorkspace() async throws {
        let oldID = UUID()
        let oldFolder = FileManager.default.temporaryDirectory.appendingPathComponent("KikoPublishFlowTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: oldFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: oldFolder) }
        let oldMedia = dummyMedia(folder: oldFolder)
        try Data([1]).write(to: oldMedia.videoURL)
        let oldServer = StubPublishServer()
        oldServer.suspendFirstPrepare = true
        let preparing = expectation(description: "Old preparation started")
        oldServer.onPrepareSuspension = { preparing.fulfill() }
        let oldUploader = StubFileUploader()
        let oldFlow = VideoPublishOperation(manifest: PublishVideoManifest(id: oldID, caption: "Old", destinationID: nil, media: oldMedia),
                                            service: oldServer, uploader: oldUploader)
        let oldTask = Task { try await oldFlow.run() }
        await fulfillment(of: [preparing], timeout: 1)
        oldFlow.invalidate()
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFolder.path))

        let newID = UUID()
        let newServer = StubPublishServer()
        newServer.preparations = [preparation(id: newID, videoUploaded: true, coverUploaded: true)]
        newServer.submissions = [.receipt(try receipt(id: newID))]
        let newUploader = StubFileUploader()
        let newFlow = VideoPublishOperation(manifest: PublishVideoManifest(id: newID, caption: "New", destinationID: nil, media: dummyMedia()),
                                            service: newServer, uploader: newUploader)
        let newReceipt = try await newFlow.run()
        oldServer.resumePrepare(with: preparation(id: oldID, videoUploaded: false, coverUploaded: false))
        do { _ = try await oldTask.value; XCTFail("Replaced flow must not continue") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(newReceipt.video.id, newID)
        XCTAssertEqual(newServer.acceptedIDs, [newID])
        XCTAssertTrue(oldUploader.files.isEmpty)
        XCTAssertTrue(oldServer.acceptedIDs.isEmpty)
    }

    private func video(_ id: String) throws -> CommunityVideo {
        try JSONDecoder().decode(CommunityVideo.self, from: Data("{\"id\":\"\(id)\",\"available\":true,\"caption\":\"Travel\",\"status\":\"published\"}".utf8))
    }

    private func receipt(id: UUID) throws -> VideoSubmission {
        let json = "{\"video\":{\"id\":\"\(id.uuidString)\",\"available\":true,\"status\":\"pending\"},\"wallet\":{\"available\":0,\"reserved\":10,\"claimed_today\":false,\"next_day\":1,\"next_reward\":1}}"
        return try JSONDecoder().decode(VideoSubmission.self, from: Data(json.utf8))
    }

    private func preparation(id: UUID, videoUploaded: Bool, coverUploaded: Bool) -> UploadPreparation {
        let videoTarget = UploadTarget(url: URL(string: "https://example.com/video")!, method: "PUT", headers: [:])
        let coverTarget = UploadTarget(url: URL(string: "https://example.com/cover")!, method: "PUT", headers: [:])
        return UploadPreparation(id: id, videoUpload: videoUploaded ? nil : videoTarget,
                                 coverUpload: coverUploaded ? nil : coverTarget,
                                 videoUploaded: videoUploaded, coverUploaded: coverUploaded)
    }

    private func dummyMedia(folder: URL? = nil) -> PreparedVideo {
        let folder = folder ?? FileManager.default.temporaryDirectory.appendingPathComponent("KikoPublishFlowDummy-\(UUID().uuidString)", isDirectory: true)
        return PreparedVideo(folder: folder, videoURL: folder.appendingPathComponent("video.mp4"),
                      coverURL: folder.appendingPathComponent("cover.jpg"), duration: 8,
                      width: 720, height: 1280, videoBytes: 100, coverBytes: 10)
    }
}

@MainActor
private final class SuspendedPageServer: VideoPageServing {
    struct Request { let source: VideoCollectionSource; let query: VideoFeedQuery; let cursor: PageCursor? }
    var requests: [Request] = []
    var onRequest: ((Int) -> Void)?
    private var continuations: [CheckedContinuation<VideoPage, Error>] = []
    func page(source: VideoCollectionSource, query: VideoFeedQuery, cursor: PageCursor?) async throws -> VideoPage {
        try await withCheckedThrowingContinuation { continuation in
            requests.append(Request(source: source, query: query, cursor: cursor))
            continuations.append(continuation)
            onRequest?(requests.count - 1)
        }
    }
    func finish(_ index: Int, page: VideoPage) { continuations[index].resume(returning: page) }
}

@MainActor
private final class StubPublishServer: PublishVideoServing {
    enum SubmitResult { case lostResponse, receipt(VideoSubmission) }
    var preparations: [UploadPreparation] = []
    var submissions: [SubmitResult] = []
    var preparedFields: [[String: Any]] = []
    var acceptedIDs: [UUID] = []
    var suspendFirstPrepare = false
    var onPrepareSuspension: (() -> Void)?
    private var prepareContinuation: CheckedContinuation<UploadPreparation, Error>?
    func prepareUpload(fields: [String: Any]) async throws -> UploadPreparation {
        preparedFields.append(fields)
        if suspendFirstPrepare {
            suspendFirstPrepare = false
            return try await withCheckedThrowingContinuation { continuation in
                prepareContinuation = continuation
                onPrepareSuspension?()
            }
        }
        guard !preparations.isEmpty else { throw AccountError.invalidResponse }
        return preparations.removeFirst()
    }
    func resumePrepare(with value: UploadPreparation) { prepareContinuation?.resume(returning: value); prepareContinuation = nil }
    func submitVideo(id: UUID) async throws -> VideoSubmission {
        acceptedIDs.append(id)
        guard !submissions.isEmpty else { throw AccountError.invalidResponse }
        switch submissions.removeFirst() {
        case .lostResponse: throw URLError(.networkConnectionLost)
        case .receipt(let receipt): return receipt
        }
    }
}

@MainActor
private final class StubFileUploader: PublishFileUploading {
    var files: [URL] = []
    var failFirstCover = false
    var suspendFirstUpload = false
    var onSuspension: (() -> Void)?
    var lateProgress: (@MainActor @Sendable (Double) -> Void)?
    private var uploadContinuation: CheckedContinuation<Void, Error>?
    func upload(_ file: URL, target: UploadTarget, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws {
        files.append(file)
        if suspendFirstUpload {
            suspendFirstUpload = false
            lateProgress = progress
            try await withCheckedThrowingContinuation { continuation in
                uploadContinuation = continuation
                onSuspension?()
            }
        }
        if failFirstCover && file.pathExtension == "jpg" {
            failFirstCover = false
            throw URLError(.networkConnectionLost)
        }
        progress(1)
    }
    func resumeFirstUpload() { uploadContinuation?.resume(); uploadContinuation = nil }
}


// Real comment screens/form; only the remote service boundary is replaced. These regressions
// catch missing peer actions, retargeted report retries and stale rows after blocking.
@MainActor
final class CommentSafetyTests: XCTestCase {
    private let videoID = UUID(uuidString: "30000000-0000-4000-8000-000000000001")!
    private let commentID = UUID(uuidString: "30000000-0000-4000-8000-000000000002")!
    private let authorID = UUID(uuidString: "30000000-0000-4000-8000-000000000003")!

    func testOtherCommentOffersReportAndBlockWhileOwnCommentRetainsDelete() async throws {
        let fixture = try await screen()
        defer { fixture.0.endCommunitySession(); fixture.1.isHidden = true; fixture.1.rootViewController = nil }
        let table = try XCTUnwrap(descendants(fixture.0.view).compactMap { $0 as? UITableView }.first)
        let other = try options(table, row: 0), own = try options(table, row: 1)
        XCTAssertFalse(other.isHidden, "Every accessible peer comment needs its safety menu")
        XCTAssertEqual(other.menu?.children.map(\.title), ["Report comment", "Block user"])
        XCTAssertFalse(own.isHidden)
        XCTAssertEqual(own.menu?.children.map(\.title), ["Delete comment"])
        XCTAssertNil(fixture.0.tableView(table, trailingSwipeActionsConfigurationForRowAt: IndexPath(row: 0, section: 0)))
        XCTAssertEqual(fixture.0.tableView(table, trailingSwipeActionsConfigurationForRowAt: IndexPath(row: 1, section: 0))?.actions.map(\.title), ["Delete"])
    }
    func testCommentReportUsesActualCommentAndKeepsUUIDReasonDetailsOnRetry() async throws {
        var reports: [[String: Any]] = []
        let received = expectation(description: "Report attempt"), retried = expectation(description: "Retry attempt")
        let fixture = try await screen { body in
            if body["action"] as? String == "report_comment" {
                reports.append(body)
                (reports.count == 1 ? received : retried).fulfill()
                return (503, ["code":"community_unavailable", "message":"Please try again."])
            }
            return nil
        }
        defer { fixture.0.endCommunitySession(); fixture.1.isHidden = true; fixture.1.rootViewController = nil }
        let table = try XCTUnwrap(descendants(fixture.0.view).compactMap { $0 as? UITableView }.first)
        let button = try options(table, row: 0)
        let action = try XCTUnwrap(button.menu?.children.compactMap { $0 as? UIAction }.first { $0.title == "Report comment" })
        button.sendAction(action)
        await settle { fixture.0.presentedViewController != nil }
        let navigation = try XCTUnwrap(fixture.0.presentedViewController as? UINavigationController)
        let form = try XCTUnwrap(navigation.topViewController as? VideoReportViewController)
        form.loadViewIfNeeded()
        let details = try XCTUnwrap(descendants(form.view).compactMap { $0 as? UITextView }.first)
        details.text = "This specific comment targets another traveler."
        let submit = try XCTUnwrap(descendants(form.view).compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Send report" || $0.title(for: .normal) == "Send report" })
        submit.sendActions(for: .touchUpInside)
        await fulfillment(of: [received], timeout: 2)
        await settle { !form.isBusy && form.presentedViewController != nil }
        form.presentedViewController?.dismiss(animated: false)
        details.text = "Changed after the lost reply"
        submit.sendActions(for: .touchUpInside)
        await fulfillment(of: [retried], timeout: 2)
        XCTAssertEqual(reports.count, 2)
        let first = try XCTUnwrap(reports.first), last = try XCTUnwrap(reports.last)
        XCTAssertEqual(Set(first.keys), Set(["action", "comment_id", "report_id", "reason", "details"]))
        XCTAssertEqual(first["comment_id"] as? String, commentID.uuidString)
        XCTAssertNotNil((first["report_id"] as? String).flatMap(UUID.init(uuidString:)))
        XCTAssertEqual(first["reason"] as? String, "spam")
        XCTAssertEqual(first["details"] as? String, "This specific comment targets another traveler.")
        XCTAssertEqual(try JSONSerialization.data(withJSONObject: first, options: .sortedKeys), try JSONSerialization.data(withJSONObject: last, options: .sortedKeys))
        (form as CommunityScreenLifecycle).endCommunitySession()
    }
    func testOpeningAndCancellingBlockConfirmationDoesNotBlockAuthor() async throws {
        var blocked = false, changes = 0
        let fixture = try await screen { [authorID] body in
            if body["action"] as? String == "block" {
                XCTAssertEqual(body["author_id"] as? String, authorID.uuidString)
                XCTAssertEqual(body["value"] as? Bool, true)
                blocked = true; return (200, ["ok":true])
            }
            if body["action"] as? String == "comments", blocked { return (200, ["items":[], "next_cursor":NSNull()]) }
            return nil
        }
        defer { fixture.0.endCommunitySession(); fixture.1.isHidden = true; fixture.1.rootViewController = nil }
        fixture.0.onChange = { changes += 1 }
        let table = try XCTUnwrap(descendants(fixture.0.view).compactMap { $0 as? UITableView }.first)
        let button = try options(table, row: 0)
        let action = try XCTUnwrap(button.menu?.children.compactMap { $0 as? UIAction }.first { $0.title == "Block user" })
        button.sendAction(action)
        let confirmation = try XCTUnwrap(fixture.0.presentedViewController as? UIAlertController)
        XCTAssertFalse(blocked, "Opening confirmation must not block without the user's choice")
        XCTAssertEqual(confirmation.actions.map(\.title), ["Cancel", "Block"])
        XCTAssertEqual(confirmation.actions.last?.style, .destructive)
        confirmation.dismiss(animated: false)
        await settle { fixture.0.presentedViewController == nil }
        XCTAssertFalse(blocked, "Cancelling must leave the author unblocked")
        XCTAssertEqual(fixture.0.tableView(table, numberOfRowsInSection: 0), 2)
        XCTAssertEqual(changes, 0)

    }
    func testCommentAndSupportAppearancesRestoreTheirNavigationBarVisibility() {
        let comments = VideoCommentsViewController(videoID: videoID, service: CommentSafetyServer { _ in
            (200, ["items":[], "next_cursor":NSNull()])
        })
        let navigation = UINavigationController(rootViewController: comments)
        let support = CommentSafetySupportServer(id: commentID)
        let reports = MyReportsViewController(service: support)
        let detail = ReportDetailViewController(service: support, id: commentID, source: .social)
        defer { detail.endCommunitySession(); reports.endCommunitySession(); comments.endCommunitySession() }
        navigation.loadViewIfNeeded(); comments.loadViewIfNeeded()
        // Drive the public appearance callbacks deterministically. The root's
        // installed-UI acceptance covers the complete modal/row/back gestures.
        comments.viewWillAppear(false)
        XCTAssertTrue(navigation.isNavigationBarHidden, "Comments own their custom DISCUSS header")
        navigation.pushViewController(reports, animated: false)
        reports.loadViewIfNeeded(); reports.viewWillAppear(false)
        XCTAssertTrue(navigation.topViewController === reports)
        XCTAssertFalse(navigation.isNavigationBarHidden, "My Reports must expose its title and back control after comments")
        navigation.pushViewController(detail, animated: false)
        detail.loadViewIfNeeded(); detail.viewWillAppear(false)
        XCTAssertTrue(navigation.topViewController === detail)
        XCTAssertFalse(navigation.isNavigationBarHidden, "Report detail must expose its title and back control")
        navigation.popViewController(animated: false); reports.viewWillAppear(false)
        XCTAssertTrue(navigation.topViewController === reports)
        XCTAssertFalse(navigation.isNavigationBarHidden)
        navigation.popViewController(animated: false); comments.viewWillAppear(false)
        XCTAssertTrue(navigation.topViewController === comments)
        XCTAssertTrue(navigation.isNavigationBarHidden, "Returning must restore comments' custom header without a duplicate system bar")
    }

    private func screen(override: (([String: Any]) -> (Int, [String: Any])?)? = nil) async throws -> (VideoCommentsViewController, UIWindow) {
        let peer: [String: Any] = ["id":commentID.uuidString,"video_id":videoID.uuidString,"author":["id":authorID.uuidString,"display_name":"Traveler"],"body":"A travel thought","created_at":"2026-12-04T00:00:00Z","is_owner":false]
        var own = peer; own["id"] = UUID().uuidString; own["is_owner"] = true
        let service = CommentSafetyServer { body in
            if let result = override?(body) { return result }
            guard body["action"] as? String == "comments" else { throw URLError(.unsupportedURL) }
            return (200, ["items":[peer,own],"next_cursor":NSNull()])
        }
        let controller = VideoCommentsViewController(videoID: videoID, service: service)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)); window.rootViewController = controller; window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        await settle { descendants(controller.view).compactMap { $0 as? UITableView }.contains { controller.tableView($0, numberOfRowsInSection: 0) == 2 } }
        let table = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? UITableView }.first)
        XCTAssertEqual(controller.tableView(table, numberOfRowsInSection: 0), 2, "Service fixture must load before checking missing safety controls")
        return (controller, window)
    }
    private func options(_ table: UITableView, row: Int) throws -> UIButton {
        guard let source = table.dataSource, source.tableView(table, numberOfRowsInSection: 0) > row else { throw AccountError.invalidResponse }
        let cell = source.tableView(table, cellForRowAt: IndexPath(row: row, section: 0))
        return try XCTUnwrap(descendants(cell).compactMap { $0 as? UIButton }.first { $0.accessibilityLabel == "Comment options" })
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
    private func settle(_ condition: () -> Bool) async {
        for _ in 0..<200 { if condition() { return }; try? await Task.sleep(nanoseconds: 10_000_000) }
    }
}
@MainActor private final class CommentSafetyServer: CommunityCommentServing {
    var support: SupportService? { nil }
    private let respond: ([String: Any]) throws -> (Int, [String: Any])
    init(respond: @escaping ([String: Any]) throws -> (Int, [String: Any])) { self.respond = respond }
    func call<T: Decodable>(_ action: String, fields: [String: Any]) async throws -> T {
        var body = fields; body["action"] = action
        let (status, response) = try respond(body)
        if status != 200 { throw AccountError.server(code:"community_unavailable",message:"Please try again.",status:status) }
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: response))
    }
    func block(_ authorID: UUID) async throws { let _: CommunityOK = try await call("block", fields:["author_id":authorID.uuidString,"value":true]) }
}

@MainActor private final class CommentSafetySupportServer: SupportServing {
    private let id: UUID
    var requestedIDs: [UUID] = []
    var requestedSources: [SupportSource] = []
    init(id: UUID) { self.id = id }
    private var report: SupportReport {
        SupportReport(id: id, source: .social, targetType: "comment", reason: "harassment", details: "Specific concern", createdAt: "2026-12-04T00:00:00Z", status: "pending", reviewedAt: nil, outcome: nil)
    }
    func bootstrap() async throws -> SupportConfiguration { throw AccountError.invalidResponse }
    func reports(cursor: SupportCursor?) async throws -> SupportPage { SupportPage(items: [report], nextCursor: nil) }
    func report(id: UUID, source: SupportSource) async throws -> SupportReport {
        requestedIDs.append(id); requestedSources.append(source)
        guard id == self.id, source == .social else { throw AccountError.invalidResponse }
        return report
    }
}

