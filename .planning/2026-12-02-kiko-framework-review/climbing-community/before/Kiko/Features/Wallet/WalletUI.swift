import UIKit

enum WalletUI {
    static func label(_ text: String, style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel(); label.text = text; label.font = .preferredFont(forTextStyle: style); label.adjustsFontForContentSizeCategory = true; label.numberOfLines = 0; label.textColor = CompanionUI.text; return label
    }
    static func button(_ title: String, primary: Bool = true) -> UIButton {
        var config = UIButton.Configuration.filled(); config.title = title; config.baseBackgroundColor = .clear; config.baseForegroundColor = primary ? .white : CompanionUI.text; config.cornerStyle = .capsule; config.contentInsets = .init(top: 12, leading: 14, bottom: 12, trailing: 14)
        if primary { config.background.customView = CompanionGradientBackground() }
        let button = UIButton(configuration: config); button.titleLabel?.font = .preferredFont(forTextStyle: .headline); button.titleLabel?.adjustsFontForContentSizeCategory = true; button.titleLabel?.numberOfLines = 0; button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true; return button
    }
    static func pin(_ child: UIView, to host: UIView, inset: CGFloat) {
        host.addSubview(child); child.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([child.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: inset), child.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -inset), child.topAnchor.constraint(equalTo: host.topAnchor, constant: inset), child.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -inset)])
    }
}
final class WalletGradientCard: UIView {
    private let gradient = CAGradientLayer()
    override init(frame: CGRect) {
        super.init(frame: frame); overrideUserInterfaceStyle = .light; gradient.colors = [UIColor(red: 0.85, green: 0.67, blue: 1, alpha: 1).cgColor, UIColor(red: 0.97, green: 0.77, blue: 0.92, alpha: 1).cgColor, UIColor(red: 0.89, green: 0.74, blue: 1, alpha: 1).cgColor]; gradient.startPoint = .init(x: 0, y: 0.5); gradient.endPoint = .init(x: 1, y: 0.5); layer.insertSublayer(gradient, at: 0)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds; gradient.cornerRadius = 28 }
}
/// Only static diamond art is sampled. All text, controls and prices are native views.
final class WalletDiamondArtwork: UIView {
    private let pile: Bool
    init(pile: Bool) { self.pile = pile; super.init(frame: .zero); backgroundColor = .clear; isOpaque = false; isAccessibilityElement = false; contentMode = .redraw }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let points = [CGPoint(x: 0.06, y: 0.32), CGPoint(x: 0.25, y: 0.12), CGPoint(x: 0.75, y: 0.12), CGPoint(x: 0.94, y: 0.32), CGPoint(x: 0.50, y: 0.88)]
        let p = points.map { CGPoint(x: bounds.width * $0.x, y: bounds.height * $0.y) }
        context.setFillColor(UIColor(red: 0.98, green: 0.65, blue: 0.91, alpha: 1).cgColor); context.addLines(between: p); context.closePath(); context.fillPath()
        context.setFillColor(UIColor(red: 0.77, green: 0.39, blue: 0.88, alpha: 1).cgColor); context.addLines(between: [p[0], p[4], CGPoint(x: bounds.midX, y: p[0].y)]); context.closePath(); context.fillPath()
        context.setFillColor(UIColor.white.withAlphaComponent(0.70).cgColor); context.addLines(between: [p[0], p[1], p[2], CGPoint(x: bounds.midX, y: p[0].y)]); context.closePath(); context.fillPath()
    }
}

/// Captured only when a fresh wallet/check-in response arrives. Sheet presentation and
/// busy-state renders share this value, including the original monotonic receipt anchor.
struct WalletCheckinSnapshot {
    let id = UUID()
    let wallet: CommunityWallet
    let resetClock: WalletResetClock
    init(wallet: CommunityWallet, receivedUptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        self.wallet = wallet
        resetClock = WalletResetClock(wallet: wallet, receivedUptime: receivedUptime)
    }
}

/// Anchors server wall time once at receipt; no local balance changes at reset.
struct WalletResetClock {
    private let reset: Date
    private let server: Date
    private let uptime: TimeInterval
    init(wallet: CommunityWallet, receivedUptime: TimeInterval) {
        func date(_ raw: String?) -> Date? {
            guard let raw else { return nil }; let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        }
        let now = date(wallet.serverTime) ?? Date(); server = now; uptime = receivedUptime
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        reset = date(wallet.nextResetAt) ?? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
    }
    func seconds(at currentUptime: TimeInterval) -> Int {
        max(0, Int(ceil(reset.timeIntervalSince(server) - (currentUptime - uptime))))
    }
    var seconds: Int { seconds(at: ProcessInfo.processInfo.systemUptime) }
    var text: String { let value = seconds; return String(format: "Resets in %02d:%02d:%02d (UTC)", value / 3600, (value / 60) % 60, value % 60) }
}
