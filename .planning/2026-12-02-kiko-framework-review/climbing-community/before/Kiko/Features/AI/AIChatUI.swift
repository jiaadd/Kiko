import UIKit

/// Native controls and text only; the original artwork is confined to its robot crop.
enum AIChatUI {
    static func label(_ text: String = "", style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel(); label.text = text; label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: style); label.adjustsFontForContentSizeCategory = true
        label.textColor = .black; return label
    }
    static func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        var config = UIButton.Configuration.plain(); config.title = title
        config.baseForegroundColor = .black
        config.contentInsets = .init(top: 10, leading: 8, bottom: 10, trailing: 8)
        button.configuration = config
        button.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        button.titleLabel?.adjustsFontForContentSizeCategory = true; button.titleLabel?.numberOfLines = 0
        let minimumHeight = button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        minimumHeight.priority = .defaultHigh; minimumHeight.isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside); return button
    }
    static func bubble(_ text: String, user: Bool) -> UIView {
        let container = UIView(), card = UIView()
        card.backgroundColor = user ? .black : UIColor(white: 0.89, alpha: 1); card.layer.cornerRadius = 16
        let label = self.label(text); label.textColor = user ? .white : .black
        label.accessibilityLabel = (user ? "You: " : "Kiko assistant: ") + text
        card.addSubview(label); container.addSubview(card)
        card.translatesAutoresizingMaskIntoConstraints = false; label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: container.topAnchor), card.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            card.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: user ? 28 : 0),
            card.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: user ? 0 : -28),
            label.topAnchor.constraint(equalTo: card.topAnchor, constant: 14), label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16), label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16)
        ]); return container
    }
}

/// Content events only: balance/busy updates cannot move a reader to the bottom.
struct AIChatScrollSnapshot {
    struct Turn {
        let id: UUID
        let status: AIRequest.Status
    }
    enum Action: Equatable { case preserve, revealLatest, offerLatest }
    let conversationID: UUID?
    let turns: [Turn]
    let pending: Set<UUID>
    let recovery: String?

    func shouldShowLatest(awayFromLatest: Bool, hasNewContent: Bool) -> Bool {
        // Bootstrap/error footnotes alone are not a reply. Keep empty chats compact.
        (!turns.isEmpty || !pending.isEmpty) && (awayFromLatest || hasNewContent)
    }

    func action(after previous: Self?, atLatest: Bool) -> Action {
        guard let previous else { return conversationID == nil && pending.isEmpty ? .preserve : .revealLatest }
        if conversationID != previous.conversationID { return .revealLatest }
        if !pending.subtracting(previous.pending).isEmpty { return .revealLatest }
        // Older pages only prepend; a changed/new last turn or a terminal transition is new content.
        let lastChanged = turns.last?.id != previous.turns.last?.id && !turns.isEmpty
        let statusChanged = turns.contains { turn in
            previous.turns.contains { $0.id == turn.id && $0.status != turn.status }
        }
        let newRecovery = recovery != nil && recovery != previous.recovery
        guard lastChanged || statusChanged || newRecovery else { return .preserve }
        return atLatest ? .revealLatest : .offerLatest
    }
}
