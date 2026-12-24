import UIKit

@MainActor
enum PPAlertStyle {
    static func font(_ size: CGFloat, _ style: UIFont.TextStyle, bold: Bool = false,
                     traits: UITraitCollection) -> UIFont {
        let family = bold ? "Beiruti-Bold" : "Beiruti-Regular"
        let base = UIFont(name: family, size: size) ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: traits)
    }

    static let riskInk = UIColor.ppDynamicColor(
        light: UIColor(red: 0.66, green: 0.14, blue: 0.13, alpha: 1),
        dark: UIColor(red: 1, green: 0.58, blue: 0.54, alpha: 1)
    )
}

final class PPAlertButton: UIButton {
    let actionStyle: PPAlertActionStyle
    var onContact: ((PPAlertButton?) -> Void)?
    private let caption = UILabel()
    private let warning = UIImageView(image: UIImage(systemName: "exclamationmark.triangle"))
    private let surface: UIColor

    init(item: PPAlertChoice, index: Int, useSurface: Bool) {
        actionStyle = item.style
        switch item.style {
        case .primary: surface = .ppPrimary
        case .destructive: surface = useSurface ? UIColor.ppError.withAlphaComponent(0.09) : .clear
        case .secondary: surface = useSurface ? .ppSecondarySurface : .clear
        case .cancel: surface = .clear
        }
        super.init(frame: .zero)
        tag = index
        semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        isPointerInteractionEnabled = true
        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityIdentifier = "pp.alert.action.\(index)"
        layer.cornerCurve = .continuous
        caption.text = item.title
        caption.numberOfLines = 0
        caption.isAccessibilityElement = false
        caption.textAlignment = .center
        caption.lineBreakMode = .byWordWrapping
        addSubview(caption)
        if actionStyle == .destructive {
            warning.contentMode = .scaleAspectFit
            warning.tintColor = PPAlertStyle.riskInk
            warning.isAccessibilityElement = false
            addSubview(warning)
        }
        applyType()
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func applyType() {
        caption.font = PPAlertStyle.font(actionStyle == .primary ? 20 : 18, .headline, bold: true, traits: traitCollection)
    }

    private var symbolSpace: CGFloat { actionStyle == .destructive ? 20 + PPSpace.sm : 0 }

    func fits(onOneLine width: CGFloat) -> Bool {
        guard let text = caption.text, let font = caption.font, !text.contains("\n") else { return false }
        let measured = (text as NSString).size(withAttributes: [.font: font])
        return ceil(measured.width) + 2 * PPSpace.md + symbolSpace <= width
    }

    private func textSize(_ width: CGFloat) -> CGSize {
        let available = max(1, width - 2 * PPSpace.md - symbolSpace)
        let measured = caption.sizeThatFits(CGSize(width: available, height: .greatestFiniteMagnitude))
        return CGSize(width: min(available, ceil(measured.width)), height: ceil(measured.height))
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let minimum: CGFloat = actionStyle == .primary ? 56 : 52
        return CGSize(width: size.width, height: max(minimum, textSize(size.width).height + 2 * PPSpace.md))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(28, bounds.height / 2)
        let size = textSize(bounds.width)
        let x = (bounds.width - size.width - symbolSpace) / 2
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        caption.frame = CGRect(x: x + (rtl ? 0 : symbolSpace), y: (bounds.height - size.height) / 2,
                               width: size.width, height: size.height)
        if actionStyle == .destructive {
            warning.frame = CGRect(x: rtl ? caption.frame.maxX + PPSpace.sm : x, y: bounds.midY - 10,
                                   width: 20, height: 20)
        }
    }

    override var isEnabled: Bool { didSet { refresh() } }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            let down = isHighlighted && isEnabled
            refresh()
            onContact?(down ? self : nil)
            guard !UIAccessibility.isReduceMotionEnabled else { transform = .identity; return }
            UIView.animate(withDuration: down ? 0.10 : 0.18, delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.transform = down ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }

    private func refresh() {
        guard isEnabled else {
            backgroundColor = .ppSecondarySurface
            caption.textColor = .ppTextSecondary
            return
        }
        if isHighlighted {
            backgroundColor = actionStyle == .primary ? .ppPressedAction : .ppSecondarySurface
        } else {
            backgroundColor = surface
        }
        switch actionStyle {
        case .primary: caption.textColor = .white
        case .destructive: caption.textColor = PPAlertStyle.riskInk
        default: caption.textColor = .ppTextPrimary
        }
    }
}

/// One native editing and accessibility owner. The six code positions are only a drawing.
final class PPAlertField: UIView, UITextFieldDelegate, UIGestureRecognizerDelegate {
    static let codeLength = 6
    let field = UITextField()
    let verification: Bool
    var onReturn: (() -> Void)?
    var onFocus: (() -> Void)?
    var onProgress: ((Int, Bool) -> Void)?
    private var slots = [UILabel]()
    private let focusRing = UIView()
    private var lastPosition: Int?
    private var updating = false

