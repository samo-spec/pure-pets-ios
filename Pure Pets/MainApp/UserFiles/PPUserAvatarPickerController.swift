import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import UIKit

private func avatarText(_ key: String) -> String {
    Language.get(key, alter: key) ?? key
}

// The manifest is discoverable only via the signed-in SDK. A preset carries the
// same kind of Firebase download URL as a normal photo for existing readers.
private struct AccountAvatarCatalog: Decodable {
    static let bucket = "pure-pets-49199.firebasestorage.app"
    static let root = "AppData/UserAvatars/v1/"
    let version: Int
    let items: [Item]

    struct Item: Decodable {
        let id: String
        let ar: String
        let en: String
        let url: URL
        var name: String { Language.isRTL() ? ar : en }

        var isValid: Bool {
            guard id.range(of: #"^[A-Z][A-Z0-9_-]{1,31}\z"#, options: .regularExpression) != nil,
                  [ar, en].allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 60 }),
                  let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  parts.scheme == "https", parts.host == "firebasestorage.googleapis.com",
                  parts.port == nil, parts.user == nil, parts.password == nil, parts.fragment == nil,
                  parts.path == "/v0/b/\(AccountAvatarCatalog.bucket)/o/\(AccountAvatarCatalog.root)\(id).png",
                  let query = parts.queryItems, query.count == 2,
                  query.contains(where: { $0.name == "alt" && $0.value == "media" }),
                  query.contains(where: { $0.name == "token" && UUID(uuidString: $0.value ?? "") != nil })
            else { return false }
            return true
        }
    }

    static func load() async throws -> [Item] {
        guard let app = FirebaseApp.app(), app.options.projectID == "pure-pets-49199" else {
            throw URLError(.resourceUnavailable)
        }
        let storage = Storage.storage(app: app, url: "gs://" + bucket)
        let reference = storage.reference(withPath: root + "catalog.json")
        let data = try await reference.data(maxSize: 65_536)
        let catalog = try JSONDecoder().decode(Self.self, from: data)
        guard catalog.version == 1, (1...96).contains(catalog.items.count) else {
            throw URLError(.cannotParseResponse)
        }
        var seen = Set<String>()
        let valid = catalog.items.filter { $0.isValid && seen.insert($0.id).inserted }
        guard !valid.isEmpty else { throw URLError(.cannotParseResponse) }
        return valid
    }
}

private final class AvatarGridLayout: UICollectionViewFlowLayout {
    override var flipsHorizontallyInOppositeLayoutDirection: Bool { true }
}

private final class AccountAvatarCell: UICollectionViewCell {
    private let picture = UIImageView()
    private let retry = UIImageView(image: UIImage(systemName: "arrow.clockwise"))
    private let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var imageTask: AppRemoteImageTask?
    private var representedID: String?
    var downloadedImage: UIImage? { picture.image }
    var failed: Bool { !retry.isHidden }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        contentView.layer.borderWidth = 2.5
        picture.clipsToBounds = true
        picture.contentMode = .scaleAspectFill
        picture.backgroundColor = .ppBackground
        retry.tintColor = .ppAccentText
        check.tintColor = .ppAccentText
        check.backgroundColor = .ppSurface
        check.layer.cornerRadius = 12
        [picture, retry, spinner, check].forEach { contentView.addSubview($0) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let box = contentView.bounds
        contentView.layer.cornerRadius = box.width / 2
        picture.frame = box.insetBy(dx: 5, dy: 5)
        picture.layer.cornerRadius = picture.bounds.width / 2
        spinner.center = CGPoint(x: box.midX, y: box.midY)
        retry.bounds.size = CGSize(width: 24, height: 24)
        retry.center = spinner.center
        check.frame = CGRect(x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? 0 : box.maxX - 24,
                             y: box.maxY - 24, width: 24, height: 24)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        representedID = nil
        imageTask?.cancel()
        picture.image = nil
    }

    func mark(_ selected: Bool) {
        check.isHidden = !selected
        contentView.layer.borderColor = (selected ? UIColor.ppAccentText : .clear)
            .resolvedColor(with: traitCollection).cgColor
        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        mark(!check.isHidden)
    }

    func show(_ item: AccountAvatarCatalog.Item, selected: Bool) {
        representedID = item.id
        accessibilityIdentifier = "profile.avatar." + item.id
        accessibilityLabel = item.name
        accessibilityHint = nil
        mark(selected)
        retry.isHidden = true
        spinner.startAnimating()
        imageTask?.cancel()
        picture.image = nil
        imageTask = AppRemoteImagePipeline.load(urlString: item.url.absoluteString) { [weak self] image in
            guard let self = self, self.representedID == item.id else { return }
            self.spinner.stopAnimating()
            self.picture.image = image
            if image == nil {
                self.retry.isHidden = false
                self.accessibilityHint = avatarText("Retry")
            }
        }
    }
}

