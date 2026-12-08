import UIKit

final class TripDetailViewController: TripScreen {
    private let state: TripDetailState
    init(service: TripServing, tripID: UUID) { state = TripDetailState(service: service, tripID: tripID); super.init(nibName: nil, bundle: nil); title = "Your Trip" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); state.onChange = { [weak self] in self?.render() }; render() }
    private func render() {
        guard isViewLoaded, !ended else { return }; clearBody()
        if state.deleted { returnToPreviousScreen(); return }
        if let trip = state.trip {
            body.addArrangedSubview(PrototypeUI.heading(trip.document.title, size: 28))
            body.addArrangedSubview(AIChatUI.label("\(trip.destination) · \(trip.dayCount) \(trip.dayCount == 1 ? "day" : "days")", style: .headline))
            body.addArrangedSubview(TripUI.card([AIChatUI.label("Budget", style: .headline), AIChatUI.label(trip.document.budgetSummary)]))
            body.addArrangedSubview(AIChatUI.label("AI travel ideas may be inaccurate. Check current hours, routes, entry rules and prices before booking.", style: .footnote))
            let edit = TripUI.button("Edit trip · free", primary: true) { [weak self] in self?.showEditor(trip) }
            edit.isEnabled = !state.busy && state.pendingEdit == nil && !state.deletionPending; body.addArrangedSubview(edit)
            for day in trip.document.days {
                body.addArrangedSubview(TripUI.card([AIChatUI.label("Day \(day.day)", style: .title2), AIChatUI.label("Morning", style: .headline), AIChatUI.label(day.morning), AIChatUI.label("Afternoon", style: .headline), AIChatUI.label(day.afternoon), AIChatUI.label("Evening", style: .headline), AIChatUI.label(day.evening), AIChatUI.label("Getting around", style: .headline), AIChatUI.label(day.transport)]))
            }
            var checklist: [UIView] = [AIChatUI.label("Packing checklist", style: .title2), AIChatUI.label("Tap an item to save your progress. Free.", style: .footnote)]
            for (index, item) in trip.document.packing.enumerated() {
                let button = TripUI.button(item.text) { [weak self] in
                    guard let self, let latest = self.state.trip, index < latest.document.packing.count else { return }
                    var changed = latest.document; changed.packing[index].packed.toggle()
                    self.operate { await self.state.save(changed) }
                }
                button.configuration?.image = UIImage(systemName: item.packed ? "checkmark.circle.fill" : "circle")
                button.configuration?.imagePadding = 10; button.contentHorizontalAlignment = .leading
                button.accessibilityValue = item.packed ? "Packed" : "Not packed"
                button.isEnabled = !state.busy && state.pendingEdit == nil && !state.deletionPending; checklist.append(button)
            }
            body.addArrangedSubview(TripUI.card(checklist))
        }
        if state.busy { body.addArrangedSubview(AIChatUI.label("Loading or saving your trip…")) }
        if let message = state.message { body.addArrangedSubview(AIChatUI.label(message)) }
        if state.pendingEdit != nil {
            let retry = TripUI.button("Retry the original save · free") { [weak self] in guard let self else { return }; self.operate { await self.state.retrySave() } }
            retry.isEnabled = !state.busy; body.addArrangedSubview(retry)
        }
        let refresh = TripUI.button(state.deletionPending ? "Confirm deletion · free" : "Reload latest trip · free") { [weak self] in self?.refreshCommunityScreen() }
        refresh.isEnabled = !state.busy; body.addArrangedSubview(refresh)
        let delete = TripUI.button("Delete trip") { [weak self] in self?.confirmDelete() }
        delete.tintColor = .systemRed; delete.isEnabled = !state.busy; body.addArrangedSubview(delete)
    }
    private func showEditor(_ trip: TripValue) {
        guard !state.busy, state.pendingEdit == nil, !state.deletionPending else { return }
        navigationController?.pushViewController(TripEditViewController(service: state.service, trip: trip), animated: true)
    }
    private func confirmDelete() {
        guard !state.busy else { return }
        let alert = UIAlertController(title: "Delete this trip?", message: "This removes the saved plan and checklist from your account. This can't be undone. Diamonds spent on its generation are not refunded.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in guard let self else { return }; self.operate { await self.state.delete() } }); present(alert, animated: true)
    }
    override func refreshCommunityScreen() { operate { [weak self] in await self?.state.load() } }
    override func pauseContent() { state.pause(); clearBody() }
    override func endCommunitySession() { state.end(); super.endCommunitySession() }
}

