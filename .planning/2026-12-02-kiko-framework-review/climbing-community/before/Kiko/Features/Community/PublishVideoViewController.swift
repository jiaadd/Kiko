import AVKit
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct PublishVideoManifest {
    let id: UUID
    let caption: String
    let destinationID: String?
    let media: PreparedVideo

    var fields: [String: Any] {
        var values: [String: Any] = [
            "id": id.uuidString.lowercased(), "caption": caption,
            "duration_seconds": media.duration, "width": media.width, "height": media.height,
            "video_bytes": media.videoBytes, "cover_bytes": media.coverBytes
        ]
        if let destinationID { values["destination_id"] = destinationID }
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
    var fields: [String: Any] {
        var values: [String: Any] = ["id": id.uuidString.lowercased(), "caption": caption, "media_type": "image",
            "images": media.images.map { ["bytes": $0.bytes, "width": $0.width, "height": $0.height] }]
        if let destinationID { values["destination_id"] = destinationID }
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
    private let submitButton = PrototypeUI.gradientButton("💎 Release")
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
        super.viewDidLoad()
        let scroll = UIScrollView(); scroll.keyboardDismissMode = .interactive
        content.axis = .vertical; content.spacing = 22
        [scroll, content].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(scroll); scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -18),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -36)
        ])
        let heading = PrototypeUI.heading("Post", size: 22)
        heading.textAlignment = .center; heading.backgroundColor = .white
        heading.layer.cornerRadius = 12; heading.clipsToBounds = true
        heading.heightAnchor.constraint(equalToConstant: 44).isActive = true
        content.addArrangedSubview(heading); content.setCustomSpacing(28, after: heading)
        let mediaRow = UIView(), selection = UIView()
        selection.backgroundColor = .white; selection.layer.cornerRadius = 20
        selection.layer.borderWidth = 0.5; selection.layer.borderColor = UIColor.black.cgColor; selection.clipsToBounds = true
        mediaRow.addSubview(selection); content.addArrangedSubview(mediaRow)
        selection.translatesAutoresizingMaskIntoConstraints = false
        let preferredWidth = selection.widthAnchor.constraint(equalToConstant: 250); preferredWidth.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            preferredWidth, selection.widthAnchor.constraint(lessThanOrEqualTo: mediaRow.widthAnchor),
            selection.centerXAnchor.constraint(equalTo: mediaRow.centerXAnchor),
            selection.topAnchor.constraint(equalTo: mediaRow.topAnchor), selection.bottomAnchor.constraint(equalTo: mediaRow.bottomAnchor),
            selection.heightAnchor.constraint(equalTo: selection.widthAnchor, multiplier: 1.2)
        ])
        cover.contentMode = .scaleAspectFill; cover.clipsToBounds = true
        pickButton.setImage(UIImage(systemName: "plus.app.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)), for: .normal)
        pickButton.tintColor = PrototypeUI.sky; pickButton.titleLabel?.font = PrototypeUI.font(14)
        var add = UIButton.Configuration.plain(); add.image = UIImage(systemName: "plus.app.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)); add.imagePlacement = .top; add.imagePadding = 8; add.baseForegroundColor = PrototypeUI.sky
        pickButton.configuration = add
        pickButton.addAction(UIAction { [weak self] _ in self?.chooseMedia() }, for: .touchUpInside)
        selectionHint.text = "Post photos or a video"; selectionHint.textColor = PrototypeUI.text
        selectionHint.font = PrototypeUI.font(13); selectionHint.textAlignment = .center
        previewButton.setTitle("◉  Preview", for: .normal); previewButton.backgroundColor = .white
        previewButton.setTitleColor(PrototypeUI.text, for: .normal); previewButton.layer.cornerRadius = 12
        previewButton.addAction(UIAction { [weak self] _ in self?.preview() }, for: .touchUpInside)
        clearButton.setImage(UIImage(systemName: "xmark.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22)), for: .normal)
        clearButton.tintColor = .white; clearButton.accessibilityLabel = "Remove selected media"
        clearButton.addAction(UIAction { [weak self] _ in self?.clearSelection() }, for: .touchUpInside)
        [cover, pickButton, selectionHint, previewButton, clearButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; selection.addSubview($0) }
        NSLayoutConstraint.activate([
            cover.topAnchor.constraint(equalTo: selection.topAnchor), cover.bottomAnchor.constraint(equalTo: selection.bottomAnchor),
            cover.leadingAnchor.constraint(equalTo: selection.leadingAnchor), cover.trailingAnchor.constraint(equalTo: selection.trailingAnchor),
            pickButton.centerXAnchor.constraint(equalTo: selection.centerXAnchor), pickButton.centerYAnchor.constraint(equalTo: selection.centerYAnchor, constant: -8),
            pickButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 80), pickButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            selectionHint.centerXAnchor.constraint(equalTo: selection.centerXAnchor), selectionHint.bottomAnchor.constraint(equalTo: selection.bottomAnchor, constant: -34),
            previewButton.centerXAnchor.constraint(equalTo: selection.centerXAnchor), previewButton.bottomAnchor.constraint(equalTo: selection.bottomAnchor, constant: -34),
            previewButton.widthAnchor.constraint(equalToConstant: 110), previewButton.heightAnchor.constraint(equalToConstant: 44),
            clearButton.trailingAnchor.constraint(equalTo: selection.trailingAnchor, constant: -2), clearButton.topAnchor.constraint(equalTo: selection.topAnchor, constant: 2),
            clearButton.widthAnchor.constraint(equalToConstant: 44), clearButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        let captionBox = UIView(); captionBox.backgroundColor = .white; captionBox.layer.cornerRadius = 12
        captionBox.layer.borderWidth = 0.5; captionBox.layer.borderColor = UIColor.black.cgColor
        captionView.delegate = self; captionView.font = PrototypeUI.font(16); captionView.textColor = PrototypeUI.text
        captionView.backgroundColor = .clear; captionView.textContainerInset = UIEdgeInsets(top: 14, left: 12, bottom: 28, right: 12)
        captionView.accessibilityLabel = "Caption, optional, up to 500 characters"
        captionPlaceholder.text = "Please input your thoughts.."; captionPlaceholder.textColor = .lightGray; captionPlaceholder.font = PrototypeUI.font(16)
        captionPlaceholder.isUserInteractionEnabled = false
        counter.font = PrototypeUI.font(13); counter.textColor = .gray; counter.textAlignment = .right
        [captionView, captionPlaceholder, counter].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; captionBox.addSubview($0) }
        content.addArrangedSubview(captionBox)
        NSLayoutConstraint.activate([
            captionBox.heightAnchor.constraint(equalToConstant: 120), captionView.topAnchor.constraint(equalTo: captionBox.topAnchor), captionView.bottomAnchor.constraint(equalTo: captionBox.bottomAnchor),
            captionView.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor), captionView.trailingAnchor.constraint(equalTo: captionBox.trailingAnchor),
            captionPlaceholder.leadingAnchor.constraint(equalTo: captionBox.leadingAnchor, constant: 17), captionPlaceholder.topAnchor.constraint(equalTo: captionBox.topAnchor, constant: 14),
            counter.trailingAnchor.constraint(equalTo: captionBox.trailingAnchor, constant: -16), counter.bottomAnchor.constraint(equalTo: captionBox.bottomAnchor, constant: -8)
        ])
        destinationButton.setImage(UIImage(systemName: "mappin.and.ellipse"), for: .normal); destinationButton.tintColor = PrototypeUI.text
        destinationButton.titleLabel?.font = PrototypeUI.font(14)
        destinationButton.addAction(UIAction { [weak self] _ in self?.chooseDestination() }, for: .touchUpInside)
        clearDestinationButton.setImage(UIImage(systemName: "xmark.circle"), for: .normal); clearDestinationButton.tintColor = .black
        clearDestinationButton.accessibilityLabel = "Clear destination"
        clearDestinationButton.addAction(UIAction { [weak self] _ in self?.setDestination(nil) }, for: .touchUpInside)
        clearDestinationButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        let destinationRow = UIStackView(arrangedSubviews: [destinationButton, clearDestinationButton]); destinationRow.heightAnchor.constraint(equalToConstant: 44).isActive = true
        content.addArrangedSubview(destinationRow); content.setCustomSpacing(10, after: destinationRow)
        let price = UILabel(); price.text = "Spend 10 Diamonds to post. Reserved during review and returned if not approved."
        price.font = PrototypeUI.font(14); price.textColor = PrototypeUI.text; price.numberOfLines = 0; price.textAlignment = .center
        content.addArrangedSubview(price)
        submitButton.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside)
        let releaseRow = UIView(); releaseRow.addSubview(submitButton); submitButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            submitButton.centerXAnchor.constraint(equalTo: releaseRow.centerXAnchor), submitButton.widthAnchor.constraint(equalTo: releaseRow.widthAnchor, multiplier: 0.72),
            submitButton.topAnchor.constraint(equalTo: releaseRow.topAnchor), submitButton.bottomAnchor.constraint(equalTo: releaseRow.bottomAnchor)
        ])
        content.addArrangedSubview(releaseRow)
        progressView.progressTintColor = .black; content.addArrangedSubview(progressView)
        statusLabel.font = PrototypeUI.font(12); statusLabel.textColor = PrototypeUI.text; statusLabel.numberOfLines = 0; statusLabel.textAlignment = .center
        content.addArrangedSubview(statusLabel)
        cancelButton.setTitle("Cancel upload", for: .normal); cancelButton.tintColor = .black
        cancelButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        cancelButton.addAction(UIAction { [weak self] _ in self?.clearSelection() }, for: .touchUpInside)
        content.addArrangedSubview(cancelButton)
        render()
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
        pickButton.setTitle("Add to", for: .normal)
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
                    flow = PhotoPublishOperation(manifest: PublishPhotoManifest(id: videoID, caption: caption, destinationID: destination?.id, media: photos), service: service, uploader: uploader)
                } else if let media {
                    flow = VideoPublishOperation(manifest: PublishVideoManifest(id: videoID, caption: caption, destinationID: destination?.id, media: media), service: service, uploader: uploader)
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
            let alert = UIAlertController(title: "More Diamonds needed", message: "Visit Me to claim your daily check-in reward, then retry this post.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Stay here", style: .cancel))
            alert.addAction(UIAlertAction(title: "Go to Me", style: .default) { [weak self] _ in self?.onNeedsDiamonds?() })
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
        let confirmation = PublishConfirmationViewController(message: status)
        confirmation.onDone = { [weak self] in self?.onSubmitted?() }
        confirmation.modalPresentationStyle = .overFullScreen
        confirmation.modalTransitionStyle = .crossDissolve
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

