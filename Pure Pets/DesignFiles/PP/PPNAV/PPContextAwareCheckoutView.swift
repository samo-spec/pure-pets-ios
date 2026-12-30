//
//  PPContextAwareCheckoutView.swift
//  Pure Pets
//
//  Cart and Buy Now supply their own checkout snapshot. Reviewing a receipt
//  never fetches the global cart or starts a second order.
//

import UIKit

@objc public enum PPContextAwareCheckoutMode: Int {
    case cart
    case payment
}

private enum PPContextCheckoutMetrics {
    static let horizontalInset: CGFloat = 20
    static let controlRadius: CGFloat = 18
    static let actionHeight: CGFloat = 56
    static let pressSpringDuration: TimeInterval = 0.24
    static let pressSpringDamping: CGFloat = 0.9
    static let checkoutTapDebounce: TimeInterval = 0.45
    static var hairline: CGFloat {
        UIAccessibility.isDarkerSystemColorsEnabled ? 1 : 1 / max(UIScreen.main.scale, 1)
    }
}

private enum PPContextCheckoutColors {
    static var action: UIColor { UIColor(named: "AppPrimaryColor") ?? .ppPrimary }
    static var pressedAction: UIColor {
        UIColor { traits in
            if traits.userInterfaceStyle == .dark, UIColor(named: "AppPrimaryColor") != nil {
                return action.resolvedColor(with: traits).withAlphaComponent(0.88)
            }
            return .ppPressedAction
        }
    }
    static var actionText: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark && UIColor(named: "AppPrimaryColor") != nil ? .black : .white
        }
    }
    static var surface: UIColor { .ppSurfaceElevated }
    static var quietSurface: UIColor { .ppSurfaceOverlay }
    static var border: UIColor { .ppSurfaceBorder }
    static var primaryText: UIColor { .ppTextPrimary }
    static var secondaryText: UIColor { .ppTextSecondary }
}

private enum PPContextCheckoutFont {
    static func medium(_ size: CGFloat, style: UIFont.TextStyle) -> UIFont {
        scaled(named: "Beiruti-Medium", size: size, weight: .medium, style: style)
    }

    static func bold(_ size: CGFloat, style: UIFont.TextStyle) -> UIFont {
        scaled(named: "Beiruti-Bold", size: size, weight: .bold, style: style)
    }

