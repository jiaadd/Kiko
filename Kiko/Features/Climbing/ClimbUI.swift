import UIKit

/// Shared visual tokens from the climbing prototype. Content remains native and live.
enum ClimbUI {
    static let background = UIColor(red: 0.078, green: 0.09, blue: 0.082, alpha: 1)
    static let card = UIColor(white: 0.13, alpha: 1)
    static let field = UIColor(white: 0.20, alpha: 1)
    static let lime = UIColor(red: 0.72, green: 0.99, blue: 0.06, alpha: 1)
    static let gold = UIColor(red: 1, green: 0.87, blue: 0.20, alpha: 1)
    static let secondary = UIColor(white: 0.62, alpha: 1)
    static func font(_ size: CGFloat, heavy: Bool = false) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: heavy ? .black : .regular)
        return UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: size)
    }
    static func label(_ text: String, _ size: CGFloat = 15, color: UIColor = .white, heavy: Bool = false) -> UILabel {
        let v = UILabel(); v.text = text; v.font = font(size, heavy: heavy); v.textColor = color; v.numberOfLines = 0
        v.adjustsFontForContentSizeCategory = true
        return v
    }
    static func heading(_ text: String, size: CGFloat = 28) -> UILabel {
        let v = label(text, size, heavy: true)
        // SF Rounded has no italic face on some iOS releases.
        v.font = UIFont(name: "Arial-BoldItalicMT", size: size) ?? .boldSystemFont(ofSize: size)
        return v
    }
    static func feedTabs(following: Bool, select: @escaping (Bool) -> Void) -> UIView {
        let row = stack(spacing: 26, horizontal: true); row.alignment = .leading
        for (index, title) in ["Trend", "Follow"].enumerated() {
            let active = following == (index == 1)
            let button = UIButton(type: .system); button.setTitle(title, for: .normal)
            button.setTitleColor(active ? .white : secondary, for: .normal); button.titleLabel?.font = font(17, heavy: true)
            button.accessibilityTraits = active ? [.button, .selected] : .button
            button.addAction(UIAction { _ in select(index == 1) }, for: .touchUpInside)
            let underline = UIView(); underline.backgroundColor = active ? lime : .clear; underline.layer.cornerRadius = 1.5
            underline.heightAnchor.constraint(equalToConstant: 3).isActive = true
            let item = stack([button, underline], spacing: 2); row.addArrangedSubview(item)
        }
        row.addArrangedSubview(UIView()); return inset(row, 6)
    }
    static func button(_ text: String, color: UIColor = lime, action: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled(); c.title = text; c.baseBackgroundColor = color; c.baseForegroundColor = (color == lime || color == gold) ? .black : .white
        c.cornerStyle = .capsule; c.contentInsets = .init(top: 13, leading: 18, bottom: 13, trailing: 18)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { var a = $0; a.font = font(15, heavy: true); return a }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() }); b.heightAnchor.constraint(greaterThanOrEqualToConstant: 46).isActive = true
        return b
    }
    static func icon(_ symbol: String, label: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setImage(UIImage(systemName: symbol), for: .normal); b.tintColor = .white; b.accessibilityLabel = label
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 44), b.heightAnchor.constraint(equalToConstant: 44)])
        return b
    }
    static func rounded(_ v: UIView, radius: CGFloat = 18) {
        v.backgroundColor = card; v.layer.cornerRadius = radius; v.clipsToBounds = true
        v.layer.borderWidth = 0.5; v.layer.borderColor = UIColor(white: 0.25, alpha: 1).cgColor
    }
    static func stack(_ views: [UIView] = [], spacing: CGFloat = 12, horizontal: Bool = false) -> UIStackView {
        let s = UIStackView(arrangedSubviews: views); s.axis = horizontal ? .horizontal : .vertical; s.spacing = spacing
        return s
    }
    static func inset(_ child: UIView, _ inset: CGFloat = 14) -> UIView {
        let v = UIView(); child.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(child)
        NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo: v.topAnchor, constant: inset), child.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -inset), child.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: inset), child.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -inset)])
        return v
    }
    static func configureNavigation(_ navigation: UINavigationController) {
        navigation.overrideUserInterfaceStyle = .dark; navigation.view.backgroundColor = background
        let a = UINavigationBarAppearance(); a.configureWithOpaqueBackground(); a.backgroundColor = background
        a.shadowColor = .clear; a.titleTextAttributes = [.foregroundColor: UIColor.white, .font: font(17, heavy: true)]
        navigation.navigationBar.standardAppearance = a; navigation.navigationBar.scrollEdgeAppearance = a; navigation.navigationBar.tintColor = .white
    }
}

