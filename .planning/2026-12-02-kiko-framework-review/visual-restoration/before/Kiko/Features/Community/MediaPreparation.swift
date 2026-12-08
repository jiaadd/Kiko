import Foundation
import AVFoundation
import UIKit
import UniformTypeIdentifiers
import ImageIO

struct PreparedVideo {
    let folder: URL
    let videoURL: URL
    let coverURL: URL
    let duration: Double
    let width: Int
    let height: Int
    let videoBytes: Int
    let coverBytes: Int

    func removeTemporaryFiles() { try? FileManager.default.removeItem(at: folder) }
    static func validate(duration: Double, bytes: Int, width: Int, height: Int) throws {
        guard duration.isFinite, duration >= 1, duration <= 60 else { throw AccountError.validation("Choose a video between 1 and 60 seconds.") }
        guard bytes > 0, bytes <= 30 * 1024 * 1024 else { throw AccountError.validation("Your video needs to be 30 MB or less after export.") }
        guard (1...8192).contains(width), (1...8192).contains(height) else { throw AccountError.validation("This video format isn't supported.") }
    }
}

enum MediaPreparer {
    private static var workspace: URL { FileManager.default.temporaryDirectory.appendingPathComponent("KikoUploads", isDirectory: true) }

    /// No background uploads survive a process exit, so only our abandoned upload workspace is removed.
    static func removeAbandonedExports() { try? FileManager.default.removeItem(at: workspace) }

    static func prepare(provider: NSItemProvider) async throws -> PreparedVideo {
        let folder = workspace.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var completed = false
        defer { if !completed { try? FileManager.default.removeItem(at: folder) } }
        let identifier = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .movie) == true } ?? UTType.movie.identifier
        let fileExtension = UTType(identifier)?.preferredFilenameExtension ?? "mov"
        let input = folder.appendingPathComponent("selected-video").appendingPathExtension(fileExtension)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            provider.loadFileRepresentation(forTypeIdentifier: identifier) { url, error in
                guard let url else { continuation.resume(throwing: error ?? AccountError.validation("This video couldn't be opened.")); return }
                do {
                    // Item-provider file lifetime ends when its callback returns; copy inside this callback.
                    try FileManager.default.copyItem(at: url, to: input)
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
        try Task.checkCancellation()
        let asset = AVURLAsset(url: input)
        let duration = CMTimeGetSeconds(try await asset.load(.duration))
        guard duration.isFinite, duration >= 1, duration <= 60 else { throw AccountError.validation("Choose a video between 1 and 60 seconds.") }
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality), exporter.supportedFileTypes.contains(.mp4) else {
            throw AccountError.validation("This video couldn't be exported as MP4. Try a different video.")
        }
        let output = folder.appendingPathComponent("video.mp4")
        exporter.outputURL = output
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                exporter.exportAsynchronously {
                    if exporter.status == .completed { continuation.resume() }
                    else if exporter.status == .cancelled { continuation.resume(throwing: CancellationError()) }
                    else { continuation.resume(throwing: AccountError.validation("Your video couldn't be prepared. Please try another video.")) }
                }
            }
        }, onCancel: { exporter.cancelExport() })
        try Task.checkCancellation()
        let exported = AVURLAsset(url: output)
        guard let track = try await exported.loadTracks(withMediaType: .video).first else { throw AccountError.validation("No video track was found.") }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let displaySize = size.applying(transform)
        guard displaySize.width.isFinite, displaySize.height.isFinite,
              (1...8192).contains(abs(displaySize.width)), (1...8192).contains(abs(displaySize.height)) else { throw AccountError.validation("This video format isn't supported.") }
        let width = Int(abs(displaySize.width).rounded())
        let height = Int(abs(displaySize.height).rounded())
        let bytes = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        try PreparedVideo.validate(duration: duration, bytes: bytes, width: width, height: height)
        let generator = AVAssetImageGenerator(asset: exported)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        let image = try generator.copyCGImage(at: CMTime(seconds: min(0.5, duration / 2), preferredTimescale: 600), actualTime: nil)
        guard let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.75), jpeg.count <= 2 * 1024 * 1024 else {
            throw AccountError.validation("A cover image couldn't be prepared. Try a different video.")
        }
        let cover = folder.appendingPathComponent("cover.jpg")
        try jpeg.write(to: cover, options: .atomic)
        try? FileManager.default.removeItem(at: input)
        try Task.checkCancellation()
        completed = true
        return PreparedVideo(folder: folder, videoURL: output, coverURL: cover, duration: duration,
                             width: width, height: height, videoBytes: bytes, coverBytes: jpeg.count)
    }
}

