import AVFoundation
import UIKit

enum CallPermissionStep: Equatable {
    case requestMicrophone, requestCamera, ready, blocked
    static func next(video: Bool, microphone: AVAudioSession.RecordPermission, camera: AVAuthorizationStatus) -> Self {
        switch microphone {
        case .undetermined: return .requestMicrophone
        case .denied: return .blocked
        case .granted: break
        @unknown default: return .blocked
        }
        guard video else { return .ready }
        switch camera {
        case .notDetermined: return .requestCamera
        case .authorized: return .ready
        case .denied, .restricted: return .blocked
        @unknown default: return .blocked
        }
    }
}

struct CallPermissionAccess {
    var isActive: @MainActor () -> Bool
    var step: @MainActor (Bool) -> CallPermissionStep
    var request: @MainActor (CallPermissionStep, @escaping () -> Void) -> Void
    static var system: Self {
        Self(isActive: { UIApplication.shared.applicationState == .active }, step: { video in
            CallPermissionStep.next(video: video, microphone: AVAudioSession.sharedInstance().recordPermission,
                                    camera: AVCaptureDevice.authorizationStatus(for: .video))
        }, request: { step, completed in
            if step == .requestMicrophone { AVAudioSession.sharedInstance().requestRecordPermission { _ in completed() } }
            else if step == .requestCamera { AVCaptureDevice.requestAccess(for: .video) { _ in completed() } }
        })
    }
}

