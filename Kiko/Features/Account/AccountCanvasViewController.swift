import UIKit

@MainActor
class AccountCanvasViewController: FormViewController {
    private let accountScroll = UIScrollView()
    private var accountBack: UIButton?
    private var accountTitle: UILabel?
    var cancelAction: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        // Replace the shared form geometry, retaining its validation, busy and alert behavior.
        content.removeFromSuperview()
        view.subviews.forEach { $0.removeFromSuperview() }
        accountScroll.translatesAutoresizingMaskIntoConstraints = false
        accountScroll.keyboardDismissMode = .interactive
        accountScroll.alwaysBounceVertical = true
        accountScroll.showsVerticalScrollIndicator = false
        content.spacing = 20
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(accountScroll)
        accountScroll.addSubview(content)
        NSLayoutConstraint.activate([
            accountScroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            accountScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            accountScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            accountScroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            content.topAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.topAnchor, constant: 12),
            content.leadingAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.leadingAnchor, constant: 19),
            content.trailingAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.trailingAnchor, constant: -19),
            content.bottomAnchor.constraint(equalTo: accountScroll.contentLayoutGuide.bottomAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: accountScroll.frameLayoutGuide.widthAnchor, constant: -38)
        ])
        let header = UIView()
        header.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let brand = UILabel()
        accountTitle = brand
        brand.text = ""
        brand.font = PrototypeUI.font(19, bold: true)
        brand.textColor = UIColor.white
        brand.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(brand)
        NSLayoutConstraint.activate([
            brand.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            brand.centerYAnchor.constraint(equalTo: header.centerYAnchor)
        ])
        if cancelAction != nil || (navigationController?.viewControllers.count ?? 0) > 1 {
            let back = ClimbUI.icon("arrow.backward", label: "Back") { [weak self] in
                guard let self, !self.isBusy else { return }
                if let cancel = self.cancelAction { cancel() }
                else { self.navigationController?.popViewController(animated: true) }
            }
            back.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(back)
            NSLayoutConstraint.activate([
                back.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: -10),
                back.centerYAnchor.constraint(equalTo: header.centerYAnchor)
            ])
            accountBack = back
        }
        content.addArrangedSubview(header)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func setBusy(_ busy: Bool, button: UIButton) {
        super.setBusy(busy, button: button)
        accountBack?.isEnabled = !busy
    }

    func addAccountIntro(title: String, message: String) {
        accountTitle?.text = title == "Log in" ? "Log In" : title == "Join Kiko" ? "Sign up" : title
        if title == "Log in" {
            let space = UIView(); space.heightAnchor.constraint(equalToConstant: 144).isActive = true; content.addArrangedSubview(space); return
        }
        let space = UIView(); space.heightAnchor.constraint(equalToConstant: 66).isActive = true; content.addArrangedSubview(space)
        let body = Self.caption(message); content.addArrangedSubview(body); content.setCustomSpacing(26, after: body)
    }

    static func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15))
        label.adjustsFontForContentSizeCategory = true
        label.textColor = ClimbUI.secondary
        label.numberOfLines = 0
        label.textAlignment = .left
        return label
    }
    static func style(_ field: AccountTextField) {
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17))
        field.attributedPlaceholder = NSAttributedString(string: field.placeholder ?? "", attributes: [.foregroundColor: ClimbUI.secondary])
        (field.rightView as? UIButton)?.tintColor = UIColor.white
        field.backgroundColor = ClimbUI.field
        field.textColor = UIColor.white
        field.layer.cornerRadius = 12
        field.layer.borderWidth = 0
    }

    static func capsule(_ title: String) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.baseBackgroundColor = .clear
        configuration.baseBackgroundColor = ClimbUI.lime
        configuration.baseForegroundColor = .black
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 24, bottom: 15, trailing: 24)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            return result
        }
        let button = UIButton(configuration: configuration)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        return button
    }

    static func textButton(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(UIColor.white, for: .normal)
        button.titleLabel?.font = PrototypeUI.font(15)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }
}
