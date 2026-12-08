import XCTest
import UIKit
import UniformTypeIdentifiers
import ImageIO
@testable import Kiko

final class PhotoPublishingTests: XCTestCase {
    @MainActor
    func testLoadedPhotoKeepsPublishPreviewWithinItsDesignedSize() throws {
        let configuration = AppConfiguration(supabaseURL: URL(string: "https://example.invalid")!, publicAPIKey: "unused", termsURL: nil, privacyURL: nil)
        let account = AccountStore(api: AccountAPI(configuration: configuration), storage: PhotoLayoutCredentials())
        let controller = PublishVideoViewController(service: CommunityService(configuration: configuration, account: account))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let remove = try XCTUnwrap(descendants(controller.view).first { $0.accessibilityLabel == "Remove selected media" })
        let selection = try XCTUnwrap(remove.superview)
        let cover = try XCTUnwrap(selection.subviews.compactMap { $0 as? UIImageView }.first)
        cover.image = UIGraphicsImageRenderer(size: CGSize(width: 720, height: 1280)).image { $0.fill(CGRect(x: 0, y: 0, width: 720, height: 1280)) }
        controller.view.layoutIfNeeded()
        XCTAssertEqual(selection.bounds.width, 140, accuracy: 0.5)
        XCTAssertEqual(selection.bounds.height, 140, accuracy: 0.5)
    }

    @MainActor
    func testPhotoPreviewNavigationTitleHasVisibleContrast() throws {
        let controller = PhotoGalleryViewController(urls: [])
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded(); controller.loadViewIfNeeded()
        let appearance = try XCTUnwrap(controller.navigationItem.standardAppearance)
        XCTAssertEqual(appearance.backgroundColor, .black)
        XCTAssertEqual(appearance.titleTextAttributes[.foregroundColor] as? UIColor, .white)
        XCTAssertEqual(controller.navigationItem.scrollEdgeAppearance?.titleTextAttributes[.foregroundColor] as? UIColor, .white)
    }

    func testPhotoDecodeKeepsOrderedImagesAndNeverTreatsTombstoneAsMedia() throws {
        let id = UUID().uuidString
        let json = "{\"id\":\"\(id)\",\"available\":true,\"media_type\":\"image\",\"image_urls\":[\"https://example.com/1.jpg\",null,\"https://example.com/3.jpg\"],\"video_url\":null}"
        let post = try JSONDecoder().decode(CommunityVideo.self, from: Data(json.utf8))
        XCTAssertTrue(post.isPhoto); XCTAssertEqual(post.imageURLs.count, 3)
        XCTAssertEqual(post.imageURLs[2]?.lastPathComponent, "3.jpg"); XCTAssertNil(post.videoURL)
        let tombstone = json.replacingOccurrences(of: "\"available\":true", with: "\"available\":false")
        let hidden = try JSONDecoder().decode(CommunityVideo.self, from: Data(tombstone.utf8))
        XCTAssertFalse(hidden.isPhoto); XCTAssertNil(hidden.mediaType); XCTAssertTrue(hidden.imageURLs.isEmpty)
        let legacy = try JSONDecoder().decode(CommunityVideo.self, from: Data("{\"id\":\"\(id)\",\"available\":true}".utf8))
        XCTAssertEqual(legacy.mediaType, "video"); XCTAssertTrue(legacy.imageURLs.isEmpty)
    }

    func testPhotoManifestUsesOrderedImageSizesAndNoVideoFields() {
        let manifest = photoManifest()
        XCTAssertEqual(manifest.fields["media_type"] as? String, "image")
        XCTAssertEqual((manifest.fields["images"] as? [[String: Int]])?.map { $0["bytes"]! }, [10, 20, 30])
        for field in ["video_bytes", "cover_bytes", "duration_seconds", "width", "height"] { XCTAssertNil(manifest.fields[field]) }
        XCTAssertNoThrow(try PreparedPhotos.validate(count: 1)); XCTAssertNoThrow(try PreparedPhotos.validate(count: 9))
        XCTAssertThrowsError(try PreparedPhotos.validate(count: 0)); XCTAssertThrowsError(try PreparedPhotos.validate(count: 10))
    }

    @MainActor
    func testPartialPhotoFailureResumesOnlyMissingImagesInOrder() async throws {
        let manifest = photoManifest()
        let server = PhotoServer()
        server.preparations = [try preparation(manifest.id, uploaded: [false, false, false]), try preparation(manifest.id, uploaded: [true, false, false])]
        let uploader = PhotoUploader(); uploader.failSecondOnce = true
        let operation = PhotoPublishOperation(manifest: manifest, service: server, uploader: uploader)
        do { _ = try await operation.run(); XCTFail("Second photo upload should fail") } catch { XCTAssertTrue(error is URLError) }
        XCTAssertFalse(operation.uploadComplete)
        let receipt = try await operation.run()
        XCTAssertEqual(receipt.video.id, manifest.id)
        XCTAssertEqual(uploader.files.map(\.lastPathComponent), ["image-1.jpg", "image-2.jpg", "image-2.jpg", "image-3.jpg"])
        XCTAssertEqual(server.fields.count, 2)
        XCTAssertEqual(server.fields.compactMap { $0["id"] as? String }, [manifest.id.uuidString.lowercased(), manifest.id.uuidString.lowercased()])
        XCTAssertEqual(server.submitted, [manifest.id])
    }

