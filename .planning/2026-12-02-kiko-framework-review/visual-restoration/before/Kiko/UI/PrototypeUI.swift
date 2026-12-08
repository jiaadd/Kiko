import UIKit

enum PrototypeUI {
    static let sky = UIColor(red: 0.65, green: 0.91, blue: 0.98, alpha: 1)
    static let cream = UIColor(red: 1, green: 0.86, blue: 0.60, alpha: 1)
    static let blue = UIColor(red: 0.18, green: 0.51, blue: 1, alpha: 1)
    static let text = UIColor(white: 0.20, alpha: 1)
    static func font(_ size: CGFloat, bold: Bool = false) -> UIFont {
        UIFont(name: bold ? "AvenirNext-DemiBold" : "AvenirNext-Regular", size: size) ?? .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }
    static func heading(_ text: String, size: CGFloat = 34, outlined: Bool = false) -> UILabel {
        let label = UILabel(); label.numberOfLines = 0
        let font = outlined
            ? UIFont(name: "Georgia-BoldItalic", size: size) ?? UIFont(descriptor: UIFont.boldSystemFont(ofSize: size).fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) ?? UIFont.boldSystemFont(ofSize: size).fontDescriptor, size: size)
            : UIFont(name: "Georgia-Bold", size: size) ?? .boldSystemFont(ofSize: size)
        label.font = font; label.textColor = .black
        if outlined {
            label.attributedText = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(red: 1, green: 0.97, blue: 0.88, alpha: 1), .strokeColor: UIColor.black, .strokeWidth: -4])
        } else { label.text = text }
        label.accessibilityTraits = .header
        return label
    }
    static func gradientButton(_ title: String) -> PrototypeGradientButton { PrototypeGradientButton(title: title) }
    static func backButton(action: UIAction) -> UIButton {
        let button = UIButton(type: .system)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 28, height: 28))
        let icon = renderer.image { context in
            blue.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 28, height: 28))
            let image = UIImage(systemName: "arrowshape.turn.up.backward.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .bold))?.withTintColor(.white, renderingMode: .alwaysOriginal)
            image?.draw(in: CGRect(x: 5, y: 5, width: 18, height: 18))
        }
        button.setImage(icon.withRenderingMode(.alwaysOriginal), for: .normal)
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
        gradient.colors = [UIColor(red: 0.48, green: 0.86, blue: 1, alpha: 1).cgColor, UIColor(red: 0.99, green: 0.96, blue: 0.88, alpha: 1).cgColor, UIColor(red: 1, green: 0.75, blue: 0.19, alpha: 1).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0.5); gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradient, at: 0)
        setTitle(title, for: .normal); setTitleColor(PrototypeUI.text, for: .normal)
        titleLabel?.font = PrototypeUI.font(18, bold: true)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        contentEdgeInsets = UIEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() { super.layoutSubviews(); gradient.frame = bounds; gradient.cornerRadius = bounds.height / 2; layer.cornerRadius = bounds.height / 2 }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.65 : isEnabled ? 1 : 0.45 } }
    override var isEnabled: Bool { didSet { alpha = isEnabled ? 1 : 0.45 } }
}