    static func monospacedBold(_ size: CGFloat, style: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: "Beiruti-Bold", size: size + 1)
            ?? UIFont.systemFont(ofSize: size, weight: .bold)
        let descriptor = base.fontDescriptor.addingAttributes([
            .featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
            ]]
        ])
        let tabular = UIFont(descriptor: descriptor, size: base.pointSize)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: tabular)
    }

    private static func scaled(
        named name: String,
        size: CGFloat,
        weight: UIFont.Weight,
        style: UIFont.TextStyle
    ) -> UIFont {
        let base = UIFont(name: name, size: size + 1)
            ?? UIFont.systemFont(ofSize: size, weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

private enum PPContextCheckoutCopy {
    static var total: String { NSLocalizedString("checkout_summary_total_label", comment: "") }
    static var quantity: String { NSLocalizedString("checkout_context_quantity", comment: "") }
    static var fallbackItem: String { NSLocalizedString("checkout_context_fallback_item", comment: "") }
    static var expandHint: String { NSLocalizedString("checkout_review_open", comment: "") }
    static var collapseHint: String { NSLocalizedString("checkout_review_collapse", comment: "") }
}

private enum PPContextCheckoutCurrency {
    private static let lock = NSLock()
    private static var cachedCode: String?
    private static var cachedFormatter: NumberFormatter?

    // ISO minor units used by the supported checkout currencies. Display only.
    static func precision(_ code: String) -> Int {
        switch code {
        case "KWD", "BHD", "OMR": return 3
        case "QAR", "USD", "EUR", "GBP", "SAR", "AED": return 2
        default:
            let reference = NumberFormatter()
            reference.locale = Locale(identifier: "en_US@currency=\(code)")
            reference.numberStyle = .currency
            reference.currencyCode = code
            return reference.minimumFractionDigits
        }
    }

    static func format(_ value: CGFloat, code: String) -> String {
        let symbol = code == "QAR" ? NSLocalizedString("Rials", comment: "") : code
        let rtl = ppContextIsRTL()
        lock.lock()
        defer { lock.unlock() }
        let formatter: NumberFormatter
        if let existing = cachedFormatter, cachedCode == code {
            formatter = existing
        } else {
            let created = NumberFormatter()
            created.locale = Locale(identifier: "en_QA")
            created.numberStyle = .decimal
            let digits = precision(code)
            created.minimumFractionDigits = digits
            created.maximumFractionDigits = digits
            cachedFormatter = created
            cachedCode = code
            formatter = created
        }
        guard value.isFinite, let number = formatter.string(from: NSNumber(value: Double(value))) else { return "—" }
        let text = rtl ? "\(number)\u{00a0}\(symbol)" : "\(symbol)\u{00a0}\(number)"
        return "\u{2066}\(text)\u{2069}"
    }
}

private func ppContextSemantic() -> UISemanticContentAttribute {
    Language.semanticAttributeForCurrentLanguage()
}

private func ppContextAlignment() -> NSTextAlignment {
    Language.alignmentForCurrentLanguage()
}

private func ppContextIsRTL() -> Bool {
    ppContextSemantic() == .forceRightToLeft
}

// MARK: - Live thumbnails

private final class PPContextCheckoutThumbnailView: UIView {
    private let imageView = UIImageView()
    private var representedKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    deinit {
        PPImageLoaderManager.shared().cancelImageLoad(for: imageView)
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        isAccessibilityElement = false
        semanticContentAttribute = .forceLeftToRight
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = PPContextCheckoutMetrics.hairline

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .center
        imageView.clipsToBounds = true
        imageView.isAccessibilityElement = false
        imageView.semanticContentAttribute = .forceLeftToRight
        addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        refreshColors()
        configure(item: nil)
    }

    func configure(item: CartItem?) {
        let itemID = (item?.itemID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let imageURL = (item?.imageURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let key = item == nil ? "placeholder" : "\(itemID)|\(imageURL)"
        guard representedKey != key else { return }
        representedKey = key

        PPImageLoaderManager.shared().cancelImageLoad(for: imageView)
        let placeholder = UIImage(
            systemName: item == nil ? "bag.fill" : "pawprint.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        imageView.contentMode = .center
        imageView.image = placeholder
        imageView.tintColor = PPContextCheckoutColors.secondaryText

        guard !imageURL.isEmpty else { return }
        let expectedKey = key
        PPImageLoaderManager.shared().setImage(
            on: imageView,
            url: imageURL,
            placeholder: placeholder,
            transitionStyle: .none
        ) { [weak self] image, _ in
            let apply = {
                guard let self,
                      self.representedKey == expectedKey,
                      let image else { return }
                self.imageView.contentMode = .scaleAspectFit
                self.imageView.image = image.withRenderingMode(.alwaysOriginal)
            }
            Thread.isMainThread ? apply() : DispatchQueue.main.async(execute: apply)
        }
    }

    func prepareForReuse() {
        representedKey = ""
        PPImageLoaderManager.shared().cancelImageLoad(for: imageView)
        configure(item: nil)
    }

    func refreshColors() {
        backgroundColor = PPContextCheckoutColors.quietSurface
        layer.borderColor = PPContextCheckoutColors.border.cgColor
        if imageView.image?.renderingMode != .alwaysOriginal {
            imageView.tintColor = PPContextCheckoutColors.secondaryText
        }
    }
}

// MARK: - Order review

private final class PPContextCheckoutItemCell: UITableViewCell {
    static let reuseIdentifier = "PPContextCheckoutItemCell"
    private let portrait = PPContextCheckoutThumbnailView()
    private let nameLabel = UILabel()
    private let metaLabel = UILabel()
    private let amountLabel = UILabel()
    private let line = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        backgroundColor = .clear
        let details = UIStackView(arrangedSubviews: [nameLabel, metaLabel])
        details.axis = .vertical
        details.spacing = 4
        line.addArrangedSubview(details)
        line.addArrangedSubview(amountLabel)
        line.spacing = 10
        let row = UIStackView(arrangedSubviews: [portrait, line])
        row.spacing = 12
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        nameLabel.font = PPContextCheckoutFont.bold(18, style: .headline)
        metaLabel.font = PPContextCheckoutFont.medium(15, style: .subheadline)
        amountLabel.font = PPContextCheckoutFont.monospacedBold(17, style: .body)
        amountLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        amountLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        for label in [nameLabel, metaLabel, amountLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.textColor = label === metaLabel ? PPContextCheckoutColors.secondaryText : PPContextCheckoutColors.primaryText
            if label !== amountLabel {
                label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            }
        }
        NSLayoutConstraint.activate([
            portrait.widthAnchor.constraint(equalToConstant: 50),
            portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) { return nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        portrait.prepareForReuse()
        nameLabel.text = nil
        metaLabel.text = nil
        amountLabel.text = nil
        accessibilityLabel = nil
        accessibilityValue = nil
    }

    func configure(item: CartItem, width: CGFloat, currency: String) {
        portrait.configure(item: item)
        portrait.refreshColors()
        let rawName = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = rawName.isEmpty ? PPContextCheckoutCopy.fallbackItem : rawName
        let options = (item.localizedOptionsSummary() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let sizeText = (item.localizedSizeText() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let variant = options.isEmpty ? sizeText : options
        let quantity = "\(PPContextCheckoutCopy.quantity) \(item.quantity)"
        let detail = [variant, quantity].filter { !$0.isEmpty }.joined(separator: " · ")
        let amount = PPContextCheckoutCurrency.format(CGFloat(item.lineSubtotal), code: currency)
        nameLabel.text = name
        metaLabel.text = detail
        amountLabel.text = amount
        accessibilityLabel = name
        accessibilityValue = "\(detail), \(amount)"
        contentView.semanticContentAttribute = ppContextSemantic()
        nameLabel.textAlignment = ppContextAlignment()
        metaLabel.textAlignment = ppContextAlignment()
        let stacked = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ||
            width < 355 || amountLabel.intrinsicContentSize.width > width * 0.35
        line.axis = stacked ? .vertical : .horizontal
        line.alignment = stacked ? .fill : .center
        amountLabel.textAlignment = stacked ? ppContextAlignment() : (ppContextIsRTL() ? .left : .right)
    }
}

private final class PPContextCheckoutPricingRow: UIView {
    private let titleLabel = UILabel()
    private let amountLabel = UILabel()
    private let line = UIStackView()

    init(emphasized: Bool = false) {
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        line.addArrangedSubview(titleLabel)
        line.addArrangedSubview(amountLabel)
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        titleLabel.font = emphasized ? PPContextCheckoutFont.bold(21, style: .headline) :
            PPContextCheckoutFont.medium(17, style: .body)
        titleLabel.textColor = emphasized ? PPContextCheckoutColors.primaryText : PPContextCheckoutColors.secondaryText
        amountLabel.font = PPContextCheckoutFont.monospacedBold(emphasized ? 21 : 17, style: .body)
        amountLabel.textColor = PPContextCheckoutColors.primaryText
        for label in [titleLabel, amountLabel] {
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
        }
        amountLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.topAnchor.constraint(equalTo: topAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { return nil }

    func configure(_ title: String, value: CGFloat, currency: String) {
        let amount = PPContextCheckoutCurrency.format(value, code: currency)
        titleLabel.text = title
        amountLabel.text = amount
        accessibilityLabel = title
        accessibilityValue = amount
        semanticContentAttribute = ppContextSemantic()
        line.semanticContentAttribute = ppContextSemantic()
        titleLabel.textAlignment = ppContextAlignment()
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        line.axis = large ? .vertical : .horizontal
        line.alignment = large ? .fill : .firstBaseline
        line.spacing = large ? 3 : 12
        amountLabel.textAlignment = large ? ppContextAlignment() : (ppContextIsRTL() ? .left : .right)
    }
}

/// A single scroll surface for long receipts and accessibility text sizes.
/// The caller owns prices and eligibility. This sheet can only inspect them.
private final class PPOrderReviewSheet: UITableViewController {
    private var items: [CartItem] = []
    private var currency = PPOrderResolvedCurrencyCode()
    private let headerContainer = UIView()
    private let headerStack = UIStackView()
    private let headerTitleLabel = UILabel()
    private let closeButton = PPAuthScaffoldView.navigationBackButton()
    private let products = PPContextCheckoutPricingRow()
    private let delivery = PPContextCheckoutPricingRow()
    private let total = PPContextCheckoutPricingRow(emphasized: true)
    private let savings = UILabel()
    private let totalsCell = UITableViewCell(style: .default, reuseIdentifier: nil)
    private var itemsTotal: CGFloat = 0
    private var shippingFee: CGFloat = 0
    private var lastWidth: CGFloat = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.systemBackground
        tableView.backgroundColor = UIColor.systemBackground
        tableView.register(PPContextCheckoutItemCell.self, forCellReuseIdentifier: PPContextCheckoutItemCell.reuseIdentifier)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 82
        tableView.separatorColor = PPContextCheckoutColors.border
        tableView.allowsSelection = false
        tableView.accessibilityIdentifier = "checkout.orderReview"
        if #available(iOS 15.0, *) {
            tableView.sectionHeaderTopPadding = 0
        }
        configureHeader()
        let divider = UIView()
        divider.backgroundColor = PPContextCheckoutColors.border
        divider.heightAnchor.constraint(equalToConstant: PPContextCheckoutMetrics.hairline).isActive = true
        savings.font = PPContextCheckoutFont.medium(16, style: .subheadline)
        savings.textColor = PPContextCheckoutColors.secondaryText
        savings.adjustsFontForContentSizeCategory = true
        savings.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [products, delivery, divider, total, savings])
        stack.axis = .vertical
        stack.spacing = 13
        stack.translatesAutoresizingMaskIntoConstraints = false
        totalsCell.backgroundColor = .clear
        totalsCell.contentView.addSubview(stack)
        let guide = totalsCell.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -6)
        ])
        refresh()
    }

    private func configureHeader() {
        headerContainer.frame = CGRect(x: 0, y: 0, width: max(tableView.bounds.width, 320), height: 84)
        headerContainer.semanticContentAttribute = ppContextSemantic()
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.addTarget(self, action: #selector(closeSheet), for: .touchUpInside)
        closeButton.accessibilityLabel = NSLocalizedString("Close", comment: "")
        closeButton.accessibilityIdentifier = "orderReview.close"

        headerTitleLabel.font = PPContextCheckoutFont.bold(28, style: .title1)
        headerTitleLabel.textColor = PPContextCheckoutColors.primaryText
        headerTitleLabel.adjustsFontForContentSizeCategory = true
        headerTitleLabel.numberOfLines = 0
        headerTitleLabel.textAlignment = ppContextAlignment()
        headerTitleLabel.accessibilityTraits = .header

        headerStack.axis = .horizontal
        headerStack.alignment = .center
        headerStack.spacing = 12
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerStack.semanticContentAttribute = ppContextSemantic()
        headerStack.addArrangedSubview(headerTitleLabel)
        headerStack.addArrangedSubview(closeButton)
        headerContainer.addSubview(headerStack)

        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: headerContainer.topAnchor, constant: 20),
            headerStack.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 16),
            headerStack.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor, constant: -16),
            headerStack.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor, constant: -16)
        ])
        tableView.tableHeaderView = headerContainer
    }

    private func updateHeaderLayoutIfNeeded() {
        let targetWidth = tableView.bounds.width
        guard targetWidth > 0 else { return }
        let size = headerContainer.systemLayoutSizeFitting(
            CGSize(width: targetWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        let targetHeight = ceil(size.height)
        if abs(headerContainer.frame.width - targetWidth) > 0.5 || abs(headerContainer.frame.height - targetHeight) > 0.5 {
            headerContainer.frame = CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight)
            tableView.tableHeaderView = headerContainer
        }
    }

    func update(items: [CartItem], subtotal: CGFloat, delivery: CGFloat, currency: String) {
        self.currency = currency
        self.items = items
        itemsTotal = subtotal
        shippingFee = delivery
        if isViewLoaded { refresh() }
    }

    private func refresh() {
        let sheetTitle = NSLocalizedString("checkout_review_sheet", comment: "")
        title = sheetTitle
        headerTitleLabel.text = sheetTitle
        headerTitleLabel.textAlignment = ppContextAlignment()
        headerContainer.semanticContentAttribute = ppContextSemantic()
        headerStack.semanticContentAttribute = ppContextSemantic()
        tableView.semanticContentAttribute = ppContextSemantic()
        products.configure(NSLocalizedString("checkout_review_items_subtotal", comment: ""), value: itemsTotal, currency: currency)
        delivery.configure(NSLocalizedString("checkout_summary_delivery_label", comment: ""), value: shippingFee, currency: currency)
        total.configure(PPContextCheckoutCopy.total, value: itemsTotal + shippingFee, currency: currency)
        let discount = items.reduce(0.0) { $0 + $1.lineDiscountTotal }
        let lineSum = items.reduce(0.0) { $0 + $1.lineSubtotal }
        // Discounts are already in the effective price. Never subtract them a second time.
        let halfMinorUnit = 0.5 / pow(10.0, Double(PPContextCheckoutCurrency.precision(currency)))
        savings.isHidden = discount < halfMinorUnit || abs(lineSum - Double(itemsTotal)) >= halfMinorUnit
        savings.text = String.localizedStringWithFormat(
            NSLocalizedString("checkout_review_savings", comment: ""),
            PPContextCheckoutCurrency.format(CGFloat(discount), code: currency))
        savings.textAlignment = ppContextAlignment()
        updateHeaderLayoutIfNeeded()
        tableView.reloadData()
    }

    @objc private func closeSheet() { dismiss(animated: true) }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateHeaderLayoutIfNeeded()
        let width = tableView.bounds.width
        guard width > 0, abs(lastWidth - width) > 1 else { return }
        lastWidth = width
        for case let cell as PPContextCheckoutItemCell in tableView.visibleCells {
            if let index = tableView.indexPath(for: cell)?.row, items.indices.contains(index) {
                cell.configure(item: items[index], width: width, currency: currency)
            }
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if isViewLoaded, previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            refresh()
        }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count + 1
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard items.indices.contains(indexPath.row) else { return totalsCell }
        let cell = tableView.dequeueReusableCell(withIdentifier: PPContextCheckoutItemCell.reuseIdentifier, for: indexPath)
        (cell as? PPContextCheckoutItemCell)?.configure(item: items[indexPath.row], width: tableView.bounds.width, currency: currency)
        return cell
    }
}

