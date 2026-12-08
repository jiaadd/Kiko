import AVKit
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct PublishVideoManifest {
    let id: UUID
    let caption: String
    let destinationID: String?
    let media: PreparedVideo
    var topicID: String? = nil

    var fields: [String: Any] {
        var values: [String: Any] = [
            "id": id.uuidString.lowercased(), "caption": caption,
            "duration_seconds": media.duration, "width": media.width, "height": media.height,
            "video_bytes": media.videoBytes, "cover_bytes": media.coverBytes
        ]
        if let destinationID { values["destination_id"] = destinationID }
        if let topicID { values["topic_id"] = topicID }
        return values
    }
}

@MainActor
protocol PublishVideoServing {
    func prepareUpload(fields: [String: Any]) async throws -> UploadPreparation
    func submitVideo(id: UUID) async throws -> VideoSubmission
}

extension CommunityService: PublishVideoServing {
    func prepareUpload(fields: [String: Any]) async throws -> UploadPreparation {
        try await call("prepare_upload", fields: fields)
    }
    func submitVideo(id: UUID) async throws -> VideoSubmission {
        try await call("submit", fields: ["id": id.uuidString.lowercased()])
    }
}

@MainActor
protocol PublishFileUploading {
    func upload(_ file: URL, target: UploadTarget, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws
}

extension MediaUploader: PublishFileUploading {}

@MainActor
protocol PostPublishing: AnyObject {
    var id: UUID { get }
    var uploadComplete: Bool { get }
    var onStage: ((String) -> Void)? { get set }
    var onProgress: ((Float) -> Void)? { get set }
    func run() async throws -> VideoSubmission
    func invalidate()
}

@MainActor
final class VideoPublishOperation: PostPublishing {
    let manifest: PublishVideoManifest
    var id: UUID { manifest.id }
    private let service: any PublishVideoServing
    private let uploader: any PublishFileUploading
    private(set) var uploadComplete = false
    private var invalidated = false
    var onStage: ((String) -> Void)?
    var onProgress: ((Float) -> Void)?

    init(manifest: PublishVideoManifest, service: any PublishVideoServing, uploader: any PublishFileUploading) {
        self.manifest = manifest; self.service = service; self.uploader = uploader
    }

    func invalidate() {
        invalidated = true; onStage = nil; onProgress = nil
        manifest.media.removeTemporaryFiles()
    }

    private func checkActive() throws {
        try Task.checkCancellation()
        if invalidated { throw CancellationError() }
    }

    func run() async throws -> VideoSubmission {
        try checkActive()
        if !uploadComplete {
            onStage?("Preparing upload…")
            let preparation = try await service.prepareUpload(fields: manifest.fields)
            try checkActive()
            guard preparation.id == manifest.id else { throw AccountError.invalidResponse }
            try await uploadMissing(with: preparation)
            try checkActive()
            uploadComplete = true
        }
        try checkActive()
        onStage?("Confirming submission…")
        let receipt = try await service.submitVideo(id: manifest.id)
        try checkActive()
        guard receipt.video.id == manifest.id, ["pending", "published"].contains(receipt.video.status ?? "") else {
            throw AccountError.invalidResponse
        }
        return receipt
    }

