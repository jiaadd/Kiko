import UIKit

final class PrototypeVideoScope: UIControl {
    private(set) var following = false
    private let selectedFill = CAGradientLayer()
    private let forYou = UIButton(type: .system)
    private let follows = UIButton(type: .system)
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.49, green: 0.66, blue: 0.70, alpha: 1)
        layer.cornerRadius = 17
        selectedFill.colors = [UIColor(red: 0.48, green: 0.97, blue: 0.98, alpha: 1).cgColor, UIColor(red: 1, green: 0.82, blue: 0.46, alpha: 1).cgColor]
        selectedFill.startPoint = CGPoint(x: 0, y: 0.5); selectedFill.endPoint = CGPoint(x: 1, y: 0.5); selectedFill.cornerRadius = 15
        layer.addSublayer(selectedFill)
        forYou.setTitle("For you", for: .normal); follows.setTitle("Following", for: .normal)
        [forYou, follows].forEach { $0.titleLabel?.font = PrototypeUI.font(13, bold: true); addSubview($0) }
        forYou.addAction(UIAction { [weak self] _ in self?.select(false) }, for: .touchUpInside)
        follows.addAction(UIAction { [weak self] _ in self?.select(true) }, for: .touchUpInside)
        updateColors()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        forYou.frame = CGRect(x: 0, y: 0, width: bounds.width / 2, height: bounds.height)
        follows.frame = CGRect(x: bounds.width / 2, y: 0, width: bounds.width / 2, height: bounds.height)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        selectedFill.frame = CGRect(x: following ? bounds.width / 2 : 2, y: 2, width: bounds.width / 2 - 2, height: bounds.height - 4)
        CATransaction.commit()
    }
    private func select(_ value: Bool) {
        guard following != value else { return }; following = value; updateColors(); setNeedsLayout(); sendActions(for: .valueChanged)
    }
    private func updateColors() {
        forYou.setTitleColor(following ? .white : PrototypeUI.text, for: .normal)
        follows.setTitleColor(following ? PrototypeUI.text : .white, for: .normal)
        forYou.accessibilityTraits = following ? .button : [.button, .selected]
        follows.accessibilityTraits = following ? [.button, .selected] : .button
    }
}
