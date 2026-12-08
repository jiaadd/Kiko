import AVKit
import SafariServices
import UIKit

final class ClimbGuideViewController: ClimbScreen {
    private let service: ClimbService
    private let category: String?
    private let videoList: Bool
    private var loading = false
    init(service: ClimbService, category: String? = nil, videoList: Bool = false) {
        self.service = service; self.category = category; self.videoList = videoList; super.init(nibName: nil, bundle: nil)
        title = category.flatMap { Self.categories[$0]?.0 } ?? (videoList ? "Tutorial Video" : "Skills Guide")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    static let categories: [String: (String, String, String)] = ["bouldering": ("Bouldering Basics", "Get started with bouldering", "climb_guide_boulder"), "technique": ("Technique Tips", "Climb smarter, not harder", "climb_guide_technique"), "training": ("Training Plans", "Build a steady routine", "climb_guide_training"), "safety": ("Safety Guide", "Climb safe, climb longer", "climb_guide_safety")]
    override func refreshCommunityScreen() {
        guard !loading, !ended else { return }; loading = true; cancelRequests()
        perform({ try await self.service.catalog() }, apply: { [weak self] catalog in self?.loading = false; self?.render(catalog.lessons) }, failure: { [weak self] error in guard let self else { return }; self.loading = false; self.clearContent(); self.empty("Couldn't load guides", message: error.localizedDescription); self.content.addArrangedSubview(ClimbUI.button("Retry") { [weak self] in self?.refreshCommunityScreen() }) })
    }
    private func render(_ lessons: [ClimbLesson]) {
        clearContent()
        if category == nil && !videoList {
            let keys = ["bouldering", "technique", "training", "safety"]
            for start in stride(from: 0, to: keys.count, by: 2) {
                let row = ClimbUI.stack(spacing: 10, horizontal: true); row.distribution = .fillEqually
                for key in keys[start..<min(start + 2, keys.count)] {
                    guard let item = Self.categories[key] else { continue }
                    let button = ClimbCategoryButton(title: item.0, subtitle: item.1, artwork: item.2, symbol: ["bouldering": "figure.climbing", "technique": "shoeprints.fill", "training": "dumbbell.fill", "safety": "mountain.2"][key] ?? "figure.climbing") { [weak self] in guard let self else { return }; let next = ClimbGuideViewController(service: self.service, category: key); next.hidesBottomBarWhenPushed = true; self.navigationController?.pushViewController(next, animated: true) }
                    row.addArrangedSubview(button)
                }
                content.addArrangedSubview(row)
            }
            content.addArrangedSubview(ClimbUI.label("✦ Top Tips", 20, heavy: true))
        }
        let filtered = lessons.filter { category == nil || $0.category == category }
        if filtered.isEmpty { empty(message: "New climbing lessons will appear here.") }
        for lesson in filtered {
            let poster = RemoteImageView(); poster.contentMode = .scaleAspectFill; poster.clipsToBounds = true; poster.layer.cornerRadius = 12
            if let url = lesson.posterURL { poster.load(url) } else { poster.image = UIImage(named: lesson.artwork) }
            let words = ClimbUI.stack([ClimbUI.label(lesson.title, 14), ClimbUI.label("◷ \(lesson.durationLabel)\(lesson.completed ? "  ✓ Completed" : "")", 12, color: lesson.completed ? ClimbUI.lime : ClimbUI.secondary)], spacing: 8)
            let play = ClimbUI.icon("play.circle.fill", label: "Open \(lesson.title)") { [weak self] in self?.open(lesson) }
            let row: UIStackView
            if videoList {
                poster.heightAnchor.constraint(equalTo: poster.widthAnchor, multiplier: 0.56).isActive = true
                row = ClimbUI.stack([poster, ClimbUI.stack([words, play], horizontal: true), ClimbUI.label(lesson.summary, 13, color: ClimbUI.secondary), ClimbUI.label("\(lesson.views) viewers", 11, color: ClimbUI.secondary)])
            } else {
                NSLayoutConstraint.activate([poster.widthAnchor.constraint(equalToConstant: 105), poster.heightAnchor.constraint(equalToConstant: 90)])
                row = ClimbUI.stack([poster, words, play], spacing: 10, horizontal: true); row.alignment = .center
            }
            let card = ClimbUI.inset(row, 10); ClimbUI.rounded(card, radius: 14); content.addArrangedSubview(card)
        }
    }
    private func open(_ lesson: ClimbLesson) { guard !ended else { return }; let screen = ClimbLessonViewController(service: service, lesson: lesson); screen.hidesBottomBarWhenPushed = true; navigationController?.pushViewController(screen, animated: true) }
}

final class ClimbTopicsViewController: ClimbScreen {
    private let service: ClimbService
    var onTopic: ((ClimbTopic) -> Void)?
    init(service: ClimbService) { self.service = service; super.init(nibName: nil, bundle: nil); title = "Featured Topics" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func refreshCommunityScreen() {
        cancelRequests(); perform({ try await self.service.catalog() }, apply: { [weak self] catalog in
            guard let self else { return }; self.clearContent()
            for topic in catalog.topics {
                let b = ClimbUI.button("#\(topic.title)\n\(topic.postCount) posts   ›", color: ClimbUI.field) { [weak self] in self?.onTopic?(topic) }; b.configuration?.baseForegroundColor = .white; b.configuration?.cornerStyle = .large; b.heightAnchor.constraint(greaterThanOrEqualToConstant: 90).isActive = true; self.content.addArrangedSubview(b)
            }
        })
    }
}

final class ClimbLessonViewController: ClimbScreen {
    private let service: ClimbService
    private let lesson: ClimbLesson
    private var session = UUID()
    private var player: AVPlayer?
    private var observer: Any?
    private var finished: NSObjectProtocol?
    private var foregroundObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var saving = false
    private var nextPosition: Int?
    private var lastSaved = -1
    private var begun = false
    private let status = ClimbUI.label("", 13, color: ClimbUI.secondary)
    private var playButton: UIButton!
    init(service: ClimbService, lesson: ClimbLesson) { self.service = service; self.lesson = lesson; super.init(nibName: nil, bundle: nil); title = lesson.title }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        let poster = RemoteImageView(); poster.contentMode = .scaleAspectFill; poster.clipsToBounds = true; poster.layer.cornerRadius = 18; poster.isUserInteractionEnabled = true
        if let url = lesson.posterURL { poster.load(url) } else { poster.image = UIImage(named: lesson.artwork) }
        poster.heightAnchor.constraint(equalTo: poster.widthAnchor, multiplier: 1.4).isActive = true
        playButton = ClimbUI.icon("play.circle.fill", label: "Play tutorial") { [weak self] in self?.play() }; playButton.translatesAutoresizingMaskIntoConstraints = false; poster.addSubview(playButton); NSLayoutConstraint.activate([playButton.centerXAnchor.constraint(equalTo: poster.centerXAnchor), playButton.centerYAnchor.constraint(equalTo: poster.centerYAnchor)])
        content.addArrangedSubview(poster); content.addArrangedSubview(ClimbUI.label(lesson.title, 22, heavy: true)); content.addArrangedSubview(ClimbUI.label("\(lesson.durationLabel) · \(lesson.views) viewers", 13, color: ClimbUI.secondary)); content.addArrangedSubview(status); status.text = lesson.completed ? "✓ Completed" : "Watch the video to record your progress."
        content.addArrangedSubview(ClimbUI.label(lesson.body, 16)); content.addArrangedSubview(ClimbUI.label(lesson.credit, 12, color: ClimbUI.secondary))
        let source = ClimbUI.button("Footage source", color: ClimbUI.field) { [weak self] in self?.openURL(self?.lesson.sourceURL) }
        let license = ClimbUI.button("Media license", color: ClimbUI.field) { [weak self] in self?.openURL(self?.lesson.licenseURL) }
        source.configuration?.baseForegroundColor = .white; license.configuration?.baseForegroundColor = .white; content.addArrangedSubview(source); content.addArrangedSubview(license)
        foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.pauseAndSave() } }
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); if presentedViewController == nil { pauseAndSave() } }
    private func openURL(_ url: URL?) { guard !ended, let url else { return }; present(SFSafariViewController(url: url), animated: true) }
    private func play() {
        guard !ended, playButton.isEnabled, !saving, nextPosition == nil else { return }; playButton.isEnabled = false; session = UUID()
        perform({ try await self.service.begin(self.lesson.id, session: self.session) }, apply: { [weak self] result in
            guard let self else { return }; self.playButton.isEnabled = true; self.begun = true; self.lastSaved = result.position; self.installPlayer(resume: result.completed ? 0 : result.position)
        }, failure: { [weak self] error in self?.playButton.isEnabled = true; self?.communityError(error) })
    }
    private func installPlayer(resume: Int) {
        tearDownPlayer(); let player = AVPlayer(url: lesson.videoURL); self.player = player
        let screen = AVPlayerViewController(); screen.player = player
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 4, preferredTimescale: 600), queue: .main) { [weak self, weak player] time in
            Task { @MainActor in guard player?.timeControlStatus == .playing else { return }; self?.checkpoint(time.seconds) }
        }
        finished = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main) { [weak self] _ in Task { @MainActor in guard let self else { return }; self.checkpoint(Double(self.lesson.durationSeconds)) } }
        statusObservation = player.currentItem?.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }; Task { @MainActor in guard let self, !self.ended else { return }; self.status.text = "Video couldn't load. Please try again."; self.player?.pause() }
        }
        present(screen, animated: true) { if resume > 0 && resume < self.lesson.durationSeconds - 1 { player.seek(to: CMTime(seconds: Double(resume), preferredTimescale: 600)) { _ in player.play() } } else { player.play() } }
    }
    private func checkpoint(_ seconds: Double) {
        guard !ended, begun, seconds.isFinite else { return }; let position = min(lesson.durationSeconds, max(0, Int(seconds.rounded())))
        guard position != lastSaved else { return }; nextPosition = position; drain()
    }
    private func drain() {
        guard !ended, !saving, let position = nextPosition else { return }; nextPosition = nil; saving = true; playButton.isEnabled = false; let currentSession = session
        perform({ try await self.service.checkpoint(self.lesson.id, session: currentSession, position: position) }, apply: { [weak self] result in guard let self else { return }; self.saving = false; self.playButton.isEnabled = true; self.lastSaved = position; self.status.text = result.completed ? "✓ Completed · progress saved" : "Progress saved · \(position)s"; self.drain() }, failure: { [weak self] _ in
            guard let self else { return }; self.saving = false; self.playButton.isEnabled = true; self.nextPosition = position; self.status.text = "Progress couldn't save. Tap Retry below."; if !self.content.arrangedSubviews.contains(where: { $0.accessibilityIdentifier == "retryLessonProgress" }) { let retry = ClimbUI.button("Retry saving progress") { [weak self] in self?.drain() }; retry.accessibilityIdentifier = "retryLessonProgress"; self.content.addArrangedSubview(retry) }
        })
    }
    private func pauseAndSave() { guard let player else { return }; player.pause(); checkpoint(player.currentTime().seconds) }
    private func tearDownPlayer() { player?.pause(); if let observer { player?.removeTimeObserver(observer) }; observer = nil; if let finished { NotificationCenter.default.removeObserver(finished) }; finished = nil; statusObservation = nil; player = nil }
    override func endCommunitySession() { tearDownPlayer(); if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }; foregroundObserver = nil; super.endCommunitySession() }
    deinit { if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }; if let finished { NotificationCenter.default.removeObserver(finished) } }
}

