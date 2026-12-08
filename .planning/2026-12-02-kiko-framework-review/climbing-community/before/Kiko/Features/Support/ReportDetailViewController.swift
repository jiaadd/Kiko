import UIKit

final class ReportDetailViewController: SupportScreen {
    private let reportID: UUID
    private let source: SupportSource
    init(service: any SupportServing, id: UUID, source: SupportSource) { reportID = id; self.source = source; super.init(service: service) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); title = "Report details" }
    override func refreshCommunityScreen() {
        request({ try await self.service.report(id: self.reportID, source: self.source) }) { [weak self] value in
            guard let self else { return }
            for text in ["\(value.targetType.capitalized) report", "Status: \(value.status.capitalized)", "Reason: \(value.reason.capitalized)", "Submitted: \(value.createdAt)", value.details.map { "Your details: \($0)" }, value.reviewedAt.map { "Reviewed: \($0)" }, value.outcome.map { "Outcome: \($0.replacingOccurrences(of: "_", with: " "))" }].compactMap({ $0 }) { self.content.addArrangedSubview(KikoTheme.body(text)) }
            self.row("Reload report") { [weak self] in self?.refreshCommunityScreen() }
        }
    }
}
