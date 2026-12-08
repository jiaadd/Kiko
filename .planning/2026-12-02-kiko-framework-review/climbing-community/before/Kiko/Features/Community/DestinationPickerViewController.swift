import UIKit

final class DestinationPickerViewController: UITableViewController, UISearchBarDelegate {
    private let service: CommunityService
    private var destinations: [TravelDestination] = []
    private var visible: [TravelDestination] = []
    private let search = UISearchBar()
    private var operation: Task<Void, Never>?
    var onSelect: ((TravelDestination?) -> Void)?
    init(service: CommunityService) { self.service = service; super.init(style: .plain); hidesBottomBarWhenPushed = true; title = "Destination" }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundView = TravelBackgroundView(); tableView.backgroundColor = .clear
        tableView.separatorColor = UIColor.black.withAlphaComponent(0.1); tableView.rowHeight = 60
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) }))
        search.searchBarStyle = .minimal; search.tintColor = .black
        search.searchTextField.font = PrototypeUI.font(16); search.searchTextField.backgroundColor = .white
        search.placeholder = "Country or city"; search.delegate = self; search.sizeToFit(); tableView.tableHeaderView = search
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "destination")
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(loadDestinations))
        loadDestinations()
    }
    @objc private func loadDestinations() {
        operation?.cancel()
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let values = try await self.service.destinations()
                guard !Task.isCancelled else { return }
                self.destinations = values; self.filter(self.search.text ?? "")
            } catch { self.communityError(error) }
        }
    }
    private func filter(_ text: String) { visible = destinations.filter { text.isEmpty || $0.label.localizedCaseInsensitiveContains(text) }; tableView.reloadData() }
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { filter(searchText) }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 1 : visible.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? nil : visible.isEmpty ? "No destinations found" : "Countries & cities" }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "destination", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = indexPath.section == 0 ? "No destination" : visible[indexPath.row].label
        content.textProperties.font = PrototypeUI.font(16); content.textProperties.color = PrototypeUI.text
        cell.backgroundColor = .clear; cell.tintColor = .black
        content.image = UIImage(systemName: indexPath.section == 0 ? "globe" : visible[indexPath.row].cityName == nil ? "flag" : "mappin.and.ellipse")
        cell.contentConfiguration = content
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        onSelect?(indexPath.section == 0 ? nil : visible[indexPath.row])
        navigationController?.popViewController(animated: true)
    }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); if isMovingFromParent { operation?.cancel() } }
}