private final class PublishConfirmationViewController: UIViewController {
    private let message: String
    var onDone: (() -> Void)?
    init(message: String) { self.message = message; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black.withAlphaComponent(0.5)
        let card = TravelBackgroundView(); card.layer.cornerRadius = 44; card.clipsToBounds = true
        let ribbon = PublishRibbonView(); ribbon.backgroundColor = .clear; ribbon.isAccessibilityElement = false
        let heading = PrototypeUI.heading("Friendly Reminder", size: 24); heading.textAlignment = .center
        let detail = UILabel(); detail.text = message; detail.font = PrototypeUI.font(18); detail.numberOfLines = 0; detail.textAlignment = .center; detail.textColor = PrototypeUI.text
        let done = UIButton(type: .system); done.setTitle("OK", for: .normal); done.setTitleColor(.white, for: .normal); done.backgroundColor = .black; done.layer.cornerRadius = 20; done.titleLabel?.font = PrototypeUI.font(18, bold: true)
        done.addAction(UIAction { [weak self] _ in guard let self else { return }; self.dismiss(animated: true) { self.onDone?() } }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [heading, detail, done]); stack.axis = .vertical; stack.spacing = 36
        [card, ribbon, stack].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }; view.addSubview(card); view.addSubview(ribbon); card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor), card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.78), card.heightAnchor.constraint(equalTo: card.widthAnchor, multiplier: 1.15),
            ribbon.centerXAnchor.constraint(equalTo: card.centerXAnchor), ribbon.bottomAnchor.constraint(equalTo: card.topAnchor, constant: 16), ribbon.widthAnchor.constraint(equalTo: card.widthAnchor, multiplier: 0.78), ribbon.heightAnchor.constraint(equalToConstant: 80),
            stack.centerYAnchor.constraint(equalTo: card.centerYAnchor), stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            done.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
}

