import UIKit

/// Shared controls used by legal documents, wallet history and account deletion.
@MainActor
enum ScreenControls {
    static let text = UIColor { $0.userInterfaceStyle == .dark ? .white : UIColor(red: 0.12, green: 0.08, blue: 0.23, alpha: 1) }
    static let secondary = UIColor { $0.userInterfaceStyle == .dark ? .white.withAlphaComponent(0.68) : .secondaryLabel }
    static let card = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.38, green: 0.40, blue: 0.50, alpha: 0.65) : UIColor(red: 0.89, green: 0.88, blue: 0.93, alpha: 0.95) }
    static func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled(); c.title = title
        c.baseBackgroundColor = card; c.baseForegroundColor = text
        c.cornerStyle = .fixed; c.background.cornerRadius = 10
        c.contentInsets = .init(top: 11, leading: 16, bottom: 11, trailing: 16)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes; result.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 15, weight: .regular)); return result
        }
        let b = UIButton(configuration: c, primaryAction: UIAction { _ in action() }); b.titleLabel?.adjustsFontForContentSizeCategory = true
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true; return b
    }
    static func textButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let b = button(title, action: action)
        b.configuration?.baseBackgroundColor = .clear; b.configuration?.baseForegroundColor = secondary
        return b
    }
    static func icon(_ symbol: String, label: String, color: UIColor = .white, background: UIColor = .black.withAlphaComponent(0.28), action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)), for: .normal)
        b.tintColor = color; b.backgroundColor = background; b.layer.cornerRadius = 22; b.accessibilityLabel = label
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 44), b.heightAnchor.constraint(equalToConstant: 44)])
        return b
    }
    static func configureNavigation(_ navigation: UINavigationController?) {
        let appearance = UINavigationBarAppearance(); appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: text, .font: UIFont.systemFont(ofSize: 16, weight: .medium)]
        navigation?.navigationBar.standardAppearance = appearance; navigation?.navigationBar.scrollEdgeAppearance = appearance
        navigation?.navigationBar.compactAppearance = appearance; navigation?.navigationBar.tintColor = text
    }
    static func barItem(_ view: UIView) -> UIBarButtonItem {
        let item = UIBarButtonItem(customView: view)
        if #available(iOS 26.0, *) { item.hidesSharedBackground = true }
        return item
    }
}