private final class CallPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private final class CallSelfBackdrop: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        let gradient = layer as! CAGradientLayer
        gradient.colors = [UIColor(red: 0.28, green: 0.67, blue: 0.80, alpha: 1).cgColor,
                           UIColor(red: 0.68, green: 0.87, blue: 0.92, alpha: 1).cgColor,
                           UIColor(red: 0.94, green: 0.94, blue: 0.82, alpha: 1).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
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
    var onEnd: (() -> Void)?
    private var unansweredTimeout: Task<Void, Never>?
    private var peer: SocialPerson?
    private let isVideo: Bool
    private let cameraQueue = DispatchQueue(label: "com.kiko.call.camera")
    // Only cameraQueue reads or writes this session. UIKit and preview-layer changes stay on main.
    private var captureSession: AVCaptureSession?
    private var cameraGeneration = 0
    private var permissionGeneration = 0
    private var permissionRequestInFlight = false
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
    private var cameraStarting = false
    private var hasCameraHardware: Bool?
    private var audioFailed = false

    private let backgroundPhoto = ClimbMessageBackground()
    private let heading = UILabel()
    private let remoteRegion = UIView()
    private let avatarFallback = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
    private let avatar = RemoteImageView()
    private let nameLabel = UILabel()
    private let statusLabel = UILabel()
    private let settingsButton = UIButton(type: .system)
    private let selfRegion = UIView()
    private let selfBackdrop = CallSelfBackdrop()
    private let selfSilhouette = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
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
        NotificationCenter.default.addObserver(self, selector: #selector(cameraInterrupted(_:)), name: AVCaptureSession.wasInterruptedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cameraInterruptionEnded(_:)), name: AVCaptureSession.interruptionEndedNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cameraRuntimeError(_:)), name: AVCaptureSession.runtimeErrorNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(audioInterrupted(_:)), name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance())
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !ended else { return }
        isVisible = true
        isForeground = UIApplication.shared.applicationState == .active
        if isForeground { checkPermissionsAndResume() }
        if unansweredTimeout == nil {
            unansweredTimeout = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 45_000_000_000) } catch { return }
                guard let self, !self.ended else { return }; self.endCall()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isVisible = false
        permissionGeneration += 1
        permissionRequestInFlight = false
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
        unansweredTimeout?.cancel(); unansweredTimeout = nil
        let completion = onEnd; onEnd = nil; completion?()
        isVisible = false
        peer = nil
        permissionGeneration += 1
        permissionRequestInFlight = false
        stopCamera()
        deactivateAudio()
        if isViewLoaded {
            backgroundPhoto.isHidden = true
            avatar.load(nil)
            nameLabel.text = nil
            statusLabel.text = nil
            selfPlaceholder.text = nil
            selfCaption.text = nil
            settingsButton.isHidden = true
            heading.text = nil
            controls.isHidden = true
        }
    }

    private func buildLayout() {
        let safe = view.safeAreaLayoutGuide
        backgroundPhoto.contentMode = .scaleToFill
        backgroundPhoto.clipsToBounds = true
        backgroundPhoto.isAccessibilityElement = false
        let shade = CallBackdropShade()
        heading.textColor = .white
        heading.isHidden = true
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
        settingsButton.setTitle("Open Settings", for: .normal)
        settingsButton.titleLabel?.font = PrototypeUI.font(13, bold: true)
        settingsButton.tintColor = .white
        settingsButton.isHidden = true
        settingsButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        settingsButton.addTarget(self, action: #selector(showPermissionSettings), for: .touchUpInside)
        let identity = UIStackView(arrangedSubviews: [avatarFallback, nameLabel, statusLabel, settingsButton])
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
        controls.addArrangedSubview(makeControl(microphoneButton, title: "Microphone"))
        controls.addArrangedSubview(makeControl(endButton, title: "End"))
        controls.addArrangedSubview(makeControl(speakerButton, title: "Speaker"))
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
            identity.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40),
            identity.widthAnchor.constraint(equalToConstant: isVideo ? 170 : 250),
            nameLabel.widthAnchor.constraint(lessThanOrEqualTo: identity.widthAnchor),
            statusLabel.widthAnchor.constraint(lessThanOrEqualTo: identity.widthAnchor),
            avatar.centerXAnchor.constraint(equalTo: avatarFallback.centerXAnchor),
            avatar.centerYAnchor.constraint(equalTo: avatarFallback.centerYAnchor),
            avatar.widthAnchor.constraint(equalTo: avatarFallback.widthAnchor),
            avatar.heightAnchor.constraint(equalTo: avatarFallback.heightAnchor)
        ])
        guard isVideo else { return }
        selfRegion.backgroundColor = .clear
        selfRegion.layer.cornerRadius = 20
        selfRegion.clipsToBounds = true
        selfRegion.layer.borderWidth = 1
        selfRegion.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        selfRegion.accessibilityIdentifier = "call.selfPreview"
        preview.previewLayer.videoGravity = .resizeAspectFill
        preview.isAccessibilityElement = true
        preview.accessibilityLabel = "Your camera preview"
        selfSilhouette.tintColor = UIColor.white.withAlphaComponent(0.82)
        selfSilhouette.contentMode = .scaleAspectFit
        selfBackdrop.isAccessibilityElement = true
        selfPlaceholder.textColor = UIColor(red: 0.12, green: 0.30, blue: 0.38, alpha: 1)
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
        [selfRegion, selfBackdrop, selfSilhouette, preview, selfPlaceholder, selfCaption, cameraButton].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        remoteRegion.addSubview(selfRegion)
        selfRegion.addSubview(selfBackdrop)
        selfRegion.addSubview(selfSilhouette)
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
            selfPlaceholder.centerYAnchor.constraint(equalTo: selfRegion.centerYAnchor, constant: 40),
            selfPlaceholder.leadingAnchor.constraint(equalTo: selfRegion.leadingAnchor, constant: 8),
            selfPlaceholder.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor, constant: -8),
            selfBackdrop.topAnchor.constraint(equalTo: selfRegion.topAnchor),
            selfBackdrop.leadingAnchor.constraint(equalTo: selfRegion.leadingAnchor),
            selfBackdrop.trailingAnchor.constraint(equalTo: selfRegion.trailingAnchor),
            selfBackdrop.bottomAnchor.constraint(equalTo: selfRegion.bottomAnchor),
            selfSilhouette.centerXAnchor.constraint(equalTo: selfRegion.centerXAnchor),
            selfSilhouette.centerYAnchor.constraint(equalTo: selfRegion.centerYAnchor, constant: -12),
            selfSilhouette.widthAnchor.constraint(equalToConstant: 60),
            selfSilhouette.heightAnchor.constraint(equalToConstant: 60),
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
        heading.text = peer?.preferredName
        nameLabel.text = peer?.preferredName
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
        } else if isVideo && AVCaptureDevice.authorizationStatus(for: .video) == .restricted {
            statusLabel.text = "Camera access restricted"
        } else if isVideo && AVCaptureDevice.authorizationStatus(for: .video) == .denied {
            statusLabel.text = "Camera access needed"
        } else {
            statusLabel.text = "Calling…"
        }
    }

    private func updatePreviewPlaceholder() {
        guard isVideo, isViewLoaded else { return }
        let ready = CallPermissionStep.next(video: true, microphone: AVAudioSession.sharedInstance().recordPermission,
                                           camera: AVCaptureDevice.authorizationStatus(for: .video)) == .ready
        preview.isHidden = ended || !cameraPreferredOn || !ready || !isVisible || !isForeground || !cameraPreviewReady
        selfSilhouette.isHidden = !preview.isHidden
        selfBackdrop.isAccessibilityElement = preview.isHidden && !ended
        selfBackdrop.accessibilityLabel = cameraPreferredOn ? "Your video preview is paused" : "Your camera is off"
        if ended || cameraFailed || !ready { selfPlaceholder.text = nil }
        else if !cameraPreferredOn { selfPlaceholder.text = "Camera off" }
        else { selfPlaceholder.text = cameraStarting ? "Starting…" : nil }
        selfPlaceholder.isHidden = !preview.isHidden || selfPlaceholder.text == nil
        selfCaption.textColor = preview.isHidden ? UIColor(red: 0.12, green: 0.30, blue: 0.38, alpha: 1) : .white
        selfCaption.backgroundColor = preview.isHidden ? .clear : UIColor.black.withAlphaComponent(0.4)
        cameraButton.isHidden = hasCameraHardware == false
        cameraButton.isEnabled = !ended
    }

    private func checkPermissionsAndResume() {
        guard isVisible, isForeground, !ended, !permissionRequestInFlight else { return }
        let audio = AVAudioSession.sharedInstance()
        let step = CallPermissionStep.next(video: isVideo, microphone: audio.recordPermission,
                                           camera: AVCaptureDevice.authorizationStatus(for: .video))
        switch step {
        case .requestMicrophone, .requestCamera:
            permissionGeneration += 1
            let token = permissionGeneration
            permissionRequestInFlight = true
            let completed: (Bool) -> Void = { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.permissionGeneration == token else { return }
                    self.permissionRequestInFlight = false
                    guard self.isVisible, self.isForeground, !self.ended else { return }
                    self.checkPermissionsAndResume()
                }
            }
            // The two system prompts are sequential; video cannot start on microphone denial.
            if step == .requestMicrophone { audio.requestRecordPermission(completed) }
            else { AVCaptureDevice.requestAccess(for: .video, completionHandler: completed) }
        case .ready:
            activateAudio()
            if isVideo, cameraPreferredOn { startCamera() }
        case .blocked:
            stopCamera()
            deactivateAudio()
        }
        renderControlsState()
        if step == .blocked { maybePresentSettingsPrompt() }
    }

    private func renderControlsState() {
        let microphoneGranted = AVAudioSession.sharedInstance().recordPermission == .granted
        speakerButton.isEnabled = microphoneGranted && audioActive
        microphoneButton.isEnabled = microphoneGranted
        speakerButton.alpha = microphoneGranted && audioActive ? 1 : 0.5
        microphoneButton.alpha = microphoneGranted ? 1 : 0.5
        let camera = AVCaptureDevice.authorizationStatus(for: .video)
        settingsButton.isHidden = ended || !(AVAudioSession.sharedInstance().recordPermission == .denied ||
                                            (isVideo && (camera == .denied || camera == .restricted)))
        updateStatus()
        updatePreviewPlaceholder()
    }

    private func maybePresentSettingsPrompt() {
        guard !settingsPromptShown, isVisible, isForeground, !ended, !permissionRequestInFlight, presentedViewController == nil else { return }
        let micDenied = AVAudioSession.sharedInstance().recordPermission == .denied
        let camera = AVCaptureDevice.authorizationStatus(for: .video)
        let cameraDenied = isVideo && (camera == .denied || camera == .restricted)
        guard micDenied || cameraDenied else { return }
        settingsPromptShown = true
        presentPermissionSettings()
    }

    @objc private func showPermissionSettings() {
        guard isVisible, isForeground, !ended, presentedViewController == nil else { return }
        presentPermissionSettings()
    }

    private func presentPermissionSettings() {
        let micDenied = AVAudioSession.sharedInstance().recordPermission == .denied
        let camera = AVCaptureDevice.authorizationStatus(for: .video)
        let cameraDenied = isVideo && (camera == .denied || camera == .restricted)
        let restricted = isVideo && camera == .restricted
        let message = restricted ? "Camera access is restricted on this device. Review Screen Time or device settings." :
            micDenied && cameraDenied ? "Allow microphone and camera access in Settings." :
            (micDenied ? "Allow microphone access in Settings." : "Allow camera access in Settings.")
        let alert = UIAlertController(title: restricted ? "Access restricted" : "Permission needed", message: message, preferredStyle: .alert)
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
        guard isVideo, isVisible, isForeground, !ended, cameraPreferredOn, !cameraStarting, !cameraPreviewReady,
              CallPermissionStep.next(video: true, microphone: AVAudioSession.sharedInstance().recordPermission,
                                      camera: AVCaptureDevice.authorizationStatus(for: .video)) == .ready else { return }
        cameraGeneration += 1
        let token = cameraGeneration
        cameraFailed = false
        cameraPreviewReady = false
        cameraStarting = true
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
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            if let device,
               let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                configured = true
            }
            session.commitConfiguration()
            self.captureSession = configured ? session : nil
            let hasDevice = device != nil
            DispatchQueue.main.async { [weak self] in
                guard let self, self.cameraGeneration == token, self.isVisible, self.isForeground, !self.ended, self.cameraPreferredOn else { return }
                self.hasCameraHardware = hasDevice
                guard configured else {
                    self.cameraStarting = false; self.cameraFailed = true; self.updatePreviewPlaceholder(); return
                }
                // The preview is the session's output. Connect it before starting capture.
                self.preview.previewLayer.session = session
                if let connection = self.preview.previewLayer.connection {
                    if connection.isVideoOrientationSupported { connection.videoOrientation = .portrait }
                    if connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = true
                    }
                }
                self.cameraQueue.async { [weak self] in
                    guard let self, self.captureSession === session else { return }
                    session.startRunning()
                    let running = session.isRunning
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.cameraGeneration == token, self.isVisible, self.isForeground, !self.ended, self.cameraPreferredOn else { return }
                        self.cameraStarting = false
                        self.cameraFailed = !running
                        self.cameraPreviewReady = running
                        if !running { self.preview.previewLayer.session = nil }
                        self.updatePreviewPlaceholder()
                    }
                }
            }
        }
    }

    private func stopCamera() {
        cameraGeneration += 1
        cameraPreviewReady = false
        cameraStarting = false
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
        permissionRequestInFlight = false
        stopCamera()
        deactivateAudio()
    }

    @objc private func didBecomeActive() {
        guard !ended else { return }
        isForeground = true
        if isVisible { checkPermissionsAndResume() }
    }

    private func ownsCameraNotification(_ notification: Notification) -> Bool {
        guard !ended, let session = preview.previewLayer.session else { return false }
        return (notification.object as? AVCaptureSession) === session
    }
    @objc private func cameraInterrupted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.ownsCameraNotification(notification) else { return }
            self.cameraPreviewReady = false
            self.cameraStarting = false
            self.updatePreviewPlaceholder()
        }
    }
    @objc private func cameraInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.ownsCameraNotification(notification), self.isVisible, self.isForeground else { return }
            self.stopCamera()
            self.checkPermissionsAndResume()
        }
    }
    @objc private func cameraRuntimeError(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.ownsCameraNotification(notification) else { return }
            self.stopCamera()
            self.cameraFailed = true
            self.updatePreviewPlaceholder()
        }
    }
    @objc private func audioInterrupted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.ended, let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                self.deactivateAudio()
                self.renderControlsState()
            } else if self.isVisible, self.isForeground { self.checkPermissionsAndResume() }
        }
    }
}