/// Both profile editors own their draft and commit the selected URL on Save.
@objc(PPUserAvatarPickerController)
final class PPUserAvatarPickerController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private let flow = AvatarGridLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
    private let portrait = UIImageView()
    private let caption = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let retry = UIButton(type: .system)
    private var owner = ""
    private var currentURL: URL?
    private var onChoose: ((UIImage, URL) -> Void)?
    private var entries: [AccountAvatarCatalog.Item] = []
    private var selected: AccountAvatarCatalog.Item?
    private var previewTask: AppRemoteImageTask?
    private var loadTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?

    @objc(presentFrom:currentURL:preview:completion:)
    static func present(from presenter: UIViewController, currentURL: URL?, preview: UIImage?,
                        completion: @escaping (UIImage, URL) -> Void) {
        guard let account = Auth.auth().currentUser, !account.isAnonymous,
              presenter.viewIfLoaded?.window != nil, presenter.presentedViewController == nil else { return }
        let picker = PPUserAvatarPickerController()
        picker.owner = account.uid
        picker.currentURL = currentURL
        picker.portrait.image = preview ?? UIImage(named: "UserAvatarBerry")
        picker.onChoose = completion
        let nav = UINavigationController(rootViewController: picker)
        nav.modalPresentationStyle = .pageSheet
        nav.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        nav.navigationBar.semanticContentAttribute = nav.view.semanticContentAttribute
        nav.navigationBar.tintColor = .ppAccentText
        nav.sheetPresentationController?.prefersGrabberVisible = true
        presenter.present(nav, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = avatarText("profile_avatar_gallery_title")
        view.backgroundColor = .ppSurface
        view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: avatarText("Cancel"), style: .plain,
                                                           target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: avatarText("profile_avatar_use"), style: .done,
                                                            target: self, action: #selector(useAvatar))
        navigationItem.rightBarButtonItem?.isEnabled = false
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "profile.avatar.use"
        portrait.clipsToBounds = true
        portrait.contentMode = .scaleAspectFill
        portrait.layer.cornerRadius = 44
        caption.font = UIFontMetrics(forTextStyle: .headline).scaledFont(
            for: UIFont(name: "Beiruti-Bold", size: 19) ?? .preferredFont(forTextStyle: .headline))
        caption.adjustsFontForContentSizeCategory = true
        caption.numberOfLines = 0
        caption.textAlignment = Language.alignmentForCurrentLanguage()
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        retry.setTitle(avatarText("Retry"), for: .normal)
        retry.tintColor = .ppAccentText
        retry.titleLabel?.font = .preferredFont(forTextStyle: .body)
        retry.titleLabel?.adjustsFontForContentSizeCategory = true
        retry.contentHorizontalAlignment = .leading
        retry.addTarget(self, action: #selector(loadGallery), for: .touchUpInside)
        let labels = UIStackView(arrangedSubviews: [caption, retry])
        labels.axis = .vertical
        let header = UIStackView(arrangedSubviews: [portrait, labels, spinner])
        header.alignment = .center
        header.spacing = 14
        header.translatesAutoresizingMaskIntoConstraints = false
        // At accessibility sizes in landscape the preview can scroll on its
        // own, so the user always has space to reach the collection.
        let headerScroll = UIScrollView()
        headerScroll.translatesAutoresizingMaskIntoConstraints = false
        headerScroll.contentInsetAdjustmentBehavior = .never
        headerScroll.addSubview(header)
        view.addSubview(headerScroll)
        flow.minimumLineSpacing = 12
        flow.minimumInteritemSpacing = 8
        flow.sectionInset = UIEdgeInsets(top: 12, left: 14, bottom: 24, right: 14)
        grid.backgroundColor = .clear
        grid.semanticContentAttribute = view.semanticContentAttribute
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.dataSource = self
        grid.delegate = self
        grid.accessibilityIdentifier = "profile.avatar.gallery"
        grid.register(AccountAvatarCell.self, forCellWithReuseIdentifier: "portrait")
        view.addSubview(grid)
        let safe = view.safeAreaLayoutGuide
        let retryHeight = retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        retryHeight.priority = .defaultHigh
        let fitHeader = headerScroll.heightAnchor.constraint(equalTo: header.heightAnchor)
        fitHeader.priority = UILayoutPriority(749)
        let gridMinimum = grid.heightAnchor.constraint(greaterThanOrEqualToConstant: 116)
        gridMinimum.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            portrait.widthAnchor.constraint(equalToConstant: 88),
            portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor),
            retryHeight,
            headerScroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 20),
            headerScroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -20),
            headerScroll.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: headerScroll.contentLayoutGuide.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: headerScroll.contentLayoutGuide.trailingAnchor),
            header.topAnchor.constraint(equalTo: headerScroll.contentLayoutGuide.topAnchor),
            header.bottomAnchor.constraint(equalTo: headerScroll.contentLayoutGuide.bottomAnchor),
            header.widthAnchor.constraint(equalTo: headerScroll.frameLayoutGuide.widthAnchor),
            fitHeader, gridMinimum,
            grid.topAnchor.constraint(equalTo: headerScroll.bottomAnchor, constant: 6),
            grid.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: safe.bottomAnchor)
        ])
        loadGallery()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = grid.bounds.width - flow.sectionInset.left - flow.sectionInset.right
        guard width > 0 else { return }
        let columns = max(1, min(6, Int((width + 8) / 88)))
        let side = floor((width - CGFloat(columns - 1) * 8) / CGFloat(columns))
        if flow.itemSize.width != side { flow.itemSize = CGSize(width: side, height: side) }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if navigationController?.isBeingDismissed == true || view.window == nil {
            loadTask?.cancel()
            timeoutTask?.cancel()
            previewTask?.cancel()
        }
    }

    @objc private func loadGallery() {
        loadTask?.cancel()
        timeoutTask?.cancel()
        retry.isHidden = true
        spinner.startAnimating()
        caption.text = avatarText("profile_avatar_loading")
        loadTask = Task { [weak self] in
            do {
                let items = try await AccountAvatarCatalog.load()
                guard let self = self, !Task.isCancelled else { return }
                self.timeoutTask?.cancel()
                guard Auth.auth().currentUser?.uid == self.owner else { self.close(); return }
                self.spinner.stopAnimating()
                self.entries = items
                self.selected = items.first(where: { $0.url == self.currentURL })
                self.caption.text = self.selected?.name ?? avatarText("profile_avatar_pick_hint")
                self.grid.reloadData()
            } catch {
                if !Task.isCancelled { self?.showError() }
            }
        }
        timeoutTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            self?.showError()
        }
    }

    private func showError() {
        loadTask?.cancel()
        timeoutTask?.cancel()
        spinner.stopAnimating()
        caption.text = avatarText("profile_avatar_unavailable")
        retry.isHidden = false
        UIAccessibility.post(notification: .layoutChanged, argument: retry)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "portrait", for: indexPath)
        let item = entries[indexPath.item]
        (cell as? AccountAvatarCell)?.show(item, selected: item.id == selected?.id)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard Auth.auth().currentUser?.uid == owner else { close(); return }
        guard let cell = grid.cellForItem(at: indexPath) as? AccountAvatarCell else { return }
        let item = entries[indexPath.item]
        previewTask?.cancel()
        navigationItem.rightBarButtonItem?.isEnabled = false
        selected = item
        caption.text = item.name
        for case let visible as AccountAvatarCell in grid.visibleCells { visible.mark(visible === cell) }
        if let image = cell.downloadedImage {
            finishPreview(image)
            return
        }
        if cell.failed { cell.show(item, selected: true) }
        spinner.startAnimating()
        // A fast tap must select the requested item even if its cell scrolls
        // away while the thumbnail request is still in flight.
        previewTask = AppRemoteImagePipeline.load(urlString: item.url.absoluteString) { [weak self] image in
            guard let self = self, self.selected?.id == item.id else { return }
            self.spinner.stopAnimating()
            if let image {
                self.finishPreview(image)
            } else {
                self.caption.text = avatarText("profile_avatar_retry_item")
                UIAccessibility.post(notification: .announcement, argument: self.caption.text)
            }
        }
    }

    private func finishPreview(_ image: UIImage) {
        spinner.stopAnimating()
        portrait.image = image
        navigationItem.rightBarButtonItem?.isEnabled = true
        UIAccessibility.post(notification: .announcement, argument: selected?.name)
    }

    @objc private func close() {
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled)
    }

    @objc private func useAvatar() {
        guard navigationItem.rightBarButtonItem?.isEnabled == true,
              let selected, let image = portrait.image, let callback = onChoose,
              Auth.auth().currentUser?.uid == owner else { return }
        onChoose = nil
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled) {
            callback(image, selected.url)
        }
    }
}