/// Blended decorative photography behind the native Home controls.
final class ClimbHeroArtwork: UIView {
    private let sky = CAGradientLayer()
    private let fade = CAGradientLayer()
    private let picture = UIImageView(image: UIImage(named: "climb_home_hero"))
    override init(frame: CGRect) {
        super.init(frame: frame)
        sky.colors = [UIColor(red: 0.87, green: 1, blue: 0.66, alpha: 1).cgColor, UIColor(red: 0.30, green: 0.79, blue: 0.96, alpha: 1).cgColor]
        sky.startPoint = .init(x: 0, y: 0.65); sky.endPoint = .init(x: 1, y: 0.2); layer.addSublayer(sky)
        picture.contentMode = .scaleAspectFill; picture.clipsToBounds = true; addSubview(picture)
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]; fade.locations = [0, 0.28, 1]; fade.startPoint = .init(x: 0, y: 0.5); fade.endPoint = .init(x: 1, y: 0.5); picture.layer.mask = fade
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews(); sky.frame = bounds; picture.frame = CGRect(x: bounds.width * 0.18, y: 0, width: bounds.width * 0.82, height: bounds.height); fade.frame = picture.bounds
    }
}

/// Cancels stale operations whenever a screen or its signed-in owner leaves.
@MainActor
class ClimbScreen: UIViewController, CommunityScreenLifecycle {
    let content = UIStackView()
    let scroll = UIScrollView()
    var scrollTop: NSLayoutConstraint!
    private(set) var ended = false
    private var epoch = 0
    private var contentEpoch = 0
    private var contentRequests: Set<UUID> = []
    private var requests: [UUID: Task<Void, Never>] = [:]
    override func loadView() { view = UIView(); view.backgroundColor = ClimbUI.background; overrideUserInterfaceStyle = .dark }
    override func viewDidLoad() {
        super.viewDidLoad(); content.axis = .vertical; content.spacing = 14
        scroll.alwaysBounceVertical = true; scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll); scroll.addSubview(content)
        scroll.translatesAutoresizingMaskIntoConstraints = false; content.translatesAutoresizingMaskIntoConstraints = false
        scrollTop = scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
        NSLayoutConstraint.activate([scrollTop, scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor), content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12), content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24), content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)])
        let refresh = UIRefreshControl(); refresh.tintColor = ClimbUI.lime; refresh.addAction(UIAction { [weak self] _ in self?.refreshCommunityScreen() }, for: .valueChanged); scroll.refreshControl = refresh
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(false, animated: animated); if !ended { refreshCommunityScreen() } }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isMovingFromParent || isBeingDismissed || navigationController?.isBeingDismissed == true { endCommunitySession() } }
    func refreshCommunityScreen() {}
    func clearContent() { content.arrangedSubviews.forEach { $0.removeFromSuperview() } }
    func cancelRequests() { epoch += 1; contentEpoch += 1; requests.values.forEach { $0.cancel() }; requests = [:]; contentRequests = [] }
    func cancelContentRequests() {
        contentEpoch += 1
        for id in contentRequests { requests[id]?.cancel(); requests[id] = nil }
        contentRequests = []
    }
    func endCommunitySession() { guard !ended else { return }; ended = true; cancelRequests(); clearContent(); viewIfLoaded?.isUserInteractionEnabled = false }
    func perform<T>(_ work: @escaping () async throws -> T, contentLoad: Bool = false, apply: @escaping (T) -> Void, failure: ((Error) -> Void)? = nil) {
        guard !ended else { return }; let generation = epoch, contentGeneration = contentEpoch, id = UUID()
        if contentLoad { contentRequests.insert(id) }
        requests[id] = Task { [weak self] in
            do { let value = try await work(); guard let self, !self.ended, self.epoch == generation, !Task.isCancelled, !contentLoad || self.contentEpoch == contentGeneration else { return }; self.requests[id] = nil; self.contentRequests.remove(id); self.scroll.refreshControl?.endRefreshing(); apply(value) }
            catch { guard let self, !self.ended, self.epoch == generation, !Task.isCancelled, !contentLoad || self.contentEpoch == contentGeneration else { return }; self.requests[id] = nil; self.contentRequests.remove(id); self.scroll.refreshControl?.endRefreshing(); if let failure { failure(error) } else { self.communityError(error) } }
        }
    }
    func empty(_ title: String = "Nothing here", message: String) {
        let icon = ClimbEmptyArtwork(); icon.heightAnchor.constraint(equalToConstant: 110).isActive = true
        let a = ClimbUI.label(title, 21, heavy: true), b = ClimbUI.label(message, 14, color: ClimbUI.secondary); a.textAlignment = .center; b.textAlignment = .center
        content.addArrangedSubview(ClimbUI.inset(ClimbUI.stack([icon, a, b]), 24))
    }
}

