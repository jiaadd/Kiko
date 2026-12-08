import UIKit

final class TripPlannerViewController: TripScreen {
    var onMyTrips: (() -> Void)?
    var onOpenTrip: ((UUID) -> Void)?
    var onNeedsDiamonds: (() -> Void)?
    private let state: TripPlannerState
    private let city = TripUI.field("Destination city")
    private let budget = TripUI.field("Budget per person (USD)", number: true)
    private let days = UIStepper()
    private let dayLabel = AIChatUI.label()
    private let style = UISegmentedControl(items: ["Relaxed", "Culture", "Food", "Adventure"])
    private let preferences = TripUI.textView("Travel preferences (optional, up to 500 characters)")
    private let balance = AIChatUI.label(style: .footnote)
    private let status = AIChatUI.label(style: .callout)
    private var generate: UIButton!
    private var sharing: UIButton!
    private var check: UIButton!
    private var retry: UIButton!
    private var open: UIButton!
    private var recharge: UIButton!
    init(state: TripPlannerState) { self.state = state; super.init(nibName: nil, bundle: nil); title = "Trip Planner" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        let heading = PrototypeUI.heading("Your next adventure", size: 28)
        let subtitle = AIChatUI.label("A day-by-day plan, made for you.", style: .callout)
        let trips = TripUI.button("My Trips") { [weak self] in self?.onMyTrips?() }
        body.addArrangedSubview(heading); body.addArrangedSubview(subtitle); body.addArrangedSubview(trips)
        days.minimumValue = 1; days.maximumValue = 7; days.value = 3; days.accessibilityLabel = "Trip duration, 1 to 7 days"
        days.addAction(UIAction { [weak self] _ in self?.renderDays() }, for: .valueChanged); renderDays()
        let duration = UIStackView(arrangedSubviews: [dayLabel, UIView(), days]); duration.alignment = .center
        style.selectedSegmentIndex = 0; style.accessibilityLabel = "Travel style"
        style.apportionsSegmentWidthsByContent = true
        let styleScroll = UIScrollView(); styleScroll.showsHorizontalScrollIndicator = false; styleScroll.addSubview(style); style.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([style.topAnchor.constraint(equalTo: styleScroll.contentLayoutGuide.topAnchor), style.bottomAnchor.constraint(equalTo: styleScroll.contentLayoutGuide.bottomAnchor), style.leadingAnchor.constraint(equalTo: styleScroll.contentLayoutGuide.leadingAnchor), style.trailingAnchor.constraint(equalTo: styleScroll.contentLayoutGuide.trailingAnchor), style.heightAnchor.constraint(greaterThanOrEqualToConstant: 44), styleScroll.heightAnchor.constraint(equalTo: style.heightAnchor), style.widthAnchor.constraint(greaterThanOrEqualTo: styleScroll.frameLayoutGuide.widthAnchor)])
        let fields = TripUI.card([AIChatUI.label("Where are you going?", style: .headline), city, duration, budget, AIChatUI.label("Travel style", style: .headline), styleScroll, AIChatUI.label("Preferences · optional", style: .headline), preferences, AIChatUI.label("City: 2–80 characters · 1–7 days · USD 1–100,000 per person for the trip, excluding travel to the city · Preferences: up to 500 characters", style: .footnote)])
        body.addArrangedSubview(fields)
        generate = TripUI.button("Generate trip · 20 Diamonds", primary: true) { [weak self] in self?.confirmGenerate() }
        sharing = TripUI.button("AI data sharing") { [weak self] in self?.showSharing() }
        check = TripUI.button("Check status · free") { [weak self] in guard let self else { return }; self.operate { await self.state.checkStatus() } }
        retry = TripUI.button("Retry original request") { [weak self] in guard let self else { return }; self.operate { await self.state.retryOriginal() } }
        open = TripUI.button("Open saved trip") { [weak self] in guard let self, let id = self.state.lastRequest?.tripID else { return }; self.onOpenTrip?(id) }
        recharge = TripUI.button("Recharge") { [weak self] in self?.onNeedsDiamonds?() }
        let refresh = TripUI.button("Refresh · free") { [weak self] in self?.refreshCommunityScreen() }
        body.addArrangedSubview(TripUI.card([balance, AIChatUI.label("20 Diamonds per saved plan. Failed generation releases the reservation; refund debt is repaid first. Viewing, editing and checklists are free. AI estimates can be inaccurate. Verify opening hours, transport and prices before booking.", style: .footnote), sharing, generate, status, check, retry, open, recharge, refresh]))
        state.onChange = { [weak self] in self?.render() }; render()
    }
    private func renderDays() { dayLabel.text = "\(Int(days.value)) \(days.value == 1 ? "day" : "days")" }
    private func render() {
        guard isViewLoaded else { return }
        if let wallet = state.snapshot?.wallet { balance.text = "\(wallet.available) Diamonds available · \(wallet.reserved) reserved" }
        else { balance.text = state.busy ? "Loading your wallet…" : "Refresh to load your wallet and AI sharing preference." }
        status.text = state.busy ? "Working… Your request can be recovered if the connection is interrupted." : state.message ?? (state.snapshot?.providerReady == false ? "Generation is temporarily unavailable. Your saved trips remain readable." : nil)
        generate.isEnabled = state.canGenerate
        sharing.isEnabled = !state.busy && state.snapshot != nil
        sharing.configuration?.title = state.snapshot?.consentAccepted == true ? "AI data sharing · allowed" : "Allow AI data sharing"
        check.isHidden = state.unresolved.isEmpty; check.isEnabled = !state.busy
        retry.isHidden = !state.canRetryOriginal
        open.isHidden = state.lastRequest?.status != .completed || state.lastRequest?.tripID == nil || state.lastRequest?.deleted == true
        recharge.isHidden = !state.needsDiamonds && (state.snapshot?.wallet.available ?? 20) >= 20
        [city, budget, preferences, days, style].forEach { $0.isUserInteractionEnabled = !state.busy && state.unresolved.isEmpty }
    }
    private func confirmGenerate() {
        view.endEditing(true)
        let draft = TripDraft(destination: city.text ?? "", days: Int(days.value), budgetUSD: Int(budget.text ?? "") ?? 0, style: TripDraft.Style.allCases[max(0, style.selectedSegmentIndex)], preferences: preferences.text ?? "").normalized
        guard draft.isValid else { communityNotice("Check your trip", TripServiceError(code: "invalid_request").localizedDescription ?? "Check the fields."); return }
        guard state.canGenerate else { return }
        let alert = UIAlertController(title: "Create your trip?", message: "\(draft.days) \(draft.days == 1 ? "day" : "days") in \(draft.destination)\nBudget: US$\(draft.budgetUSD) per person\n\nYour city, duration, budget, travel style and preferences will be sent to SiliconFlow for processing in China. A valid saved plan costs 20 Diamonds. Viewing and editing are free.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); alert.addAction(UIAlertAction(title: "Generate · 20 Diamonds", style: .default) { [weak self] _ in guard let self else { return }; self.operate { await self.state.generate(draft) } }); present(alert, animated: true)
    }
    private func showSharing() {
        guard let boot = state.snapshot, !state.busy else { return }
        guard boot.supportsSharingConsent else { communityNotice("AI sharing unavailable", TripServiceError(code: "provider_changed").localizedDescription ?? "Refresh Kiko."); return }
        let message = "You must be 18 or older. Trip Planner sends your city, number of days, USD budget, travel style and optional preferences through Kiko's server to SiliconFlow for processing in China. Kiko does not add your profile, email, social data, media or device location. Details you type are included. Don't enter sensitive information.\n\nThis permission also covers AI chat questions and up to six recent completed question/reply pairs. Saved plans cost 20 Diamonds; saved chat replies cost 5. Viewing and manual editing are free. AI can be inaccurate.\n\nYou can stop future sharing here or in the AI chat. Saved trips and chats stay readable; already shared information cannot be recalled."
        let alert = UIAlertController(title: boot.consentAccepted ? "AI data sharing" : "Share with SiliconFlow?", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: boot.consentAccepted ? "Stop future sharing" : "I'm 18+ and agree", style: boot.consentAccepted ? .destructive : .default) { [weak self] _ in guard let self else { return }; self.operate { await self.state.setConsent(!boot.consentAccepted) } })
        present(alert, animated: true)
    }
    override func refreshCommunityScreen() { state.onChange = { [weak self] in self?.render() }; operate { [weak self] in await self?.state.refresh() } }
    override func pauseContent() { state.pause(); city.text = nil; budget.text = nil; preferences.text = nil }
    override func endCommunitySession() { state.end(); city.text = nil; budget.text = nil; preferences.text = nil; super.endCommunitySession() }
}

