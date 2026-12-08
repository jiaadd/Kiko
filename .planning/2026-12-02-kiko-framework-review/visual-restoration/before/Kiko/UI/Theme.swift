import UIKit

enum KikoTheme {
    static let ink = UIColor.label
    static let secondary = UIColor.secondaryLabel
    static let cyan = UIColor(red: 0.31, green: 0.88, blue: 0.94, alpha: 1)
    static let yellow = UIColor(red: 1, green: 0.91, blue: 0.55, alpha: 1)

    static func title(_ text: String, size: CGFloat = 34) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = ink
        label.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: size, weight: .bold))
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    static func body(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = secondary
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    static func button(_ title: String, primary: Bool = true) -> UIButton {
        var configuration = primary ? UIButton.Configuration.filled() : .plain()
        configuration.title = title
        configuration.baseBackgroundColor = ink
        configuration.baseForegroundColor = primary ? .white : ink
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 17, leading: 24, bottom: 17, trailing: 24)
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        return button
    }
}

final class TravelBackgroundView: UIView {
    private let gradient = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradient.colors = [PrototypeUI.sky.cgColor, UIColor(red: 0.83, green: 0.96, blue: 0.99, alpha: 1).cgColor, UIColor(red: 1, green: 0.99, blue: 0.98, alpha: 1).cgColor, PrototypeUI.cream.cgColor]
        gradient.locations = [0, 0.32, 0.52, 1]
        layer.insertSublayer(gradient, at: 0)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds }
}

@MainActor
class FormViewController: UIViewController {
    let content = UIStackView()
    private let scroll = UIScrollView()
    private(set) var isBusy = false

    override func loadView() { view = CompanionBackgroundView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        content.axis = .vertical
        content.spacing = 20
        scroll.keyboardDismissMode = .interactive
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 28),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -28),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 32),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -56)
        ])
    }

    func setBusy(_ busy: Bool, button: UIButton) {
        isBusy = busy
        button.configuration?.showsActivityIndicator = busy
        content.isUserInteractionEnabled = !busy
        navigationItem.hidesBackButton = busy
        isModalInPresentation = busy
    }

    func showError(_ error: Error) {
        if (error as? AccountError) == .superseded || error is CancellationError { return }
        let message = (error as? AccountError)?.errorDescription ?? "Check your connection and try again."
        showMessage(title: "Couldn't continue", message: message)
    }

    func showMessage(title: String, message: String?) {
        guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

final class AccountTextField: UITextField {
    init(placeholder: String, password: Bool = false) {
        super.init(frame: .zero)
        self.placeholder = placeholder
        font = .preferredFont(forTextStyle: .body)
        adjustsFontForContentSizeCategory = true
        backgroundColor = .white.withAlphaComponent(0.85)
        textColor = KikoTheme.ink
        layer.cornerRadius = 18
        layer.borderWidth = 1
        layer.borderColor = UIColor.black.withAlphaComponent(0.07).cgColor
        autocapitalizationType = .none
        autocorrectionType = .no
        spellCheckingType = .no
        clearButtonMode = password ? .never : .whileEditing
        textContentType = password ? .password : .emailAddress
        keyboardType = password ? .default : .emailAddress
        isSecureTextEntry = password
        accessibilityLabel = placeholder
        let inset = UIView(frame: CGRect(x: 0, y: 0, width: 18, height: 10))
        leftView = inset
        leftViewMode = .always
        heightAnchor.constraint(greaterThanOrEqualToConstant: 58).isActive = true
        if password {
            let toggle = UIButton(type: .system)
            toggle.frame = CGRect(x: 0, y: 0, width: 52, height: 48)
            toggle.tintColor = KikoTheme.ink
            toggle.setImage(UIImage(systemName: "eye"), for: .normal)
            toggle.accessibilityLabel = "Show password"
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                guard let self else { return }
                self.isSecureTextEntry.toggle()
                toggle?.setImage(UIImage(systemName: self.isSecureTextEntry ? "eye" : "eye.slash"), for: .normal)
                toggle?.accessibilityLabel = self.isSecureTextEntry ? "Show password" : "Hide password"
            }, for: .touchUpInside)
            rightView = toggle
            rightViewMode = .always
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
