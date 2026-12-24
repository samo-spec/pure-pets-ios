import UIKit

/// The illustration is decorative. Its resting expression comes from the alert type,
/// never from an inferred result of a tap or a partially entered code.
final class PPAlertCompanion: UIView {
    private let head = UIImageView()
    private let gaze = UIView()
    private let eyes = UIImageView()
    private let paws = UIImageView()
    private let tagBackground = UIView()
    private let symbol = UIImageView()
    private let quiet: Bool
    private var idleGaze: CGFloat = 0
    private var isCompact = false

    init(request: PPAlertRequest) {
        let hasRisk = request.choices.contains { $0.style == .destructive }
        let destructiveOnly = hasRisk && request.defaultIndex == nil
        quiet = request.type == .error || request.type == .warning || destructiveOnly
        super.init(frame: CGRect(x: 0, y: 0, width: 180, height: 120))
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        head.image = quiet ? Artwork.concerned : Artwork.neutral
        eyes.image = request.type == .success ? Artwork.happy : Artwork.open
        paws.image = Artwork.paws
        addSubview(head)
        head.addSubview(gaze)
        gaze.addSubview(eyes)
        addSubview(paws)
        addSubview(tagBackground)
        tagBackground.addSubview(symbol)

        let iconName: String
        let ink: UIColor
        switch request.type {
        case .success:
            iconName = "checkmark"
            ink = .ppSuccess
        case .warning:
            iconName = "exclamationmark"
            ink = .ppWarning
        case .error:
            iconName = "xmark"
            ink = .ppError
        case .info:
            iconName = "info"
            ink = .ppPrimary
        case .confirmation:
            iconName = destructiveOnly ? "exclamationmark" : "questionmark"
            ink = destructiveOnly ? .ppError : .ppPrimary
        case .textInput:
            iconName = destructiveOnly ? "exclamationmark" : "pencil"
            ink = destructiveOnly ? .ppError : .ppPrimary
        }

        tagBackground.backgroundColor = .ppElevatedSurface
        tagBackground.layer.cornerRadius = 21
        tagBackground.layer.shadowColor = UIColor.black.cgColor
        tagBackground.layer.shadowRadius = 5
        tagBackground.layer.shadowOffset = CGSize(width: 0, height: 2)
        tagBackground.layer.shadowOpacity = 0.14
        let configuration = UIImage.SymbolConfiguration(pointSize: 19, weight: .bold)
        symbol.image = request.icon ?? UIImage(systemName: iconName, withConfiguration: configuration)
        symbol.preferredSymbolConfiguration = configuration
        symbol.contentMode = .scaleAspectFit
        symbol.tintColor = .white
        let disc = UIView(frame: CGRect(x: 3, y: 3, width: 36, height: 36))
        disc.layer.cornerRadius = 18
        disc.backgroundColor = quiet || request.type == .success ? Self.deepInk(ink) : .ppPrimary
        tagBackground.insertSubview(disc, belowSubview: symbol)
        symbol.frame = CGRect(x: 10, y: 10, width: 22, height: 22)
        head.frame = bounds
        gaze.frame = CGRect(x: 48, y: 43, width: 84, height: 24)
        eyes.frame = gaze.bounds
        paws.frame = bounds
        tagBackground.frame = CGRect(x: 69, y: 81, width: 42, height: 42)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 4)
        layer.shadowOpacity = 0.10
        layer.shadowRadius = 4
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // PP semantic colors are intended for marks. Deepen them behind the white symbol.
    private static func deepInk(_ color: UIColor) -> UIColor {
        UIColor { traits in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            else { return .ppPressedAction }
            return UIColor(red: r * 0.55, green: g * 0.55, blue: b * 0.55, alpha: 1)
        }
    }

    func setCompact(_ compact: Bool) {
        guard compact != isCompact else { return }
        isCompact = compact
        head.isHidden = compact
        paws.isHidden = compact
        if compact { resetMotion() }
    }