// Decorative native ribbon, never a purchasable gift or screenshot-backed interface.
private final class PublishRibbonView: UIView {
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState(); context.scaleBy(x: rect.width / 240, y: rect.height / 80)
        for right in [false, true] {
            context.saveGState()
            if right { context.translateBy(x: 240, y: 0); context.scaleBy(x: -1, y: 1) }
            let loop = UIBezierPath()
            loop.move(to: CGPoint(x: 120, y: 67)); loop.addCurve(to: CGPoint(x: 16, y: 55), controlPoint1: CGPoint(x: 50, y: 82), controlPoint2: CGPoint(x: -4, y: 74))
            loop.addCurve(to: CGPoint(x: 120, y: 67), controlPoint1: CGPoint(x: 3, y: -22), controlPoint2: CGPoint(x: 89, y: 3)); loop.close()
            loop.addClip()
            let colors = right ? [UIColor.white.cgColor, PrototypeUI.sky.cgColor, PrototypeUI.blue.cgColor] : [UIColor.white.cgColor, PrototypeUI.cream.cgColor, UIColor.orange.cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.45, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 80), options: [])
            }
            context.restoreGState()
        }
        UIColor(red: 1, green: 0.76, blue: 0.63, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 100, y: 45, width: 40, height: 32), cornerRadius: 13).fill()
        context.restoreGState()
    }
}