    init(input: PPAlertInput, title: String) {
        verification = input.verification
        super.init(frame: .zero)
        semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        isAccessibilityElement = false
        field.accessibilityIdentifier = "pp.alert.input"
        field.accessibilityLabel = input.placeholder.flatMap { $0.isEmpty ? nil : $0 } ?? title
        field.keyboardType = input.keyboard
        field.returnKeyType = .done
        field.isSecureTextEntry = input.secure
        field.text = input.initialText
        field.textAlignment = Language.alignmentForCurrentLanguage()
        field.tintColor = .ppAccentText
        field.textColor = .ppTextPrimary
        field.clearButtonMode = .whileEditing
        if input.secure {
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
            field.spellCheckingType = .no
        }
        if verification {
            field.textContentType = .oneTimeCode
            field.autocorrectionType = .no
            field.semanticContentAttribute = .forceLeftToRight
            field.textAlignment = .center
            field.clearButtonMode = .never
            field.textColor = .clear
            field.tintColor = .clear
            for _ in 0..<Self.codeLength {
                let digit = UILabel()
                digit.isAccessibilityElement = false
                digit.textAlignment = .center
                digit.textColor = .ppTextPrimary
                digit.adjustsFontSizeToFitWidth = true
                digit.minimumScaleFactor = 0.45
                digit.layer.cornerRadius = PPSpace.base
                digit.layer.cornerCurve = .continuous
                digit.clipsToBounds = true
                addSubview(digit)
                slots.append(digit)
            }
            field.addTarget(self, action: #selector(edited), for: .editingChanged)
            let tap = UITapGestureRecognizer(target: self, action: #selector(selectPosition(_:)))
            tap.delegate = self
            tap.cancelsTouchesInView = false
            field.addGestureRecognizer(tap)
        } else {
            backgroundColor = .ppSecondarySurface
            layer.cornerRadius = PPCorner.medium
            layer.cornerCurve = .continuous
            field.placeholder = input.placeholder
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus)))
            gestureRecognizers?.first?.cancelsTouchesInView = false
        }
        focusRing.isUserInteractionEnabled = false
        focusRing.layer.cornerCurve = .continuous
        focusRing.layer.cornerRadius = verification ? PPSpace.base : PPCorner.medium
        addSubview(focusRing)
        addSubview(field)
        field.delegate = self
        applyType()
        updateFocus(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func focus() {
        if !field.isFirstResponder { field.becomeFirstResponder() }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer is UITapGestureRecognizer
    }

    @objc private func selectPosition(_ tap: UITapGestureRecognizer) {
        let x = tap.location(in: self).x
        guard let slot = slots.indices.min(by: {
            abs(slots[$0].frame.midX - x) < abs(slots[$1].frame.midX - x)
        }) else { return }
        focus()
        // Run after UIKit has placed its caret using the invisible field's glyph widths.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.field.isFirstResponder, self.field.markedTextRange == nil else { return }
            let count = self.value.count
            self.select(from: min(count, slot), to: min(count, slot + 1))
        }
    }

    private func select(from start: Int, to end: Int) {
        guard let first = field.position(from: field.beginningOfDocument, offset: start),
              let last = field.position(from: field.beginningOfDocument, offset: end) else { return }
        field.selectedTextRange = field.textRange(from: first, to: last)
    }

    func applyType() {
        field.font = PPAlertStyle.font(18, .body, traits: traitCollection)
        let digit = UIFontMetrics(forTextStyle: .title2).scaledFont(
            for: .monospacedDigitSystemFont(ofSize: 24, weight: .semibold), compatibleWith: traitCollection)
        for label in slots { label.font = digit }
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let lineHeight = slots.first?.font.lineHeight ?? field.font?.lineHeight ?? 0
        return CGSize(width: size.width, height: max(58, ceil(lineHeight) + PPSpace.lg))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        field.frame = verification ? bounds : bounds.insetBy(dx: PPSpace.base, dy: 0)
        if verification {
            let gap = bounds.width < 300 ? PPSpace.xs : PPSpace.sm
            let width = (bounds.width - gap * CGFloat(slots.count - 1)) / CGFloat(slots.count)
            for (index, slot) in slots.enumerated() {
                slot.frame = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: bounds.height)
            }
        }
        updateFocus(animated: false)
    }