private final class ClimbCategoryButton: UIButton {
    private let shade = CAGradientLayer()
    init(title: String, subtitle: String, artwork: String, symbol: String, action: @escaping () -> Void) {
        super.init(frame: .zero); layer.cornerRadius = 12; clipsToBounds = true; backgroundColor = ClimbUI.card; accessibilityLabel = title + ". " + subtitle
        addAction(UIAction { _ in action() }, for: .touchUpInside)
        let photo = UIImageView(image: UIImage(named: artwork)); photo.contentMode = .scaleAspectFill; photo.clipsToBounds = true; photo.translatesAutoresizingMaskIntoConstraints = false; addSubview(photo)
        shade.colors = [UIColor.black.withAlphaComponent(0.82).cgColor, UIColor.black.withAlphaComponent(0.3).cgColor, UIColor.clear.cgColor]; shade.startPoint = CGPoint(x: 0, y: 0.5); shade.endPoint = CGPoint(x: 1, y: 0.5); layer.addSublayer(shade)
        let icon = UIImageView(image: UIImage(systemName: symbol)); icon.tintColor = ClimbUI.lime; icon.contentMode = .scaleAspectFit
        let heading = ClimbUI.label(title, 14, heavy: true), body = ClimbUI.label(subtitle, 10, color: UIColor(white: 0.82, alpha: 1))
        let arrow = UIImageView(image: UIImage(systemName: "arrow.right.circle.fill")); arrow.tintColor = .white.withAlphaComponent(0.8)
        [icon, heading, body, arrow].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; $0.isUserInteractionEnabled = false; addSubview($0) }
        NSLayoutConstraint.activate([heightAnchor.constraint(equalToConstant: 118), photo.leadingAnchor.constraint(equalTo: leadingAnchor), photo.trailingAnchor.constraint(equalTo: trailingAnchor), photo.topAnchor.constraint(equalTo: topAnchor), photo.bottomAnchor.constraint(equalTo: bottomAnchor), icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10), icon.topAnchor.constraint(equalTo: topAnchor, constant: 10), icon.widthAnchor.constraint(equalToConstant: 22), icon.heightAnchor.constraint(equalToConstant: 22), heading.leadingAnchor.constraint(equalTo: icon.leadingAnchor), heading.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 5), heading.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.65), body.leadingAnchor.constraint(equalTo: icon.leadingAnchor), body.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 4), body.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -35), body.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8), arrow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8), arrow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10), arrow.widthAnchor.constraint(equalToConstant: 18), arrow.heightAnchor.constraint(equalToConstant: 18)])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); shade.frame = bounds }
}