    func arrive() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        tagBackground.transform = CGAffineTransform(scaleX: 0.80, y: 0.80)
        UIView.animate(withDuration: 0.26, delay: 0.04, usingSpringWithDamping: 0.78,
                       initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.tagBackground.transform = .identity
        }
        guard !isCompact, !quiet else { return }
        head.transform = CGAffineTransform(translationX: 0, y: 14).scaledBy(x: 0.94, y: 0.94)
        UIView.animate(withDuration: 0.30, delay: 0, usingSpringWithDamping: 0.78,
                       initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.head.transform = .identity
        }
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = [1, 0.08, 1]
        blink.duration = 0.18
        blink.beginTime = eyes.layer.convertTime(CACurrentMediaTime(), from: nil) + 0.40
        eyes.layer.add(blink, forKey: "arrivalBlink")
    }

    func followCode(position: Int, count: Int) {
        idleGaze = position == count ? 0 : (CGFloat(position) - CGFloat(count - 1) / 2) * 1.25
        look(towards: nil)
    }

    /// The offset is measured from the rendered button, so mirrored actions stay in sync.
    func look(towards offset: CGFloat?) {
        guard !isCompact, !UIAccessibility.isReduceMotionEnabled else { return }
        let shift = offset.map { min(1, max(-1, $0)) }
        let angle = quiet ? 0 : (shift ?? 0) * 0.09
        let transform = CGAffineTransform(translationX: 0, y: shift == nil ? 0 : 2).rotated(by: angle)
        UIView.animate(withDuration: 0.18, delay: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
            self.head.transform = transform
            self.gaze.transform = CGAffineTransform(translationX: shift.map { $0 * 3.5 } ?? self.idleGaze,
                                                     y: shift == nil ? 0 : 2)
        }
    }

    func resetMotion() {
        for view in [head, gaze, eyes, tagBackground] {
            view.layer.removeAllAnimations()
            view.transform = .identity
        }
    }
}

// The face, pupils and paws are drawn separately once. Interaction only moves those layers.
@MainActor
private enum Artwork {
    static let cream = UIColor(red: 1, green: 0.956, blue: 0.898, alpha: 1)
    static let cocoa = UIColor(red: 0.32, green: 0.23, blue: 0.255, alpha: 1)
    static let apricot = UIColor(red: 0.925, green: 0.60, blue: 0.35, alpha: 1)
    static let coral = UIColor(red: 0.93, green: 0.60, blue: 0.54, alpha: 1)
    static let pupil = UIColor(red: 0.157, green: 0.114, blue: 0.14, alpha: 1)
    static let neutral = face(concerned: false)
    static let concerned = face(concerned: true)
    static let open = eyes(happy: false)
    static let happy = eyes(happy: true)

    private static func stroke(_ context: CGContext, _ color: UIColor, _ width: CGFloat,
                               _ start: CGPoint, _ end: CGPoint, via control: CGPoint? = nil) {
        context.setStrokeColor(color.cgColor)
        context.setLineCap(.round)
        context.setLineWidth(width)
        context.move(to: start)
        if let control { context.addQuadCurve(to: end, control: control) }
        else { context.addLine(to: end) }
        context.strokePath()
    }