    private func uploadMissing(with preparation: UploadPreparation) async throws {
        let total = Double(manifest.media.videoBytes + manifest.media.coverBytes)
        var completed = 0.0
        if preparation.videoUploaded { completed += Double(manifest.media.videoBytes) }
        if preparation.coverUploaded { completed += Double(manifest.media.coverBytes) }
        onProgress?(Float(completed / total))
        if !preparation.videoUploaded {
            try checkActive()
            guard let target = preparation.videoUpload else { throw AccountError.invalidResponse }
            onStage?("Uploading video…")
            let base = completed
            let videoBytes = manifest.media.videoBytes
            try await uploader.upload(manifest.media.videoURL, target: target) { [weak self] fraction in
                guard let self, !self.invalidated else { return }
                self.onProgress?(Float((base + Double(videoBytes) * fraction) / total))
            }
            try checkActive()
            completed += Double(manifest.media.videoBytes)
        }
        if !preparation.coverUploaded {
            try checkActive()
            guard let target = preparation.coverUpload else { throw AccountError.invalidResponse }
            onStage?("Uploading cover…")
            let base = completed
            let coverBytes = manifest.media.coverBytes
            try await uploader.upload(manifest.media.coverURL, target: target) { [weak self] fraction in
                guard let self, !self.invalidated else { return }
                self.onProgress?(Float((base + Double(coverBytes) * fraction) / total))
            }
            try checkActive()
        }
        onProgress?(1)
    }
}

struct PublishPhotoManifest {
    let id: UUID
    let caption: String
    let destinationID: String?
    let media: PreparedPhotos
    var topicID: String? = nil
    var fields: [String: Any] {
        var values: [String: Any] = ["id": id.uuidString.lowercased(), "caption": caption, "media_type": "image",
            "images": media.images.map { ["bytes": $0.bytes, "width": $0.width, "height": $0.height] }]
        if let destinationID { values["destination_id"] = destinationID }
        if let topicID { values["topic_id"] = topicID }
        return values
    }
}

@MainActor
final class PhotoPublishOperation: PostPublishing {
    let manifest: PublishPhotoManifest
    var id: UUID { manifest.id }
    private let service: any PublishVideoServing
    private let uploader: any PublishFileUploading
    private var invalidated = false
    private(set) var uploadComplete = false
    var onStage: ((String) -> Void)?
    var onProgress: ((Float) -> Void)?
    init(manifest: PublishPhotoManifest, service: any PublishVideoServing, uploader: any PublishFileUploading) {
        self.manifest = manifest; self.service = service; self.uploader = uploader
    }
    func invalidate() { invalidated = true; onStage = nil; onProgress = nil; manifest.media.removeTemporaryFiles() }
    private func checkActive() throws {
        try Task.checkCancellation()
        if invalidated { throw CancellationError() }
    }
    func run() async throws -> VideoSubmission {
        try checkActive()
        try PreparedPhotos.validate(count: manifest.media.images.count)
        if !uploadComplete {
            onStage?("Preparing upload…")
            let preparation = try await service.prepareUpload(fields: manifest.fields)
            try checkActive()
            guard preparation.id == id, preparation.imageUploaded.count == manifest.media.images.count,
                  preparation.imageUploads.count == manifest.media.images.count else { throw AccountError.invalidResponse }
            let total = Double(manifest.media.images.reduce(0) { $0 + $1.bytes })
            guard total > 0 else { throw AccountError.invalidResponse }
            var completed = zip(manifest.media.images, preparation.imageUploaded).reduce(0.0) { $0 + ($1.1 ? Double($1.0.bytes) : 0) }
            onProgress?(Float(completed / total))
            for (index, image) in manifest.media.images.enumerated() where !preparation.imageUploaded[index] {
                try checkActive()
                guard let target = preparation.imageUploads[index] else { throw AccountError.invalidResponse }
                onStage?("Uploading photo \(index + 1) of \(manifest.media.images.count)…")
                let base = completed
                try await uploader.upload(image.url, target: target) { [weak self] fraction in
                    guard let self, !self.invalidated else { return }
                    self.onProgress?(Float((base + Double(image.bytes) * fraction) / total))
                }
                try checkActive(); completed += Double(image.bytes)
            }
            uploadComplete = true; onProgress?(1)
        }
        try checkActive(); onStage?("Confirming submission…")
        let receipt = try await service.submitVideo(id: id)
        try checkActive()
        guard receipt.video.id == id, ["pending", "published"].contains(receipt.video.status ?? "") else { throw AccountError.invalidResponse }
        return receipt
    }
}

@MainActor
final class PublishVideoViewController: UIViewController, CommunityScreenLifecycle, PHPickerViewControllerDelegate, UITextViewDelegate {
    private let content = UIStackView()
    private let captionPlaceholder = UILabel()
    private let service: CommunityService
    private let uploader = MediaUploader()
    private let cover = UIImageView()
    private let selectionHint = UILabel()
    private let pickButton = UIButton(type: .system)
    private let previewButton = UIButton(type: .system)
    private let clearButton = UIButton(type: .system)
    private let captionView = UITextView()
    private let counter = UILabel()
    private let destinationButton = UIButton(type: .system)
    private let clearDestinationButton = UIButton(type: .system)
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let statusLabel = UILabel()
    private let submitButton = ClimbUI.button("Share now     🪙 99") {}
    private let cancelButton = UIButton(type: .system)

