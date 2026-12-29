import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import UIKit

private func avatarText(_ key: String) -> String {
    Language.get(key, alter: key) ?? key
}

// The picker and the stitched screen headers use the same scalable artwork. These views
// have no user data and do not intercept taps or become VoiceOver elements.
final class PPAccountStitchView: UIView {
    enum Artwork: Equatable {
        case fabric
        case compactFabric
        case compactTransition(sheet: UIColor, thread: UIColor)
        case portrait(progress: CGFloat)
    }

    static let linen = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 50/255, green: 36/255, blue: 31/255, alpha: 1)
            : UIColor(red: 1, green: 242/255, blue: 223/255, alpha: 1)
    }
    // Keep the app's rose ink legible against the darker fabric as well.
    static let threadColor = UIColor { traits in
        let ink: UIColor = traits.userInterfaceStyle == .dark ? .ppQuickActionShopping : .ppAccentText
        return ink.resolvedColor(with: traits)
    }
    static let hemHeight: CGFloat = 9
    static let seamBottomInset = hemHeight + 7
    var artwork: Artwork {
        didSet { if oldValue != artwork { setNeedsDisplay() } }
    }

    init(_ artwork: Artwork) {
        self.artwork = artwork
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        switch artwork {
        case .fabric, .compactFabric:
            drawFabric(fill: Self.linen, ink: .ppMenuPetsAccent, fillBelowEdge: false)
        case .compactTransition(let sheet, let thread):
            drawFabric(fill: sheet, ink: thread, fillBelowEdge: true)
        case .portrait(let progress):
            drawPortrait(progress)
        }
    }

    private func drawFabric(fill: UIColor, ink: UIColor, fillBelowEdge: Bool) {
        let width = bounds.width
        let edge = bounds.height - Self.hemHeight
        let count = max(1, Int((width / (2 * Self.hemHeight)).rounded()))
        let step = width / CGFloat(count)
        let panel = UIBezierPath()
        // Pet Care supplies its own fabric, including the direction-aware tint.
        // Fill the other side of the same scallops so that background stays continuous.
        let closingY = fillBelowEdge ? bounds.height : 0
        panel.move(to: CGPoint(x: 0, y: closingY))
        panel.addLine(to: CGPoint(x: 0, y: edge))
        for i in 0..<count {
            let x = step * CGFloat(i)
            panel.addCurve(to: CGPoint(x: x + step, y: edge),
                           controlPoint1: CGPoint(x: x + 1, y: edge + 12),
                           controlPoint2: CGPoint(x: x + step - 1, y: edge + 12))
        }
        panel.addLine(to: CGPoint(x: width, y: closingY))
        panel.close()
        fill.setFill()
        panel.fill()

        let seam = UIBezierPath()
        let seamY = bounds.height - Self.seamBottomInset
        seam.move(to: CGPoint(x: 0, y: seamY))
        seam.addLine(to: CGPoint(x: width, y: seamY))
        seam.setLineDash([3, 3], count: 2, phase: 0)
        ink.withAlphaComponent(0.38).setStroke()
        seam.stroke()

        let thread = UIBezierPath()
        thread.move(to: CGPoint(x: -2, y: 25))
        thread.addCurve(to: CGPoint(x: 22, y: 36), controlPoint1: CGPoint(x: 19, y: 10),
                        controlPoint2: CGPoint(x: 45, y: 40))
        thread.addCurve(to: CGPoint(x: 68, y: 42), controlPoint1: CGPoint(x: 4, y: 32),
                        controlPoint2: CGPoint(x: 30, y: 3))
        // A title or search field can sit directly above the hem in the compact headers.
        // Keep the leading loop between the content and the dashed seam in that case.
        let compact = fillBelowEdge || artwork == .compactFabric
        func loopPoint(_ inset: CGFloat, _ rise: CGFloat) -> CGPoint {
            let fraction = (rise - 14) / (64 - 14)
            let maxRise = PPStitchedHero.bottomPadding - Self.hemHeight - 2
            let height = compact ? 10 + fraction * (maxRise - 10) : rise
            return CGPoint(x: width - inset, y: edge - height)
        }
        thread.move(to: loopPoint(-1, 51))
        thread.addCurve(to: loopPoint(35, 39), controlPoint1: loopPoint(18, 64), controlPoint2: loopPoint(54, 26))
        thread.addCurve(to: loopPoint(79, 14), controlPoint1: loopPoint(15, 63), controlPoint2: loopPoint(68, 54))
        thread.lineCapStyle = .round
        thread.lineWidth = 1.4
        if effectiveUserInterfaceLayoutDirection == .leftToRight {
            thread.apply(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0))
        }
        thread.setLineDash([4, 5], count: 2, phase: 0)
        ink.withAlphaComponent(0.32).setStroke()
        thread.stroke()
    }

    private func drawPortrait(_ progress: CGFloat) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2
        UIColor.ppElevatedSurface.setFill()
        UIBezierPath(ovalIn: bounds).fill()
        // Two stitches per field. The picker uses a full decorative ring.
        let count = PPMenuCompletionField.allCases.count * 2
        let step = 2 * CGFloat.pi / CGFloat(count)
        let active = Int((CGFloat(count) * progress).rounded())
        for index in 0..<count {
            let start = CGFloat(index) * step - .pi / 2
            let mark = UIBezierPath(arcCenter: center, radius: max(0, radius - 3.5),
                                    startAngle: start + step * 0.11, endAngle: start + step * 0.89,
                                    clockwise: true)
            mark.lineWidth = 2.4
            mark.lineCapStyle = .round
            Self.threadColor.withAlphaComponent(index < active ? 1 : 0.20).setStroke()
            mark.stroke()
        }
    }
}