// MARK: - Action button

private final class PPContextCheckoutActionButton: UIButton {
    private var visibleTitle = ""
    private var visibleImage: UIImage?
    private var loading = false
    var imageAtStart = false

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            setNeedsUpdateConfiguration()
            animatePressState(highlighted: isHighlighted)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonButtonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonButtonInit()
    }

    private func commonButtonInit() {
        translatesAutoresizingMaskIntoConstraints = false
        accessibilityIdentifier = "contextCheckout.primaryAction"
        layer.cornerCurve = .continuous
        layer.masksToBounds = false
        configuration = .filled()
    }

    override func updateConfiguration() {
        super.updateConfiguration()
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .fixed
        config.background.cornerRadius = PPContextCheckoutMetrics.controlRadius
        config.baseBackgroundColor = isHighlighted
            ? PPContextCheckoutColors.pressedAction
            : PPContextCheckoutColors.action
        config.baseForegroundColor = PPContextCheckoutColors.actionText
        config.imagePlacement = imageAtStart ? .leading : .trailing
        config.imagePadding = 7
        config.titleLineBreakMode = .byWordWrapping
        config.titleAlignment = .center
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)
        config.showsActivityIndicator = loading
        config.activityIndicatorColorTransformer = UIConfigurationColorTransformer { _ in
            PPContextCheckoutColors.actionText
        }

        if !loading {
            var attributes = AttributeContainer()
            attributes.font = PPContextCheckoutFont.bold(19, style: .headline)
            attributes.foregroundColor = PPContextCheckoutColors.actionText
            config.attributedTitle = AttributedString(visibleTitle, attributes: attributes)
            config.image = visibleImage?.withRenderingMode(.alwaysTemplate)
        }
        configuration = config
        alpha = isEnabled || loading ? 1 : 0.58
    }

    private func animatePressState(highlighted: Bool) {
        guard !UIAccessibility.isReduceMotionEnabled, UIView.areAnimationsEnabled else {
            transform = .identity
            return
        }
        let targetScale: CGFloat = highlighted ? 0.975 : 1.0
        UIView.animate(
            withDuration: highlighted ? 0.10 : PPContextCheckoutMetrics.pressSpringDuration,
            delay: 0,
            usingSpringWithDamping: highlighted ? 1.0 : PPContextCheckoutMetrics.pressSpringDamping,
            initialSpringVelocity: highlighted ? 0 : 0.2,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: {
                self.transform = CGAffineTransform(scaleX: targetScale, y: targetScale)
            }
        )
    }

    func configure(title: String, image: UIImage?) {
        visibleTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSLocalizedString("checkout_cart_continue", comment: "")
            : title
        visibleImage = image
        accessibilityLabel = visibleTitle
        setNeedsUpdateConfiguration()
    }

    func setLoading(_ loading: Bool) {
        self.loading = loading
        isEnabled = !loading
        accessibilityValue = loading ? NSLocalizedString("Loading", comment: "") : nil
        setNeedsUpdateConfiguration()
    }

    func acknowledgeSelection(accentColor: UIColor?) {
        let feedback = UISelectionFeedbackGenerator()
        feedback.prepare()
        feedback.selectionChanged()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let color = accentColor ?? PPContextCheckoutColors.action
        layer.borderColor = color.cgColor
        layer.borderWidth = 2
        UIView.animate(withDuration: 0.18, animations: {
            self.layer.borderColor = UIColor.clear.cgColor
        }, completion: { _ in
            self.layer.borderWidth = 0
        })
    }
}

