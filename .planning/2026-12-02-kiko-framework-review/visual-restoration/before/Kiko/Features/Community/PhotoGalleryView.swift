import UIKit

/// In-memory images only. Signed URLs are renewed by the owning screen's server refresh.
final class PhotoGalleryView: UIView, UIScrollViewDelegate {
    private let scroll = UIScrollView()
    private let pages = UIStackView()
    private let indicator = UIPageControl()
    private var represented: [URL?] = []
    private(set) var currentPage = 0
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        scroll.isPagingEnabled = true; scroll.showsHorizontalScrollIndicator = false; scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        pages.axis = .horizontal; pages.spacing = 0
        indicator.isUserInteractionEnabled = true; indicator.hidesForSinglePage = true
        indicator.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.currentPage = self.indicator.currentPage
            self.scroll.setContentOffset(CGPoint(x: CGFloat(self.currentPage) * self.scroll.bounds.width, y: 0), animated: true)
        }, for: .valueChanged)
        [scroll, indicator].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; addSubview($0) }
        pages.translatesAutoresizingMaskIntoConstraints = false; scroll.addSubview(pages)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            pages.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), pages.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            pages.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), pages.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            pages.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            indicator.centerXAnchor.constraint(equalTo: centerXAnchor), indicator.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 62),
            indicator.heightAnchor.constraint(equalToConstant: 36), indicator.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -32)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func setURLs(_ urls: [URL?]) {
        guard urls != represented else { return }
        represented = urls
        pages.arrangedSubviews.forEach { view in (view as? RemoteImageView)?.load(nil); pages.removeArrangedSubview(view); view.removeFromSuperview() }
        currentPage = min(currentPage, max(0, urls.count - 1))
        for (index, url) in urls.enumerated() {
            let image = RemoteImageView(); image.contentMode = .scaleAspectFit; image.clipsToBounds = true
            if let url, url.isFileURL { image.image = UIImage(contentsOfFile: url.path) } else { image.load(url) }
            image.isAccessibilityElement = true; image.accessibilityLabel = "Photo \(index + 1) of \(urls.count)"
            pages.addArrangedSubview(image); image.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor).isActive = true
        }
        indicator.numberOfPages = urls.count; indicator.currentPage = currentPage
        setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if !scroll.isDragging && !scroll.isDecelerating { scroll.contentOffset = CGPoint(x: CGFloat(currentPage) * scroll.bounds.width, y: 0) }
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.bounds.width > 0 else { return }
        currentPage = max(0, min(max(0, represented.count - 1), Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())))
        indicator.currentPage = currentPage
    }
}

final class PhotoGalleryViewController: UIViewController {
    private let urls: [URL]
    init(urls: [URL]) { self.urls = urls; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Photos"
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground(); appearance.backgroundColor = .black
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance
        navigationController?.navigationBar.tintColor = .white
        let gallery = PhotoGalleryView(); view = gallery; gallery.setURLs(urls.map { Optional($0) })
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
    }
    @objc private func close() { dismiss(animated: true) }
}
