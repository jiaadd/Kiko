import UIKit

final class HelpSupportViewController: SupportScreen {
    private var configuration: SupportConfiguration?
    override func viewDidLoad() { super.viewDidLoad(); title = "Help & Support" }
    override func clearSupport() { configuration = nil; super.clearSupport() }
    override func refreshCommunityScreen() {
        request({ try await self.service.bootstrap() }) { [weak self] value in
            guard let self, value.valid else { return }; self.configuration = value
            self.row("Contact Support") { [weak self] in self?.contact() }
            self.row("My Reports") { [weak self] in guard let self else { return }; self.navigationController?.pushViewController(MyReportsViewController(service: self.service), animated: true) }
            if let text = value.supportURL, let url = SupportConfiguration.website(text) { self.row("Support website") { [weak self] in guard self?.configuration != nil else { return }; UIApplication.shared.open(url) } }
            self.content.addArrangedSubview(KikoTheme.title("Frequently asked questions"))
            for faq in value.faqs { self.row(faq.title) { [weak self] in self?.showMessage(title: faq.title, message: faq.body) } }
        }
    }
    private func contact() {
        guard !ended, let value = configuration, let url = SupportConfiguration.mailURL(value.supportEmail) else { return }
        let epoch = generation
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            Task { @MainActor in
                guard let self, !self.ended, epoch == self.generation, self.configuration != nil, !opened else { return }
                let alert = UIAlertController(title: "Contact Support", message: value.supportEmail, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Copy address", style: .default) { [weak self] _ in guard let self, !self.ended, epoch == self.generation else { return }; UIPasteboard.general.string = value.supportEmail })
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); self.present(alert, animated: true)
            }
        }
    }
}
