import UIKit

enum WalletUI {
    static func label(_ text: String, style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel(); label.text = text; label.font = .preferredFont(forTextStyle: style); label.adjustsFontForContentSizeCategory = true; label.numberOfLines = 0; label.textColor = .white; return label
    }
    static func button(_ title: String, primary: Bool = true) -> UIButton {
        var config = UIButton.Configuration.filled(); config.title = title; config.baseBackgroundColor = primary ? ClimbUI.lime : .clear; config.baseForegroundColor = primary ? .black : .white; config.cornerStyle = .capsule; config.contentInsets = .init(top: 12, leading: 14, bottom: 12, trailing: 14)
        let button = UIButton(configuration: config); button.titleLabel?.font = .preferredFont(forTextStyle: .headline); button.titleLabel?.adjustsFontForContentSizeCategory = true; button.titleLabel?.numberOfLines = 0; button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true; return button
    }
    static func pin(_ child: UIView, to host: UIView, inset: CGFloat) {
        host.addSubview(child); child.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([child.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: inset), child.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -inset), child.topAnchor.constraint(equalTo: host.topAnchor, constant: inset), child.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -inset)])
    }
}