    var value: String { (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    var isReady: Bool {
        guard field.markedTextRange == nil else { return false }
        return !verification || (value.count == Self.codeLength && value == Self.digits(value))
    }

    private static func digits(_ string: String) -> String {
        var output = ""
        for scalar in string.unicodeScalars {
            switch scalar.value {
            case 48...57: output.unicodeScalars.append(scalar)
            case 0x0660...0x0669: output.append(String(scalar.value - 0x0660))
            case 0x06F0...0x06F9: output.append(String(scalar.value - 0x06F0))
            default: continue
            }
            if output.count > codeLength { break }
        }
        return output
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                   replacementString replacement: String) -> Bool {
        guard verification, textField.markedTextRange == nil, !updating else { return true }
        let current = textField.text ?? ""
        guard let span = Range(range, in: current) else { return false }
        let digits = Self.digits(replacement)
        guard replacement.isEmpty || !digits.isEmpty else { return false }
        // A complete pasted or AutoFilled code replaces any partial entry. A single
        // insertion may never evict a different digit from the end of a full code.
        let wholeCode = digits.count == Self.codeLength
        let next = wholeCode ? digits : current.replacingCharacters(in: span, with: digits)
        guard next.count <= Self.codeLength else { return false }
        if replacement == digits, next == current.replacingCharacters(in: span, with: replacement) { return true }
        let caret = wholeCode ? digits.count : range.location + digits.count
        updating = true
        textField.text = next
        select(from: caret, to: caret)
        updating = false
        textField.sendActions(for: .editingChanged)
        return false
    }

    @objc private func edited() {
        guard verification, !updating else { return }
        guard field.markedTextRange == nil else { onProgress?(0, false); return }
        updating = true
        defer { updating = false }
        let raw = field.text ?? ""
        let normalized = Self.digits(raw)
        let overflow = normalized.count > Self.codeLength
        let digits = overflow ? slots.compactMap { $0.text }.joined() : normalized
        if raw != digits {
            let selection = field.selectedTextRange
            func offset(_ position: UITextPosition?) -> Int {
                guard let position else { return digits.count }
                let index = field.offset(from: field.beginningOfDocument, to: position)
                let text = raw as NSString
                let prefix = text.substring(to: max(0, min(index, text.length)))
                return min(Self.digits(prefix).count, digits.count)
            }
            let start = offset(selection?.start)
            let end = offset(selection?.end)
            field.text = digits
            select(from: start, to: end)
        }
        let symbols = Array(digits)
        field.accessibilityValue = digits.isEmpty ? nil : symbols.map { String($0) }.joined(separator: " ")
        for (index, label) in slots.enumerated() {
            label.text = index < symbols.count ? String(symbols[index]) : nil
        }
        updateFocus(animated: true)
        onProgress?(digits.count, isReady)
    }

    func textFieldDidChangeSelection(_ textField: UITextField) {
        guard verification, !updating else { return }
        updateFocus(animated: true)
    }

    private func updateFocus(animated: Bool) {
        let focused = field.isFirstResponder
        let color: UIColor = focused ? .ppAccentText : .ppSurfaceBorder
        focusRing.layer.borderColor = color.resolvedColor(with: traitCollection).cgColor
        focusRing.layer.borderWidth = focused || traitCollection.accessibilityContrast == .high ? 2 : 1
        guard verification else { focusRing.frame = bounds; return }
        guard !slots.isEmpty else { return }
        let range = field.selectedTextRange
        let index = range.map { field.offset(from: field.beginningOfDocument, to: $0.start) } ?? value.count
        let end = range.map { field.offset(from: field.beginningOfDocument, to: $0.end) } ?? index
        let current = max(0, min(index, slots.count - 1))
        for (i, slot) in slots.enumerated() {
            slot.backgroundColor = (i >= index && i < end) ? .ppSoftRose : .ppSecondarySurface
        }
        focusRing.isHidden = !focused || (isReady && index == value.count)
        let target = slots[current].frame
        focusRing.bounds = CGRect(origin: .zero, size: target.size)
        focusRing.center = CGPoint(x: target.width / 2, y: target.height / 2)
        let position = CGAffineTransform(translationX: target.minX, y: target.minY)
        if animated, lastPosition != current, !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.16, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
                self.focusRing.transform = position
            }
        } else {
            focusRing.transform = position
        }
        lastPosition = current
    }

    func resetMotion() {
        focusRing.layer.removeAllAnimations()
        updateFocus(animated: false)
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        updateFocus(animated: false)
        onFocus?()
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        updateFocus(animated: false)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if isReady { onReturn?() }
        return false
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateFocus(animated: false)
    }
}