private func avatarFont(_ weight: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
    guard let font = UIFont(name: "Beiruti-\(weight)", size: size) else { return .preferredFont(forTextStyle: style) }
    return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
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
    private let selectionHalo = UIView()
    private let selectionRing = CAShapeLayer()
    private let retry = UIImageView(image: UIImage(systemName: "arrow.clockwise"))
    private let check = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var imageTask: AppRemoteImageTask?
    private var selectionAnimator: UIViewPropertyAnimator?
    private var highlightAnimator: UIViewPropertyAnimator?
    private var representedID: String?
    private var representsChoice = false
    private var renderedChecked = false
    private var pendingAnimatedSelection = false
    var downloadedImage: UIImage? { picture.image }
    var failed: Bool { !retry.isHidden }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        selectionHalo.isUserInteractionEnabled = false
        selectionHalo.alpha = 0
        picture.clipsToBounds = true
        picture.contentMode = .scaleAspectFill
        picture.backgroundColor = .ppBackground
        selectionRing.fillColor = UIColor.clear.cgColor
        selectionRing.lineWidth = 2.6
        selectionRing.lineCap = .round
        selectionRing.opacity = 0
        selectionRing.strokeEnd = 0
        retry.tintColor = .ppAccentText
        check.tintColor = .ppAccentText
        check.backgroundColor = .ppSurface
        check.layer.cornerRadius = 12
        check.clipsToBounds = true
        check.alpha = 0
        check.isHidden = true
        [selectionHalo, picture, retry, spinner, check].forEach { contentView.addSubview($0) }
        contentView.layer.insertSublayer(selectionRing, above: picture.layer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            animateHighlight(isHighlighted)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let box = contentView.bounds
        contentView.layer.cornerRadius = box.width / 2
        selectionHalo.frame = box
        selectionHalo.layer.cornerRadius = box.width / 2
        let savedPictureTransform = picture.transform
        picture.transform = .identity
        picture.frame = box.insetBy(dx: 5, dy: 5)
        picture.layer.cornerRadius = picture.bounds.width / 2
        picture.transform = savedPictureTransform

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionRing.frame = box
        let ringRadius = max(0, min(box.width, box.height) / 2 - 1.4)
        selectionRing.path = UIBezierPath(
            arcCenter: CGPoint(x: box.midX, y: box.midY),
            radius: ringRadius,
            startAngle: -.pi / 2,
            endAngle: 1.5 * .pi,
            clockwise: true
        ).cgPath
        CATransaction.commit()

        spinner.center = CGPoint(x: box.midX, y: box.midY)
        retry.bounds.size = CGSize(width: 24, height: 24)
        retry.center = spinner.center
        let savedCheckTransform = check.transform
        check.transform = .identity
        check.frame = CGRect(x: effectiveUserInterfaceLayoutDirection == .rightToLeft ? 0 : box.maxX - 24,
                             y: box.maxY - 24, width: 24, height: 24)
        check.transform = savedCheckTransform
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        stopMotionImmediately()
        representedID = nil
        imageTask?.cancel()
        picture.image = nil
        picture.backgroundColor = .ppBackground
        isAccessibilityElement = true
        spinner.stopAnimating()
        retry.isHidden = true
        mark(false, animated: false)
    }

    func showPlaceholder() {
        stopMotionImmediately()
        isAccessibilityElement = false
        picture.backgroundColor = .ppSecondarySurface
        retry.isHidden = true
        mark(false, animated: false)
    }

    private func stopMotionImmediately() {
        pendingAnimatedSelection = false
        selectionAnimator?.stopAnimation(true)
        selectionAnimator = nil
        highlightAnimator?.stopAnimation(true)
        highlightAnimator = nil
        selectionRing.removeAllAnimations()
        contentView.transform = .identity
        contentView.alpha = 1.0
    }

    private func resolvedRingColor() -> UIColor {
        UIColor.ppAccentText.resolvedColor(with: traitCollection)
    }

    private func animateHighlight(_ highlighted: Bool) {
        highlightAnimator?.stopAnimation(true)
        if UIAccessibility.isReduceMotionEnabled {
            contentView.transform = .identity
            contentView.alpha = highlighted ? 0.86 : 1.0
            return
        }
        contentView.alpha = 1.0
        let targetScale: CGFloat = highlighted ? 0.93 : 1.0
        let timing = UISpringTimingParameters(dampingRatio: 0.86,
                                              initialVelocity: CGVector(dx: 0.4, dy: 0.4))
        let animator = UIViewPropertyAnimator(duration: highlighted ? 0.14 : 0.22, timingParameters: timing)
        animator.isUserInteractionEnabled = true
        animator.addAnimations {
            self.contentView.transform = highlighted
                ? CGAffineTransform(scaleX: targetScale, y: targetScale)
                : .identity
        }
        animator.startAnimation()
        highlightAnimator = animator
    }

    func pulseAlreadySelected() {
        guard renderedChecked else { return }
        if UIAccessibility.isReduceMotionEnabled {
            let pulse = UIViewPropertyAnimator(duration: 0.14, curve: .easeOut) {
                self.selectionHalo.alpha = 0.22
            }
            pulse.addCompletion { _ in
                UIView.animate(withDuration: 0.16) { self.selectionHalo.alpha = 0.11 }
            }
            pulse.startAnimation()
            return
        }
        selectionAnimator?.stopAnimation(true)
        check.transform = CGAffineTransform(scaleX: 0.84, y: 0.84)
        let timing = UISpringTimingParameters(dampingRatio: 0.78,
                                              initialVelocity: CGVector(dx: 2.0, dy: 2.0))
        let animator = UIViewPropertyAnimator(duration: 0.28, timingParameters: timing)
        animator.isUserInteractionEnabled = true
        animator.addAnimations {
            self.check.transform = .identity
            self.picture.transform = CGAffineTransform(scaleX: 0.945, y: 0.945)
        }
        animator.startAnimation()
        selectionAnimator = animator
    }

    func mark(_ selected: Bool, animated: Bool = false) {
        representsChoice = selected
        if !selected {
            pendingAnimatedSelection = false
        } else if picture.image == nil && animated {
            pendingAnimatedSelection = true
        }
        let checked = selected && picture.image != nil
        let shouldAnimate = animated || (checked && pendingAnimatedSelection)
        if checked { pendingAnimatedSelection = false }
        let ringColor = resolvedRingColor()
        accessibilityTraits = checked ? [.button, .selected] : .button

        let wasChecked = renderedChecked
        renderedChecked = checked

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionRing.strokeColor = ringColor.cgColor
        selectionHalo.backgroundColor = ringColor
        CATransaction.commit()

        guard shouldAnimate, window != nil, wasChecked != checked else {
            selectionAnimator?.stopAnimation(true)
            selectionAnimator = nil
            selectionRing.removeAllAnimations()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionRing.opacity = checked ? 1 : 0
            selectionRing.strokeEnd = checked ? 1 : 0
            selectionRing.transform = CATransform3DIdentity
            CATransaction.commit()
            selectionHalo.alpha = checked ? 0.11 : 0
            picture.transform = checked ? CGAffineTransform(scaleX: 0.945, y: 0.945) : .identity
            check.transform = checked ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
            check.alpha = checked ? 1 : 0
            check.isHidden = !checked
            return
        }

        selectionAnimator?.stopAnimation(true)
        selectionRing.removeAllAnimations()

        if UIAccessibility.isReduceMotionEnabled {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionRing.strokeEnd = checked ? 1 : 0
            selectionRing.transform = CATransform3DIdentity
            CATransaction.commit()
            picture.transform = .identity
            check.transform = .identity
            if checked { check.isHidden = false }

            let ringFade = CABasicAnimation(keyPath: "opacity")
            ringFade.fromValue = selectionRing.presentation()?.opacity ?? (checked ? 0 : 1)
            ringFade.toValue = checked ? 1.0 : 0.0
            ringFade.duration = 0.16
            ringFade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            selectionRing.opacity = checked ? 1 : 0
            selectionRing.add(ringFade, forKey: "avatar.ring.fade")

            let animator = UIViewPropertyAnimator(duration: 0.16, curve: .easeOut) {
                self.selectionHalo.alpha = checked ? 0.11 : 0
                self.check.alpha = checked ? 1 : 0
            }
            animator.isUserInteractionEnabled = true
            animator.addCompletion { [weak self] _ in
                guard let self, !self.renderedChecked else { return }
                self.check.isHidden = true
            }
            animator.startAnimation()
            selectionAnimator = animator
            return
        }

        if checked {
            // Selected choreography: draw circular rose stitch ring, cushion avatar into
            // its framed mat, and bloom the checkmark badge into place.
            if check.isHidden {
                check.alpha = 0
                check.transform = CGAffineTransform(scaleX: 0.45, y: 0.45).rotated(by: -0.20)
                check.isHidden = false
            }

            let fromStroke = selectionRing.presentation()?.strokeEnd ?? 0
            let fromOpacity = selectionRing.presentation()?.opacity ?? 0
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionRing.transform = CATransform3DIdentity
            selectionRing.opacity = 1
            selectionRing.strokeEnd = 1
            CATransaction.commit()

            let draw = CABasicAnimation(keyPath: "strokeEnd")
            draw.fromValue = fromStroke > 0.95 ? 0.0 : fromStroke
            draw.toValue = 1.0
            draw.duration = 0.28
            draw.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            selectionRing.add(draw, forKey: "avatar.ring.draw")

            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = fromOpacity
            fadeIn.toValue = 1.0
            fadeIn.duration = 0.16
            fadeIn.timingFunction = CAMediaTimingFunction(name: .easeOut)
            selectionRing.add(fadeIn, forKey: "avatar.ring.fade")

            let timing = UISpringTimingParameters(dampingRatio: 0.78,
                                                  initialVelocity: CGVector(dx: 1.6, dy: 1.6))
            let animator = UIViewPropertyAnimator(duration: 0.34, timingParameters: timing)
            animator.isUserInteractionEnabled = true
            animator.addAnimations {
                self.picture.transform = CGAffineTransform(scaleX: 0.945, y: 0.945)
                self.selectionHalo.alpha = 0.11
                self.check.alpha = 1
                self.check.transform = .identity
            }
            animator.startAnimation()
            selectionAnimator = animator
        } else {
            // Deselected choreography: critically damped release — badge tucks away,
            // selection ring dissolves outward without bounce, and portrait relaxes to 1.0.
            let fromOpacity = selectionRing.presentation()?.opacity ?? 1
            let fromTransform = selectionRing.presentation()?.transform ?? CATransform3DIdentity
            let targetTransform = CATransform3DMakeScale(0.95, 0.95, 1)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionRing.opacity = 0
            selectionRing.strokeEnd = 0
            selectionRing.transform = CATransform3DIdentity
            CATransaction.commit()

            let ringRelease = CAAnimationGroup()
            ringRelease.duration = 0.22
            ringRelease.timingFunction = CAMediaTimingFunction(name: .easeOut)
            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = fromOpacity
            fadeOut.toValue = 0.0
            let shrink = CABasicAnimation(keyPath: "transform")
            shrink.fromValue = fromTransform
            shrink.toValue = targetTransform
            ringRelease.animations = [fadeOut, shrink]
            selectionRing.add(ringRelease, forKey: "avatar.ring.release")

            let timing = UISpringTimingParameters(dampingRatio: 0.92,
                                                  initialVelocity: CGVector.zero)
            let animator = UIViewPropertyAnimator(duration: 0.24, timingParameters: timing)
            animator.isUserInteractionEnabled = true
            animator.addAnimations {
                self.picture.transform = .identity
                self.selectionHalo.alpha = 0
                self.check.alpha = 0
                self.check.transform = CGAffineTransform(scaleX: 0.52, y: 0.52)
            }
            animator.addCompletion { [weak self] _ in
                guard let self, !self.renderedChecked else { return }
                self.check.isHidden = true
            }
            animator.startAnimation()
            selectionAnimator = animator
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        mark(representsChoice, animated: false)
    }

    func fulfillImageIfNeeded(_ image: UIImage, for id: String) {
        guard representedID == id, picture.image == nil else { return }
        imageTask?.cancel()
        imageTask = nil
        spinner.stopAnimating()
        retry.isHidden = true
        accessibilityHint = nil
        picture.image = image
    }

    func show(_ item: AccountAvatarCatalog.Item, selected: Bool) {
        stopMotionImmediately()
        representedID = item.id
        accessibilityIdentifier = "profile.avatar." + item.id
        accessibilityLabel = item.name
        accessibilityHint = nil
        retry.isHidden = true
        spinner.startAnimating()
        imageTask?.cancel()
        picture.image = nil
        mark(selected, animated: false)
        imageTask = AppRemoteImagePipeline.load(urlString: item.url.absoluteString,
                                                displaySize: CGSize(width: 120, height: 120)) { [weak self] image in
            guard let self = self, self.representedID == item.id else { return }
            self.spinner.stopAnimating()
            self.picture.image = image
            self.mark(self.representsChoice, animated: false)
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
    private let portraitFrame = PPAccountStitchView(.portrait(progress: 1))
    private let portrait = UIImageView()
    private let badge = UIImageView(image: UIImage(systemName: "pawprint.fill"))
    private let menuPortrait = UIImageView()
    private let actionPortrait = UIImageView()
    private let previewRow = UIStackView()
    private let detail = UIStackView()
    private let sample = UIStackView()
    private let previewLabel = UILabel()
    private let caption = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private enum Failure: Equatable { case catalog, preview }
    private var failure: Failure?
    private let useButton = UIButton(type: .custom)
    private let useTitle = UILabel()
    private let saveHint = UILabel()
    private var portraitWidth: NSLayoutConstraint!
    private var initialPreviewImage: UIImage?
    private var resolvedSelection: (id: String, image: UIImage)?
    private var previewGeneration = 0
    private var owner = ""
    private var currentURL: URL?
    private var onChoose: ((UIImage, URL) -> Void)?
    private var entries: [AccountAvatarCatalog.Item] = []
    private var loadingCatalog = false
    private var selected: AccountAvatarCatalog.Item?
    private var previewAnimator: UIViewPropertyAnimator?
    private var decisionAnimator: UIViewPropertyAnimator?
    private var buttonPressAnimator: UIViewPropertyAnimator?
    private var previewTask: AppRemoteImageTask?
    private var loadTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var authObserver: AuthStateDidChangeListenerHandle?

    @objc(presentFrom:currentURL:preview:completion:)
    static func present(from presenter: UIViewController, currentURL: URL?, preview: UIImage?,
                        completion: @escaping (UIImage, URL) -> Void) {
        guard let account = Auth.auth().currentUser, !account.isAnonymous,
              presenter.viewIfLoaded?.window != nil, presenter.presentedViewController == nil else { return }
        let picker = PPUserAvatarPickerController()
        picker.owner = account.uid
        picker.currentURL = currentURL
        let fallbackImage = preview ?? UIImage(named: "UserAvatarBerry")
        picker.initialPreviewImage = fallbackImage
        picker.portrait.image = fallbackImage
        picker.onChoose = completion
        let nav = UINavigationController(rootViewController: picker)
        nav.modalPresentationStyle = .pageSheet
        nav.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        nav.navigationBar.semanticContentAttribute = nav.view.semanticContentAttribute
        nav.navigationBar.tintColor = PPAccountStitchView.threadColor
        nav.sheetPresentationController?.prefersGrabberVisible = true
        presenter.present(nav, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = avatarText("profile_avatar_gallery_title")
        view.backgroundColor = .ppElevatedSurface
        view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: avatarText("Cancel"), style: .plain,
                                                           target: self, action: #selector(close))
        let chrome = UINavigationBarAppearance()
        chrome.configureWithTransparentBackground()
        chrome.titleTextAttributes = [.font: avatarFont("Bold", 20, .headline), .foregroundColor: UIColor.ppTextPrimary]
        navigationItem.standardAppearance = chrome
        navigationItem.scrollEdgeAppearance = chrome
        navigationItem.compactAppearance = chrome

        let header = buildPreview()
        let footer = buildDecision()
        let fabric = PPAccountStitchView(.fabric)
        fabric.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(fabric, at: 0)

        flow.minimumLineSpacing = 6
        flow.minimumInteritemSpacing = 6
        flow.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 20, right: 16)
        grid.backgroundColor = .clear
        grid.contentInsetAdjustmentBehavior = .never
        grid.semanticContentAttribute = view.semanticContentAttribute
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.dataSource = self
        grid.delegate = self
        grid.accessibilityIdentifier = "profile.avatar.gallery"
        grid.register(AccountAvatarCell.self, forCellWithReuseIdentifier: "portrait")
        view.addSubview(grid)

        let safe = view.safeAreaLayoutGuide
        let minimumGrid = grid.heightAnchor.constraint(greaterThanOrEqualToConstant: 76)
        minimumGrid.priority = .defaultHigh
        let minimumHeader = header.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        minimumHeader.priority = UILayoutPriority(751)
        let minimumFooter = footer.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        minimumFooter.priority = UILayoutPriority(751)
        NSLayoutConstraint.activate([
            fabric.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            fabric.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            fabric.topAnchor.constraint(equalTo: view.topAnchor),
            fabric.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: 24),
            header.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: PPSpace.lg),
            header.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -PPSpace.lg),
            header.topAnchor.constraint(equalTo: safe.topAnchor, constant: PPSpace.sm),
            header.heightAnchor.constraint(lessThanOrEqualTo: safe.heightAnchor, multiplier: 0.40),
            grid.topAnchor.constraint(equalTo: fabric.bottomAnchor),
            grid.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            grid.bottomAnchor.constraint(equalTo: footer.topAnchor),
            minimumHeader, minimumGrid, minimumFooter,
            footer.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            footer.heightAnchor.constraint(lessThanOrEqualTo: safe.heightAnchor, multiplier: 0.38)
        ])
        updatePreviewLayout()
        authObserver = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self, self.onChoose != nil else { return }
            if user?.uid != self.owner || user?.isAnonymous != false { self.close() }
        }
        loadGallery()
    }

    // Keep the collection reachable when a long Arabic name or accessibility
    // text needs more space than a landscape sheet has above or below the grid.
    private func fittedScroll(_ content: UIView, priority: Float) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentInsetAdjustmentBehavior = .never
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        view.addSubview(scroll)
        let fit = scroll.heightAnchor.constraint(equalTo: content.heightAnchor)
        fit.priority = UILayoutPriority(priority)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            fit
        ])
        return scroll
    }

    private func preparePhoto(_ image: UIImageView, diameter: CGFloat,
                              priority: UILayoutPriority = .required) -> NSLayoutConstraint {
        image.translatesAutoresizingMaskIntoConstraints = false
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = diameter / 2
        image.isAccessibilityElement = false
        let width = image.widthAnchor.constraint(equalToConstant: diameter)
        width.priority = priority
        NSLayoutConstraint.activate([width, image.heightAnchor.constraint(equalTo: image.widthAnchor)])
        return width
    }

    private func buildPreview() -> UIScrollView {
        let frame = portraitFrame
        badge.tintColor = .white
        badge.backgroundColor = .ppPrimary
        badge.contentMode = .center
        badge.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.layer.cornerRadius = 14
        badge.layer.borderWidth = 2
        portraitWidth = preparePhoto(portrait, diameter: 78)
        frame.addSubview(portrait)
        frame.addSubview(badge)
        NSLayoutConstraint.activate([
            portrait.centerXAnchor.constraint(equalTo: frame.centerXAnchor),
            portrait.centerYAnchor.constraint(equalTo: frame.centerYAnchor),
            frame.widthAnchor.constraint(equalTo: portrait.widthAnchor, constant: 16),
            frame.heightAnchor.constraint(equalTo: frame.widthAnchor),
            badge.widthAnchor.constraint(equalToConstant: 28),
            badge.heightAnchor.constraint(equalTo: badge.widthAnchor),
            badge.trailingAnchor.constraint(equalTo: frame.trailingAnchor),
            badge.bottomAnchor.constraint(equalTo: frame.bottomAnchor)
        ])

        previewLabel.text = avatarText("profile_avatar_preview")
        previewLabel.font = avatarFont("Medium", 15, .subheadline)
        previewLabel.textColor = .ppTextSecondary
        caption.font = avatarFont("Black", 24, .title2)
        caption.textColor = .ppTextPrimary
        caption.accessibilityIdentifier = "profile.avatar.caption"
        for label in [previewLabel, caption] {
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = 0
            label.textAlignment = Language.alignmentForCurrentLanguage()
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let labels = UIStackView(arrangedSubviews: [previewLabel, caption])
        labels.axis = .vertical
        labels.spacing = PPSpace.xs
        detail.addArrangedSubview(frame)
        detail.addArrangedSubview(labels)
        detail.alignment = .center
        detail.spacing = PPSpace.md
        detail.semanticContentAttribute = view.semanticContentAttribute

        // PPRootAvatarView and the legacy UIKit tab use different selected sizes.
        let menuDiameter: CGFloat
        if #available(iOS 17.0, *), PPRootFeatureFlag.shared.isSwiftUIRootEnabled {
            menuDiameter = 26
        } else {
            menuDiameter = 22
        }
        _ = preparePhoto(menuPortrait, diameter: menuDiameter)
        menuPortrait.layer.borderWidth = 2
        menuPortrait.image = portrait.image
        let menuName = UILabel()
        menuName.font = avatarFont("Bold", 14, .caption1)
        menuName.adjustsFontForContentSizeCategory = true
        menuName.textColor = .ppAccentText
        menuName.numberOfLines = 0
        menuName.text = avatarText("user_menu_tab_title")
        sample.addArrangedSubview(menuPortrait)
        sample.addArrangedSubview(menuName)
        sample.semanticContentAttribute = view.semanticContentAttribute
        sample.spacing = PPSpace.xs
        sample.alignment = .center
        sample.isLayoutMarginsRelativeArrangement = true
        sample.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 14, bottom: 8, trailing: 14)
        sample.backgroundColor = .ppSurface
        sample.layer.cornerRadius = PPCorner.medium
        sample.layer.cornerCurve = .continuous
        sample.isAccessibilityElement = true
        sample.accessibilityLabel = avatarText("profile_avatar_menu_preview")
        sample.setContentHuggingPriority(.required, for: .horizontal)
        previewRow.addArrangedSubview(detail)
        previewRow.addArrangedSubview(spinner)
        previewRow.alignment = .center
        previewRow.spacing = PPSpace.md
        previewRow.semanticContentAttribute = view.semanticContentAttribute
        return fittedScroll(previewRow, priority: 748)
    }

    private func buildDecision() -> UIScrollView {
        let footer = UIStackView()
        footer.axis = .vertical
        footer.spacing = PPSpace.sm
        footer.isLayoutMarginsRelativeArrangement = true
        footer.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 18, bottom: 10, trailing: 18)
        footer.backgroundColor = .ppSurface
        saveHint.font = avatarFont("Bold", 15, .footnote)
        saveHint.textColor = .ppTextSecondary
        saveHint.textAlignment = .center
        saveHint.adjustsFontForContentSizeCategory = true
        saveHint.numberOfLines = 0
        footer.addArrangedSubview(saveHint)

        useButton.layer.cornerCurve = .continuous
        useButton.layer.cornerRadius = PPCorner.medium
        useButton.accessibilityIdentifier = "profile.avatar.use"
        useButton.addTarget(self, action: #selector(useAvatar), for: .touchUpInside)
        useButton.addTarget(self, action: #selector(press), for: [.touchDown, .touchDragEnter])
        useButton.addTarget(self, action: #selector(releasePress), for: [.touchCancel, .touchUpOutside, .touchDragExit])
        // The stack collapses this thumbnail while there is no usable choice.
        _ = preparePhoto(actionPortrait, diameter: 32, priority: UILayoutPriority(999))
        actionPortrait.layer.borderWidth = 1.5
        actionPortrait.layer.borderColor = UIColor.white.cgColor
        useTitle.font = avatarFont("Bold", 19, .headline)
        useTitle.numberOfLines = 0
        useTitle.adjustsFontForContentSizeCategory = true
        useTitle.textAlignment = .center
        useTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let content = UIStackView(arrangedSubviews: [actionPortrait, useTitle])
        content.spacing = 10
        content.alignment = .center
        content.isUserInteractionEnabled = false
        content.accessibilityElementsHidden = true
        content.semanticContentAttribute = view.semanticContentAttribute
        content.translatesAutoresizingMaskIntoConstraints = false
        useButton.addSubview(content)
        NSLayoutConstraint.activate([
            useButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
            content.centerXAnchor.constraint(equalTo: useButton.centerXAnchor),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: useButton.leadingAnchor, constant: 14),
            content.topAnchor.constraint(equalTo: useButton.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: useButton.bottomAnchor, constant: -10)
        ])
        footer.addArrangedSubview(useButton)
        let scroll = fittedScroll(footer, priority: 749)
        let line = UIView()
        line.backgroundColor = .ppSeparator
        line.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: scroll.topAnchor),
            line.heightAnchor.constraint(equalToConstant: 1 / max(1, traitCollection.displayScale))
        ])
        return scroll
    }

    private func updatePreviewLayout() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let compact = traitCollection.verticalSizeClass == .compact
        previewRow.axis = large ? .vertical : .horizontal
        previewRow.alignment = large ? .fill : .center
        detail.axis = large ? .vertical : .horizontal
        detail.alignment = large ? .leading : .center
        sample.axis = large ? .horizontal : .vertical
        menuPortrait.layer.borderColor = UIColor.ppAccentText.cgColor
        badge.layer.borderColor = UIColor.ppElevatedSurface.cgColor
        portraitWidth.constant = compact ? 44 : 78
        portrait.layer.cornerRadius = portraitWidth.constant / 2
        badge.isHidden = compact
        updateDecision()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if isViewLoaded, portraitWidth != nil { updatePreviewLayout() }
    }

    @objc private func press() {
        guard useButton.isEnabled else { return }
        useButton.backgroundColor = .ppPressedAction
        buttonPressAnimator?.stopAnimation(true)
        guard !UIAccessibility.isReduceMotionEnabled else {
            useButton.transform = .identity
            return
        }
        let timing = UISpringTimingParameters(dampingRatio: 0.86,
                                              initialVelocity: CGVector(dx: 0.4, dy: 0.4))
        let animator = UIViewPropertyAnimator(duration: 0.14, timingParameters: timing)
        animator.isUserInteractionEnabled = true
        animator.addAnimations {
            self.useButton.transform = CGAffineTransform(scaleX: 0.98, y: 0.98)
        }
        animator.startAnimation()
        buttonPressAnimator = animator
    }

    @objc private func releasePress() {
        useButton.backgroundColor = useButton.isEnabled ? .ppPrimary : .ppSecondarySurface
        buttonPressAnimator?.stopAnimation(true)
        guard useButton.transform != .identity else { return }
        if UIAccessibility.isReduceMotionEnabled {
            useButton.transform = .identity
            return
        }
        let timing = UISpringTimingParameters(dampingRatio: 0.84, initialVelocity: .zero)
        let animator = UIViewPropertyAnimator(duration: 0.22, timingParameters: timing)
        animator.isUserInteractionEnabled = true
        animator.addAnimations {
            self.useButton.transform = .identity
        }
        animator.startAnimation()
        buttonPressAnimator = animator
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = grid.bounds.width - flow.sectionInset.left - flow.sectionInset.right
        guard width > 0 else { return }
        // Keep the four-column sheet on phone widths while protecting small targets.
        let columns = max(1, min(width < 450 ? 4 : 6, Int((width + 8) / 76)))
        let side = floor((width - CGFloat(columns - 1) * 8) / CGFloat(columns))
        if flow.itemSize.width != side { flow.itemSize = CGSize(width: side, height: side) }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if navigationController?.isBeingDismissed == true || view.window == nil {
            stopRequests()
        }
    }

    deinit {
        if let authObserver { Auth.auth().removeStateDidChangeListener(authObserver) }
    }

    private var isOwner: Bool {
        guard let account = Auth.auth().currentUser else { return false }
        return !account.isAnonymous && account.uid == owner
    }

    private func stopRequests() {
        previewGeneration &+= 1
        previewAnimator?.stopAnimation(true)
        previewAnimator = nil
        decisionAnimator?.stopAnimation(true)
        decisionAnimator = nil
        buttonPressAnimator?.stopAnimation(true)
        buttonPressAnimator = nil
        previewTask?.cancel()
        loadTask?.cancel()
        timeoutTask?.cancel()
        if let authObserver {
            Auth.auth().removeStateDidChangeListener(authObserver)
            self.authObserver = nil
        }
    }

    private func loadGallery() {
        guard isOwner else { close(); return }
        loadTask?.cancel()
        timeoutTask?.cancel()
        loadingCatalog = true
        failure = nil
        grid.backgroundView = nil
        grid.isScrollEnabled = false
        grid.reloadData()
        resolvedSelection = nil
        previewLabel.isHidden = true
        sample.removeFromSuperview()
        spinner.startAnimating()
        updateDecision()
        caption.text = avatarText("profile_avatar_loading")
        loadTask = Task { [weak self] in
            do {
                let items = try await AccountAvatarCatalog.load()
                guard let self = self, !Task.isCancelled else { return }
                self.timeoutTask?.cancel()
                guard self.isOwner else { self.close(); return }
                self.spinner.stopAnimating()
                self.loadingCatalog = false
                self.grid.isScrollEnabled = true
                self.entries = items
                self.selected = items.first(where: { $0.url == self.currentURL })
                self.caption.text = self.selected?.name ?? avatarText("profile_avatar_pick_hint")
                self.previewRow.addArrangedSubview(self.sample)
                self.previewLabel.isHidden = self.selected == nil
                self.previewLabel.text = avatarText("profile_avatar_current")
                self.sample.accessibilityValue = self.selected?.name
                self.updateDecision()
                self.grid.reloadData()
                if let current = self.selected { self.refreshCurrentPortrait(current) }
                UIAccessibility.post(notification: .layoutChanged, argument: self.caption)
            } catch {
                if !Task.isCancelled { self?.showError() }
            }
        }
        timeoutTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            self?.showError()
        }
    }

    // The editor can still be displaying its placeholder when the sheet opens.
    // Resolve only a matching catalog URL, without treating it as a new choice.
    private func refreshCurrentPortrait(_ item: AccountAvatarCatalog.Item) {
        let generation = previewGeneration
        previewTask = AppRemoteImagePipeline.load(urlString: item.url.absoluteString,
                                                  displaySize: CGSize(width: 120, height: 120)) { [weak self] image in
            guard let self, let image, self.isOwner, self.previewGeneration == generation,
                  self.selected?.id == item.id, item.url == self.currentURL else { return }
            self.initialPreviewImage = image
            self.portrait.image = image
            self.menuPortrait.image = image
        }
    }

    private func showError() {
        loadTask?.cancel()
        timeoutTask?.cancel()
        loadingCatalog = false
        failure = .catalog
        grid.reloadData()
        let offline = UIImageView(image: UIImage(systemName: "photo.on.rectangle.angled"))
        offline.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 54, weight: .light)
        offline.contentMode = .center
        offline.tintColor = .ppTextSecondary
        grid.backgroundView = offline
        spinner.stopAnimating()
        previewLabel.isHidden = false
        previewLabel.text = avatarText("profile_avatar_unchanged")
        caption.text = avatarText("profile_avatar_unavailable")
        updateDecision()
        UIAccessibility.post(notification: .layoutChanged, argument: caption)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        loadingCatalog ? 12 : entries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "portrait", for: indexPath)
        if loadingCatalog {
            (cell as? AccountAvatarCell)?.showPlaceholder()
            return cell
        }
        let item = entries[indexPath.item]
        (cell as? AccountAvatarCell)?.show(item, selected: failure == nil && item.id == selected?.id)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard isOwner else { close(); return }
        guard !loadingCatalog, entries.indices.contains(indexPath.item),
              let cell = grid.cellForItem(at: indexPath) as? AccountAvatarCell, onChoose != nil else { return }
        let item = entries[indexPath.item]
        if item.id == selected?.id && failure == nil {
            // Tapping an already-selected draft choice deselects it and restores the initial state.
            if item.url != currentURL {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                deselectCurrentChoice()
            } else {
                UISelectionFeedbackGenerator().selectionChanged()
                cell.pulseAlreadySelected()
            }
            return
        }
        UISelectionFeedbackGenerator().selectionChanged()
        preview(item, cell: cell)
    }

    private func deselectCurrentChoice() {
        previewGeneration &+= 1
        previewTask?.cancel()
        spinner.stopAnimating()
        failure = nil
        resolvedSelection = nil

        if let original = entries.first(where: { $0.url == currentURL }) {
            selected = original
            let originalIndex = entries.firstIndex(where: { $0.id == original.id })
            let originalCell = originalIndex.flatMap {
                grid.cellForItem(at: IndexPath(item: $0, section: 0)) as? AccountAvatarCell
            }
            for path in grid.indexPathsForVisibleItems where entries.indices.contains(path.item) {
                (grid.cellForItem(at: path) as? AccountAvatarCell)?
                    .mark(entries[path.item].id == original.id, animated: true)
            }
            let image = originalCell?.downloadedImage ?? initialPreviewImage
            applyPreviewTransition(
                image: image,
                labelText: avatarText("profile_avatar_current"),
                captionText: original.name,
                menuValue: original.name,
                isSelecting: false
            )
            if originalCell?.downloadedImage == nil {
                refreshCurrentPortrait(original)
            }
            updateDecision(animated: true)
            UIAccessibility.post(notification: .announcement, argument: original.name)
            return
        }

        selected = nil
        for case let visible as AccountAvatarCell in grid.visibleCells {
            visible.mark(false, animated: true)
        }
        let hint = avatarText("profile_avatar_pick_hint")
        applyPreviewTransition(
            image: initialPreviewImage,
            labelText: avatarText("profile_avatar_unchanged"),
            captionText: hint,
            menuValue: nil,
            isSelecting: false
        )
        updateDecision(animated: true)
        UIAccessibility.post(notification: .announcement, argument: hint)
    }

    private func preview(_ item: AccountAvatarCatalog.Item, cell: AccountAvatarCell?) {
        previewGeneration &+= 1
        let generation = previewGeneration
        previewTask?.cancel()
        failure = nil
        resolvedSelection = nil
        selected = item
        let nextLabel = avatarText(item.url == currentURL ? "profile_avatar_current" : "profile_avatar_preview")
        for case let visible as AccountAvatarCell in grid.visibleCells {
            visible.mark(visible === cell, animated: true)
        }
        if let image = cell?.downloadedImage {
            finishPreview(item, image: image)
            return
        }

        // A new name must never appear beside the previous selection's image.
        previewLabel.isHidden = false
        previewLabel.text = nextLabel
        caption.text = item.name
        portrait.image = nil
        menuPortrait.image = nil
        portrait.backgroundColor = .ppSecondarySurface
        menuPortrait.backgroundColor = .ppSecondarySurface
        sample.accessibilityValue = nil
        spinner.startAnimating()
        updateDecision(animated: true)
        if let cell, cell.failed { cell.show(item, selected: true) }
        previewTask = AppRemoteImagePipeline.load(urlString: item.url.absoluteString,
                                                  displaySize: CGSize(width: 120, height: 120)) { [weak self] image in
            guard let self, self.previewGeneration == generation, self.selected?.id == item.id else { return }
            guard self.isOwner else { self.close(); return }
            if let image {
                self.finishPreview(item, image: image)
            } else {
                self.spinner.stopAnimating()
                self.failure = .preview
                for case let visible as AccountAvatarCell in self.grid.visibleCells {
                    visible.mark(false, animated: true)
                }
                self.portrait.image = UIImage(systemName: "arrow.clockwise.circle")
                self.menuPortrait.image = UIImage(systemName: "person.crop.circle")
                self.previewLabel.text = avatarText("profile_avatar_retry_item")
                self.updateDecision(animated: true)
                UIAccessibility.post(notification: .announcement, argument: self.previewLabel.text)
            }
        }
    }

    private func finishPreview(_ item: AccountAvatarCatalog.Item, image: UIImage) {
        spinner.stopAnimating()
        resolvedSelection = (item.id, image)
        let labelText = avatarText(item.url == currentURL ? "profile_avatar_current" : "profile_avatar_preview")
        applyPreviewTransition(
            image: image,
            labelText: labelText,
            captionText: item.name,
            menuValue: item.name,
            isSelecting: true
        )
        for path in grid.indexPathsForVisibleItems where entries.indices.contains(path.item) {
            guard let cell = grid.cellForItem(at: path) as? AccountAvatarCell else { continue }
            let isTarget = entries[path.item].id == item.id
            if isTarget { cell.fulfillImageIfNeeded(image, for: item.id) }
            cell.mark(isTarget, animated: true)
        }
        sample.accessibilityValue = item.name
        updateDecision(animated: true)
        UIAccessibility.post(notification: .announcement, argument: item.name)
    }

    private func applyPreviewTransition(image: UIImage?,
                                        labelText: String,
                                        captionText: String,
                                        menuValue: String?,
                                        isSelecting: Bool) {
        previewAnimator?.stopAnimation(true)
        previewLabel.isHidden = false
        sample.accessibilityValue = menuValue
        portrait.backgroundColor = .clear
        menuPortrait.backgroundColor = .clear

        let canAnimate = view.window != nil
        guard canAnimate else {
            portrait.image = image
            menuPortrait.image = image
            previewLabel.text = labelText
            caption.text = captionText
            return
        }

        let crossFadeDuration: TimeInterval = UIAccessibility.isReduceMotionEnabled ? 0.16 : 0.22
        UIView.transition(with: portrait, duration: crossFadeDuration,
                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]) {
            self.portrait.image = image
        }
        UIView.transition(with: menuPortrait, duration: crossFadeDuration,
                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]) {
            self.menuPortrait.image = image
        }
        UIView.transition(with: previewLabel, duration: 0.18,
                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]) {
            self.previewLabel.text = labelText
        }
        UIView.transition(with: caption, duration: 0.18,
                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]) {
            self.caption.text = captionText
        }

        guard !UIAccessibility.isReduceMotionEnabled else {
            portraitFrame.transform = .identity
            badge.transform = .identity
            menuPortrait.transform = .identity
            caption.transform = .identity
            return
        }

        if isSelecting {
            portraitFrame.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
            badge.transform = CGAffineTransform(scaleX: 0.78, y: 0.78)
            menuPortrait.transform = CGAffineTransform(scaleX: 0.88, y: 0.88)
            caption.transform = CGAffineTransform(translationX: 0, y: 3)
            let timing = UISpringTimingParameters(dampingRatio: 0.78,
                                                  initialVelocity: CGVector(dx: 1.5, dy: 1.5))
            let animator = UIViewPropertyAnimator(duration: 0.34, timingParameters: timing)
            animator.isUserInteractionEnabled = true
            animator.addAnimations {
                self.portraitFrame.transform = .identity
                self.badge.transform = .identity
                self.menuPortrait.transform = .identity
                self.caption.transform = .identity
            }
            animator.startAnimation()
            previewAnimator = animator
        } else {
            portraitFrame.transform = CGAffineTransform(scaleX: 1.03, y: 1.03)
            caption.transform = CGAffineTransform(translationX: 0, y: -2)
            let timing = UISpringTimingParameters(dampingRatio: 0.92, initialVelocity: .zero)
            let animator = UIViewPropertyAnimator(duration: 0.24, timingParameters: timing)
            animator.isUserInteractionEnabled = true
            animator.addAnimations {
                self.portraitFrame.transform = .identity
                self.badge.transform = .identity
                self.menuPortrait.transform = .identity
                self.caption.transform = .identity
            }
            animator.startAnimation()
            previewAnimator = animator
        }
    }

    private func updateDecision(animated: Bool = false) {
        let choice = selected.flatMap { item -> AccountAvatarCatalog.Item? in
            guard item.id == resolvedSelection?.id, item.url != currentURL else { return nil }
            return item
        }
        let current = selected.map { $0.url == currentURL } ?? false
        let ready = choice != nil && onChoose != nil && failure == nil
        let title = choice.map { String(format: avatarText("profile_avatar_use_named"), $0.name) }
        let fallback = avatarText(current ? "profile_avatar_current" : "profile_avatar_use")
        let action = failure == nil ? (title ?? fallback) : avatarText("Retry")
        let nextEnabled = ready || (failure != nil && onChoose != nil)
        let wasEnabled = useButton.isEnabled
        let wasThumbnailHidden = actionPortrait.isHidden

        useButton.isEnabled = nextEnabled
        useButton.accessibilityLabel = action
        useButton.accessibilityHint = ready ? avatarText("profile_avatar_draft_hint") : nil
        let nextTitle = traitCollection.preferredContentSizeCategory.isAccessibilityCategory && ready
            ? avatarText("profile_avatar_use") : action
        let nextTitleColor: UIColor = nextEnabled ? .white : .ppTextSecondary

        let nextHint: String?
        if failure == .preview {
            nextHint = avatarText("profile_avatar_preview_failed")
        } else if ready {
            nextHint = avatarText("profile_avatar_save_next")
        } else {
            nextHint = current && !spinner.isAnimating ? avatarText("profile_avatar_different") : nil
        }

        actionPortrait.image = ready ? resolvedSelection?.image : nil
        let targetBg: UIColor = nextEnabled ? .ppPrimary : .ppSecondarySurface

        guard animated, view.window != nil, (wasEnabled != nextEnabled || wasThumbnailHidden != (!ready) || useTitle.text != nextTitle) else {
            decisionAnimator?.stopAnimation(true)
            decisionAnimator = nil
            useTitle.text = nextTitle
            useTitle.textColor = nextTitleColor
            saveHint.text = nextHint
            saveHint.isHidden = nextHint == nil
            actionPortrait.isHidden = !ready
            actionPortrait.alpha = ready ? 1 : 0
            actionPortrait.transform = .identity
            useButton.backgroundColor = targetBg
            useButton.transform = .identity
            return
        }

        decisionAnimator?.stopAnimation(true)
        UIView.transition(with: useTitle, duration: 0.16,
                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState]) {
            self.useTitle.text = nextTitle
            self.useTitle.textColor = nextTitleColor
        }
        saveHint.text = nextHint

        if UIAccessibility.isReduceMotionEnabled {
            let animator = UIViewPropertyAnimator(duration: 0.16, curve: .easeOut) {
                self.saveHint.isHidden = nextHint == nil
                self.actionPortrait.isHidden = !ready
                self.actionPortrait.alpha = ready ? 1 : 0
                self.useButton.backgroundColor = targetBg
                self.useButton.superview?.layoutIfNeeded()
            }
            animator.isUserInteractionEnabled = true
            animator.startAnimation()
            decisionAnimator = animator
            return
        }

        if ready && wasThumbnailHidden {
            actionPortrait.alpha = 0
            actionPortrait.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
            actionPortrait.isHidden = false
        }
        let damping: CGFloat = ready ? 0.80 : 0.92
        let duration: TimeInterval = ready ? 0.30 : 0.22
        let timing = UISpringTimingParameters(dampingRatio: damping,
                                              initialVelocity: ready ? CGVector(dx: 1.2, dy: 1.2) : .zero)
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
        animator.isUserInteractionEnabled = true
        animator.addAnimations {
            self.saveHint.isHidden = nextHint == nil
            self.actionPortrait.isHidden = !ready
            self.actionPortrait.alpha = ready ? 1 : 0
            self.actionPortrait.transform = ready ? .identity : CGAffineTransform(scaleX: 0.6, y: 0.6)
            self.useButton.backgroundColor = targetBg
            self.useButton.transform = .identity
            self.useButton.superview?.layoutIfNeeded()
        }
        animator.addCompletion { [weak self] _ in
            guard let self, self.actionPortrait.isHidden else { return }
            self.actionPortrait.transform = .identity
        }
        animator.startAnimation()
        decisionAnimator = animator
    }

    @objc private func close() {
        onChoose = nil
        stopRequests()
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled)
    }

    @objc private func useAvatar() {
        guard isOwner else { close(); return }
        if failure == .catalog {
            loadGallery()
            return
        }
        if failure == .preview, let selected, let index = entries.firstIndex(where: { $0.id == selected.id }) {
            let cell = grid.cellForItem(at: IndexPath(item: index, section: 0)) as? AccountAvatarCell
            preview(selected, cell: cell)
            return
        }
        guard useButton.isEnabled, let selected, let resolvedSelection,
              selected.id == resolvedSelection.id, selected.url != currentURL,
              let callback = onChoose else { return }
        let originalOwner = owner
        onChoose = nil
        useButton.isEnabled = false
        stopRequests()
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled) {
            guard let account = Auth.auth().currentUser, account.uid == originalOwner, !account.isAnonymous else { return }
            callback(resolvedSelection.image, selected.url)
        }
    }
}
