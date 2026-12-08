import UIKit

final class VideoFeedViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchBarDelegate, CommunityScreenLifecycle {
    private let model: VideoFeedModel
    private let service: CommunityService
    private let collection: UICollectionView
    private let search = UISearchBar()
    private let destinationButton = KikoTheme.button("Anywhere", primary: false)
    private let clearFilter = UIButton(type: .system)
    private let more = KikoTheme.button("Load more", primary: false)
    private let refresh = UIRefreshControl()
    private let emptyHost = UIView()
    private let emptyText = KikoTheme.body("")
    private let emptyAction = KikoTheme.button("Try again")
    private let loadingPlaceholder = ContentLoadingView(style: .grid)
    private let profileAvatar = RemoteImageView()
    private let searchPanel = UIStackView()
    private var ended = false
    private var destination: TravelDestination?
    private var layoutWidth: CGFloat = 0
    var onPublish: (() -> Void)?
    var onOpenVideo: ((UUID) -> Void)?
    var onOpenProfile: (() -> Void)?

    init(service: CommunityService, source: VideoCollectionSource = .home) {
        self.service = service
        model = VideoFeedModel(service: service, source: source)
        collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = source != .home
        title = source == .home ? "Kiko" : source == .mine ? "My posts" : "Saved"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func loadView() { view = TravelBackgroundView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        let header = UIStackView(); header.axis = .vertical; header.spacing = 4
        let top = UIView(); top.heightAnchor.constraint(equalToConstant: 56).isActive = true; header.addArrangedSubview(top)
        if model.source == .home {
            let avatarButton = UIButton(type: .system); avatarButton.accessibilityLabel = "Your profile"
            avatarButton.addAction(UIAction { [weak self] _ in self?.onOpenProfile?() }, for: .touchUpInside)
            profileAvatar.contentMode = .scaleAspectFill; profileAvatar.clipsToBounds = true; profileAvatar.layer.cornerRadius = 22.5
            profileAvatar.layer.borderColor = UIColor.white.cgColor; profileAvatar.layer.borderWidth = 1
            profileAvatar.image = UIImage(systemName: "person.crop.circle.fill"); profileAvatar.tintColor = .white
            profileAvatar.translatesAutoresizingMaskIntoConstraints = false; avatarButton.addSubview(profileAvatar)
            let segments = PrototypeVideoScope()
            segments.addAction(UIAction { [weak self, weak segments] _ in
                guard let self else { return }; self.model.query.following = segments?.following == true; self.model.reload()
            }, for: .valueChanged)
            let openSearch = UIButton(type: .system)
            var searchConfiguration = UIButton.Configuration.plain()
            searchConfiguration.image = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 23, weight: .regular))
            searchConfiguration.baseForegroundColor = PrototypeUI.text; searchConfiguration.background.backgroundColor = .white.withAlphaComponent(0.5)
            searchConfiguration.background.cornerRadius = 22; openSearch.configuration = searchConfiguration; openSearch.accessibilityLabel = "Search places and videos"
            openSearch.addAction(UIAction { [weak self] _ in
                guard let self else { return }; self.searchPanel.isHidden.toggle()
                if !self.searchPanel.isHidden { self.search.becomeFirstResponder() } else { self.search.resignFirstResponder() }
            }, for: .touchUpInside)
            [avatarButton, segments, openSearch].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; top.addSubview($0) }
            NSLayoutConstraint.activate([
                avatarButton.leadingAnchor.constraint(equalTo: top.leadingAnchor), avatarButton.topAnchor.constraint(equalTo: top.topAnchor), avatarButton.widthAnchor.constraint(equalToConstant: 45), avatarButton.heightAnchor.constraint(equalToConstant: 45),
                profileAvatar.leadingAnchor.constraint(equalTo: avatarButton.leadingAnchor), profileAvatar.topAnchor.constraint(equalTo: avatarButton.topAnchor), profileAvatar.trailingAnchor.constraint(equalTo: avatarButton.trailingAnchor), profileAvatar.bottomAnchor.constraint(equalTo: avatarButton.bottomAnchor),
                segments.centerXAnchor.constraint(equalTo: top.centerXAnchor), segments.centerYAnchor.constraint(equalTo: avatarButton.centerYAnchor), segments.widthAnchor.constraint(equalToConstant: 140), segments.heightAnchor.constraint(equalToConstant: 34),
                openSearch.trailingAnchor.constraint(equalTo: top.trailingAnchor), openSearch.centerYAnchor.constraint(equalTo: avatarButton.centerYAnchor), openSearch.widthAnchor.constraint(equalToConstant: 40), openSearch.heightAnchor.constraint(equalToConstant: 40)
            ])
            search.placeholder = "Search places, people, moments"; search.delegate = self; search.searchBarStyle = .minimal
            search.autocapitalizationType = .none; search.returnKeyType = .search
            let filters = UIStackView(arrangedSubviews: [destinationButton, clearFilter]); filters.spacing = 8
            clearFilter.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal); clearFilter.accessibilityLabel = "Clear destination filter"; clearFilter.isHidden = true
            clearFilter.addAction(UIAction { [weak self] _ in self?.selectDestination(nil); self?.model.reload() }, for: .touchUpInside)
            destinationButton.addAction(UIAction { [weak self] _ in self?.pickDestination() }, for: .touchUpInside)
            searchPanel.axis = .vertical; searchPanel.spacing = 0; searchPanel.isHidden = true
            [search, filters].forEach { searchPanel.addArrangedSubview($0) }; header.addArrangedSubview(searchPanel)
        } else {
            let back = PrototypeUI.backButton(action: UIAction { [weak self] _ in self?.navigationController?.popViewController(animated: true) })
            let heading = PrototypeUI.heading(model.source == .mine ? "My posts" : "Saved", size: 24)
            [back, heading].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; top.addSubview($0) }
            NSLayoutConstraint.activate([back.leadingAnchor.constraint(equalTo: top.leadingAnchor), back.topAnchor.constraint(equalTo: top.topAnchor), heading.centerXAnchor.constraint(equalTo: top.centerXAnchor), heading.centerYAnchor.constraint(equalTo: back.centerYAnchor)])
        }
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)
        collection.backgroundColor = .clear; collection.alwaysBounceVertical = true
        collection.dataSource = self; collection.delegate = self
        collection.register(VideoGridCell.self, forCellWithReuseIdentifier: VideoGridCell.identifier)
        collection.refreshControl = refresh
        refresh.addAction(UIAction { [weak self] _ in self?.model.reload() }, for: .valueChanged)
        more.addAction(UIAction { [weak self] _ in
            guard let self else { return }; self.model.items.isEmpty ? self.model.reload() : self.model.loadMore()
        }, for: .touchUpInside)
        [collection, more].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8), header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 17),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -17),
            collection.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4), collection.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collection.trailingAnchor.constraint(equalTo: view.trailingAnchor), collection.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            more.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), more.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            more.heightAnchor.constraint(equalToConstant: 44), more.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
        configureEmptyState()
        model.onChange = { [weak self] in self?.render() }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            collection.collectionViewLayout.invalidateLayout()
        }
    }

    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); navigationController?.setNavigationBarHidden(true, animated: animated); if !ended { model.reload() } }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); navigationController?.setNavigationBarHidden(false, animated: animated) }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); model.cancel() }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if collection.bounds.width != layoutWidth { layoutWidth = collection.bounds.width; collection.collectionViewLayout.invalidateLayout() }
    }
    func refreshCommunityScreen() { if isViewLoaded, view.window != nil { model.reload() } }
    func updateIdentity(avatarURL: URL?) { profileAvatar.load(avatarURL); if avatarURL == nil { profileAvatar.image = UIImage(systemName: "person.crop.circle.fill") } }
    func endCommunitySession() { ended = true; model.clear(); profileAvatar.load(nil); onOpenProfile = nil; onOpenVideo = nil; onPublish = nil }

    private func configureEmptyState() {
        emptyText.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [emptyText, emptyAction]); stack.axis = .vertical; stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        emptyHost.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerYAnchor.constraint(equalTo: emptyHost.centerYAnchor), stack.leadingAnchor.constraint(equalTo: emptyHost.leadingAnchor, constant: 30), stack.trailingAnchor.constraint(equalTo: emptyHost.trailingAnchor, constant: -30)])
        emptyAction.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if self.model.error != nil { self.model.reload() }
            else { self.onPublish?() }
        }, for: .touchUpInside)
    }
    private func render() {
        if !model.loading { refresh.endRefreshing() }
        // Pagination starts without recycling every visible image/cell.
        if !model.loading || model.items.isEmpty { collection.reloadData() }
        collection.backgroundView = model.items.isEmpty ? (model.loading ? loadingPlaceholder : emptyHost) : nil
        emptyText.isHidden = model.loading
        emptyAction.isHidden = model.loading || (model.error == nil && model.source != .home)
        if model.error != nil {
            emptyText.text = "We couldn't load these posts. Check your connection and try again."
            emptyAction.configuration?.title = "Try again"
        } else {
            emptyText.text = model.source == .mine ? "Your videos will appear here after you start sharing." : model.source == .saved ? "Save travel moments you want to return to." : model.query.following ? "Follow travelers to see their latest moments here." : "No moments found. Try another search or share your first adventure."
            emptyAction.configuration?.title = "Share a moment"
        }
        more.isHidden = model.items.isEmpty || (!model.loading && model.error == nil)
        more.isEnabled = !model.loading
        more.configuration?.showsActivityIndicator = model.loading && !model.items.isEmpty
        more.configuration?.title = model.loading ? "Loading more…" : model.error == nil ? "Load more" : "Try loading more"
    }
    private func pickDestination() {
        let picker = DestinationPickerViewController(service: service)
        picker.onSelect = { [weak self] value in self?.selectDestination(value) }
        navigationController?.pushViewController(picker, animated: true)
    }
    private func selectDestination(_ value: TravelDestination?) {
        destination = value
        model.query.countryCode = value?.countryCode
        model.query.destinationID = value?.cityName == nil ? nil : value?.id
        destinationButton.configuration?.title = value?.label ?? "Anywhere"
        clearFilter.isHidden = value == nil
    }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder(); model.query.text = String((searchBar.text ?? "").prefix(100)); model.reload() }
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { if searchText.isEmpty, !model.query.text.isEmpty { model.query.text = ""; model.reload() } }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { model.items.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: VideoGridCell.identifier, for: indexPath) as! VideoGridCell
        let video = model.items[indexPath.item]; cell.configure(video, showsReport: model.source == .home)
        cell.onReport = { [weak self] in
            guard let self else { return }
            self.present(UINavigationController(rootViewController: VideoReportViewController(videoID: video.id, service: self.service)), animated: true)
        }
        cell.onRemove = { [weak self] in
            guard let self else { return }
            Task { do { _ = try await self.service.set("save", id: video.id, value: false); self.model.reload() } catch { self.communityError(error) } }
        }
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let video = model.items[indexPath.item]
        guard video.available else { return }
        if let onOpenVideo { onOpenVideo(video.id) }
        else { navigationController?.pushViewController(VideoDetailViewController(id: video.id, service: service), animated: true) }
    }
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        model.refreshExpiredMedia()
        if indexPath.item >= model.items.count - 4 { model.loadMore() }
    }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let columns: CGFloat = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 1 : 2
        let width = floor((collectionView.bounds.width - 34 - (columns - 1) * 16) / columns)
        let cellWidth = max(100, width)
        let captionFont = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
        return CGSize(width: cellWidth, height: VideoGridCell.height(for: cellWidth, captionFont: captionFont))
    }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets { UIEdgeInsets(top: 0, left: 17, bottom: 18, right: 17) }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat { 16 }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat { 16 }
}
