import AVFoundation
import Speech
import UIKit

@MainActor
final class CompanionVoice: NSObject, AVAudioRecorderDelegate {
    enum Phase { case idle, requesting, recording, transcribing, review }
    private(set) var phase = Phase.idle
    private var recorder: AVAudioRecorder?, recognition: SFSpeechRecognitionTask?
    private var file: URL?, duration: TimeInterval = 0
    private var epoch = UUID()
    var onStatus: ((String) -> Void)?, onTranscript: ((String, URL, TimeInterval) -> Void)?, onFailure: ((String) -> Void)?
    static func removeAbandonedRecordings() {
        let files = (try? FileManager.default.contentsOfDirectory(at: FileManager.default.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("kiko-voice-") && file.pathExtension == "m4a" { try? FileManager.default.removeItem(at: file) }
    }
    func start() {
        guard phase == .idle else { return }; phase = .requesting; epoch = UUID(); let current = epoch
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self, self.epoch == current else { return }
                guard granted else { self.failed("Microphone access is off. You can enable it in iOS Settings or continue with text."); return }
                SFSpeechRecognizer.requestAuthorization { [weak self] status in
                    Task { @MainActor in
                        guard let self, self.epoch == current else { return }
                        guard status == .authorized else { self.failed("Speech recognition access is off. You can enable it in iOS Settings or continue with text."); return }
                        self.record()
                    }
                }
            }
        }
    }
    private func record() {
        do {
            guard SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.isAvailable == true else { failed("English speech recognition is unavailable. Please continue with text."); return }
            let session = AVAudioSession.sharedInstance(); try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth]); try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("kiko-voice-\(UUID().uuidString).m4a"); file = url
            let recording = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 32000, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue]); recording.delegate = self; recorder = recording
            guard recording.record(forDuration: 60) else { failed("Couldn't start recording. Please try again or send text."); return }
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
            phase = .recording; onStatus?("Listening… Tap the microphone to finish. Up to 60 seconds.")
        } catch { failed("Couldn't access the microphone. Please try again or send text.") }
    }
    func stop() { guard phase == .recording else { return }; duration = min(recorder?.currentTime ?? 0, 60); recorder?.stop() }
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard phase == .recording else { return }
        if duration == 0 { duration = min(recorder.currentTime, 60); if duration == 0 { duration = 60 } }
        self.recorder = nil; try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard flag, duration >= 0.2, let file else { failed("The recording was too short. Try again or send text."); return }
        phase = .transcribing; onStatus?("Transcribing… You can review the words before sending.")
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else { failed("Speech recognition is unavailable. Please continue with text."); return }
        let request = SFSpeechURLRecognitionRequest(url: file); request.shouldReportPartialResults = false; request.taskHint = .dictation
        let current = epoch
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self, self.epoch == current, self.phase == .transcribing else { return }
                if let result, result.isFinal {
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty, text.count <= 2000 else { self.failed("The transcript is empty or too long. Please record again or use text."); return }
                    self.phase = .review; self.recognition = nil; self.onTranscript?(text, file, self.duration)
                } else if error != nil { self.failed("Couldn't transcribe this recording. Please try again or use text.") }
            }
        }
    }
    private func failed(_ message: String) { cancel(); onFailure?(message) }
    func cancel() {
        epoch = UUID(); phase = .idle; recorder?.delegate = nil; recorder?.stop(); recorder = nil; recognition?.cancel(); recognition = nil
        if let file { try? FileManager.default.removeItem(at: file) }; file = nil; duration = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    deinit { recognition?.cancel(); recorder?.stop(); if let file { try? FileManager.default.removeItem(at: file) } }
}

@MainActor
final class CompanionVoiceReviewViewController: CompanionScreen {
    private let transcript: String, file: URL, duration: TimeInterval
    private let input = UITextView()
    private var player: AVAudioPlayer?
    var onSend: ((String, URL, TimeInterval) -> Void)?, onCancel: (() -> Void)?
    private var submitted = false
    init(text: String, file: URL, duration: TimeInterval) { transcript = text; self.file = file; self.duration = duration; super.init(nibName: nil, bundle: nil); title = "Review voice message"; isModalInPresentation = true }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); note("Review or edit your transcript. The recording is saved privately for your playback when sent. Only this text is sent to the AI provider. A completed reply costs 5 Diamonds.")
        input.text = transcript; input.accessibilityLabel = "Voice transcript"; input.font = .preferredFont(forTextStyle: .body); input.textColor = CompanionUI.text; input.backgroundColor = CompanionUI.card; input.layer.cornerRadius = 16; input.textContainerInset = .init(top: 14, left: 12, bottom: 14, right: 12); input.heightAnchor.constraint(equalToConstant: 170).isActive = true; content.addArrangedSubview(input)
        row("Play recording · \(Int(duration.rounded()))s", symbol: "play.fill") { [weak self] in guard let self else { return }; do { try AVAudioSession.sharedInstance().setCategory(.playback); try AVAudioSession.sharedInstance().setActive(true); self.player = try AVAudioPlayer(contentsOf: self.file); self.player?.play() } catch { self.fail(error) } }
        let send = CompanionUI.button("Send · 5 Diamonds", symbol: "arrow.up") { [weak self] in
            guard let self, !self.submitted else { return }; let text = self.input.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 2000 else { self.alert("Check your message", "Use between 1 and 2,000 characters."); return }; self.submitted = true; self.player?.stop(); self.onSend?(text, self.file, self.duration)
        }
        let discard = CompanionUI.textButton("Discard recording") { [weak self] in self?.player?.stop(); self?.onCancel?() }
        pinAction(CompanionUI.stack([send, discard], spacing: 4))
    }
    override func endCommunitySession() { player?.stop(); input.text = ""; onSend = nil; onCancel = nil; super.endCommunitySession() }
    deinit { player?.stop() }
}