    private var media: PreparedVideo?
    private var photos: PreparedPhotos?
    private var pickingPhotos = false
    private var videoID: UUID?
    private var destination: TravelDestination?
    private var publishFlow: (any PostPublishing)?
    private var exportTask: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var generation = 0
    private var ended = false
    private var status = "Choose up to 9 photos or a video between 1 and 60 seconds (up to 30 MB)."

    var topicID: String?
    private let topicButton = UIButton(type: .system)
    var onNeedsDiamonds: (() -> Void)?
    var onSubmitted: (() -> Void)?

    init(service: CommunityService) {
        self.service = service
        super.init(nibName: nil, bundle: nil)
        title = "Post"
        tabBarItem.title = "Post"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() { view = TravelBackgroundView() }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
    override func viewDidLoad() {
        super.viewDidLoad(); overrideUserInterfaceStyle = .dark
        let scroll = UIScrollView(); scroll.keyboardDismissMode = .interactive
        content.axis = .vertical; content.spacing = 18
        let back = ClimbUI.icon("arrow.backward", label: "Back") { [weak self] in self?.navigationController?.popViewController(animated: true) }
        let title = ClimbUI.label("Post", 18, heavy: true); title.textAlignment = .center
        let header = ClimbUI.stack([back, title, UIView()], horizontal: true); header.arrangedSubviews.last?.widthAnchor.constraint(equalToConstant: 44).isActive = true
        [header, scroll, content, submitButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(header); view.addSubview(scroll); scroll.addSubview(content); view.addSubview(submitButton)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12), header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 18), scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: submitButton.topAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16), content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 18), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -18), content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -36),
            submitButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18), submitButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18), submitButton.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -20)
        ])
        let captionBox = UIView(); ClimbUI.rounded(captionBox)
        captionView.delegate = self; captionView.font = ClimbUI.font(16); captionView.textColor = .white; captionView.backgroundColor = .clear; captionView.textContainerInset = .init(top: 16, left: 12, bottom: 28, right: 12); captionView.accessibilityLabel = "Share your climbing story, up to 500 characters"
        captionPlaceholder.text = "Share your climbing story..."; captionPlaceholder.textColor = ClimbUI.secondary; captionPlaceholder.font = ClimbUI.font(15); captionPlaceholder.isUserInteractionEnabled = false
        counter.font = ClimbUI.font(11); counter.textColor = ClimbUI.secondary
        [captionView, captionPlaceholder, counter].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; captionBox.addSubview($0) }
        NSLayoutConstraint.activate([captionBox.heightAnchor.constraint(equalToConstant: 250), captionView.topAnchor.constraint(equalTo: captionBox.topAnchor), captionView.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor), captionView.trailingAnchor.constraint(equalTo: captionBox.trailingAnchor), captionView.bottomAnchor.constraint(equalTo: captionBox.bottomAnchor), captionPlaceholder.topAnchor.constraint(equalTo: captionBox.topAnchor, constant: 16), captionPlaceholder.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor, constant: 18), counter.bottomAnchor.constraint(equalTo: captionBox.bottomAnchor, constant: -10), counter.trailingAnchor.constraint(equalTo: captionBox.trailingAnchor, constant: -14)])
        content.addArrangedSubview(captionBox)
        let selection = UIView(); ClimbUI.rounded(selection); selection.translatesAutoresizingMaskIntoConstraints = false
        let holder = UIView(); holder.addSubview(selection); content.addArrangedSubview(holder)
        NSLayoutConstraint.activate([selection.leadingAnchor.constraint(equalTo: holder.leadingAnchor), selection.topAnchor.constraint(equalTo: holder.topAnchor), selection.bottomAnchor.constraint(equalTo: holder.bottomAnchor), selection.widthAnchor.constraint(equalToConstant: 140), selection.heightAnchor.constraint(equalToConstant: 140)])
        cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true
        pickButton.setImage(UIImage(systemName: "camera.fill"), for: .normal); pickButton.tintColor = ClimbUI.lime; pickButton.addAction(UIAction { [weak self] _ in self?.chooseMedia() }, for: .touchUpInside)
        previewButton.tintColor = .white; previewButton.backgroundColor = UIColor.black.withAlphaComponent(0.6); previewButton.layer.cornerRadius = 12; previewButton.addAction(UIAction { [weak self] _ in self?.preview() }, for: .touchUpInside)
        clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal); clearButton.tintColor = .white; clearButton.accessibilityLabel = "Remove selected media"; clearButton.addAction(UIAction { [weak self] _ in self?.clearSelection() }, for: .touchUpInside)
        [cover, pickButton, previewButton, clearButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; selection.addSubview($0) }
        NSLayoutConstraint.activate([cover.leadingAnchor.constraint(equalTo: selection.leadingAnchor), cover.trailingAnchor.constraint(equalTo: selection.trailingAnchor), cover.topAnchor.constraint(equalTo: selection.topAnchor), cover.bottomAnchor.constraint(equalTo: selection.bottomAnchor), pickButton.leadingAnchor.constraint(equalTo: selection.leadingAnchor), pickButton.trailingAnchor.constraint(equalTo: selection.trailingAnchor), pickButton.topAnchor.constraint(equalTo: selection.topAnchor), pickButton.bottomAnchor.constraint(equalTo: selection.bottomAnchor), previewButton.leadingAnchor.constraint(equalTo: selection.leadingAnchor, constant: 6), previewButton.trailingAnchor.constraint(equalTo: selection.trailingAnchor, constant: -6), previewButton.bottomAnchor.constraint(equalTo: selection.bottomAnchor, constant: -8), previewButton.heightAnchor.constraint(equalToConstant: 44), clearButton.trailingAnchor.constraint(equalTo: selection.trailingAnchor), clearButton.topAnchor.constraint(equalTo: selection.topAnchor), clearButton.widthAnchor.constraint(equalToConstant: 44), clearButton.heightAnchor.constraint(equalToConstant: 44)])
        topicButton.setTitle("Choose a topic (optional)  \u{203a}", for: .normal); topicButton.tintColor = ClimbUI.lime; topicButton.contentHorizontalAlignment = .left; topicButton.heightAnchor.constraint(equalToConstant: 44).isActive = true; topicButton.addAction(UIAction { [weak self] _ in self?.chooseTopic() }, for: .touchUpInside); content.addArrangedSubview(topicButton)
        content.addArrangedSubview(ClimbUI.label("99 Coins are reserved during review. You pay only when your post is published.", 12, color: ClimbUI.secondary))
        progressView.progressTintColor = ClimbUI.lime; content.addArrangedSubview(progressView)
        statusLabel.textColor = ClimbUI.secondary; statusLabel.font = ClimbUI.font(13); statusLabel.numberOfLines = 0; content.addArrangedSubview(statusLabel)
        cancelButton.setTitle("Cancel upload", for: .normal); cancelButton.tintColor = ClimbUI.secondary; cancelButton.addAction(UIAction { [weak self] _ in self?.clearSelection() }, for: .touchUpInside); content.addArrangedSubview(cancelButton)
        submitButton.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside); render()
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isMovingFromParent || isBeingDismissed || navigationController?.isBeingDismissed == true { endCommunitySession() } }
    private func chooseTopic() {
        guard !ended, publishFlow == nil else { return }; let epoch = generation
        Task { [weak self] in
            guard let self else { return }
            do {
                let catalog: ClimbCatalog = try await self.service.call("climb_catalog")
                guard !self.ended, epoch == self.generation, self.presentedViewController == nil else { return }
                let sheet = UIAlertController(title: "Topic", message: nil, preferredStyle: .actionSheet)
                for topic in catalog.topics { sheet.addAction(UIAlertAction(title: "#" + topic.title, style: .default) { [weak self] _ in self?.topicID = topic.id; self?.render() }) }
                sheet.addAction(UIAlertAction(title: "No topic", style: .default) { [weak self] _ in self?.topicID = nil; self?.render() }); sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel)); sheet.popoverPresentationController?.sourceView = self.topicButton; self.present(sheet, animated: true)
            } catch { if !self.ended, epoch == self.generation { self.communityError(error) } }
        }
    }

    func refreshCommunityScreen() { guard !ended else { return }; render() }

    func endCommunitySession() {
        guard !ended else { return }
        ended = true
        discardCurrent()
        destination = nil
        captionView.text = ""
        render()
    }

    private func render() {
        guard isViewLoaded else { return }
        let working = exportTask != nil || operation != nil
        let locked = publishFlow != nil
        pickButton.setTitle(nil, for: .normal)
        topicButton.setTitle(topicID.map { "#" + $0.replacingOccurrences(of: "-", with: " ").capitalized } ?? "Choose a topic (optional)", for: .normal)
        topicButton.isEnabled = !locked && !working && !ended
        let selected = media != nil || photos != nil
        pickButton.isHidden = selected
        pickButton.accessibilityLabel = "Add photos or video"
        pickButton.isEnabled = !ended
        previewButton.isHidden = !selected
        previewButton.setTitle(photos.map { "\($0.images.count) photos" } ?? "◉  Preview", for: .normal)
        clearButton.isHidden = !selected && exportTask == nil && publishFlow == nil
        captionView.isEditable = !locked && !ended
        destinationButton.isEnabled = !locked && !ended
        destinationButton.setTitle(destination?.label ?? "Add destination", for: .normal)
        clearDestinationButton.isHidden = destination == nil || locked
        counter.text = "\(captionView.text?.unicodeScalars.count ?? 0)/500"
        captionPlaceholder.isHidden = !(captionView.text ?? "").isEmpty
        submitButton.isEnabled = selected && !working && !ended
        cancelButton.isHidden = !working
        progressView.isHidden = !working || exportTask != nil
        statusLabel.text = status
        statusLabel.isHidden = !working && (status.hasPrefix("Choose up to") || status == "Ready to submit.")
        if let url = media?.coverURL ?? photos?.images.first?.url, let image = UIImage(contentsOfFile: url.path) { cover.image = image }
        else { cover.image = nil }
        selectionHint.isHidden = cover.image != nil
    }

    private func chooseMedia() {
        guard !ended, exportTask == nil, operation == nil else { return }
        let choices = UIAlertController(title: "Add to your post", message: nil, preferredStyle: .actionSheet)
        choices.addAction(UIAlertAction(title: "Photos · up to 9", style: .default) { [weak self] _ in self?.chooseVideo(photos: true) })
        choices.addAction(UIAlertAction(title: "Video · up to 60 seconds", style: .default) { [weak self] _ in self?.chooseVideo(photos: false) })
        choices.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        choices.popoverPresentationController?.sourceView = pickButton
        present(choices, animated: true)
    }

    private func chooseVideo(photos choosingPhotos: Bool) {
        guard !ended else { return }
        if media != nil || photos != nil || exportTask != nil || operation != nil || publishFlow != nil {
            discardCurrent()
            status = "Choose up to 9 photos or a video between 1 and 60 seconds (up to 30 MB)."
            render()
        }
        pickingPhotos = choosingPhotos
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = choosingPhotos ? .images : .videos
        configuration.selectionLimit = choosingPhotos ? 9 : 1
        configuration.selection = .ordered
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard !ended, let provider = results.first?.itemProvider else { return }
        discardCurrent()
        let attempt = generation
        videoID = UUID()
        let isPhoto = pickingPhotos
        status = isPhoto ? "Preparing photos…" : "Preparing video…"
        exportTask = Task { [weak self] in
            do {
                if isPhoto {
                    let prepared = try await MediaPreparer.preparePhotos(providers: results.map(\.itemProvider))
                    guard let self, !self.ended, self.generation == attempt, !Task.isCancelled else { prepared.removeTemporaryFiles(); return }
                    self.photos = prepared
                } else {
                    let prepared = try await MediaPreparer.prepare(provider: provider)
                    guard let self, !self.ended, self.generation == attempt, !Task.isCancelled else { prepared.removeTemporaryFiles(); return }
                    self.media = prepared
                }
                guard let self, !self.ended, self.generation == attempt else { return }
                self.status = "Ready to submit."
                self.exportTask = nil
                self.render()
            } catch {
                guard let self, !self.ended, self.generation == attempt else { return }
                self.exportTask = nil
                self.videoID = nil
                self.status = "Media preparation failed. Choose photos or a video to try again."
                self.render()
                self.communityError(error)
            }
        }
        render()
    }

    private func preview() {
        guard !ended else { return }
        if let photos {
            let gallery = PhotoGalleryViewController(urls: photos.images.map(\.url))
            present(UINavigationController(rootViewController: gallery), animated: true)
            return
        }
        guard let media else { return }
        let player = AVPlayerViewController()
        player.player = AVPlayer(url: media.videoURL)
        present(player, animated: true) { player.player?.play() }
    }

    private func chooseDestination() {
        guard publishFlow == nil, !ended else { return }
        let picker = DestinationPickerViewController(service: service)
        picker.onSelect = { [weak self] value in self?.setDestination(value) }
        navigationController?.pushViewController(picker, animated: true)
    }

    private func setDestination(_ value: TravelDestination?) {
        guard publishFlow == nil, !ended else { return }
        destination = value
        render()
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard publishFlow == nil, !ended, let current = textView.text,
              let swiftRange = Range(range, in: current) else { return false }
        return current.replacingCharacters(in: swiftRange, with: text).unicodeScalars.count <= 500
    }
    func textViewDidChange(_ textView: UITextView) { render() }

    private func submit() {
        guard !ended, operation == nil, exportTask == nil, media != nil || photos != nil, let videoID else { return }
        let flow: any PostPublishing
        if let publishFlow { flow = publishFlow }
        else {
            do {
                let caption = try CommunityValidation.caption(captionView.text ?? "")
                if let photos {
                    flow = PhotoPublishOperation(manifest: PublishPhotoManifest(id: videoID, caption: caption, destinationID: destination?.id, media: photos, topicID: topicID), service: service, uploader: uploader)
                } else if let media {
                    flow = VideoPublishOperation(manifest: PublishVideoManifest(id: videoID, caption: caption, destinationID: destination?.id, media: media, topicID: topicID), service: service, uploader: uploader)
                } else { return }
            } catch { communityError(error); return }
            publishFlow = flow
        }
        let attempt = generation
        status = flow.uploadComplete ? "Confirming submission…" : "Preparing upload…"
        progressView.progress = flow.uploadComplete ? 1 : 0
        flow.onStage = { [weak self] stage in
            guard let self, !self.ended, self.generation == attempt else { return }
            self.status = stage; self.render()
        }
        flow.onProgress = { [weak self] fraction in
            guard let self, !self.ended, self.generation == attempt else { return }
            self.progressView.progress = fraction
        }
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let receipt = try await flow.run()
                guard !self.ended, self.generation == attempt, !Task.isCancelled else { return }
                self.finishSubmission(status: receipt.video.status ?? "pending")
            } catch {
                guard !self.ended, self.generation == attempt, !Task.isCancelled else { return }
                self.operation = nil
                self.status = "Submission didn't finish. Try again with the same post."
                self.render()
                self.handleSubmissionError(error)
            }
        }
        render()
    }

    private func handleSubmissionError(_ error: Error) {
        if let accountError = error as? AccountError,
           case .server(_, _, let code) = accountError, code == 402 {
            guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
            let alert = UIAlertController(title: "More Coins needed", message: "You need 99 Coins. Open Coin store, then return and retry this post.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Stay here", style: .cancel))
            alert.addAction(UIAlertAction(title: "Coin store", style: .default) { [weak self] _ in self?.onNeedsDiamonds?() })
            present(alert, animated: true)
        } else { communityError(error) }
    }

    private func finishSubmission(status submittedStatus: String) {
        generation += 1
        operation = nil
        media?.removeTemporaryFiles(); photos?.removeTemporaryFiles()
        media = nil; photos = nil; videoID = nil; publishFlow = nil
        destination = nil; captionView.text = ""
        progressView.progress = 0
        status = submittedStatus == "published" ? "Post published." : "Submitted for review."
        render()
        guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
        let confirmation = UIAlertController(title: status, message: submittedStatus == "published" ? "99 Coins were used to publish your post." : "99 Coins are reserved during review and returned if your post is not approved.", preferredStyle: .alert)
        confirmation.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in self?.onSubmitted?() })
        present(confirmation, animated: true)
    }

    private func clearSelection() {
        guard !ended else { return }
        discardCurrent()
        status = "Choose up to 9 photos or a video between 1 and 60 seconds (up to 30 MB)."
        render()
    }

    private func discardCurrent() {
        generation += 1
        let hadFlow = publishFlow != nil
        publishFlow?.invalidate()
        let previousOperation = operation
        exportTask?.cancel(); operation?.cancel()
        exportTask = nil; operation = nil
        let draftID = publishFlow?.id
        if !hadFlow { media?.removeTemporaryFiles(); photos?.removeTemporaryFiles() }
        media = nil; photos = nil; videoID = nil; publishFlow = nil
        progressView.progress = 0
        if let draftID {
            let service = service
            Task {
                await previousOperation?.value
                try? await service.delete(draftID)
            }
        }
    }
}
