import UIKit

enum PrototypeUI {
    static let blue = ClimbUI.lime
    static let text = UIColor.white
    static func font(_ size: CGFloat, bold: Bool = false) -> UIFont { ClimbUI.font(size, heavy: bold) }
    static func gradientButton(_ title: String) -> PrototypeGradientButton { PrototypeGradientButton(title: title) }
    static func backButton(action: UIAction) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "arrow.backward"), for: .normal); button.tintColor = .white
        button.accessibilityLabel = "Back"; button.addAction(action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }
}

final class PrototypeGradientButton: UIButton {
    private let gradient = CAGradientLayer()
    init(title: String) {
        super.init(frame: .zero)
        gradient.colors = [ClimbUI.lime.cgColor, ClimbUI.lime.cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0.5); gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradient, at: 0)
        setTitle(title, for: .normal); setTitleColor(.black, for: .normal)
        titleLabel?.font = PrototypeUI.font(18, bold: true)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        contentEdgeInsets = UIEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds; gradient.cornerRadius = bounds.height / 2; layer.cornerRadius = bounds.height / 2 }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.65 : isEnabled ? 1 : 0.45 } }
    override var isEnabled: Bool { didSet { alpha = isEnabled ? 1 : 0.45 } }
}