final class MyTripsViewController: TripScreen {
    var onCreate: (() -> Void)?
    var onOpen: ((UUID) -> Void)?
    private let service: TripServing
    private var pages = AIPagination<TripSummary>()
    private var generation = 0
    init(service: TripServing) { self.service = service; super.init(nibName: nil, bundle: nil); title = "My Trips" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func render(_ message: String? = nil, loading: Bool = false) {
        clearBody(); body.addArrangedSubview(PrototypeUI.heading("My Trips", size: 30))
        body.addArrangedSubview(AIChatUI.label("Saved on your account. Viewing, editing and packing checklists are free.", style: .callout))
        body.addArrangedSubview(TripUI.button("Plan a trip · 20 Diamonds", primary: true) { [weak self] in self?.onCreate?() })
        if let message { body.addArrangedSubview(AIChatUI.label(message)) }
        if !loading && pages.items.isEmpty && message == nil { body.addArrangedSubview(TripUI.card([AIChatUI.label("Your next adventure starts here", style: .headline), AIChatUI.label("Create a plan to see your days and packing list in one place.")])) }
        for item in pages.items {
            let button = TripUI.button("\(item.title)\n\(item.destination) · \(item.dayCount) \(item.dayCount == 1 ? "day" : "days")") { [weak self] in self?.onOpen?(item.id) }
            button.contentHorizontalAlignment = .leading; body.addArrangedSubview(TripUI.card([button]))
        }
        if loading { body.addArrangedSubview(AIChatUI.label("Loading trips…")) }
        if let cursor = pages.nextCursor { body.addArrangedSubview(TripUI.button("Load more") { [weak self] in self?.load(cursor: cursor) }) }
        let refresh = TripUI.button("Refresh") { [weak self] in self?.refreshCommunityScreen() }; refresh.isEnabled = !loading; body.addArrangedSubview(refresh)
    }
    private func load(cursor: AICursor?) {
        guard !ended, !operationInProgress else { return }; generation += 1; let epoch = generation; render(loading: true)
        operate { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.service.trips(cursor: cursor)
                guard !self.ended, self.generation == epoch, !Task.isCancelled else { return }
                self.pages.merge(page); self.render(self.pages.cycleDetected ? "Refresh to reload your trips." : nil)
            } catch {
                guard !self.ended, self.generation == epoch, !Task.isCancelled else { return }
                self.render(TripServiceError(code: TripServiceError.code(error)).localizedDescription)
            }
        }
    }
    override func refreshCommunityScreen() { guard !operationInProgress else { return }; pages.reset(); load(cursor: nil) }
    override func pauseContent() { generation += 1; pages.reset(); clearBody() }
}
