import UIKit

final class SettingsViewController: ClimbScreen {
    var onSupport: (() -> Void)?
    var onBlacklist: (() -> Void)?
    var onLogout: (() -> Void)?
    var onDeleteAccount: (() -> Void)?
    var onPrivacy: (() -> Void)?
    var onTerms: (() -> Void)?
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Setting"; scroll.refreshControl = nil
        let actions: [(String, () -> Void)] = [
            ("Blacklist", { [weak self] in self?.onBlacklist?() }),
            ("Privacy agreement", { [weak self] in self?.onPrivacy?() }),
            ("User agreement", { [weak self] in self?.onTerms?() }),
            ("Contact Us", { [weak self] in self?.onSupport?() }),
            ("Community Guidelines", { [weak self] in let screen = ClimbGuidelinesViewController(); screen.hidesBottomBarWhenPushed = true; self?.navigationController?.pushViewController(screen, animated: true) }),
            ("Log out", { [weak self] in self?.onLogout?() }),
            ("Deletion of account", { [weak self] in self?.onDeleteAccount?() })
        ]
        for (title, action) in actions {
            let button = UIButton(type: .system); button.setTitle(title, for: .normal); button.setTitleColor(.white, for: .normal); button.contentHorizontalAlignment = .left; button.titleLabel?.font = ClimbUI.font(16); button.backgroundColor = ClimbUI.card; button.layer.cornerRadius = 14; button.contentEdgeInsets = .init(top: 18, left: 20, bottom: 18, right: 44); button.heightAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true
            let arrow = UIImageView(image: UIImage(systemName: "chevron.right")); arrow.tintColor = ClimbUI.secondary; arrow.translatesAutoresizingMaskIntoConstraints = false; button.addSubview(arrow); NSLayoutConstraint.activate([arrow.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -18), arrow.centerYAnchor.constraint(equalTo: button.centerYAnchor)])
            button.addAction(UIAction { _ in action() }, for: .touchUpInside); content.addArrangedSubview(button)
        }
    }
}

final class ClimbGuidelinesViewController: ClimbScreen {
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Community Guidelines"; scroll.refreshControl = nil
        for (title, body) in [
            ("Climb together", "Be kind, welcome beginners and respect different abilities. Harassment, threats, hate and discrimination are not allowed."),
            ("Share what is yours", "Post photos and videos you own or have permission to share. Respect people's privacy and obtain permission before posting identifiable people."),
            ("Keep the community safe", "Do not post sexual content, exploitation, graphic violence, scams, spam or instructions that encourage dangerous behavior. Never encourage a beginner to climb without appropriate instruction or protection."),
            ("Learn responsibly", "Guides provide general learning material. Learn practical climbing and safety skills from a qualified instructor and follow your climbing venue's rules."),
            ("Report and block", "Use the options on posts, comments, member profiles and messages to report inappropriate content. Block members from their profile or a post. Manage them in Setting > Blacklist."),
            ("Review and support", "New posts and comments are checked before public display. Reports can lead to content removal or account restrictions. Contact yhxy@kiko.com or open Contact Us > My reports for help and report updates.")
        ] { content.addArrangedSubview(ClimbUI.label(title, 20, heavy: true)); content.addArrangedSubview(ClimbUI.label(body, 16, color: ClimbUI.secondary)) }
    }
}