// MARK: - Shared Cart and Payment dock

@objc(PPContextAwareCheckoutView)
@objcMembers
public final class PPContextAwareCheckoutView: UIView {
    public var itemsTotal: CGFloat = 0
    public var shippingFee: CGFloat = 0
    public private(set) var subtotal: CGFloat = 0
    public var showDetails = true
    public var showsItemsPreview = false
    public var onTapCheckOut: (() -> Void)?
    public var presentationMode: PPContextAwareCheckoutMode = .cart {
        didSet {
            guard oldValue != presentationMode else { return }
            reviewExpanded = false
            includesPaymentAmount = false
            updateContextVisibility(animated: false)
            updatePriceLabels()
        }
    }

    private let contentStack = UIStackView()
    private let pricingBreakdownStack = UIStackView()
    private let decisionStack = UIStackView()
    private let receiptControl = UIControl()
    private let totalStack = UIStackView()
    private let captionStack = UIStackView()
    private let captionLabel = UILabel()
    private let deliveryLabel = UILabel()
    private let totalLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.up",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)))
    private let actionButton = PPContextCheckoutActionButton()
    private let inlineBreakdown = UIStackView()
    private let itemsPricingRow = PPContextCheckoutPricingRow()
    private let deliveryPricingRow = PPContextCheckoutPricingRow()
    private let separator = UIView()
    private var contentBottomConstraint: NSLayoutConstraint?
    private var minimumBottomConstraint: NSLayoutConstraint?
    private var emptyCartHeightConstraint: NSLayoutConstraint?
    private var receiptHeightConstraint: NSLayoutConstraint?
    private var checkoutItems: [CartItem] = []
    private var currency = PPOrderResolvedCurrencyCode()
    private var checkoutLoading = false
    private var checkoutTapGate = false
    private var checkoutTitle: String?
    private var checkoutImage: UIImage?
    private var includesPaymentAmount = false
    private var reviewExpanded = false
    private var visibilityGeneration = 0
    private weak var receipt: PPOrderReviewSheet?
    private var lastAdaptiveLayoutWidth: CGFloat = -1
    private var lastAdaptiveContentSizeCategory: UIContentSizeCategory?
    private var lastAdaptiveCopy = ""
    private var fullDeliveryText = ""
    private var compactDeliveryText = ""

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private func commonInit() {
        translatesAutoresizingMaskIntoConstraints = false
        accessibilityIdentifier = "contextCheckout"
        shouldGroupAccessibilityChildren = true
        backgroundColor = PPContextCheckoutColors.surface
        separator.backgroundColor = PPContextCheckoutColors.border
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 8
        addSubview(contentStack)

        // Both the basket and payment total open the same read-only receipt.
        receiptControl.accessibilityIdentifier = "contextCheckout.reviewOrder"
        receiptControl.isAccessibilityElement = true
        receiptControl.accessibilityTraits = .button
        receiptControl.addTarget(self, action: #selector(presentOrderReview), for: .touchUpInside)
        captionLabel.textColor = PPContextCheckoutColors.primaryText
        captionLabel.font = PPContextCheckoutFont.bold(18, style: .headline)
        deliveryLabel.textColor = PPContextCheckoutColors.secondaryText
        deliveryLabel.font = PPContextCheckoutFont.medium(14, style: .footnote)
        totalLabel.font = PPContextCheckoutFont.monospacedBold(24, style: .title3)
        totalLabel.textColor = PPContextCheckoutColors.primaryText
        totalLabel.semanticContentAttribute = .forceLeftToRight
        for label in [captionLabel, deliveryLabel, totalLabel] {
            label.isAccessibilityElement = false
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
        }
        chevron.tintColor = PPContextCheckoutColors.secondaryText
        chevron.contentMode = .scaleAspectFit
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let caption = UIStackView(arrangedSubviews: [captionLabel, chevron])
        caption.spacing = 6
        caption.alignment = .center
        captionStack.axis = .vertical
        captionStack.alignment = .leading
        captionStack.addArrangedSubview(caption)
        captionStack.addArrangedSubview(deliveryLabel)
        captionStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        totalLabel.setContentHuggingPriority(.required, for: .horizontal)
        totalLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        totalStack.translatesAutoresizingMaskIntoConstraints = false
        totalStack.isUserInteractionEnabled = false
        totalStack.addArrangedSubview(captionStack)
        totalStack.addArrangedSubview(totalLabel)
        receiptControl.addSubview(totalStack)
        inlineBreakdown.axis = .vertical
        inlineBreakdown.spacing = 8
        inlineBreakdown.addArrangedSubview(itemsPricingRow)
        inlineBreakdown.addArrangedSubview(deliveryPricingRow)
        inlineBreakdown.isHidden = true
        pricingBreakdownStack.axis = .vertical
        pricingBreakdownStack.spacing = 5
        pricingBreakdownStack.addArrangedSubview(inlineBreakdown)
        pricingBreakdownStack.addArrangedSubview(receiptControl)
        contentStack.addArrangedSubview(pricingBreakdownStack)
        decisionStack.axis = .vertical
        decisionStack.alignment = .fill
        decisionStack.addArrangedSubview(actionButton)
        contentStack.addArrangedSubview(decisionStack)
        actionButton.addTarget(self, action: #selector(didTapCheckout), for: .touchUpInside)

        // Width follows the host's safe area, with a bounded reading width on iPad.
        let inset = PPContextCheckoutMetrics.horizontalInset
        let safe = safeAreaLayoutGuide
        let preferredWidth = contentStack.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -2 * inset)
        preferredWidth.priority = UILayoutPriority(998)
        contentBottomConstraint = contentStack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8)
        contentBottomConstraint?.priority = UILayoutPriority(999)
        minimumBottomConstraint = contentStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -12)
        emptyCartHeightConstraint = heightAnchor.constraint(equalToConstant: 0)
        let receiptHeight = receiptControl.heightAnchor.constraint(greaterThanOrEqualToConstant: 46)
        receiptHeight.priority = UILayoutPriority(999)
        receiptHeightConstraint = receiptHeight
        let fit = receiptControl.heightAnchor.constraint(equalToConstant: 46)
        fit.priority = UILayoutPriority(240)
        fit.isActive = true
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: PPContextCheckoutMetrics.hairline),
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            contentStack.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            contentStack.widthAnchor.constraint(lessThanOrEqualToConstant: 640),
            contentStack.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor),
            preferredWidth,
            receiptHeight,
            totalStack.leadingAnchor.constraint(equalTo: receiptControl.leadingAnchor),
            totalStack.trailingAnchor.constraint(equalTo: receiptControl.trailingAnchor),
            totalStack.centerYAnchor.constraint(equalTo: receiptControl.centerYAnchor),
            totalStack.heightAnchor.constraint(lessThanOrEqualTo: receiptControl.heightAnchor),
            actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: PPContextCheckoutMetrics.actionHeight)
        ])
        installObservers()
        applyLanguage()
        updateContextVisibility(animated: false)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        updateAdaptiveDecisionLayout()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory ||
            previousTraitCollection?.hasDifferentColorAppearance(comparedTo: traitCollection) == true {
            actionButton.setNeedsUpdateConfiguration()
            setNeedsLayout()
        }
    }

    @nonobjc public func setPresentationMode(_ mode: PPContextAwareCheckoutMode) {
        presentationMode = mode
    }

    @objc(formattedCheckoutAmount:)
    public func formattedCheckoutAmount(_ value: CGFloat) -> String {
        PPContextCheckoutCurrency.format(value, code: currency)
    }

    @objc(formattedCheckoutAmount:currencyCode:)
    public func formattedCheckoutAmount(_ value: CGFloat, currencyCode: String?) -> String {
        let code = currencyCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        guard code.utf8.count == 3, code.utf8.allSatisfy({ (65...90).contains($0) }) else { return "—" }
        return PPContextCheckoutCurrency.format(value, code: code)
    }

    @objc(updateTotalsWithItems:shipping:showTitle:)
    public func updateTotalsWithItems(_ itemsTotal: CGFloat, shipping shippingFee: CGFloat, showTitle _: Bool) {
        self.itemsTotal = itemsTotal
        self.shippingFee = shippingFee
        subtotal = itemsTotal + shippingFee
        updatePriceLabels()
    }

    @objc(updatePreviewItems:)
    public func updatePreviewItems(_ items: [CartItem]?) {
        checkoutItems = items ?? []
        if checkoutItems.isEmpty {
            reviewExpanded = false
            receipt?.dismiss(animated: false)
            receipt = nil
        }
        updateContextVisibility(animated: false)
        updateReceipt()
    }

    @objc(setCheckoutBTNTitle:image:)
    public func setCheckoutBTNTitle(_ title: String?, image: UIImage?) {
        checkoutTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        checkoutImage = image
        updateAction()
    }

    @objc(setPaymentActionIncludesAmount:)
    public func setPaymentActionIncludesAmount(_ enabled: Bool) {
        includesPaymentAmount = enabled
        updateAction()
    }

    private func updateAction() {
        let payment = presentationMode == .payment
        let base = payment ? NSLocalizedString("payment_pay_now", comment: "") : NSLocalizedString("checkout_cart_continue", comment: "")
        var title = checkoutTitle.flatMap { $0.isEmpty ? nil : $0 } ?? base
        var image = checkoutImage
        actionButton.imageAtStart = payment
        if payment && includesPaymentAmount {
            title = String.localizedStringWithFormat(NSLocalizedString("checkout_review_pay_amount", comment: ""),
                                                     formattedCheckoutAmount(subtotal))
            image = UIImage(systemName: "lock")
        } else if !payment && title == base {
            image = UIImage(systemName: ppContextIsRTL() ? "arrow.left" : "arrow.right")
        } else if payment {
            // A missing address, phone or method is a corrective action, not a charge.
            image = nil
        }
        actionButton.configure(title: title, image: image)
    }

    @objc(setCheckoutLoading:)
    public func setCheckoutLoading(_ loading: Bool) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.setCheckoutLoading(loading) }
            return
        }
        checkoutLoading = loading
        if !loading { checkoutTapGate = false }
        actionButton.setLoading(loading)
        receiptControl.isEnabled = !loading
    }

    @objc(setCheckoutSurfaceState:title:subtitle:)
    public func setCheckoutSurfaceState(_ rawState: String?, title: String?, subtitle: String?) {
        _ = rawState
        let hint = [title, subtitle]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        actionButton.accessibilityHint = hint.isEmpty ? nil : hint
    }

    @objc(clearCheckoutSurfaceState)
    public func clearCheckoutSurfaceState() {
        actionButton.accessibilityHint = nil
    }


    @objc(setCollapsible:initiallyCollapsed:)
    public func setCollapsible(_ enabled: Bool, initiallyCollapsed collapsed: Bool) {
        if enabled { setSummaryCollapsed(collapsed, animated: false) }
    }

    // Programmatic expansion remains available to embedded payment hosts.
    // Direct taps open the single, scrollable itemized receipt.
    @objc(setSummaryCollapsed:animated:)
    public func setSummaryCollapsed(_ collapsed: Bool, animated: Bool) {
        if collapsed, let receipt { receipt.dismiss(animated: animated) }
        guard presentationMode == .payment else { return }
        reviewExpanded = !collapsed && !checkoutItems.isEmpty
        updateContextVisibility(animated: animated)
    }

    @objc(skipCardEntranceAnimation)
    public func skipCardEntranceAnimation() { layer.removeAllAnimations() }

    @objc(pp_startTrustBannerShimmer)
    public func pp_startTrustBannerShimmer() { actionButton.setNeedsUpdateConfiguration() }

    @objc(pp_stopTrustBannerShimmer)
    public func pp_stopTrustBannerShimmer() { actionButton.setNeedsUpdateConfiguration() }

    @objc(triggerPaymentMethodChangeFeedbackWithAccent:)
    public func triggerPaymentMethodChangeFeedback(accentColor: UIColor?) {
        actionButton.acknowledgeSelection(accentColor: accentColor)
    }

    @objc(triggerPaymentMethodChangeFeedback)
    public func triggerPaymentMethodChangeFeedback() {
        triggerPaymentMethodChangeFeedback(accentColor: nil)
    }

    private func updateContextVisibility(animated: Bool) {
        let hasItems = !checkoutItems.isEmpty
        let payment = presentationMode == .payment
        let emptyCart = !payment && !hasItems
        let showReviewControl = payment && hasItems
        let showItems = showReviewControl && reviewExpanded
        let expanded = showItems
        receiptControl.accessibilityHint = expanded ? PPContextCheckoutCopy.collapseHint : PPContextCheckoutCopy.expandHint
        receiptHeightConstraint?.constant = payment ? 52 : 46
        chevron.transform = expanded ? CGAffineTransform(rotationAngle: .pi) : .identity
        deliveryLabel.isHidden = payment
        separator.isHidden = emptyCart
        self.pricingBreakdownStack.isHidden = !hasItems
        if !emptyCart { emptyCartHeightConstraint?.isActive = false }
        self.contentBottomConstraint?.isActive = !emptyCart
        self.minimumBottomConstraint?.isActive = !emptyCart
        self.emptyCartHeightConstraint?.isActive = emptyCart
        contentStack.isHidden = emptyCart
        isUserInteractionEnabled = !emptyCart
        accessibilityElementsHidden = emptyCart
        visibilityGeneration += 1
        let generation = visibilityGeneration
        guard inlineBreakdown.isHidden == showItems else { return }
        let changes = {
            self.inlineBreakdown.isHidden = !showItems
            self.setNeedsLayout()
            self.superview?.setNeedsLayout()
        }
        guard animated, window != nil, !bounds.isEmpty,
              UIView.areAnimationsEnabled, !UIAccessibility.isReduceMotionEnabled else {
            changes()
            return
        }
        let root = superview ?? self
        root.layoutIfNeeded()
        UIView.animate(withDuration: 0.22, delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut],
                       animations: {
                           changes()
                           root.layoutIfNeeded()
                       }, completion: { [weak self] _ in
                           guard let self, self.visibilityGeneration == generation else { return }
                           UIAccessibility.post(notification: .layoutChanged, argument: self.receiptControl)
                       })
    }

    private func updatePriceLabels() {
        currency = PPOrderResolvedCurrencyCode()
        let amount = formattedCheckoutAmount(subtotal)
        let delivery = String.localizedStringWithFormat(NSLocalizedString("checkout_cart_fee_included", comment: ""),
                                                        formattedCheckoutAmount(shippingFee))
        fullDeliveryText = delivery
        compactDeliveryText = String.localizedStringWithFormat(
            NSLocalizedString("checkout_cart_fee_compact", comment: ""), formattedCheckoutAmount(shippingFee))
        totalLabel.text = amount
        updateAdaptiveDecisionLayout()
        receiptControl.accessibilityLabel = PPContextCheckoutCopy.total
        receiptControl.accessibilityValue = presentationMode == .cart ? "\(amount), \(delivery)" : amount
        itemsPricingRow.configure(NSLocalizedString("checkout_review_items_subtotal", comment: ""), value: itemsTotal, currency: currency)
        deliveryPricingRow.configure(NSLocalizedString("checkout_summary_delivery_label", comment: ""), value: shippingFee, currency: currency)
        updateAction()
        updateReceipt()
        setNeedsLayout()
    }

    private func updateReceipt() {
        receipt?.update(items: checkoutItems, subtotal: itemsTotal, delivery: shippingFee, currency: currency)
    }

    @objc public func presentOrderReview() {
        guard !checkoutLoading, !checkoutTapGate, receipt == nil, !checkoutItems.isEmpty,
              window != nil else { return }
        if reviewExpanded {
            setSummaryCollapsed(true, animated: true)
            return
        }
        var responder: UIResponder? = next
        while let current = responder, !(current is UIViewController) { responder = current.next }
        guard let host = responder as? UIViewController,
              host.presentedViewController == nil, !host.isBeingDismissed,
              host.viewIfLoaded?.window != nil else { return }
        let controller = PPOrderReviewSheet(style: .plain)
        receipt = controller
        updateReceipt()
        controller.modalPresentationStyle = .pageSheet
        controller.view.semanticContentAttribute = ppContextSemantic()
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ||
                checkoutItems.count > 2 ? .large : .medium
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
        host.present(controller, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    @objc private func didTapCheckout() {
        guard !checkoutLoading, !checkoutTapGate, receipt == nil,
              presentationMode == .payment || !checkoutItems.isEmpty else { return }
        checkoutTapGate = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onTapCheckOut?()
        DispatchQueue.main.asyncAfter(deadline: .now() + PPContextCheckoutMetrics.checkoutTapDebounce) { [weak self] in
            guard let self, !self.checkoutLoading else { return }
            self.checkoutTapGate = false
        }
    }

    private func applyLanguage() {
        let semantic = ppContextSemantic()
        for view in [self, contentStack, captionStack, pricingBreakdownStack, decisionStack,
                     totalStack, actionButton, receiptControl] as [UIView] {
            view.semanticContentAttribute = semantic
        }
        captionLabel.text = PPContextCheckoutCopy.total
        captionLabel.textAlignment = ppContextAlignment()
        deliveryLabel.textAlignment = ppContextAlignment()
        receipt?.view.semanticContentAttribute = semantic
        lastAdaptiveCopy = ""
        updatePriceLabels()
    }

    @objc private func languageDidChange() {
        applyLanguage()
        updateContextVisibility(animated: false)
    }

    @objc private func appearanceDidChange() {
        actionButton.setNeedsUpdateConfiguration()
    }

    @objc private func reduceMotionDidChange() {
        visibilityGeneration += 1
        actionButton.layer.removeAllAnimations()
        actionButton.transform = .identity
        updateContextVisibility(animated: false)
    }

    private func installObservers() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(languageDidChange), name: Notification.Name("LanguageDidChangeNotification"), object: nil)
        center.addObserver(self, selector: #selector(languageDidChange), name: Notification.Name("PPLanguageDidChangeNotification"), object: nil)
        center.addObserver(self, selector: #selector(appearanceDidChange), name: UIAccessibility.darkerSystemColorsStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(appearanceDidChange), name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(reduceMotionDidChange), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    private func updateAdaptiveDecisionLayout() {
        // Use the actual guide in split view. The host width is only a first-layout fallback.
        let hostWidth = superview?.bounds.width ?? bounds.width
        let safeWidth = safeAreaLayoutGuide.layoutFrame.width
        let width = min(640, (safeWidth > 1 ? safeWidth : hostWidth) - 2 * PPContextCheckoutMetrics.horizontalInset)
        guard width.isFinite, width > 1 else { return }
        let category = traitCollection.preferredContentSizeCategory
        let fee = deliveryLabel.isHidden ? "" : fullDeliveryText
        let copy = [captionLabel.text ?? "", totalLabel.text ?? "", fee].joined(separator: "|")
        guard abs(width - lastAdaptiveLayoutWidth) > 0.5 ||
                category != lastAdaptiveContentSizeCategory || copy != lastAdaptiveCopy else { return }
        lastAdaptiveLayoutWidth = width
        lastAdaptiveContentSizeCategory = category
        lastAdaptiveCopy = copy

        // Measure once, unconstrained. A wrapped amount must never change its own axis.
        func measure(_ label: UILabel, text: String? = nil) -> CGFloat {
            let font = label.font ?? UIFont.preferredFont(forTextStyle: .body)
            return ceil(((text ?? label.text ?? "") as NSString).size(withAttributes: [.font: font]).width)
        }
        let room = width - measure(totalLabel) - 14
        let useCompactFee = !fee.isEmpty && !category.isAccessibilityCategory &&
            measure(deliveryLabel, text: fee) > room && measure(deliveryLabel, text: compactDeliveryText) <= room
        let caption = useCompactFee ? compactDeliveryText : fullDeliveryText
        if deliveryLabel.text != caption { deliveryLabel.text = caption }
        let captionWidth = max(measure(captionLabel) + 26, fee.isEmpty ? 0 : measure(deliveryLabel))
        let shouldStack = category.isAccessibilityCategory || captionWidth > room
        totalStack.axis = shouldStack ? .vertical : .horizontal
        totalStack.alignment = shouldStack ? .fill : .center
        totalStack.spacing = shouldStack ? 2 : 12
        totalLabel.textAlignment = shouldStack ? ppContextAlignment() : (ppContextIsRTL() ? .left : .right)
    }
}
