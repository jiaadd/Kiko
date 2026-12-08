import AVFoundation
import UIKit

private final class CallPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private final class CallBackdropShade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        let gradient = layer as! CAGradientLayer
        gradient.colors = [UIColor.black.withAlphaComponent(0.16).cgColor, UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.88).cgColor]
        gradient.locations = [0, 0.4, 1]
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class CallViewController: UIViewController, CommunityScreenLifecycle {
    private var peer: SocialPerson?
    private let isVideo: Bool
    private let cameraQueue = DispatchQueue(label: "com.kiko.call.camera")
    // Only cameraQueue reads or writes this session. UIKit and preview-layer changes stay on main.
    private var captureSession: AVCaptureSession?
    private var cameraGeneration = 0
    private var permissionGeneration = 0
    private var isVisible = false
    private var isForeground = true
    private var ended = false
    private var cameraPreferredOn = true
    private var isMuted = false
    private var speakerOn = false
    private var audioActive = false
    private var settingsPromptShown = false
    private var cameraFailed = false
    private var cameraPreviewReady = false
    private var audioFailed = false

    private let backgroundPhoto = RemoteImageView()
    private let heading = UILabel()
    private let remoteRegion = UIView()
    private let avatarFallback = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
    private let avatar = RemoteImageView()
    private let nameLabel = UILabel()
    private let statusLabel = UILabel()
    private let selfRegion = UIView()
    private let preview = CallPreviewView()
    private let selfPlaceholder = UILabel()
    private let selfCaption = UILabel()
    private let controls = UIStackView()
    private let speakerButton = UIButton(type: .system)
    private let microphoneButton = UIButton(type: .system)
    private let cameraButton = UIButton(type: .system)
    private let endButton = UIButton(type: .system)

    init(peer: SocialPerson, video: Bool) {
        self.peer = peer
        self.isVideo = video
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .darkGray
        buildLayout()
        renderIdentity()
        renderControls()
        NotificationCenter.default.addObserver(self, selector: #selector(didEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !ended else { return }
        isVisible = true
        isForeground = UIApplication.shared.applicationState == .active
        if isForeground { checkPermissionsAndResume() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isVisible = false
        permissionGeneration += 1
        stopCamera()
        deactivateAudio()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true {
            endCommunitySession()
        }
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func refreshCommunityScreen() {
        guard isVisible, isForeground, !ended else { return }
        checkPermissionsAndResume()
    }

    func endCommunitySession() {
        guard !ended else { return }
        ended = true
        isVisible = false
        peer = nil
        permissionGeneration += 1
        stopCamera()
        deactivateAudio()
        if isViewLoaded {
            backgroundPhoto.load(nil)
            avatar.load(nil)
            nameLabel.text = nil
            statusLabel.text = nil
            selfPlaceholder.text = nil
            heading.text = nil
            controls.isHidden = true
        }
    }

    private func buildLayout() {
        let safe = view.safeAreaLayoutGuide
        backgroundPhoto.contentMode = .scaleAspectFill
        backgroundPhoto.clipsToBounds = true
        backgroundPhoto.isAccessibilityElement = false
        let shade = CallBackdropShade()
        heading.textColor = .white
        heading.font = PrototypeUI.font(20, bold: true)
        heading.textAlignment = .center
        remoteRegion.backgroundColor = .clear
        let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.endCall() })
        back.accessibilityLabel = "End call and go back"

        avatarFallback.tintColor = UIColor.white.withAlphaComponent(0.7)
        avatarFallback.contentMode = .scaleAspectFit
        avatar.contentMode = .scaleAspectFill
        avatar.clipsToBounds = true
        avatar.layer.cornerRadius = 50
        avatar.backgroundColor = .clear
        nameLabel.textColor = .white
        nameLabel.font = PrototypeUI.font(18, bold: true)
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        statusLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        statusLabel.font = PrototypeUI.font(14)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        let identity = UIStackView(arrangedSubviews: [avatarFallback, nameLabel, statusLabel])
        identity.axis = .vertical
        identity.alignment = .center
        identity.spacing = 12
        avatarFallback.widthAnchor.constraint(equalToConstant: 100).isActive = true
        avatarFallback.heightAnchor.constraint(equalToConstant: 100).isActive = true

        [backgroundPhoto, shade, remoteRegion, heading, back, controls].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        [identity, avatar].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; remoteRegion.addSubview($0) }
        controls.axis = .horizontal
        controls.alignment = .center
        controls.distribution = .equalSpacing
        controls.addArrangedSubview(makeControl(speakerButton, title: "Speaker"))
        controls.addArrangedSubview(makeControl(endButton, title: "End"))
        controls.addArrangedSubview(makeControl(microphoneButton, title: "Microphone"))
        NSLayoutConstraint.activate([
            backgroundPhoto.topAnchor.constraint(equalTo: view.topAnchor),
            backgroundPhoto.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backgroundPhoto.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backgroundPhoto.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            shade.topAnchor.constraint(equalTo: view.topAnchor),
            shade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shade.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            remoteRegion.topAnchor.constraint(equalTo: view.topAnchor),
            remoteRegion.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            remoteRegion.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            remoteRegion.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            heading.topAnchor.constraint(equalTo: safe.topAnchor, constant: 10),
            heading.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            heading.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, constant: -120),
            heading.heightAnchor.constraint(equalToConstant: 44),
            back.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 10),
            back.centerYAnchor.constraint(equalTo: heading.centerYAnchor),
            controls.widthAnchor.constraint(equalToConstant: 236),
            controls.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            controls.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -30),
            controls.heightAnchor.constraint(equalToConstant: 48),
            identity.centerXAnchor.constraint(equalTo: safe.centerXAnchor, constant: isVideo ? -30 : 0),
            identity.topAnchor.constraint(equalTo: safe.topAnchor, constant: 94),
            identity.widthAnchor.constraint(equalToConstant: isVideo ? 170 : 250),
            nameLabel.widthAnchor.constraint(lessThanOrEqualTo: identity.widthAnchor),
            statusLabel.widthAnchor.constraint(lessThanOrEqualTo: identity.widthAnchor),
            avatar.centerXAnchor.constraint(equalTo: avatarFallback.centerXAnchor),
            avatar.centerYAnchor.constraint(equalTo: avatarFallback.centerYAnchor),
            avatar.widthAnchor.constraint(equalTo: avatarFallback.widthAnchor),
            avatar.heightAnchor.constraint(equalTo: avatarFallback.heightAnchor)
        ])
        guard isVideo else { return }
        selfRegion.backgroundColor = UIColor(white: 0.18, alpha: 1)
        selfRegion.layer.cornerRadius = 20
        selfRegion.clipsToBounds = true
        selfRegion.layer.borderWidth = 1
        selfRegion.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        selfRegion.isAccessibilityElement = true
        preview.previewLayer.videoGravity = .resizeAspectFill
        selfPlaceholder.textColor = .white
        selfPlaceholder.font = PrototypeUI.font(12)
        selfPlaceholder.textAlignment = .center
        selfPlaceholder.numberOfLines = 2
        selfCaption.text = "You"
        selfCaption.font = PrototypeUI.font(11)
        selfCaption.textColor = .white
        selfCaption.textAlignment = .center
        selfCaption.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        cameraButton.tintColor = .white
        cameraButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        cameraButton.layer.cornerRadius = 22
        [selfRegion, preview, selfPlaceholder, selfCaption, cameraButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        remoteRegion.addSubview(selfRegion)
        selfRegion.addSubview(selfPlaceholder)
        selfRegion.addSubview(preview)
        selfRegion.addSubview(selfCaption)
        selfRegion.addSubview(cameraButton)
        NSLayoutConstraint.activate([
            selfRegion.topAnchor.constraint(equalTo: safe.topAnchor, constant: 118),
            selfRegion.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -34),
            selfRegion.widthAnchor.constraint(equalToConstant: 120),
            selfRegion.heightAnchor.constraint(equalToConstant: 180),
            selfPlaceholder.centerXAnchor.constraint(equalTo: selfRegion.centerXAnchor),
            selfPlaceholder.centerYAnchor.constraint(equalTo: selfRegion.centerYAnchor),
            selfPlaceholder.leadingAnchor.constraint(equalTo: selfRegion.leadingAnchor, constant: 8),
            selfPlaceholder.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor, constant: -8),
            preview.topAnchor.constraint(equalTo: selfRegion.topAnchor),
            preview.leadingAnchor.constraint(equalTo: selfRegion.leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor),
            preview.bottomAnchor.constraint(equalTo: selfRegion.bottomAnchor),
            selfCaption.leadingAnchor.constraint(equalTo: selfRegion.leadingAnchor),
            selfCaption.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor),
            selfCaption.bottomAnchor.constraint(equalTo: selfRegion.bottomAnchor),
            selfCaption.heightAnchor.constraint(equalToConstant: 24),
            cameraButton.topAnchor.constraint(equalTo: selfRegion.topAnchor, constant: 2),
            cameraButton.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor, constant: -2),
            cameraButton.widthAnchor.constraint(equalToConstant: 44),
            cameraButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func makeControl(_ button: UIButton, title: String) -> UIView {
        button.tintColor = .white
        button.backgroundColor = UIColor.white.withAlphaComponent(0.2)
        button.layer.cornerRadius = 24
        button.accessibilityLabel = title
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 48).isActive = true
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        return button
    }

    private func renderIdentity() {
        heading.text = peer?.displayName
        nameLabel.text = peer?.displayName
        backgroundPhoto.load(peer?.coverURL ?? peer?.avatarURL)
        avatar.load(peer?.avatarURL)
        updateStatus()
    }

    private func renderControls() {
        let microphoneGranted = AVAudioSession.sharedInstance().recordPermission == .granted
        speakerButton.setImage(UIImage(systemName: speakerOn ? "speaker.wave.3.fill" : "speaker.slash.fill"), for: .normal)
        speakerButton.accessibilityLabel = speakerOn ? "Turn speaker off" : "Turn speaker on"
        speakerButton.isEnabled = microphoneGranted && audioActive
        microphoneButton.setImage(UIImage(systemName: isMuted ? "mic.slash.fill" : "mic.fill"), for: .normal)
        microphoneButton.accessibilityLabel = isMuted ? "Unmute microphone" : "Mute microphone"
        microphoneButton.isEnabled = microphoneGranted
        cameraButton.setImage(UIImage(systemName: cameraPreferredOn ? "video.fill" : "video.slash.fill"), for: .normal)
        cameraButton.accessibilityLabel = cameraPreferredOn ? "Turn camera off" : "Turn camera on"
        endButton.setImage(UIImage(systemName: "phone.down.fill"), for: .normal)
        endButton.backgroundColor = UIColor.systemRed
        endButton.accessibilityLabel = "End call"
        speakerButton.addTarget(self, action: #selector(toggleSpeaker), for: .touchUpInside)
        microphoneButton.addTarget(self, action: #selector(toggleMicrophone), for: .touchUpInside)
        cameraButton.addTarget(self, action: #selector(toggleCamera), for: .touchUpInside)
        endButton.addTarget(self, action: #selector(endCall), for: .touchUpInside)
        updatePreviewPlaceholder()
    }

    private func updateStatus() {
        guard !ended else { statusLabel.text = nil; return }
        if audioFailed {
            statusLabel.text = "Audio route unavailable"
        } else if AVAudioSession.sharedInstance().recordPermission == .denied {
            statusLabel.text = "Microphone access needed"
        } else if isVideo && AVCaptureDevice.authorizationStatus(for: .video) == .denied {
            statusLabel.text = "Camera access needed"
        } else {
            statusLabel.text = "Calling…"
        }
    }

    private func updatePreviewPlaceholder() {
        guard isVideo, isViewLoaded else { return }
        let authorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        preview.isHidden = !cameraPreferredOn || !authorized || !isVisible || !isForeground || !cameraPreviewReady
        if !cameraPreferredOn { selfPlaceholder.text = "Camera off" }
        else if cameraFailed { selfPlaceholder.text = "Camera unavailable" }
        else if !authorized { selfPlaceholder.text = "Camera access needed" }
        else { selfPlaceholder.text = "Starting camera…" }
        selfRegion.accessibilityLabel = cameraPreviewReady && !preview.isHidden ? "Your camera preview" : selfPlaceholder.text
    }

    private func checkPermissionsAndResume() {
        guard isVisible, isForeground, !ended else { return }
        permissionGeneration += 1
        let token = permissionGeneration
        let audio = AVAudioSession.sharedInstance()
        switch audio.recordPermission {
        case .granted: activateAudio()
        case .undetermined:
            audio.requestRecordPermission { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.permissionGeneration == token, self.isVisible, self.isForeground, !self.ended else { return }
                    if granted { self.activateAudio() }
                    self.renderControlsState()
                    self.maybePresentSettingsPrompt()
                }
            }
        case .denied: break
        @unknown default: break
        }
        if isVideo {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: if cameraPreferredOn { startCamera() }
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self, self.permissionGeneration == token, self.isVisible, self.isForeground, !self.ended else { return }
                        if granted && self.cameraPreferredOn { self.startCamera() }
                        self.renderControlsState()
                        self.maybePresentSettingsPrompt()
                    }
                }
            case .denied, .restricted: break
            @unknown default: break
            }
        }
        renderControlsState()
        maybePresentSettingsPrompt()
    }

    private func renderControlsState() {
        let microphoneGranted = AVAudioSession.sharedInstance().recordPermission == .granted
        speakerButton.isEnabled = microphoneGranted && audioActive
        microphoneButton.isEnabled = microphoneGranted
        speakerButton.alpha = microphoneGranted && audioActive ? 1 : 0.5
        microphoneButton.alpha = microphoneGranted ? 1 : 0.5
        updateStatus()
        updatePreviewPlaceholder()
    }

    private func maybePresentSettingsPrompt() {
        guard !settingsPromptShown, isVisible, !ended, presentedViewController == nil else { return }
        let micDenied = AVAudioSession.sharedInstance().recordPermission == .denied
        let cameraDenied = isVideo && AVCaptureDevice.authorizationStatus(for: .video) == .denied
        guard micDenied || cameraDenied else { return }
        settingsPromptShown = true
        let message = micDenied && cameraDenied ? "Allow microphone and camera access in Settings." :
            (micDenied ? "Allow microphone access in Settings." : "Allow camera access in Settings.")
        let alert = UIAlertController(title: "Permission needed", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        })
        present(alert, animated: true)
    }

    private func activateAudio() {
        guard !audioActive, !ended, isVisible, isForeground,
              AVAudioSession.sharedInstance().recordPermission == .granted else { return }
        audioFailed = false
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth])
            try audio.setActive(true)
            audioActive = true
            try audio.overrideOutputAudioPort(speakerOn ? .speaker : .none)
        } catch {
            deactivateAudio()
            audioFailed = true
        }
        updateStatus()
    }

    private func deactivateAudio() {
        guard audioActive else { return }
        try? AVAudioSession.sharedInstance().overrideOutputAudioPort(.none)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        audioActive = false
    }

    private func startCamera() {
        guard isVideo, isVisible, isForeground, !ended, cameraPreferredOn,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        cameraGeneration += 1
        let token = cameraGeneration
        cameraFailed = false
        cameraPreviewReady = false
        updatePreviewPlaceholder()
        cameraQueue.async { [weak self] in
            guard let self else { return }
            if let current = self.captureSession {
                if current.isRunning { current.stopRunning() }
                self.captureSession = nil
            }
            let session = AVCaptureSession()
            session.beginConfiguration()
            session.sessionPreset = .medium
            var configured = false
            if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
               let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                configured = true
            }
            session.commitConfiguration()
            if configured {
                self.captureSession = session
                session.startRunning()
            }
            let running = session.isRunning
            DispatchQueue.main.async { [weak self] in
                guard let self, self.cameraGeneration == token, self.isVisible, self.isForeground, !self.ended else { return }
                self.cameraFailed = !configured || !running
                self.cameraPreviewReady = configured && running
                self.preview.previewLayer.session = self.cameraFailed ? nil : session
                self.updatePreviewPlaceholder()
            }
        }
    }

    private func stopCamera() {
        cameraGeneration += 1
        cameraPreviewReady = false
        if isViewLoaded, isVideo {
            preview.previewLayer.session = nil
            updatePreviewPlaceholder()
        }
        cameraQueue.async { [self] in
            guard let session = captureSession else { return }
            if session.isRunning { session.stopRunning() }
            captureSession = nil
        }
    }

    @objc private func toggleSpeaker() {
        guard !ended, audioActive else { return }
        do {
            let next = !speakerOn
            try AVAudioSession.sharedInstance().overrideOutputAudioPort(next ? .speaker : .none)
            speakerOn = next
            speakerButton.setImage(UIImage(systemName: next ? "speaker.wave.3.fill" : "speaker.slash.fill"), for: .normal)
            speakerButton.accessibilityLabel = next ? "Turn speaker off" : "Turn speaker on"
        } catch { statusLabel.text = "Audio route unavailable" }
    }

    @objc private func toggleMicrophone() {
        guard !ended, AVAudioSession.sharedInstance().recordPermission == .granted else { return }
        // This control reflects local intent; there is no audio capture or remote call transport.
        isMuted.toggle()
        microphoneButton.setImage(UIImage(systemName: isMuted ? "mic.slash.fill" : "mic.fill"), for: .normal)
        microphoneButton.accessibilityLabel = isMuted ? "Unmute microphone" : "Mute microphone"
    }

    @objc private func toggleCamera() {
        guard isVideo, !ended else { return }
        cameraPreferredOn.toggle()
        cameraButton.setImage(UIImage(systemName: cameraPreferredOn ? "video.fill" : "video.slash.fill"), for: .normal)
        cameraButton.accessibilityLabel = cameraPreferredOn ? "Turn camera off" : "Turn camera on"
        if cameraPreferredOn { checkPermissionsAndResume() }
        else { stopCamera() }
        updatePreviewPlaceholder()
    }

    @objc private func endCall() {
        endCommunitySession()
        if presentingViewController != nil { dismiss(animated: true) }
        else { navigationController?.popViewController(animated: true) }
    }

    @objc private func didEnterBackground() {
        guard !ended else { return }
        isForeground = false
        permissionGeneration += 1
        stopCamera()
        deactivateAudio()
    }

    @objc private func didBecomeActive() {
        guard !ended else { return }
        isForeground = true
        if isVisible { checkPermissionsAndResume() }
    }
}
