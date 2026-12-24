import UIKit

/// Stable viewport between the safe top and the keyboard. Keep the controls fixed
/// as long as the message and focused input still have room to be read.
final class PPAlertSurface: UIView, UIGestureRecognizerDelegate {
    private let request: PPAlertRequest
    private let stage = UIView()
    private let paper = UIView()
    private let wash = CAGradientLayer()
    private let scroll = UIScrollView()
    private let title = UILabel()
    private let message = UILabel()
    private let actions = UIView()
    private let separator = UIView()
    private let companion: PPAlertCompanion
    private let input: PPAlertField?
    private var buttons = [PPAlertButton]()
    private var lastViewport = CGSize.zero
    private var pan: UIPanGestureRecognizer?
    private var bottomAligned = false
    private var canDrag = false
    private var isDragging = false
    private var dismissing = false
    var onChoice: ((Int) -> Void)?
    var onDefault: (() -> Void)?
    var onCancel: (() -> Void)?
    var onPull: ((CGFloat) -> Void)?
    var ready = false

    init(request: PPAlertRequest) {
        self.request = request
        self.companion = PPAlertCompanion(request: request)
        self.input = request.input.map { PPAlertField(input: $0, title: request.title) }
        super.init(frame: .zero)
        semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        addSubview(stage)
        stage.addSubview(paper)
        stage.addSubview(companion)
        paper.backgroundColor = .ppElevatedSurface
        paper.layer.cornerCurve = .continuous
        paper.clipsToBounds = true
        paper.layer.addSublayer(wash)
        paper.addSubview(scroll)
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = false
        scroll.scrollsToTop = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(title)
        scroll.addSubview(message)
        title.text = request.title
        title.accessibilityIdentifier = "pp.alert.title"
        title.accessibilityTraits.insert(.header)
        title.textColor = .ppTextPrimary
        message.text = request.subtitle
        message.accessibilityIdentifier = "pp.alert.message"
        for label in [title, message] {
            label.numberOfLines = 0
            label.textAlignment = .center
            label.isHidden = label.text?.isEmpty != false
            label.lineBreakMode = .byWordWrapping
            label.semanticContentAttribute = semanticContentAttribute
        }

        paper.addSubview(actions)
        separator.backgroundColor = .ppSeparator
        separator.isAccessibilityElement = false
        actions.addSubview(separator)
        for (index, item) in request.choices.enumerated() {
            let button = PPAlertButton(item: item, index: index,
                                       useSurface: request.isSheet || request.defaultIndex == nil)
            button.onContact = { [weak self] touched in
                guard let self, self.ready else { return }
                self.companion.look(towards: touched.map {
                    ($0.center.x / max(1, self.actions.bounds.width) - 0.5) * 2
                })
            }
            button.addTarget(self, action: #selector(selected(_:)), for: .touchUpInside)
            actions.addSubview(button)
            buttons.append(button)
        }

        if let input {
            scroll.addSubview(input)
            input.onFocus = { [weak self] in self?.revealField() }
            input.onReturn = { [weak self] in self?.onDefault?() }
            if input.verification, let index = request.defaultIndex {
                buttons[index].isEnabled = false
                input.onProgress = { [weak self] count, complete in
                    guard let self else { return }
                    self.companion.followCode(position: count, count: PPAlertField.codeLength)
                    let button = self.buttons[index]
                    guard button.isEnabled != complete else { return }
                    if UIAccessibility.isReduceMotionEnabled {
                        button.isEnabled = complete
                    } else {
                        UIView.transition(with: button, duration: 0.16,
                                          options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState],
                                          animations: { button.isEnabled = complete })
                    }
                }
            }
        }
        if request.isSheet && request.cancelIndex != nil {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
            recognizer.delegate = self
            stage.addGestureRecognizer(recognizer)
            pan = recognizer
        }
        restyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func restyle() {
        title.font = PPAlertStyle.font(28, .title1, bold: true, traits: traitCollection)
        message.font = PPAlertStyle.font(18, .body, traits: traitCollection)
        let highContrast = traitCollection.accessibilityContrast == .high
        message.textColor = highContrast ? .ppTextPrimary : .ppTextSecondary
        buttons.forEach { $0.applyType() }
        input?.applyType()
        let accent = UIColor.ppAccentText.resolvedColor(with: traitCollection)
        wash.colors = [accent.withAlphaComponent(highContrast ? 0 : 0.07).cgColor,
                       accent.withAlphaComponent(0).cgColor]
        setNeedsLayout()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        restyle()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        stage.frame.contains(point)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !dismissing, bounds.width > 0, bounds.height > 0 else { return }
        let isPhone = traitCollection.userInterfaceIdiom == .phone
        let dock = isPhone && traitCollection.horizontalSizeClass != .regular && bounds.width < 560
        let width = dock ? bounds.width : min(440, max(1, bounds.width - PPSpace.xxl))
        let padding = width < 350 ? PPSpace.base : PPSpace.lg
        let inner = max(1, width - padding * 2)
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let actionHeight = arrangeButtons(width: inner, large: large)
        var copyHeight: CGFloat = 0
        for label in [title, message] where !label.isHidden {
            if copyHeight > 0 { copyHeight += PPSpace.sm }
            let size = label.sizeThatFits(CGSize(width: inner, height: .greatestFiniteMagnitude))
            label.frame = CGRect(x: padding, y: copyHeight, width: inner, height: ceil(size.height))
            copyHeight = label.frame.maxY
        }
        let previousInputFrame = input?.frame
        if let input {
            if copyHeight > 0 { copyHeight += PPSpace.lg }
            let height = input.sizeThatFits(CGSize(width: inner, height: 0)).height
            input.frame = CGRect(x: padding, y: copyHeight, width: inner, height: height)
            copyHeight = input.frame.maxY
        }

        // The keyboard guide rests at the safe bottom when the keyboard is hidden.
        let safeBottom = superview?.safeAreaInsets.bottom ?? 0
        let gap = (superview?.bounds.maxY ?? frame.maxY) - frame.maxY
        let extensionHeight: CGFloat = dock && gap <= safeBottom + 1 ? max(0, gap) : 0
        let bottom = dock ? PPSpace.md : PPSpace.base
        let spacing = copyHeight > 0 ? PPSpace.lg : 0
        let content = copyHeight + spacing + actionHeight
        // Shrink the artwork first so a number pad can arrive without replacing
        // the companion on a nearly full screen. Text and hit targets keep their size.
        let artSpace = bounds.height - content - bottom - 46
        let compact = large || artSpace < 60
        let artScale: CGFloat = compact ? 1 : min(1, artSpace / 90)
        let crown: CGFloat = compact ? 20 : 90 * artScale
        let top: CGFloat = compact ? 34 : 46
        let visible = max(1, bounds.height - crown - top - bottom)
        let used = min(content, visible)
        let height = crown + top + used + bottom + extensionHeight
        let originY = dock ? bounds.height + extensionHeight - height : (bounds.height - height) * 0.5
        bottomAligned = dock
        canDrag = dock && request.isSheet && request.cancelIndex != nil
        if isDragging && lastViewport != bounds.size { endDrag(animated: false) }
        lastViewport = bounds.size

        // Set bounds and center, never a transformed frame during a spring or an interactive pull.
        stage.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        stage.center = CGPoint(x: bounds.midX, y: originY + height * 0.5)
        paper.frame = CGRect(x: 0, y: crown, width: width, height: height - crown)
        paper.layer.maskedCorners = dock ? [.layerMinXMinYCorner, .layerMaxXMinYCorner] :
            [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        paper.layer.cornerRadius = compact ? PPCorner.card : PPCorner.large
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wash.frame = CGRect(x: 0, y: 0, width: width, height: min(130, paper.bounds.height))
        CATransaction.commit()
        companion.setCompact(compact)
        companion.transform = CGAffineTransform(scaleX: artScale, y: artScale)
        companion.center = CGPoint(x: width / 2, y: crown - 30 * artScale)

        // On very short viewports one continuous scroll is safer than two competing scroll areas.
        let fixed = content <= visible || visible - actionHeight - spacing >= max(108, (input?.bounds.height ?? 0) + 24)
        let owner: UIView = fixed ? paper : scroll
        if actions.superview !== owner { owner.addSubview(actions) }
        let viewport = fixed ? max(0, used - actionHeight - spacing) : used
        let previous = scroll.bounds.size
        scroll.frame = CGRect(x: 0, y: top, width: width, height: viewport)
        scroll.contentSize = CGSize(width: width, height: fixed ? copyHeight : content)
        scroll.isScrollEnabled = scroll.contentSize.height > viewport
        actions.frame = CGRect(x: padding, y: fixed ? top + viewport + spacing : copyHeight + spacing,
                               width: inner, height: actionHeight)
        if input?.field.isFirstResponder == true,
           previous != scroll.bounds.size || previousInputFrame != input?.frame {
            revealField()
        }
    }

    private func arrangeButtons(width: CGFloat, large: Bool) -> CGFloat {
        let normal = buttons.filter { $0.actionStyle != .cancel }
        let cancels = buttons.filter { $0.actionStyle == .cancel }
        var ordered = normal + cancels
        let half = (width - PPSpace.sm) / 2
        let threeChoices = !request.isSheet && normal.count == 2 && normal.first?.actionStyle == .primary && cancels.count == 1
        // Keep the safe alternative beside or immediately after the primary choice,
        // including when the label lengths force all actions onto their own rows.
        if threeChoices && normal[1].actionStyle == .destructive { ordered.swapAt(1, 2) }
        let pair = threeChoices && !large && ordered.dropFirst().allSatisfy { $0.fits(onOneLine: half) }

        var y: CGFloat = 0
        func place(_ button: PPAlertButton, x: CGFloat, width: CGFloat, height: CGFloat) {
            button.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            button.center = CGPoint(x: x + width / 2, y: y + height / 2)
        }
        separator.isHidden = !pair
        for (index, button) in ordered.enumerated() {
            if index > 0 { y += PPSpace.sm }
            if pair && index == 1 {
                let trailing = ordered[2]
                let height = max(button.sizeThatFits(CGSize(width: half, height: 0)).height,
                                 trailing.sizeThatFits(CGSize(width: half, height: 0)).height)
                let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
                place(button, x: rtl ? width - half : 0, width: half, height: height)
                place(trailing, x: rtl ? 0 : width - half, width: half, height: height)
                separator.frame = CGRect(x: width / 2, y: y + (height - 24) / 2, width: 1, height: 24)
                y += height
                break
            }
            let height = button.sizeThatFits(CGSize(width: width, height: 0)).height
            place(button, x: 0, width: width, height: height)
            y += height
        }
        actions.accessibilityElements = ordered
        return y
    }

    private func revealField() {
        guard let input, scroll.bounds.height > 0 else { return }
        scroll.scrollRectToVisible(input.frame.insetBy(dx: 0, dy: -PPSpace.sm), animated: false)
    }

    var initialFocus: UIView? {
        if !title.isHidden { return title }
        if !message.isHidden { return message }
        if let input { return input.field }
        return buttons.first
    }

    var text: String { input?.value ?? "" }
    var composing: Bool { input?.field.markedTextRange != nil }

    func canActivate(_ index: Int) -> Bool {
        guard buttons.indices.contains(index), buttons[index].isEnabled else { return false }
        return buttons[index].actionStyle == .cancel || (input?.isReady ?? true)
    }

    func focusField() -> Bool { input?.field.becomeFirstResponder() ?? false }

    @objc private func selected(_ sender: PPAlertButton) {
        guard ready, !isDragging else { return }
        onChoice?(sender.tag)
    }

    func prepareEntrance() {
        stage.alpha = 0
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        stage.transform = bottomAligned
            ? CGAffineTransform(translationX: 0, y: stage.bounds.height + PPSpace.base)
            : CGAffineTransform(translationX: 0, y: PPSpace.lg).scaledBy(x: 0.94, y: 0.94)
        companion.arrive()
    }

    func appear() {
        stage.transform = .identity
        stage.alpha = 1
    }

    func beginDismissal() {
        ready = false
        dismissing = true
    }

    func disappear() {
        stage.alpha = 0
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let offset = bottomAligned ? stage.bounds.height + PPSpace.base : PPSpace.md
        stage.transform = CGAffineTransform(translationX: 0, y: offset)
    }

    func resetMotion() {
        companion.resetMotion()
        input?.resetMotion()
        if isDragging { endDrag(animated: false) }
        for button in buttons {
            button.layer.removeAllAnimations()
            button.transform = .identity
        }
    }

    @objc private func drag(_ recognizer: UIPanGestureRecognizer) {
        guard ready, canDrag else { return }
        let dy = max(0, recognizer.translation(in: self).y)
        switch recognizer.state {
        case .began:
            isDragging = true
        case .changed:
            guard isDragging else { return }
            if !UIAccessibility.isReduceMotionEnabled {
                stage.transform = CGAffineTransform(translationX: 0, y: dy)
            }
            onPull?(min(1, dy / 220))
        case .ended:
            guard isDragging else { return }
            if dy > 88 || (dy > 12 && recognizer.velocity(in: self).y > 720) {
                isDragging = false
                onCancel?()
            } else {
                endDrag(animated: true)
            }
        case .cancelled, .failed:
            endDrag(animated: true)
        default: break
        }
    }

    private func endDrag(animated: Bool) {
        isDragging = false
        let restore: () -> Void = {
            self.stage.transform = CGAffineTransform.identity
            self.onPull?(0)
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.26, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: restore)
        } else {
            restore()
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan, gestureRecognizer === pan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let velocity = pan.velocity(in: self)
        return ready && canDrag && velocity.y > abs(velocity.x) && scroll.contentOffset.y <= 0
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // A drag starting on a choice must never be interpreted as an outside cancel.
        guard let view = touch.view, !view.isDescendant(of: actions) else { return false }
        return !view.isDescendant(of: scroll) || !scroll.isScrollEnabled
    }
}