final class TripEditViewController: TripScreen {
    private let state: TripDetailState
    private let titleField = TripUI.field("Trip title")
    private let budget = TripUI.textView("Budget summary")
    private var dayFields: [(Int, [UITextView])] = []
    private var packingFields: [(String, UITextField, Bool)] = []
    private let status = AIChatUI.label(style: .callout)
    private var saveButton: UIButton!
    private var retryButton: UIButton!
    private var refreshButton: UIButton!
    private var renderedRevision: Int?
    init(service: TripServing, trip: TripValue) {
        state = TripDetailState(service: service, tripID: trip.id, initial: trip)
        super.init(nibName: nil, bundle: nil); title = "Edit Trip"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() { super.viewDidLoad(); state.onChange = { [weak self] in self?.render() }; render() }
    private func render() {
        guard isViewLoaded, !ended else { return }
        if state.lastSavedOperationID != nil { returnToPreviousScreen(); return }
        if renderedRevision != state.trip?.revision || saveButton == nil {
            clearBody(); dayFields = []; packingFields = []; renderedRevision = state.trip?.revision
            body.addArrangedSubview(AIChatUI.label("Edit your saved plan. No Diamonds are charged.", style: .headline))
            if let trip = state.trip {
                titleField.text = trip.document.title; budget.text = trip.document.budgetSummary
                body.addArrangedSubview(TripUI.card([AIChatUI.label("Title · up to 100 characters", style: .headline), titleField, AIChatUI.label("Budget summary · up to 1,000 characters", style: .headline), budget]))
                for day in trip.document.days {
                    let texts = [day.morning, day.afternoon, day.evening, day.transport]
                    let names = ["Morning", "Afternoon", "Evening", "Getting around"]
                    var fields: [UITextView] = []; var views: [UIView] = [AIChatUI.label("Day \(day.day)", style: .title2), AIChatUI.label("Each field: 3–600 characters", style: .footnote)]
                    for (name, value) in zip(names, texts) { let text = TripUI.textView("Day \(day.day) \(name)", value: value); fields.append(text); views.append(AIChatUI.label(name, style: .headline)); views.append(text) }
                    dayFields.append((day.day, fields)); body.addArrangedSubview(TripUI.card(views))
                }
                var packing: [UIView] = [AIChatUI.label("Packing list", style: .title2), AIChatUI.label("Each item: 1–160 characters. Packed status is kept.", style: .footnote)]
                for item in trip.document.packing {
                    let field = TripUI.field("Packing item"); field.text = item.text; packingFields.append((item.id, field, item.packed)); packing.append(field)
                }
                body.addArrangedSubview(TripUI.card(packing))
            }
            saveButton = TripUI.button("Save changes · free", primary: true) { [weak self] in self?.save() }
            retryButton = TripUI.button("Retry the original save · free") { [weak self] in guard let self else { return }; self.operate { await self.state.retrySave() } }
            refreshButton = TripUI.button("Reload latest · discard unsaved changes") { [weak self] in self?.reload() }
            body.addArrangedSubview(TripUI.card([status, saveButton, retryButton, refreshButton]))
        }
        status.text = state.busy ? "Saving or loading…" : state.message
        saveButton.isEnabled = !state.busy && state.trip != nil && state.pendingEdit == nil
        retryButton.isHidden = state.pendingEdit == nil; retryButton.isEnabled = !state.busy; refreshButton.isEnabled = !state.busy
        [titleField, budget].forEach { $0.isUserInteractionEnabled = !state.busy && state.pendingEdit == nil }
        dayFields.flatMap { $0.1 }.forEach { $0.isEditable = !state.busy && state.pendingEdit == nil }
        packingFields.forEach { $0.1.isEnabled = !state.busy && state.pendingEdit == nil }
    }
    private func save() {
        view.endEditing(true)
        let document = TripDocument(title: titleField.text ?? "", budgetSummary: budget.text ?? "", days: dayFields.map { number, fields in .init(day: number, morning: fields[0].text, afternoon: fields[1].text, evening: fields[2].text, transport: fields[3].text) }, packing: packingFields.map { .init(id: $0.0, text: $0.1.text ?? "", packed: $0.2) })
        operate { [weak self] in await self?.state.save(document) }
    }
    private func reload() { renderedRevision = nil; operate { [weak self] in await self?.state.load() } }
    override func refreshCommunityScreen() {
        if state.trip == nil { operate { [weak self] in await self?.state.load() } } else { render() }
    }
    override func pauseContent() { state.pause(); renderedRevision = nil; dayFields = []; packingFields = []; titleField.text = nil; budget.text = nil; clearBody() }
    override func endCommunitySession() { state.end(); super.endCommunitySession() }
}
