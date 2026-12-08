import UIKit

enum TripUI {
    static func button(_ title: String, primary: Bool = false, action: @escaping () -> Void) -> UIButton {
        let button = AIChatUI.button(title, action: action)
        if primary {
            var config = UIButton.Configuration.filled(); config.title = title; config.baseBackgroundColor = .black; config.baseForegroundColor = .white
            config.cornerStyle = .large; config.contentInsets = .init(top: 14, leading: 16, bottom: 14, trailing: 16); button.configuration = config
        }
        return button
    }
    static func card(_ views: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views); stack.axis = .vertical; stack.spacing = 12
        stack.backgroundColor = .white; stack.layer.cornerRadius = 20
        stack.isLayoutMarginsRelativeArrangement = true; stack.directionalLayoutMargins = .init(top: 18, leading: 16, bottom: 18, trailing: 16)
        return stack
    }
    static func field(_ placeholder: String, number: Bool = false) -> UITextField {
        let field = UITextField(); field.placeholder = placeholder; field.accessibilityLabel = placeholder
        field.borderStyle = .roundedRect; field.font = .preferredFont(forTextStyle: .body); field.adjustsFontForContentSizeCategory = true
        field.backgroundColor = UIColor(white: 0.96, alpha: 1); field.textColor = .black
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        field.keyboardType = number ? .numberPad : .default; field.autocorrectionType = number ? .no : .default
        return field
    }
    static func textView(_ label: String, value: String = "", height: CGFloat = 100) -> UITextView {
        let text = UITextView(); text.text = value; text.accessibilityLabel = label
        text.backgroundColor = UIColor(white: 0.96, alpha: 1); text.textColor = .black; text.layer.cornerRadius = 10
        text.font = .preferredFont(forTextStyle: .body); text.adjustsFontForContentSizeCategory = true
        text.textContainerInset = .init(top: 10, left: 8, bottom: 10, right: 8)
        text.heightAnchor.constraint(equalToConstant: height).isActive = true; return text
    }
}

/// Requests are cancelled when hidden; account shutdown also clears the live view tree.
class TripScreen: UIViewController, CommunityScreenLifecycle {
    let body = UIStackView()
    let scroll = UIScrollView()
    private(set) var ended = false
    private var visible = false
    private var task: Task<Void, Never>?
    private var operationEpoch = 0
    private var returnedToPreviousScreen = false
    var operationInProgress: Bool { task != nil }
    private var observers: [NSObjectProtocol] = []
    override func loadView() { view = TravelBackgroundView() }
    override func viewDidLoad() {
        super.viewDidLoad(); hidesBottomBarWhenPushed = true
        body.axis = .vertical; body.spacing = 16; body.isLayoutMarginsRelativeArrangement = true
        body.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 28, trailing: 16)
        scroll.keyboardDismissMode = .interactive; scroll.alwaysBounceVertical = true
        view.addSubview(scroll); scroll.addSubview(body); scroll.translatesAutoresizingMaskIntoConstraints = false; body.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            body.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), body.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor), body.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), body.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor), body.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.stop() } })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self, self.visible, !self.ended else { return }; self.refreshCommunityScreen() }
        })
    }
    deinit { task?.cancel(); observers.forEach { NotificationCenter.default.removeObserver($0) } }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); visible = true; navigationController?.setNavigationBarHidden(false, animated: animated)
        refreshCommunityScreen()
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); visible = false; stop() }
    func operate(_ work: @escaping @MainActor () async -> Void) {
        guard !ended, visible, task == nil else { return }
        operationEpoch += 1; let epoch = operationEpoch
        task = Task { [weak self] in await work(); if self?.operationEpoch == epoch { self?.task = nil } }
    }
    private func stop() { operationEpoch += 1; task?.cancel(); task = nil; view.endEditing(true); pauseContent() }
    func pauseContent() {}
    func returnToPreviousScreen() {
        // Disappearing pauses state and renders again during the same transition.
        guard !ended, !returnedToPreviousScreen, let navigationController,
              navigationController.topViewController === self else { return }
        returnedToPreviousScreen = true
        navigationController.popViewController(animated: true)
    }
    func clearBody() { body.arrangedSubviews.forEach { body.removeArrangedSubview($0); $0.removeFromSuperview() } }
    func refreshCommunityScreen() {}
    func endCommunitySession() { guard !ended else { return }; ended = true; stop(); clearBody(); observers.forEach { NotificationCenter.default.removeObserver($0) }; observers = [] }
}