private final class MediaUploadProgress: NSObject, URLSessionTaskDelegate {
    private let progress: @MainActor @Sendable (Double) -> Void
    init(progress: @escaping @MainActor @Sendable (Double) -> Void) { self.progress = progress }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let fraction = min(1, Double(totalBytesSent) / Double(totalBytesExpectedToSend))
        Task { @MainActor [progress] in progress(fraction) }
    }
}

final class MediaUploader {
    private let session: URLSession
    init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.httpCookieStorage = nil; config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 120; config.timeoutIntervalForResource = 240
        session = URLSession(configuration: config)
    }
    func upload(_ file: URL, target: UploadTarget, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws {
        guard target.url.scheme == "https", ["PUT", "POST"].contains(target.method) else { throw AccountError.invalidResponse }
        var request = URLRequest(url: target.url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = target.method
        target.headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, response) = try await session.upload(for: request, fromFile: file, delegate: MediaUploadProgress(progress: progress))
        guard let response = response as? HTTPURLResponse else { throw AccountError.invalidResponse }
        if response.statusCode == 409 { return } // Final submit verifies immutable object size/MIME before charging.
        guard (200..<300).contains(response.statusCode) else {
            let payload = try? JSONDecoder().decode(APIErrorPayload.self, from: data)
            if response.statusCode == 400, ["Duplicate", "ResourceAlreadyExists"].contains(payload?.symbolicCode ?? "") { return }
            throw AccountError.validation("Upload couldn't finish. Check your connection and try again.")
        }
    }
}


struct PreparedPhoto {
    let url: URL
    let bytes: Int
    let width: Int
    let height: Int
}

struct PreparedPhotos {
    let folder: URL
    let images: [PreparedPhoto]
    func removeTemporaryFiles() { try? FileManager.default.removeItem(at: folder) }
    static func validate(count: Int) throws {
        guard (1...9).contains(count) else { throw AccountError.validation("Choose between 1 and 9 photos.") }
    }
}

extension MediaPreparer {
    static func preparePhotos(providers: [NSItemProvider]) async throws -> PreparedPhotos {
        try PreparedPhotos.validate(count: providers.count)
        let folder = workspace.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var completed = false
        defer { if !completed { try? FileManager.default.removeItem(at: folder) } }
        var images: [PreparedPhoto] = []
        for (index, provider) in providers.enumerated() {
            try Task.checkCancellation()
            let identifier = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true } ?? UTType.image.identifier
            let input = folder.appendingPathComponent("selected-\(index)")
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                provider.loadFileRepresentation(forTypeIdentifier: identifier) { url, error in
                    guard let url else { continuation.resume(throwing: error ?? AccountError.validation("This photo couldn't be opened.")); return }
                    do {
                        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard bytes > 0, bytes <= 80 * 1024 * 1024 else { throw AccountError.validation("Choose a smaller photo.") }
                        try FileManager.default.copyItem(at: url, to: input)
                        continuation.resume()
                    } catch { continuation.resume(throwing: error) }
                }
            }
            try Task.checkCancellation()
            guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
                  let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2048,
                    kCGImageSourceShouldCacheImmediately: true
                  ] as CFDictionary) else { throw AccountError.validation("This photo format isn't supported.") }
            // Redrawing strips source EXIF/location and normalizes orientation and transparency.
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
            let image = UIGraphicsImageRenderer(size: CGSize(width: thumbnail.width, height: thumbnail.height), format: format).image { context in
                UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: thumbnail.width, height: thumbnail.height))
                UIImage(cgImage: thumbnail).draw(in: CGRect(x: 0, y: 0, width: thumbnail.width, height: thumbnail.height))
            }
            var jpeg: Data?
            for quality in [0.85, 0.7, 0.55, 0.4] {
                if let data = image.jpegData(compressionQuality: quality), data.count <= 2 * 1024 * 1024 { jpeg = data; break }
            }
            guard let jpeg else { throw AccountError.validation("This photo couldn't be resized. Try another photo.") }
            let output = folder.appendingPathComponent("image-\(index + 1).jpg")
            try jpeg.write(to: output, options: .atomic)
            try FileManager.default.removeItem(at: input)
            images.append(PreparedPhoto(url: output, bytes: jpeg.count, width: thumbnail.width, height: thumbnail.height))
        }
        try Task.checkCancellation()
        completed = true
        return PreparedPhotos(folder: folder, images: images)
    }
}