    private static func face(concerned: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 180, height: 120)).image { renderer in
            let c = renderer.cgContext
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            c.setFillColor(cream.cgColor)
            c.move(to: p(33, 44))
            c.addQuadCurve(to: p(36, 3), control: p(23, 1))
            c.addQuadCurve(to: p(67, 19), control: p(46, 2))
            c.addQuadCurve(to: p(113, 19), control: p(90, 11))
            c.addQuadCurve(to: p(145, 3), control: p(136, 1))
            c.addQuadCurve(to: p(147, 44), control: p(157, 4))
            c.addCurve(to: p(90, 100), control1: p(171, 92), control2: p(119, 100))
            c.addCurve(to: p(33, 44), control1: p(61, 100), control2: p(9, 92))
            c.fillPath()
            c.setFillColor(cocoa.cgColor)
            c.move(to: p(33, 44))
            c.addQuadCurve(to: p(36, 3), control: p(23, 1))
            c.addQuadCurve(to: p(67, 19), control: p(46, 2))
            c.addQuadCurve(to: p(88, 15), control: p(76, 16))
            c.addQuadCurve(to: p(78, 46), control: p(83, 25))
            c.addQuadCurve(to: p(47, 65), control: p(73, 65))
            c.addQuadCurve(to: p(27, 59), control: p(35, 64))
            c.fillPath()
            c.setFillColor(apricot.cgColor)
            c.move(to: p(95, 15))
            c.addQuadCurve(to: p(113, 19), control: p(104, 16))
            c.addQuadCurve(to: p(145, 3), control: p(136, 1))
            c.addQuadCurve(to: p(147, 44), control: p(157, 4))
            c.addQuadCurve(to: p(152, 61), control: p(152, 54))
            c.addQuadCurve(to: p(114, 61), control: p(131, 72))
            c.addQuadCurve(to: p(101, 34), control: p(103, 54))
            c.fillPath()
            for mirror in [false, true] {
                c.saveGState()
                if mirror {
                    c.translateBy(x: 180, y: 0)
                    c.scaleBy(x: -1, y: 1)
                }
                c.setFillColor(coral.cgColor)
                c.move(to: p(40, 35))
                c.addQuadCurve(to: p(41, 13), control: p(31, 5))
                c.addLine(to: p(56, 24))
                c.fillPath()
                if concerned {
                    stroke(c, cream, 3, p(56, 42), p(67, 37), via: p(62, 42))
                } else {
                    stroke(c, cream, 3, p(54, 41), p(63, 38), via: p(58, 37))
                }
                stroke(c, coral.withAlphaComponent(0.66), 5, p(46, 69), p(55, 69))
                stroke(c, cream, 2, p(37, 66), p(14, 62))
                stroke(c, cream, 2, p(40, 73), p(18, 78))
                c.restoreGState()
            }
            stroke(c, cocoa, 2.3, p(90, 65), p(90, 69))
            stroke(c, cocoa, 2.3, p(80, 70), p(90, 69), via: p(85, concerned ? 70 : 76))
            stroke(c, cocoa, 2.3, p(90, 69), p(100, 70), via: p(95, concerned ? 70 : 76))
            c.setFillColor(UIColor(red: 0.62, green: 0.30, blue: 0.31, alpha: 1).cgColor)
            c.move(to: p(85, 62))
            c.addCurve(to: p(95, 62), control1: p(85, 59), control2: p(95, 59))
            c.addQuadCurve(to: p(85, 62), control: p(90, 71))
            c.fillPath()
            c.setFillColor(UIColor.ppPrimary.cgColor)
            c.move(to: p(67, 83))
            c.addQuadCurve(to: p(113, 83), control: p(90, 90))
            c.addLine(to: p(110, 93))
            c.addLine(to: p(70, 93))
            c.fillPath()
        }
    }

    private static func eyes(happy: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 84, height: 24)).image { renderer in
            let c = renderer.cgContext
            for x: CGFloat in [14, 70] {
                if happy {
                    stroke(c, pupil, 4, CGPoint(x: x - 7, y: 13), CGPoint(x: x + 7, y: 13),
                           via: CGPoint(x: x, y: 2))
                } else {
                    c.setFillColor(pupil.cgColor)
                    c.fillEllipse(in: CGRect(x: x - 7.4, y: 3.4, width: 14.8, height: 17.2))
                    c.setFillColor(UIColor.white.cgColor)
                    c.fillEllipse(in: CGRect(x: x - 4.3, y: 6.7, width: 4.6, height: 4.6))
                }
            }
        }
    }

    static let paws = UIGraphicsImageRenderer(size: CGSize(width: 180, height: 120)).image { renderer in
        let c = renderer.cgContext
        for center: CGFloat in [40, 140] {
            c.setFillColor(cream.cgColor)
            c.fillEllipse(in: CGRect(x: center - 17, y: 79, width: 34, height: 26))
            for x in [center - 5, center + 5] {
                stroke(c, coral.withAlphaComponent(0.65), 2, CGPoint(x: x, y: 103), CGPoint(x: x, y: 97))
            }
        }
    }
}