    @MainActor
    func testLostPhotoSubmitResponseDoesNotUploadOrChargeNewPostOnRetry() async throws {
        let manifest = photoManifest()
        let server = PhotoServer(); server.loseFirstSubmit = true
        server.preparations = [try preparation(manifest.id, uploaded: [false, false, false])]
        let uploader = PhotoUploader()
        let operation = PhotoPublishOperation(manifest: manifest, service: server, uploader: uploader)
        do { _ = try await operation.run(); XCTFail("Submit response should be lost") } catch { XCTAssertTrue(error is URLError) }
        XCTAssertTrue(operation.uploadComplete)
        _ = try await operation.run()
        XCTAssertEqual(server.fields.count, 1); XCTAssertEqual(uploader.files.count, 3)
        XCTAssertEqual(server.submitted, [manifest.id, manifest.id])
    }

    @MainActor
    func testWrongPhotoManifestResponseCannotUploadOrSubmit() async throws {
        let manifest = photoManifest()
        let server = PhotoServer(); server.preparations = [try preparation(manifest.id, uploaded: [false])]
        let uploader = PhotoUploader()
        let operation = PhotoPublishOperation(manifest: manifest, service: server, uploader: uploader)
        do { _ = try await operation.run(); XCTFail("Server manifest count must match") } catch { XCTAssertEqual(error as? AccountError, .invalidResponse) }
        XCTAssertTrue(uploader.files.isEmpty); XCTAssertTrue(server.submitted.isEmpty)
        operation.invalidate()
        do { _ = try await operation.run(); XCTFail("Cancelled post must not restart") } catch { XCTAssertTrue(error is CancellationError) }
    }

    @MainActor
    func testPhotoPreparationResizesAndWritesFreshJpegWithoutSourceMetadata() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KikoPhotoPreparation-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sourceURL = folder.appendingPathComponent("source.jpg")
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2800, height: 1400), format: format).image { context in UIColor.orange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 2800, height: 1400)) }
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(sourceURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 40.1, kCGImagePropertyGPSLongitude: 100.1]] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.jpeg.identifier, fileOptions: [], visibility: .all) { completion in completion(sourceURL, false, nil); return nil }
        let photos = try await MediaPreparer.preparePhotos(providers: [provider])
        defer { photos.removeTemporaryFiles() }
        let prepared = try XCTUnwrap(photos.images.first)
        XCTAssertEqual(prepared.width, 2048); XCTAssertEqual(prepared.height, 1024)
        XCTAssertLessThanOrEqual(prepared.bytes, 2 * 1024 * 1024)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(prepared.url as CFURL, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        XCTAssertEqual(CGImageSourceGetType(source) as String?, UTType.jpeg.identifier)
        photos.removeTemporaryFiles()
        XCTAssertFalse(FileManager.default.fileExists(atPath: photos.folder.path))
    }

    private func photoManifest() -> PublishPhotoManifest {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("KikoPhotoDummy-\(UUID())")
        return PublishPhotoManifest(id: UUID(), caption: "A day by the sea", destinationID: nil,
            media: PreparedPhotos(folder: folder, images: (1...3).map { PreparedPhoto(url: folder.appendingPathComponent("image-\($0).jpg"), bytes: $0 * 10, width: 100, height: 200) }))
    }
    private func preparation(_ id: UUID, uploaded: [Bool]) throws -> UploadPreparation {
        let targets: [Any] = uploaded.map { value -> Any in value ? NSNull() : ["url":"https://example.com/upload.jpg", "method":"PUT", "headers":["Content-Type":"image/jpeg"]] }
        let data = try JSONSerialization.data(withJSONObject: ["id":id.uuidString,"image_uploads":targets,"image_uploaded":uploaded])
        return try JSONDecoder().decode(UploadPreparation.self, from: data)
    }
}

@MainActor private final class PhotoServer: PublishVideoServing {
    var preparations: [UploadPreparation] = []
    var fields: [[String: Any]] = []
    var submitted: [UUID] = []
    var loseFirstSubmit = false
    func prepareUpload(fields: [String: Any]) async throws -> UploadPreparation { self.fields.append(fields); return preparations.removeFirst() }
    func submitVideo(id: UUID) async throws -> VideoSubmission {
        submitted.append(id)
        if loseFirstSubmit { loseFirstSubmit = false; throw URLError(.networkConnectionLost) }
        let data = Data("{\"video\":{\"id\":\"\(id)\",\"available\":true,\"media_type\":\"image\",\"status\":\"pending\"},\"wallet\":{\"available\":10,\"reserved\":10,\"claimed_today\":false,\"next_day\":1,\"next_reward\":10}}".utf8)
        return try JSONDecoder().decode(VideoSubmission.self, from: data)
    }
}
private final class PhotoLayoutCredentials: CredentialStoring {
    func read() throws -> SessionCredentials? { nil }
    func save(_ credentials: SessionCredentials) throws {}
    func clear() throws {}
}
@MainActor private final class PhotoUploader: PublishFileUploading {
    var files: [URL] = []
    var failSecondOnce = false
    func upload(_ file: URL, target: UploadTarget, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws {
        files.append(file)
        if failSecondOnce && file.lastPathComponent == "image-2.jpg" { failSecondOnce = false; throw URLError(.networkConnectionLost) }
        progress(1)
    }
}