/// Native vector version of the prototype's friendly empty-state illustration.
final class ClimbEmptyArtwork: UIView {
    override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .clear; isOpaque = false; isAccessibilityElement = false }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }; c.saveGState()
        let size = min(rect.width, rect.height); c.translateBy(x: (rect.width-size)/2, y: (rect.height-size)/2); c.scaleBy(x: size/120, y: size/120)
        func polygon(_ points: [CGPoint], _ color: UIColor) { let p = UIBezierPath(); p.move(to: points[0]); points.dropFirst().forEach { p.addLine(to: $0) }; p.close(); color.setFill(); p.fill() }
        let purple = UIColor(red: 0.75, green: 0.73, blue: 1, alpha: 1)
        polygon([.init(x: 20,y: 66),.init(x: 60,y: 53),.init(x: 101,y: 67),.init(x: 60,y: 90)], purple)
        ClimbUI.gold.setFill(); UIBezierPath(roundedRect: CGRect(x: 39,y: 29,width: 43,height: 52),cornerRadius: 22).fill(); UIBezierPath(ovalIn: CGRect(x: 66,y: 17,width: 18,height: 26)).fill()
        UIColor.white.setFill(); for x: CGFloat in [45,62] { UIBezierPath(ovalIn: CGRect(x:x,y:43,width:16,height:21)).fill() }
        UIColor.black.setFill(); for x: CGFloat in [53,67] { UIBezierPath(ovalIn:CGRect(x:x,y:50,width:5,height:11)).fill() }
        polygon([.init(x: 59,y: 65),.init(x: 66,y: 65),.init(x: 62,y: 75)], .systemOrange)
        polygon([.init(x:20,y:68),.init(x:60,y:83),.init(x:60,y:112),.init(x:22,y:101)], UIColor(red:0.86,green:0.84,blue:1,alpha:1))
        polygon([.init(x:60,y:83),.init(x:100,y:68),.init(x:98,y:101),.init(x:60,y:112)], UIColor(red:0.73,green:0.74,blue:1,alpha:1))
        polygon([.init(x:20,y:66),.init(x:60,y:80),.init(x:44,y:94),.init(x:5,y:79)], .white)
        polygon([.init(x:60,y:80),.init(x:101,y:66),.init(x:115,y:79),.init(x:77,y:94)], UIColor(red:0.94,green:0.94,blue:1,alpha:1))
        purple.setStroke(); let sparkle = UIBezierPath(); sparkle.move(to:.init(x:22,y:23)); sparkle.addLine(to:.init(x:22,y:33)); sparkle.move(to:.init(x:17,y:28)); sparkle.addLine(to:.init(x:27,y:28)); sparkle.lineWidth=3; sparkle.lineCapStyle = .round; sparkle.stroke()
        c.restoreGState()
    }
}
