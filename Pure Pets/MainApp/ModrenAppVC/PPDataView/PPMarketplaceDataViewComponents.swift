import SwiftUI
import Combine
import UIKit

@available(iOS 15.0, *)
extension Color {
    static var ppMarketplaceTextPrimary: Color {
        Color(uiColor: UIColor(named: "PrimaryTextColor") ?? .label)
    }

    static var ppMarketplaceTextSecondary: Color {
        Color(uiColor: UIColor(named: "SecondaryTextColor") ?? .secondaryLabel)
    }

    static var ppMarketplaceSurface: Color {
        Color(uiColor: UIColor(named: "AppForegroundColor") ?? .secondarySystemBackground)
    }

    static var ppMarketplaceCanvas: Color {
        Color(uiColor: .systemBackground)
    }

    static var ppMarketplaceSeparator: Color {
        Color(uiColor: .separator)
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceAtmosphere: View {
    let accent: UIColor
    let usesBrandAccent: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .top) {
            WorldGlassBackground(
                tint: usesBrandAccent ? .worldGlassBerry : Color(accent),
                isFaded: true
            )

            if !reduceTransparency && contrast != .increased {
                LinearGradient(
                    stops: [
                        .init(
                            color: Color(uiColor: accent).opacity(colorScheme == .dark ? 0.13 : 0.065),
                            location: 0.0
                        ),
                        .init(
                            color: Color(uiColor: accent).opacity(colorScheme == .dark ? 0.05 : 0.025),
                            location: 0.45
                        ),
                        .init(color: Color.clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 280)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Top Deck Metrics & Field Geometry

@available(iOS 15.0, *)
enum PPMarketplaceTopDeckMetrics {
    /// Radius of the center X half-circle container for the current category icon (0 = clean straight separator).
    static let halfCircleRadius: CGFloat = 0.0
    /// Vertical amplitude of the organic wave bottom contour (retained for backward compatibility).
    static let waveDepth: CGFloat = 10.0
    /// Depth of the living horizon where the results canvas rises into the top deck.
    static let horizonDepth: CGFloat = 16.0
    /// Stroke width for the semantic accent carried by the horizon.
    static let separatorStrokeWidth: CGFloat = 1.5
    /// High-contrast accessible stroke width.
    static let separatorStrokeIncreasedContrastWidth: CGFloat = 2.0
    /// Keeps every dock control clear of the highest point of the horizon.
    static let dockBottomPadding: CGFloat = 18.0
}

/// A semantic-trailing focus bay behind the marketplace action side. The
/// shape mirrors as geometry rather than relying on an image transform, so its
/// visual reading order remains intentional in Arabic and English.
@available(iOS 15.0, *)
struct PPMarketplaceTopDeckFocusFieldShape: Shape {
    var isRightToLeft: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }

        func semanticX(_ progress: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, progress))
            return isRightToLeft
                ? rect.maxX - (rect.width * clamped)
                : rect.minX + (rect.width * clamped)
        }

        path.move(to: CGPoint(x: semanticX(0.46), y: rect.minY))
        path.addCurve(
            to: CGPoint(x: semanticX(0.64), y: rect.minY + (rect.height * 0.34)),
            control1: CGPoint(x: semanticX(0.50), y: rect.minY + (rect.height * 0.10)),
            control2: CGPoint(x: semanticX(0.69), y: rect.minY + (rect.height * 0.20))
        )
        path.addCurve(
            to: CGPoint(x: semanticX(0.54), y: rect.minY + (rect.height * 0.76)),
            control1: CGPoint(x: semanticX(0.58), y: rect.minY + (rect.height * 0.49)),
            control2: CGPoint(x: semanticX(0.48), y: rect.minY + (rect.height * 0.60))
        )
        path.addCurve(
            to: CGPoint(x: semanticX(0.68), y: rect.maxY),
            control1: CGPoint(x: semanticX(0.60), y: rect.minY + (rect.height * 0.88)),
            control2: CGPoint(x: semanticX(0.65), y: rect.minY + (rect.height * 0.94))
        )
        path.addLine(to: CGPoint(x: semanticX(1), y: rect.maxY))
        path.addLine(to: CGPoint(x: semanticX(1), y: rect.minY))
        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceDeckHorizonGeometry {
    static func linePath(
        in rect: CGRect,
        isRightToLeft: Bool,
        depth: CGFloat
    ) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }

        let resolvedDepth = min(max(0, depth), rect.height)

        func semanticPoint(_ progress: CGFloat, lift: CGFloat) -> CGPoint {
            let clampedProgress = min(1, max(0, progress))
            let x = isRightToLeft
                ? rect.maxX - (rect.width * clampedProgress)
                : rect.minX + (rect.width * clampedProgress)
            return CGPoint(
                x: x,
                y: rect.maxY - (resolvedDepth * min(1, max(0, lift)))
            )
        }

        path.move(to: semanticPoint(0, lift: 0.78))
        path.addCurve(
            to: semanticPoint(0.44, lift: 0.32),
            control1: semanticPoint(0.12, lift: 0.84),
            control2: semanticPoint(0.29, lift: 0.26)
        )
        path.addCurve(
            to: semanticPoint(1, lift: 0.56),
            control1: semanticPoint(0.68, lift: 0.40),
            control2: semanticPoint(0.88, lift: 0.62)
        )
        return path
    }

    static func endpoint(
        progress: CGFloat,
        lift: CGFloat,
        in rect: CGRect,
        isRightToLeft: Bool,
        depth: CGFloat
    ) -> CGPoint {
        let resolvedDepth = min(max(0, depth), rect.height)
        let clampedProgress = min(1, max(0, progress))
        let x = isRightToLeft
            ? rect.maxX - (rect.width * clampedProgress)
            : rect.minX + (rect.width * clampedProgress)
        return CGPoint(
            x: x,
            y: rect.maxY - (resolvedDepth * min(1, max(0, lift)))
        )
    }
}

/// The single authored boundary between browse controls and marketplace
/// results. Its path is traversed from semantic leading to semantic trailing,
/// allowing the accent signal to follow each language's reading direction.
@available(iOS 15.0, *)
struct PPMarketplaceDeckHorizonShape: Shape {
    var isRightToLeft: Bool
    var depth: CGFloat = PPMarketplaceTopDeckMetrics.horizonDepth

    func path(in rect: CGRect) -> Path {
        PPMarketplaceDeckHorizonGeometry.linePath(
            in: rect,
            isRightToLeft: isRightToLeft,
            depth: depth
        )
    }
}

/// Opaque results-canvas underlay below the horizon. This prevents cards or
/// scrolling content from bleeding into the pinned deck while preserving the
/// spatial impression that results rise toward the controls.
@available(iOS 15.0, *)
struct PPMarketplaceDeckHorizonBandShape: Shape {
    var isRightToLeft: Bool
    var depth: CGFloat = PPMarketplaceTopDeckMetrics.horizonDepth

    func path(in rect: CGRect) -> Path {
        var path = PPMarketplaceDeckHorizonGeometry.linePath(
            in: rect,
            isRightToLeft: isRightToLeft,
            depth: depth
        )
        guard rect.width > 0, rect.height > 0 else { return path }

        let trailing = PPMarketplaceDeckHorizonGeometry.endpoint(
            progress: 1,
            lift: 0.56,
            in: rect,
            isRightToLeft: isRightToLeft,
            depth: depth
        )
        let leading = PPMarketplaceDeckHorizonGeometry.endpoint(
            progress: 0,
            lift: 0.78,
            in: rect,
            isRightToLeft: isRightToLeft,
            depth: depth
        )
        path.addLine(to: CGPoint(x: trailing.x, y: rect.maxY))
        path.addLine(to: CGPoint(x: leading.x, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceTopDeckWaveShape: Shape {
    var isRightToLeft: Bool = true
    var waveDepth: CGFloat = PPMarketplaceTopDeckMetrics.waveDepth

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let baseY = max(0, height - waveDepth)

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: width, y: 0))

        if isRightToLeft {
            // Line down right edge to wave end
            path.addLine(to: CGPoint(x: width, y: baseY + (waveDepth * 0.25)))

            // Right curve to central crest
            path.addCurve(
                to: CGPoint(x: width * 0.60, y: baseY + (waveDepth * 0.30)),
                control1: CGPoint(x: width * 0.88, y: baseY + (waveDepth * 0.95)),
                control2: CGPoint(x: width * 0.76, y: baseY + (waveDepth * 0.65))
            )

            // Crest curve to left edge
            path.addCurve(
                to: CGPoint(x: 0, y: baseY),
                control1: CGPoint(x: width * 0.35, y: baseY + (waveDepth * 0.90)),
                control2: CGPoint(x: width * 0.18, y: baseY + (waveDepth * 0.95))
            )

            // Up left edge to top
            path.addLine(to: CGPoint(x: 0, y: 0))
        } else {
            // LTR mirrored
            path.addLine(to: CGPoint(x: width, y: baseY))

            path.addCurve(
                to: CGPoint(x: width * 0.40, y: baseY + (waveDepth * 0.30)),
                control1: CGPoint(x: width * 0.82, y: baseY + (waveDepth * 0.95)),
                control2: CGPoint(x: width * 0.65, y: baseY + (waveDepth * 0.90))
            )

            path.addCurve(
                to: CGPoint(x: 0, y: baseY + (waveDepth * 0.25)),
                control1: CGPoint(x: width * 0.24, y: baseY + (waveDepth * 0.65)),
                control2: CGPoint(x: width * 0.12, y: baseY + (waveDepth * 0.95))
            )

            path.addLine(to: CGPoint(x: 0, y: 0))
        }

        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceWaveSeparatorLine: Shape {
    var isRightToLeft: Bool = true
    var waveDepth: CGFloat = PPMarketplaceTopDeckMetrics.waveDepth
    var time: TimeInterval = 0.0

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        guard width > 0, height > 0 else { return path }

        let baseY = max(0, height - waveDepth)
        let segments = 48
        let dx = width / CGFloat(segments)

        var points: [CGPoint] = []
        points.reserveCapacity(segments + 1)

        let direction: CGFloat = isRightToLeft ? 1.0 : -1.0

        for i in 0...segments {
            let x = CGFloat(i) * dx
            let rawU = x / width
            let u = isRightToLeft ? rawU : (1.0 - rawU)

            // Progressive traveling wave harmonics (authentic liquid wave physics)
            let phase1 = (u * 1.35 * .pi * 2.0) + (direction * CGFloat(time) * 1.40)
            let phase2 = (u * 2.70 * .pi * 2.0) - (direction * CGFloat(time) * 0.90) + 1.2
            let phase3 = (u * 0.85 * .pi * 2.0) + (direction * CGFloat(time) * 0.55) + 2.4

            // Boundary envelope anchoring edges cleanly while permitting natural fluid motion across dock
            let envelope = 0.35 + (0.65 * sin(rawU * .pi))

            let baseDip = sin(rawU * .pi) * (waveDepth * 0.58)
            let wave1 = sin(phase1) * (waveDepth * 0.18)
            let wave2 = cos(phase2) * (waveDepth * 0.08)
            let wave3 = sin(phase3) * (waveDepth * 0.05)

            let totalWaveMotion = (wave1 + wave2 + wave3) * envelope
            let y = baseY + baseDip + totalWaveMotion
            points.append(CGPoint(x: x, y: y))
        }

        guard let first = points.first else { return path }
        path.move(to: first)

        for i in 1..<points.count {
            let p0 = points[i - 1]
            let p1 = points[i]
            let mid = CGPoint(x: (p0.x + p1.x) / 2.0, y: (p0.y + p1.y) / 2.0)
            path.addQuadCurve(to: mid, control: p0)
        }

        if let last = points.last {
            path.addLine(to: last)
        }

        return path
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceTopDeckStraightShape: Shape {
    var halfCircleRadius: CGFloat = PPMarketplaceTopDeckMetrics.halfCircleRadius

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        guard width > 0, height > 0 else { return path }

        let r = min(halfCircleRadius, min(width / 4.0, height))
        guard r > 0 else {
            path.addRect(rect)
            return path
        }
        let baseY = max(0, height - r)
        let midX = width / 2.0

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: width, y: 0))
        path.addLine(to: CGPoint(x: width, y: baseY))
        path.addLine(to: CGPoint(x: midX + r, y: baseY))

        // Center X downward half circle (right to left through bottom)
        path.addArc(
            center: CGPoint(x: midX, y: baseY),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(180),
            clockwise: false
        )

        path.addLine(to: CGPoint(x: 0, y: baseY))
        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceDeckSeparatorShape: Shape {
    var halfCircleRadius: CGFloat = PPMarketplaceTopDeckMetrics.halfCircleRadius

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        guard width > 0, height > 0 else { return path }

        let r = min(halfCircleRadius, min(width / 4.0, height))
        guard r > 0 else {
            path.move(to: CGPoint(x: 0, y: height))
            path.addLine(to: CGPoint(x: width, y: height))
            return path
        }
        let baseY = max(0, height - r)
        let midX = width / 2.0

        path.move(to: CGPoint(x: 0, y: baseY))
        path.addLine(to: CGPoint(x: midX - r, y: baseY))

        // Center X downward half circle (left to right through bottom)
        path.addArc(
            center: CGPoint(x: midX, y: baseY),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: true
        )

        path.addLine(to: CGPoint(x: width, y: baseY))
        return path
    }
}

// MARK: - Top Deck Background Views

@available(iOS 15.0, *)
struct PPMarketplaceTopDeckBackground: View {
    var accent: Color = Color.ppPrimary
    var isRightToLeft: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        // One opaque paper-like field. Horizontal tonal stops stay consistent
        // across the differently sized expanded canopy and pinned dock.
        Color.ppSurface
            .overlay {
                if !reduceTransparency && contrast != .increased {
                    LinearGradient(
                        stops: [
                            .init(color: accent.opacity(colorScheme == .dark ? 0.12 : 0.065), location: 0),
                            .init(color: accent.opacity(colorScheme == .dark ? 0.045 : 0.022), location: 0.48),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Only the seam consumes this scroll coordinate. Keep physical offsets intact
/// for scrolling, restoration, the pinned dock and accessibility.
enum PPMarketplaceScrollGeometry {
    static let maximumHeroHeight: CGFloat = 420
    static let underflowDistance: CGFloat = 34

    static func seamMinY(_ minY: CGFloat) -> CGFloat {
        // All seam channels have saturated beyond the tallest possible hero.
        max(minY, -(maximumHeroHeight + underflowDistance))
    }

    static func replacementFloor(content: CGFloat, viewport: CGFloat) -> CGFloat {
        min(max(content, viewport), viewport + 300)
    }
}

/// Read-only projection of the seam's actual pin state. The deck observes
/// only this boolean rather than invalidating its controls on scroll frames.
@available(iOS 15.0, *)
@MainActor
final class PPMarketplaceDockPinState: ObservableObject {
    @Published private(set) var isPinned = false

    fileprivate func update(_ pinned: Bool) {
        guard isPinned != pinned else { return }
        isPinned = pinned
    }
}

@available(iOS 15.0, *)
@MainActor
final class PPMarketplaceSeamDriver: ObservableObject {
    private struct ScrollProgress: Equatable {
        var collapse: CGFloat = 0
        var underflow: CGFloat = 0
        var overscroll: CGFloat = 0
        var isDockPinned = false
    }
    @Published private var progress = ScrollProgress()
    let pinState = PPMarketplaceDockPinState()
    var collapseProgress: CGFloat { progress.collapse }
    var underflowProgress: CGFloat { progress.underflow }
    var overscrollStretch: CGFloat { progress.overscroll }
    var isDockPinned: Bool { progress.isDockPinned }
    @Published private(set) var pulseToken: Int = 0

    private var rawDockMinY: CGFloat = .greatestFiniteMagnitude
    private var rawStackMinY: CGFloat = 0
    private var inferredHeroHeight: CGFloat = 136
    private var pendingSchedule = false

    func update(dockMinY: CGFloat? = nil, stackMinY: CGFloat? = nil) {
        if let dockMinY, dockMinY.isFinite {
            rawDockMinY = dockMinY
        }
        if let stackMinY, stackMinY.isFinite {
            rawStackMinY = stackMinY
        }
        scheduleSync()
    }

    func resetScroll() {
        rawStackMinY = 0
        rawDockMinY = .greatestFiniteMagnitude
        if progress != ScrollProgress() { progress = ScrollProgress() }
        pinState.update(false)
    }

    func triggerPulse() {
        DispatchQueue.main.async { [weak self] in
            self?.pulseToken &+= 1
        }
    }

    private func scheduleSync() {
        guard !pendingSchedule else { return }
        pendingSchedule = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingSchedule = false

            if self.rawDockMinY.isFinite, self.rawDockMinY > 2.0 {
                let candidateHeight = self.rawDockMinY - self.rawStackMinY
                if candidateHeight >= 40, candidateHeight <= PPMarketplaceScrollGeometry.maximumHeroHeight {
                    self.inferredHeroHeight = candidateHeight
                }
            }

            let heroSpan = max(44.0, self.inferredHeroHeight)
            let travel = max(0, -self.rawStackMinY)
            // Actual pinned geometry, not a partial collapse estimate,
            // owns the exclusive back/cart handoff. A one-point tolerance
            // accounts for the top anchor and subpixel scroll coordinates.
            let pinThreshold: CGFloat = self.progress.isDockPinned ? 4 : 1
            let nextPinned = travel > 1 && self.rawDockMinY <= pinThreshold
            let nextCollapse = nextPinned ? 1 : min(max(travel / heroSpan, 0), 1)
            let nextUnderflow = min(max((travel - heroSpan) / PPMarketplaceScrollGeometry.underflowDistance, 0), 1)
            let nextOverscroll = min(max(self.rawStackMinY / 68.0, 0), 1)

            func significant(_ next: CGFloat, _ current: CGFloat) -> Bool {
                abs(next - current) > 0.008 || ((next == 0 || next == 1) && next != current)
            }
            var next = self.progress
            next.isDockPinned = nextPinned
            if significant(nextCollapse, next.collapse) { next.collapse = nextCollapse }
            if significant(nextUnderflow, next.underflow) { next.underflow = nextUnderflow }
            if significant(nextOverscroll, next.overscroll) { next.overscroll = nextOverscroll }
            if next != self.progress { self.progress = next }
            self.pinState.update(nextPinned)
        }
    }
}

@available(iOS 15.0, *)
private enum PPMarketplaceLivingApertureGeometry {
    static func amplitude(
        underflow: CGFloat,
        overscroll: CGFloat,
        increasedContrast: Bool
    ) -> CGFloat {
        increasedContrast
            ? 4.0
            : max(6.5, (14.0 - (6.5 * underflow)) + (6.0 * overscroll))
    }

    // Keep the edge fixed during scroll, overscroll and category changes.
    // The fill and all stroke layers use the same physical baseline.
    static func seamY(in rect: CGRect) -> CGFloat {
        max(rect.minY, rect.maxY - 0.5)
    }

    static func archPath(
        in rect: CGRect,
        isRightToLeft: Bool,
        amplitude: CGFloat,
        phaseShift: CGFloat = 0
    ) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        let leadingX = isRightToLeft ? rect.maxX : rect.minX
        let trailingX = isRightToLeft ? rect.minX : rect.maxX
        let y = seamY(in: rect)
        path.move(to: CGPoint(x: leadingX, y: y))
        path.addLine(to: CGPoint(x: trailingX, y: y))
        return path
    }

    static func canopyPath(
        in rect: CGRect,
        isRightToLeft: Bool,
        amplitude: CGFloat,
        phaseShift: CGFloat = 0
    ) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        let leadingX = isRightToLeft ? rect.maxX : rect.minX
        let trailingX = isRightToLeft ? rect.minX : rect.maxX
        let y = seamY(in: rect)
        path.move(to: CGPoint(x: leadingX, y: rect.minY))
        path.addLine(to: CGPoint(x: leadingX, y: y))
        path.addLine(to: CGPoint(x: trailingX, y: y))
        path.addLine(to: CGPoint(x: trailingX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceLivingApertureStrokeShape: Shape {
    var isRightToLeft: Bool
    var amplitude: CGFloat
    var phaseShift: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(amplitude, phaseShift) }
        set {
            amplitude = newValue.first
            phaseShift = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        PPMarketplaceLivingApertureGeometry.archPath(
            in: rect,
            isRightToLeft: isRightToLeft,
            amplitude: amplitude,
            phaseShift: phaseShift
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceLivingApertureCanopyShape: Shape {
    var isRightToLeft: Bool
    var amplitude: CGFloat
    var phaseShift: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(amplitude, phaseShift) }
        set {
            amplitude = newValue.first
            phaseShift = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        PPMarketplaceLivingApertureGeometry.canopyPath(
            in: rect,
            isRightToLeft: isRightToLeft,
            amplitude: amplitude,
            phaseShift: phaseShift
        )
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceTopDeckCanopyView: View {
    let isRightToLeft: Bool
    @ObservedObject var seamDriver: PPMarketplaceSeamDriver

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let isIncreasedContrast = contrast == .increased
        let amplitude = PPMarketplaceLivingApertureGeometry.amplitude(
            underflow: seamDriver.underflowProgress,
            overscroll: seamDriver.overscrollStretch,
            increasedContrast: isIncreasedContrast
        )

        PPMarketplaceBagStyle.paper
            .clipShape(
                PPMarketplaceLivingApertureCanopyShape(
                    isRightToLeft: isRightToLeft,
                    amplitude: amplitude
                )
            )
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceCurrentDockBackground: View {
    let isPinned: Bool
    let statusBarHeight: CGFloat
    let isRightToLeft: Bool
    var accent: Color = Color.ppPrimary
    var seamDriver: PPMarketplaceSeamDriver? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let seamDriver {
            PPMarketplaceLiveDockBackgroundBody(
                seamDriver: seamDriver,
                isPinned: isPinned,
                statusBarHeight: statusBarHeight,
                isRightToLeft: isRightToLeft,
                accent: accent
            )
        } else {
            PPMarketplaceLiveDockBackgroundContent(
                collapseProgress: isPinned ? 1 : 0,
                underflowProgress: isPinned ? 1 : 0,
                overscrollStretch: 0,
                pulseToken: 0,
                statusBarHeight: statusBarHeight,
                isRightToLeft: isRightToLeft,
                accent: accent
            )
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceLiveDockBackgroundBody: View {
    @ObservedObject var seamDriver: PPMarketplaceSeamDriver
    let isPinned: Bool
    let statusBarHeight: CGFloat
    let isRightToLeft: Bool
    let accent: Color

    var body: some View {
        PPMarketplaceLiveDockBackgroundContent(
            collapseProgress: max(seamDriver.collapseProgress, isPinned ? 1 : 0),
            underflowProgress: seamDriver.underflowProgress,
            overscrollStretch: seamDriver.overscrollStretch,
            pulseToken: seamDriver.pulseToken,
            statusBarHeight: statusBarHeight,
            isRightToLeft: isRightToLeft,
            accent: accent
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceLiveDockBackgroundContent: View {
    let collapseProgress: CGFloat
    let underflowProgress: CGFloat
    let overscrollStretch: CGFloat
    let pulseToken: Int
    let statusBarHeight: CGFloat
    let isRightToLeft: Bool
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulseProgress: CGFloat = 1.0
    @State private var pulseActive = false

    private var seamPulseMotionDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
            || contrast == .increased
    }

    var body: some View {
        GeometryReader { proxy in
            let isPinned = collapseProgress >= 0.92
            let topExtension = isPinned ? max(0, statusBarHeight) + PPCorner.hero : 0
            let canopyHeight = proxy.size.height + topExtension
            let amplitude = PPMarketplaceLivingApertureGeometry.amplitude(
                underflow: underflowProgress,
                overscroll: overscrollStretch,
                increasedContrast: contrast == .increased
            )
            let canopyClip = PPMarketplaceLivingApertureCanopyShape(
                isRightToLeft: isRightToLeft,
                amplitude: amplitude
            )
            let seamShape = PPMarketplaceLivingApertureStrokeShape(
                isRightToLeft: isRightToLeft,
                amplitude: amplitude
            )

            ZStack(alignment: .bottom) {
                // An opaque surface keeps moving products out of the menu labels.
                Color.ppSurface
                    .clipShape(canopyClip)

                seamShape
                    .stroke(
                        contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator.opacity(0.52),
                        lineWidth: contrast == .increased
                            ? PPMarketplaceTopDeckMetrics.separatorStrokeIncreasedContrastWidth
                            : 0.75
                    )

                if pulseActive && !seamPulseMotionDisabled && proxy.size.width > 0 {
                    let width = proxy.size.width
                    let beamWidth = max(72, min(180, width * 0.44))
                    let startX = isRightToLeft ? (width + beamWidth * 0.5) : (-beamWidth * 0.5)
                    let endX = isRightToLeft ? (-beamWidth * 0.5) : (width + beamWidth * 0.5)
                    let currentX = startX + (endX - startX) * pulseProgress
                    let fadeEnvelope = sin(min(max(pulseProgress, 0), 1) * .pi)

                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: accent.opacity(colorScheme == .dark ? 0.85 : 0.65), location: 0.45),
                            .init(color: Color.white.opacity(colorScheme == .dark ? 0.90 : 0.75), location: 0.55),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: isRightToLeft ? .trailing : .leading,
                        endPoint: isRightToLeft ? .leading : .trailing
                    )
                    .frame(width: beamWidth, height: canopyHeight)
                    .position(x: currentX, y: canopyHeight * 0.5)
                    .mask(
                        seamShape.stroke(Color.white, lineWidth: 2.0)
                    )
                    .opacity(Double(fadeEnvelope) * 0.4)
                }
            }
            .frame(width: proxy.size.width, height: canopyHeight)
            .offset(y: -topExtension)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: pulseToken) { _ in
                guard !seamPulseMotionDisabled else {
                    pulseActive = false
                    pulseProgress = 1.0
                    return
                }
                var reset = Transaction()
                reset.animation = nil
                reset.disablesAnimations = true
                withTransaction(reset) {
                    pulseProgress = 0.0
                    pulseActive = true
                }
                withAnimation(.easeOut(duration: 0.46)) {
                    pulseProgress = 1.0
                }
            }
        }
    }
}

// MARK: - Reusable Top Deck Horizon Separator

@available(iOS 15.0, *)
struct PPMarketplaceDeckHorizonSeparator: View {
    let accent: Color
    let isRightToLeft: Bool
    var depth: CGFloat = PPMarketplaceTopDeckMetrics.horizonDepth

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isBreathing = false
    @State private var wavePhase: CGFloat = 0.0

    var body: some View {
        let isIncreasedContrast = contrast == .increased
        let horizon = PPMarketplaceDeckHorizonShape(
            isRightToLeft: isRightToLeft,
            depth: depth
        )

        ZStack(alignment: .center) {
            if !isIncreasedContrast {
                // A restrained contact shadow makes the pinned boundary
                // legible without surrounding the whole header in a card.
                horizon
                    .stroke(
                        Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                    .offset(y: 1.5)

                // Living Radiant Bloom (Ambient Aura behind the line)
                if !reduceMotion {
                    horizon
                        .stroke(
                            accent.opacity(isBreathing ? (colorScheme == .dark ? 0.50 : 0.30) : (colorScheme == .dark ? 0.18 : 0.09)),
                            style: StrokeStyle(
                                lineWidth: isBreathing ? 3.4 : 1.8,
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )
                        .blur(radius: isBreathing ? 3.0 : 1.2)
                }
            }

            // A non-color keyline always carries the structural boundary.
            horizon
                .stroke(
                    baselineColor(isIncreasedContrast: isIncreasedContrast),
                    style: StrokeStyle(
                        lineWidth: isIncreasedContrast
                            ? PPMarketplaceTopDeckMetrics.separatorStrokeIncreasedContrastWidth
                            : 0.75,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )

            if !isIncreasedContrast {
                // The section accent begins at semantic leading and
                // dissolves along the locale's natural reading direction.
                horizon
                    .stroke(
                        horizonSignalGradient,
                        style: StrokeStyle(
                            lineWidth: !reduceMotion && isBreathing ? 1.65 : PPMarketplaceTopDeckMetrics.separatorStrokeWidth,
                            lineCap: .round,
                            lineJoin: .round
                        )
                    )
                    .opacity(!reduceMotion && isBreathing ? 1.0 : 0.78)

                // Dynamic Living Photon Shimmer Wave
                if !reduceMotion {
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        let height = proxy.size.height

                        if width > 0, height > 0 {
                            let beamWidth: CGFloat = max(60, min(140, width * 0.40))
                            let startX: CGFloat = isRightToLeft ? (width + beamWidth * 0.6) : (-beamWidth * 0.6)
                            let endX: CGFloat = isRightToLeft ? (-beamWidth * 0.6) : (width + beamWidth * 0.6)
                            let currentX = startX + (endX - startX) * wavePhase

                            ZStack {
                                // Photon ambient halo
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.clear, location: 0),
                                        .init(color: accent.opacity(colorScheme == .dark ? 0.70 : 0.45), location: 0.5),
                                        .init(color: Color.clear, location: 1.0)
                                    ],
                                    startPoint: isRightToLeft ? .trailing : .leading,
                                    endPoint: isRightToLeft ? .leading : .trailing
                                )
                                .frame(width: beamWidth * 1.3, height: height)
                                .position(x: currentX, y: height / 2)
                                .blur(radius: 3.5)

                                // Photon core brilliance
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.clear, location: 0),
                                        .init(color: accent.opacity(0.40), location: 0.22),
                                        .init(color: Color.white.opacity(colorScheme == .dark ? 0.95 : 0.88), location: 0.5),
                                        .init(color: accent.opacity(0.85), location: 0.72),
                                        .init(color: Color.clear, location: 1.0)
                                    ],
                                    startPoint: isRightToLeft ? .trailing : .leading,
                                    endPoint: isRightToLeft ? .leading : .trailing
                                )
                                .frame(width: beamWidth, height: height)
                                .position(x: currentX, y: height / 2)
                                .blur(radius: 0.8)
                            }
                            .mask(
                                horizon.stroke(
                                    Color.white,
                                    style: StrokeStyle(
                                        lineWidth: 2.2,
                                        lineCap: .round,
                                        lineJoin: .round
                                    )
                                )
                            )
                            .opacity(isBreathing ? 0.95 : 0.70)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(depth + 2, 16))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            if !isBreathing {
                withAnimation(
                    .easeInOut(duration: 2.6)
                        .repeatForever(autoreverses: true)
                ) {
                    isBreathing = true
                }
            }
            if wavePhase == 0 {
                withAnimation(
                    .easeInOut(duration: 3.2)
                        .repeatForever(autoreverses: false)
                ) {
                    wavePhase = 1.0
                }
            }
        }
    }

    private func baselineColor(isIncreasedContrast: Bool) -> Color {
        if isIncreasedContrast {
            return Color.ppTextPrimary
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color.ppSeparator.opacity(0.68)
    }

    private var horizonSignalGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(
                    color: accent.opacity(colorScheme == .dark ? 0.96 : 0.88),
                    location: 0
                ),
                .init(
                    color: accent.opacity(colorScheme == .dark ? 0.62 : 0.48),
                    location: 0.28
                ),
                .init(color: accent.opacity(0.14), location: 0.60),
                .init(color: Color.clear, location: 0.84),
                .init(color: Color.clear, location: 1)
            ],
            startPoint: isRightToLeft ? .trailing : .leading,
            endPoint: isRightToLeft ? .leading : .trailing
        )
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceHeroControlLayoutMetrics: Equatable {
    let spacing: CGFloat
    let searchButtonSize: CGFloat
    let categoryMinimumHeight: CGFloat
    let usesCompactHeader: Bool
}

@available(iOS 15.0, *)
enum PPMarketplaceHeroControlLayoutPolicy {
    private static let compactHeaderWidth: CGFloat = 360

    static func artworkWidth(availableWidth: CGFloat, typeSize: DynamicTypeSize) -> CGFloat {
        let stacked = availableWidth < compactHeaderWidth || typeSize >= .xLarge
        let fraction: CGFloat = typeSize.isAccessibilitySize ? 0.23 : (stacked ? 0.33 : 0.405)
        return min(184, availableWidth * fraction)
    }

    static func metrics(
        availableWidth: CGFloat,
        isAccessibilitySize: Bool,
        layoutDirection: LayoutDirection
    ) -> PPMarketplaceHeroControlLayoutMetrics {
        // The frame is symmetric. SwiftUI mirrors the leading and trailing controls.
        _ = layoutDirection
        return PPMarketplaceHeroControlLayoutMetrics(
            spacing: PPSpace.md,
            searchButtonSize: 50,
            categoryMinimumHeight: isAccessibilitySize ? 76 : 58,
            usesCompactHeader: isAccessibilitySize || availableWidth < compactHeaderWidth
        )
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceContentGeometry {
    static let mosaicOuterInset: CGFloat = 10
    // Modern cards carry their own 3pt selection inset on each side.
    // Account for both in the 12pt visible gutter, including during loading.
    static var mosaicCellSpacing: CGFloat {
        if #available(iOS 16.0, *) { return 12 - 2 * PPUniversalCardMetrics.horizontalInset }
        return 10
    }
    static let mosaicLineSpacing: CGFloat = 10

    static func mosaicColumnWidth(availableWidth: CGFloat, columnCount: Int) -> CGFloat {
        let count = max(1, columnCount)
        let usable = availableWidth - 2 * mosaicOuterInset - CGFloat(count - 1) * mosaicCellSpacing
        return max(1, usable / CGFloat(count))
    }

    static func mosaicColumnCount(
        availableWidth: CGFloat,
        horizontalSizeClass: UserInterfaceSizeClass?,
        isAccessibilitySize: Bool
    ) -> Int {
        let usableWidth = max(0, availableWidth - (mosaicOuterInset * 2))
        let minimumCardWidth = isAccessibilitySize ? usableWidth : 168
        let proposedCount = Int(
            (usableWidth + mosaicCellSpacing) /
                (max(1, minimumCardWidth) + mosaicCellSpacing)
        )
        let maximumCount = horizontalSizeClass == .regular ? 4 : 2
        return max(1, min(maximumCount, proposedCount))
    }

    static func focusHeight(isAccessibilitySize: Bool) -> CGFloat {
        isAccessibilitySize ? 820 : 536
    }

    static func listSpacing(for layout: PPMarketplaceLayout) -> CGFloat {
        layout == .showcase ? PPSpace.lg : PPSpace.md
    }
}

/// Palette shared by the market header, its pinned controls and the filter sheet.
@available(iOS 15.0, *)
enum PPMarketplaceBagStyle {
    static let paper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.188, green: 0.157, blue: 0.165, alpha: 1)
            : UIColor(red: 0.984, green: 0.937, blue: 0.875, alpha: 1)
    })
    static let berry = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.55, blue: 0.66, alpha: 1)
            : UIColor.ppPrimaryDarker.resolvedColor(with: traits)
    })
    static let action = Color(red: 0.71, green: 0.11, blue: 0.28)

    static var storefront: String {
        if #available(iOS 17.0, *) { return "storefront" }
        return "bag"
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceHeroPaper: View {
    var body: some View { PPMarketplaceBagStyle.paper }
}

@available(iOS 15.0, *)
struct PPMarketplaceHero: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let availableWidth: CGFloat
    let artWidth: CGFloat
    let showsBackControl: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let metrics = PPMarketplaceHeroControlLayoutPolicy.metrics(
            availableWidth: availableWidth,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
            layoutDirection: store.isRightToLeft ? .rightToLeft : .leftToRight
        )
        let inset = horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PPSpace.sm) {
                PPMarketplaceBackControl(isRightToLeft: store.isRightToLeft, embedded: true, action: store.goBack)
                    .frame(width: metrics.searchButtonSize, height: metrics.searchButtonSize)
                Button(action: store.beginFilterEditing) {
                    Text(PPMarketplaceText.localized("accessory_view_market_badge"))
                        .font(HomeFont.bold(20))
                        .foregroundStyle(Color.ppTextPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(store.isReplacingContext)
                .accessibilityValue(store.navigationContext.accessibilityLabel)
                .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
                .accessibilityIdentifier("pp.data.filters.smartDockedPill")
                PPMarketplaceSearchControl(store: store, embedded: true)
                    .frame(width: metrics.searchButtonSize, height: metrics.searchButtonSize)
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? inset : PPSpace.xs)
            PPMarketplaceDepartmentMenu(store: store, compact: false)
                .padding(.leading, inset)
                .padding(.trailing, artWidth + PPSpace.sm)
        }
        .accessibilityElement(children: .contain)
        .accessibilityHidden(!showsBackControl)
        .allowsHitTesting(showsBackControl)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceDepartmentMenu: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let title = PPMarketplaceText.localized(store.currentSectionDescriptor.titleKey)
        PPMenuHelper(
            items: {
                store.sections.map { section in
                    PPMenuHelperItem(
                        id: String(section.rawValue),
                        title: PPMarketplaceText.localized(section.titleKey),
                        systemImage: section.iconName,
                        isSelected: section.rawValue == store.currentSection.rawValue
                    )
                }
            },
            accessibilityLabel: PPMarketplaceText.localized("marketplace_switcher_departments"),
            accessibilityValue: title,
            accessibilityHint: PPMarketplaceText.localized("marketplace_section_select_hint"),
            accessibilityIdentifier: compact ? "pp.marketplace.sections.pinned" : "pp.marketplace.sections",
            accessibilityTraits: [.button, .header],
            onSelect: { item in
                guard let section = store.sections.first(where: { String($0.rawValue) == item.id }) else { return }
                store.selectSection(section)
            }
        ) {
            if compact {
                Image(systemName: "list.bullet")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
            } else {
                HStack(spacing: PPSpace.xs) {
                    Text(title)
                        .font(HomeFont.black(typeSize >= .xLarge ? 30 : 37))
                        .multilineTextAlignment(.leading)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        .minimumScaleFactor(0.82)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .fixedSize()
                }
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
        .disabled(store.isReplacingContext)
    }
}

/// Presentation assets follow the bridge's stable MainKinds IDs in every locale.
@available(iOS 15.0, *)
private struct PPMarketplacePetPortrait: View {
    let kindID: Int
    var isRightToLeft = false
    var isShortcut = false

    // Felt Friends belongs only to the header. The rail keeps its Home artwork.
    // Insets are pixels below the chest line / PNG height, so paws rest over
    // the edge. Right-facing portraits are already oriented for Arabic.
    private var artwork: (name: String, insetFraction: CGFloat, authoredForRTL: Bool)? {
        if kindID == 0 { return isShortcut ? nil : ("PPMarketplacePetPair", 23.0 / 501, false) }
        guard let art = HomeHeroPetArt(rawValue: kindID) else { return nil }
        switch art {
        case .bird: return ("PPMarketplacePetBird", 38.0 / 544, false)
        case .camel: return ("PPMarketplacePetCamel", 10.0 / 567, false)
        case .horse: return ("PPMarketplacePetHorse", 10.0 / 561, false)
        case .sheep: return ("PPMarketplacePetSheep", 35.0 / 528, false)
        case .cat: return ("PPMarketplacePetCat", 29.0 / 553, true)
        case .dog: return ("PPMarketplacePetDog", 31.0 / 551, false)
        case .fish: return ("PPMarketplacePetFish", 0, false)
        case .lopRabbit: return ("PPMarketplacePetLopRabbit", 26.0 / 498, false)
        case .monkey: return ("PPMarketplacePetMonkey", 38.0 / 566, false)
        case .gazelle: return ("PPMarketplacePetGazelle", 10.0 / 602, false)
        case .falcon: return ("PPMarketplacePetFalcon", 29.0 / 499, false)
        case .rabbit: return ("PPMarketplacePetRabbit", 27.0 / 599, true)
        case .hamster: return ("PPMarketplacePetHamster", 28.0 / 503, false)
        case .sugarGlider: return ("PPMarketplacePetSugarGlider", 32.0 / 513, true)
        case .turtle: return ("PPMarketplacePetTurtle", 32.0 / 450, false)
        }
    }

    private var horizontalScale: CGFloat {
        guard let artwork else { return 1 }
        if artwork.authoredForRTL {
            return isRightToLeft ? 1 : -1
        }
        return isRightToLeft ? -1 : 1
    }

    func bodyInset(height: CGFloat, displayScale: CGFloat) -> CGFloat {
        guard let artwork else { return 0 }
        return (height * artwork.insetFraction * displayScale).rounded(.up) / displayScale
    }

    var body: some View {
        Group {
            if let artwork {
                Image(decorative: artwork.name)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(x: horizontalScale, y: 1)
            } else {
                Image(systemName: "pawprint.fill")
                    .font(.title2)
                    .foregroundStyle(PPMarketplaceBagStyle.berry)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePetSwitcher: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    @Binding var expanded: Bool
    var onToggleExpanded: (() -> Void)? = nil
    let artWidth: CGFloat
    let barOverlap: CGFloat
    let availableWidth: CGFloat
    let motionDisabled: Bool

    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var breedMenuOpen = false
    @State private var displayedMainKindID: Int?

    private var portraitChangeTransition: AnyTransition {
        guard !motionDisabled else { return .identity }
        let trailingOffset: CGFloat = store.isRightToLeft ? -12 : 12
        return .asymmetric(
            insertion: .opacity
                .combined(with: .scale(scale: 0.80, anchor: .bottom))
                .combined(with: .offset(x: trailingOffset, y: 14)),
            removal: .opacity
                .combined(with: .scale(scale: 0.86, anchor: .bottom))
                .combined(with: .offset(x: -trailingOffset * 0.5, y: 10))
        )
    }

    var body: some View {
        let inset = horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
        let stacked = typeSize >= .xLarge || availableWidth < 360
        let artHeight = min(artWidth * 0.65, 102)
        let liveMainKindID = store.currentMainKindID
        let activeKindID = displayedMainKindID ?? liveMainKindID
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 0) {
                    petButton
                    breedPicker
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    petButton
                    Divider().frame(height: 16).accessibilityHidden(true)
                    breedPicker
                }
            }
        }
        .padding(.leading, inset)
        .padding(.trailing, artWidth + PPSpace.sm)
        .padding(.bottom, PPSpace.xs)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background {
            VStack(spacing: 0) {
                PPMarketplaceBagStyle.paper
                if barOverlap > 0 {
                    Color.ppSurface.frame(height: barOverlap)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button(action: togglePets) {
                ZStack(alignment: .bottom) {
                    let portrait = PPMarketplacePetPortrait(
                        kindID: activeKindID,
                        isRightToLeft: store.isRightToLeft
                    )
                    let bodyInset = portrait.bodyInset(height: artHeight, displayScale: displayScale)
                    portrait
                        .offset(y: bodyInset - barOverlap)
                        .id(activeKindID)
                        .transition(portraitChangeTransition)
                }
                .frame(width: artWidth, height: artHeight, alignment: .bottom)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.isReplacingContext)
            .accessibilityHidden(true)
            .padding(.trailing, PPSpace.xs)
            .fixedSize()
        }
        .onAppear {
            if displayedMainKindID == nil {
                displayedMainKindID = liveMainKindID
            }
        }
        .onChange(of: liveMainKindID) { nextKindID in
            guard displayedMainKindID != nextKindID else { return }
            if motionDisabled {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    displayedMainKindID = nextKindID
                }
            } else {
                withAnimation(PPMarketplaceMenuMotion.portraitChange) {
                    displayedMainKindID = nextKindID
                }
            }
        }
    }

    private func togglePets() {
        guard !store.isReplacingContext else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        if let onToggleExpanded {
            onToggleExpanded()
            return
        }
        if motionDisabled {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                expanded.toggle()
            }
        } else {
            withAnimation(PPMarketplaceMenuMotion.railVisibility) {
                expanded.toggle()
            }
        }
    }

    private var petButton: some View {
        let title = store.currentMainKindID == 0
            ? PPMarketplaceText.localized("marketplace_switcher_all_pets") : store.currentMainKindTitle
        return Button(action: togglePets) {
            pickerLabel(title, isOpen: expanded)
        }
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: motionDisabled))
        .disabled(store.isReplacingContext)
        .accessibilityLabel(PPMarketplaceText.formatted("marketplace_switcher_pet_format", title))
        .accessibilityValue(PPMarketplaceText.localized(expanded ? "marketplace_switcher_expanded" : "marketplace_switcher_collapsed"))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_switcher_pet_hint"))
        .accessibilityIdentifier("pp.marketplace.category.main-kind")
    }

    @ViewBuilder private var breedPicker: some View {
        let title = store.currentSubKindID == 0
            ? PPMarketplaceText.localized("marketplace_switcher_all_breeds") : store.currentSubKindTitle
        if store.currentMainKindID == 0 {
            // A breed needs a parent species. Keep the existing cancellable pair editor.
            Button(action: store.beginCategoryEditing) {
                pickerLabel(title, isOpen: false)
            }
            .buttonStyle(PPMarketplacePressStyle(reduceMotion: motionDisabled))
            .disabled(store.isReplacingContext)
            .accessibilityHint(PPMarketplaceText.localized("marketplace_category_open_hint"))
            .accessibilityIdentifier("pp.marketplace.category.subkind")
        } else {
            PPMenuHelper(
                items: {
                    store.subKindChoices.map { choice in
                        PPMenuHelperItem(
                            id: String(choice.id),
                            title: choice.id == 0 ? PPMarketplaceText.localized("marketplace_switcher_all_breeds") : choice.title,
                            systemImage: "tag.fill",
                            isSelected: choice.id == store.currentSubKindID
                        )
                    }
                },
                accessibilityLabel: PPMarketplaceText.formatted("marketplace_switcher_breed_format", title),
                accessibilityHint: PPMarketplaceText.localized("marketplace_switcher_breed_hint"),
                accessibilityIdentifier: "pp.marketplace.category.subkind",
                onPresentationChange: { isPresented in
                    withAnimation(motionDisabled ? nil : PPMarketplaceMenuMotion.selection) {
                        breedMenuOpen = isPresented
                    }
                },
                onSelect: { item in
                    guard let choice = store.subKindChoices.first(where: { String($0.id) == item.id }) else { return }
                    store.applySubKindShortcut(choice)
                }
            ) {
                pickerLabel(title, isOpen: breedMenuOpen)
            }
            .disabled(store.isReplacingContext)
        }
    }

    private func pickerLabel(_ text: String, isOpen: Bool) -> some View {
        HStack(spacing: PPSpace.xs) {
            Text(text)
                .font(HomeFont.bold(18))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .animation(motionDisabled ? nil : PPMarketplaceMenuMotion.selection, value: isOpen)
                .accessibilityHidden(true)
        }
        .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : PPMarketplaceBagStyle.berry)
        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePetChoices: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    @Binding var expanded: Bool
    var onCollapse: (() -> Void)? = nil
    let motionDisabled: Bool
    var loadsRemoteArt = true
    var revealProgress: CGFloat = 1
    @ScaledMetric(relativeTo: .subheadline) private var columnWidth: CGFloat = 74
    @ScaledMetric(relativeTo: .subheadline) private var portraitSide: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let choices = store.mainKindChoices
        let slotIndices = Dictionary(
            uniqueKeysWithValues: choices.enumerated().map { ($0.element.id, $0.offset) }
        )
        let avatarSide = min(60, max(48, portraitSide))

        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: PPSpace.xs) {
                    ForEach(store.mainKindChoices) { choice in
                        let selected = choice.id == store.currentMainKindID
                        let title = choice.id == 0 ? PPMarketplaceText.localized("marketplace_switcher_all_pets") : choice.title
                        Button {
                            guard !store.isReplacingContext else { return }
                            store.applyMainKindShortcut(choice)
                        } label: {
                            VStack(spacing: PPSpace.xs) {
                                PPMarketplaceHomeMainKindAvatar(
                                    choice: choice,
                                    selected: selected,
                                    side: avatarSide,
                                    loadsRemoteArt: loadsRemoteArt,
                                    motionDisabled: motionDisabled
                                )
                                Text(title)
                                    .font(HomeFont.bold(16))
                                    .foregroundStyle(selected ? PPMarketplaceBagStyle.berry : Color.ppTextPrimary)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                                Capsule()
                                    .fill(selected ? PPMarketplaceBagStyle.berry : Color.clear)
                                    .frame(width: 34, height: 3)
                            }
                            .frame(width: max(66, columnWidth))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PPMarketplacePressStyle(reduceMotion: motionDisabled))
                        .modifier(
                            PPMarketplaceRailItemRevealModifier(
                                progress: motionDisabled ? (expanded ? 1 : 0) : revealProgress,
                                slotIndex: slotIndices[choice.id] ?? 0,
                                isRightToLeft: store.isRightToLeft
                            )
                        )
                        .disabled(store.isReplacingContext)
                        .accessibilityLabel(title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("pp.marketplace.species.\(choice.id)")
                        .id(choice.id)
                    }
                }
                .padding(.horizontal, PPSpace.sm)
                .padding(.top, PPSpace.xs + PPSpace.xxs)
                .padding(.bottom, PPSpace.xs)
            }
            .fixedSize(horizontal: false, vertical: true)
            .onAppear {
                let selected = store.currentMainKindID
                DispatchQueue.main.async { proxy.scrollTo(selected, anchor: .center) }
            }
            .onChange(of: expanded) { isExpanded in
                guard isExpanded else { return }
                let selected = store.currentMainKindID
                DispatchQueue.main.async { proxy.scrollTo(selected, anchor: .center) }
            }
            .onChange(of: store.currentMainKindID) { selected in
                guard expanded else { return }
                DispatchQueue.main.async {
                    if motionDisabled {
                        proxy.scrollTo(selected, anchor: .center)
                    } else {
                        withAnimation(PPMarketplaceMenuMotion.selection) {
                            proxy.scrollTo(selected, anchor: .center)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) {
            if let onCollapse {
                onCollapse()
                return
            }
            if motionDisabled {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    expanded = false
                }
            } else {
                withAnimation(PPMarketplaceMenuMotion.railVisibility) {
                    expanded = false
                }
            }
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceNavigationCircle: ViewModifier {
    let embedded: Bool

    func body(content: Content) -> some View {
        content
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color.ppTextPrimary)
            .frame(width: 44, height: 44)
            .background {
                if !embedded {
                    Circle().fill(Color.ppSurface)
                        .shadow(color: .black.opacity(0.055), radius: 5, y: 2)
                }
            }
            .contentShape(Rectangle())
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceBackControl: View {
    let isRightToLeft: Bool
    var embedded = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isRightToLeft ? "chevron.right" : "chevron.left")
                .modifier(PPMarketplaceNavigationCircle(embedded: embedded))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPMarketplaceText.localized("Back"))
        .accessibilityIdentifier("pp.marketplace.back")
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceSearchControl: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    var embedded = false

    var body: some View {
        Button(action: store.openSearch) {
            Image(systemName: "magnifyingglass")
                .modifier(PPMarketplaceNavigationCircle(embedded: embedded))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_search_title"))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_search_hint"))
        .accessibilityIdentifier("pp.marketplace.search")
    }
}

@available(iOS 15.0, *)
private extension HomeHeroPetArt {
    var marketplaceRailBackdrop: Color {
        switch self {
        case .bird:                 return Color(hex: 0xDAF2F4)
        case .falcon, .sugarGlider: return Color(hex: 0xECEBF2)
        case .cat, .hamster:        return Color(hex: 0xFBEADA)
        case .dog, .turtle:         return Color(hex: 0xE7EFEB)
        case .horse, .monkey:       return Color(hex: 0xFAE7D6)
        case .camel:                return Color(hex: 0xF9E8D5)
        case .gazelle:              return Color(hex: 0xE5EFE8)
        case .sheep, .lopRabbit:    return Color(hex: 0xE3EBF7)
        case .fish:                 return Color(hex: 0xDEF0F6)
        case .rabbit:               return Color(hex: 0xF6E9EE)
        }
    }

    var marketplaceRailScale: CGFloat {
        switch self {
        case .falcon: return 1.07
        case .gazelle: return 1.06
        case .sheep, .horse, .camel: return 1.04
        case .dog: return 1.02
        case .fish: return 0.95
        default: return 1
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceHomeMainKindAvatar: View {
    let choice: PPMarketplaceMainKindChoice
    let selected: Bool
    let side: CGFloat
    let loadsRemoteArt: Bool
    let motionDisabled: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let art = HomeHeroPetArt(rawValue: choice.id)
        let isAll = choice.id == 0
        let fillTint: Color = {
            if isAll {
                return selected
                    ? PPMarketplaceBagStyle.berry.opacity(contrast == .increased ? 0.18 : 0.11)
                    : Color.ppSecondarySurface
            }
            return art?.marketplaceRailBackdrop ?? Color(hex: 0xEDEAED)
        }()
        let ringColor = contrast == .increased ? Color.ppTextPrimary : PPMarketplaceBagStyle.berry
        let ringWidth: CGFloat = contrast == .increased ? 2.5 : 2
        let liftScale: CGFloat = (selected && !motionDisabled) ? 1.04 : 1.0

        Circle()
            .fill(fillTint)
            .frame(width: side, height: side)
            .overlay(alignment: .bottom) {
                if isAll {
                    Image(systemName: "pawprint.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(ringColor)
                        .frame(width: side * 0.45, height: side * 0.45)
                        .frame(width: side, height: side)
                        .scaleEffect(liftScale)
                } else {
                    speciesArtwork(art: art)
                        .scaleEffect(liftScale, anchor: .bottom)
                }
            }
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(ringColor, lineWidth: ringWidth)
                    .opacity(selected ? 1 : 0)
            }
            .animation(motionDisabled ? nil : PPMarketplaceMenuMotion.selection, value: selected)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func fallbackAssetName(for art: HomeHeroPetArt) -> String {
        return art.fallbackAsset
    }

    @ViewBuilder
    private func speciesArtwork(art: HomeHeroPetArt?) -> some View {
        let fallbackImage = art.flatMap { UIImage(named: fallbackAssetName(for: $0)) } ?? choice.localImage
        let remoteURL: String? = {
            guard loadsRemoteArt, let url = choice.imageURL, !url.isEmpty else { return nil }
            return url
        }()
        let fallback = Group {
            if let fallbackImage {
                Image(uiImage: fallbackImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "pawprint.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(selected ? PPMarketplaceBagStyle.berry : Color.ppTextSecondary)
                    .frame(width: side * 0.48, height: side * 0.48)
            }
        }

        if remoteURL == nil && fallbackImage == nil {
            fallback.frame(width: side, height: side)
        } else {
            Group {
                if let url = remoteURL {
                    AppRemoteImage(
                        urlString: url,
                        displaySize: CGSize(width: side, height: side),
                        contentMode: .fit,
                        fadeDuration: 0,
                        showsRetryAction: false
                    ) {
                        fallback
                    } failurePlaceholder: {
                        fallback
                    }
                    .allowsHitTesting(false)
                } else {
                    fallback
                }
            }
            .frame(width: side, height: side * 0.98, alignment: .bottom)
            .scaleEffect(art?.marketplaceRailScale ?? 1, anchor: .bottom)
            .offset(y: side * 0.03)
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRailHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRailItemRevealModifier: AnimatableModifier {
    var progress: CGFloat
    let slotIndex: Int
    var isRightToLeft = false

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(progress, 0), 1)
        if clamped >= 0.999 {
            content
        } else {
            let cappedSlot = min(max(0, slotIndex), 6)
            let delay = CGFloat(cappedSlot) * 0.042
            let local = min(max((clamped - delay) / max(1 - delay, 0.001), 0), 1)
            let horizontalDrift = (1 - local) * (isRightToLeft ? -12 : 12)
            content
                .opacity(Double(local))
                .scaleEffect(0.84 + (0.16 * local), anchor: .top)
                .offset(x: horizontalDrift, y: (1 - local) * -8)
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRailApertureModifier: AnimatableModifier {
    var progress: CGFloat
    let naturalHeight: CGFloat
    let motionDisabled: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(progress, 0), 1)
        let resolvedHeight: CGFloat? = {
            if motionDisabled && clamped >= 0.999 {
                return nil
            }
            if naturalHeight > 0 {
                return naturalHeight * clamped
            }
            return clamped > 0.5 ? nil : 0
        }()
        let opacity = motionDisabled
            ? Double(clamped >= 0.5 ? 1 : 0)
            : Double(min(max((clamped - 0.04) / 0.96, 0), 1))
        let yOffset = motionDisabled ? 0 : (1 - clamped) * -14
        let scaleX = motionDisabled ? 1 : (0.985 + (0.015 * clamped))
        let scaleY = motionDisabled ? 1 : (0.94 + (0.06 * clamped))

        content
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: PPMarketplaceRailHeightPreferenceKey.self,
                        value: proxy.size.height
                    )
                }
            }
            .opacity(opacity)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .top)
            .offset(y: yOffset)
            .frame(height: resolvedHeight, alignment: .top)
            .clipped()
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRailsFadedSeparator: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let isHighContrast = contrast == .increased
        let centerColor: Color = {
            if isHighContrast {
                return Color.ppTextPrimary
            }
            return colorScheme == .dark
                ? Color.white.opacity(0.32)
                : Color(red: 0.24, green: 0.22, blue: 0.25).opacity(0.28)
        }()
        let shoulderColor = isHighContrast
            ? Color.ppTextPrimary.opacity(0.85)
            : centerColor.opacity(0.76)

        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.00),
                .init(color: centerColor.opacity(0.28), location: 0.06),
                .init(color: shoulderColor, location: 0.16),
                .init(color: centerColor, location: 0.50),
                .init(color: shoulderColor, location: 0.84),
                .init(color: centerColor.opacity(0.28), location: 0.94),
                .init(color: .clear, location: 1.00)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(maxWidth: .infinity)
        .frame(height: isHighContrast ? 1.5 : 1.0)
        .padding(.horizontal, PPSpace.sm)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum PPMarketplaceMenuMotion {
    static let selection = Animation.spring(response: 0.24, dampingFraction: 0.84)
    static let contextMorph = Animation.spring(response: 0.32, dampingFraction: 0.86)
    static let railVisibility = Animation.spring(response: 0.38, dampingFraction: 0.83, blendDuration: 0.06)
    static let portraitChange = Animation.spring(response: 0.38, dampingFraction: 0.78, blendDuration: 0.06)
}

@available(iOS 15.0, *)
struct PPMarketplaceCurrentDock: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let showsPinnedBackControl: Bool
    let availableWidth: CGFloat
    let statusBarHeight: CGFloat
    var seamDriver: PPMarketplaceSeamDriver? = nil
    let artWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var isApplicationActive = UIApplication.shared.applicationState != .background
    @State private var lastRefinementSignature = ""
    @State private var presentedMenuID: String?

    // Disclosure belongs to this Marketplace visit. Keep the selected filters independent.
    @State private var showsPetChoices = false
    @State private var railRevealProgress: CGFloat = 0
    @State private var hasLoadedPetChoicesArt = false
    @State private var measuredPetChoicesHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .subheadline) private var toolWidth: CGFloat = 68

    var body: some View {
        // Keep the paper overlap fixed whether the categories rail is expanded
        // or collapsed so the hero illustration's Y anchor never shifts.
        let barOverlap = showsPinnedBackControl ? 0 : PPSpace.sm
        let isPetChoicesVisible: Bool = {
            if showsPetChoices && !showsPinnedBackControl {
                return true
            }
            return false
        }()
        let effectiveRailProgress = showsPinnedBackControl ? 0 : railRevealProgress

        VStack(spacing: 0) {
            // The selector and the pinned navigation share a row. Pinning must
            // not insert an extra navigation bar above the visible products.
            Group {
                if showsPinnedBackControl {
                    pinnedContext
                } else {
                    PPMarketplacePetSwitcher(
                        store: store,
                        expanded: $showsPetChoices,
                        onToggleExpanded: {
                            setPetChoicesExpanded(!showsPetChoices)
                        },
                        artWidth: artWidth,
                        barOverlap: barOverlap,
                        availableWidth: availableWidth,
                        motionDisabled: interactionMotionIsDisabled
                    )
                }
            }
            .frame(minHeight: (dynamicTypeSize >= .xLarge || availableWidth < 360) ? 92 : 52)
            .zIndex(2)

            if !showsPinnedBackControl {
                PPMarketplacePetChoices(
                    store: store,
                    expanded: $showsPetChoices,
                    onCollapse: {
                        setPetChoicesExpanded(false)
                    },
                    motionDisabled: interactionMotionIsDisabled,
                    loadsRemoteArt: hasLoadedPetChoicesArt || showsPetChoices,
                    revealProgress: effectiveRailProgress
                )
                .modifier(
                    PPMarketplaceRailApertureModifier(
                        progress: effectiveRailProgress,
                        naturalHeight: measuredPetChoicesHeight,
                        motionDisabled: interactionMotionIsDisabled
                    )
                )
                .animation(
                    interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.railVisibility,
                    value: effectiveRailProgress
                )
                .allowsHitTesting(isPetChoicesVisible)
                .accessibilityHidden(!isPetChoicesVisible)
                .zIndex(1)
            }

            PPMarketplaceRailsFadedSeparator()
                .offset(y: -barOverlap * (1 - effectiveRailProgress))
                .animation(
                    interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.railVisibility,
                    value: effectiveRailProgress
                )
            actionRail
            if store.activeFilterCount > 0 {
                appliedSummary
            }
        }
        .onPreferenceChange(PPMarketplaceRailHeightPreferenceKey.self) { height in
            guard height > 1, abs(measuredPetChoicesHeight - height) > 0.5 else { return }
            measuredPetChoicesHeight = height
        }
        .onChange(of: showsPinnedBackControl) { pinned in
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                railRevealProgress = (!pinned && showsPetChoices) ? 1 : 0
            }
        }
        .onChange(of: showsPetChoices) { isExpanded in
            if isExpanded { hasLoadedPetChoicesArt = true }
            let expected: CGFloat = (isExpanded && !showsPinnedBackControl) ? 1 : 0
            if abs(railRevealProgress - expected) > 0.001 {
                if interactionMotionIsDisabled {
                    railRevealProgress = expected
                } else {
                    withAnimation(PPMarketplaceMenuMotion.railVisibility) {
                        railRevealProgress = expected
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            isApplicationActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            isApplicationActive = false
        }
        .background {
            PPMarketplaceCurrentDockBackground(
                isPinned: showsPinnedBackControl,
                statusBarHeight: statusBarHeight,
                isRightToLeft: store.isRightToLeft,
                accent: PPMarketplaceBagStyle.berry,
                seamDriver: seamDriver
            )
        }
        .zIndex(4)
    }

    private var pinnedContext: some View {
        HStack(spacing: PPSpace.xs) {
            PPMarketplaceBackControl(isRightToLeft: store.isRightToLeft, embedded: true, action: store.goBack)
            Button(action: store.beginCategoryEditing) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PPMarketplaceText.localized(store.currentSectionDescriptor.titleKey))
                        .font(HomeFont.black(17))
                        .foregroundStyle(Color.ppTextPrimary)
                    HStack(spacing: 4) {
                        Text(petScope)
                            .font(HomeFont.medium(15))
                            .foregroundStyle(Color.ppTextSecondary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(PPMarketplaceBagStyle.berry)
                    }
                }
                .lineLimit(dynamicTypeSize >= .xLarge ? 2 : 1)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
            .disabled(store.isReplacingContext)
            .accessibilityLabel(store.navigationContext.title)
            .accessibilityValue(petScope)
            .accessibilityHint(PPMarketplaceText.localized("marketplace_category_open_hint"))
            .accessibilityIdentifier("pp.marketplace.category.pinned")
            PPMarketplaceDepartmentMenu(store: store, compact: true)
            PPMarketplaceSearchControl(store: store, embedded: true)
        }
        .padding(.horizontal, horizontalInset)
        .padding(.vertical, PPSpace.xxs)
    }

    private var petScope: String {
        if store.currentMainKindID == 0 { return PPMarketplaceText.localized("marketplace_switcher_all_pets") }
        return store.currentSubKindID == 0
            ? store.currentMainKindTitle
            : [store.currentMainKindTitle, store.currentSubKindTitle].joined(separator: " · ")
    }

    private var actionRail: some View {
        let innerWidth = availableWidth - 2 * horizontalInset
        let countWidth = max(80, floor(innerWidth / CGFloat(toolCount + 1)))
        return Group {
            if stacksTools {
                VStack(spacing: PPSpace.xs) {
                    filtersControl
                    refinementRail(width: innerWidth)
                }
            } else {
                HStack(spacing: 0) {
                    filtersControl.frame(width: countWidth)
                    refinementRail(width: innerWidth - countWidth)
                }
            }
        }
        .padding(.horizontal, horizontalInset)
        .padding(.vertical, PPSpace.xs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_browse_controls"))
    }

    private var stacksTools: Bool {
        dynamicTypeSize >= .xxLarge || availableWidth < 340
    }

    private var showsProvider: Bool {
        store.bridge.sectionSupportsProviderFilter(store.currentSection) && !store.providerOptions.isEmpty
    }

    private var toolCount: Int {
        store.currentFilterState.groups.count + (showsProvider ? 1 : 0) + 1
    }

    private var appliedSummary: some View {
        let names = store.currentFilterState.groups.filter { $0.isActive() }.map { filterChipTitle($0) }
            + (store.selectedProviderID == nil ? [] : [selectedProviderTitle])
        let summary = names.isEmpty ? store.navigationContext.subtitle : names.joined(separator: " · ")
        return HStack(spacing: PPSpace.sm) {
            Button(action: store.beginFilterEditing) {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                    Text(summary)
                        .font(HomeFont.bold(15))
                        .multilineTextAlignment(.leading)
                        .lineLimit(showsPinnedBackControl ? (dynamicTypeSize.isAccessibilitySize ? 1 : 2) : nil)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(summary)
            .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
            .accessibilityIdentifier("pp.marketplace.filters.applied")
            Button(action: store.clearAllFilters) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(PPMarketplaceText.localized("marketplace_clear_filters"))
            .accessibilityIdentifier("pp.marketplace.filters.clear")
        }
        .padding(.horizontal, horizontalInset)
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
        .foregroundStyle(PPMarketplaceBagStyle.berry)
        .disabled(store.isReplacingContext)
    }

    private var refinementRailTransition: AnyTransition {
        guard !interactionMotionIsDisabled else { return .identity }
        let logicalDirection: CGFloat
        if case .sectionChange(let direction) = store.contentPresentationIntent {
            logicalDirection = direction >= 0 ? 1 : -1
        } else {
            logicalDirection = 1
        }
        let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
        return .asymmetric(
            insertion: .opacity
                .combined(with: .offset(x: physicalDirection * 18, y: 2))
                .combined(with: .scale(scale: 0.985, anchor: .top)),
            removal: .opacity
                .combined(with: .offset(x: -physicalDirection * 14, y: -1))
                .combined(with: .scale(scale: 0.99, anchor: .top))
        )
    }

    private func refinementRail(width: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                refinementControls(width: width)
            }
            .animation(
                interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.contextMorph,
                value: store.currentSection.rawValue
            )
            .onAppear {
                lastRefinementSignature = activeRefinementSignature
                DispatchQueue.main.async {
                    revealActiveRefinement(using: proxy, animated: false)
                }
            }
            .onReceive(store.$contentRevision.dropFirst()) { _ in
                // Defer until the bridge has committed its filter state so the
                // selected refinement is revealed, not the previous section's chip.
                DispatchQueue.main.async {
                    let nextSignature = activeRefinementSignature
                    guard nextSignature != lastRefinementSignature else { return }
                    lastRefinementSignature = nextSignature
                    if activeRefinementScrollID != nil {
                        revealActiveRefinement(using: proxy, animated: !interactionMotionIsDisabled)
                    } else {
                        let reset = { proxy.scrollTo("refinement-start", anchor: .leading) }
                        if interactionMotionIsDisabled {
                            reset()
                        } else {
                            withAnimation(.easeInOut(duration: 0.18), reset)
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func refinementControls(width: CGFloat) -> some View {
        let count = CGFloat(max(1, toolCount))
        let spacing = count * PPSpace.xxs + 1
        let itemWidth = max(toolWidth, floor((width - spacing) / count))
        return HStack(spacing: PPSpace.xxs) {
            Color.clear
                .frame(width: 1, height: 1)
                .id("refinement-start")
                .accessibilityHidden(true)

            ForEach(store.currentFilterState.groups, id: \.filterID) { group in
                quickFilterButton(group: group, width: itemWidth)
            }

            if showsProvider {
                PPMenuHelper(
                    items: {
                        let selectedProviderID = store.selectedProviderID
                        var items: [PPMenuHelperItem] = [
                            PPMenuHelperItem(
                                id: "__all__",
                                title: PPMarketplaceText.localized("marketplace_all_providers"),
                                systemImage: "square.grid.2x2.fill",
                                isSelected: selectedProviderID == nil
                            )
                        ]
                        items.append(contentsOf: store.providerOptions.map { provider in
                            PPMenuHelperItem(
                                id: "provider:\(provider.providerID)",
                                title: provider.title,
                                systemImage: PPMarketplaceBagStyle.storefront,
                                isSelected: selectedProviderID == provider.providerID
                            )
                        })
                        return items
                    },
                    accessibilityLabel: PPMarketplaceText.localized("dataview_filter_by_provider"),
                    accessibilityValue: selectedProviderTitle,
                    accessibilityIdentifier: "pp.marketplace.provider",
                    onPresentationChange: { isPresented in
                        updatePresentedMenu(id: "provider", isPresented: isPresented)
                    },
                    onSelect: { item in
                        if item.id == "__all__" {
                            store.selectProvider(nil)
                        } else if item.id.hasPrefix("provider:") {
                            let providerID = String(item.id.dropFirst("provider:".count))
                            store.selectProvider(providerID)
                        }
                    }
                ) {
                    PPMarketplaceRefinementLabel(
                        icon: PPMarketplaceBagStyle.storefront,
                        title: PPMarketplaceText.localized("marketplace_switcher_store"),
                        minimumWidth: itemWidth,
                        selected: store.selectedProviderID != nil,
                        isMenuPresented: presentedMenuID == "provider"
                    )
                }
                .disabled(store.isReplacingContext)
                .id("refinement-provider")
            }

            PPMenuHelper(
                items: {
                    let currentLayout = store.layout
                    return PPMarketplaceLayout.allCases.map { layout in
                        PPMenuHelperItem(
                            id: String(layout.rawValue),
                            title: PPMarketplaceText.localized(layout.titleKey),
                            systemImage: layout.iconName,
                            isSelected: layout == currentLayout
                        )
                    }
                },
                accessibilityLabel: PPMarketplaceText.localized("marketplace_switcher_layout"),
                accessibilityValue: PPMarketplaceText.localized(store.layout.titleKey),
                accessibilityIdentifier: "pp.marketplace.layout",
                onPresentationChange: { isPresented in
                    updatePresentedMenu(id: "layout", isPresented: isPresented)
                },
                onSelect: { item in
                    guard let rawValue = Int(item.id),
                          let layout = PPMarketplaceLayout(rawValue: rawValue) else {
                        return
                    }
                    store.selectLayout(layout)
                }
            ) {
                PPMarketplaceRefinementLabel(
                    icon: store.layout.iconName,
                    title: PPMarketplaceText.localized("marketplace_switcher_layout"),
                    minimumWidth: itemWidth,
                    selected: false,
                    isMenuPresented: presentedMenuID == "layout"
                )
            }
            .disabled(store.isReplacingContext)
            .id("refinement-layout")
        }
        .id("refinement-section-\(store.currentSection.rawValue)")
        .transition(refinementRailTransition)
    }

    private var activeRefinementSignature: String {
        let filterValues = store.currentFilterState.groups
            .map { "\($0.filterID)=\($0.selectedValue)" }
            .joined(separator: "|")
        return "\(store.currentSection.rawValue)|\(store.selectedProviderID ?? "all")|\(store.providerOptions.count)|\(filterValues)"
    }

    private var activeRefinementScrollID: String? {
        if store.selectedProviderID != nil {
            return "refinement-provider"
        }
        guard let activeGroup = store.currentFilterState.groups.first(where: { $0.isActive() }) else {
            return nil
        }
        return refinementRailID(for: activeGroup)
    }

    private func refinementRailID(for group: PPFilterGroup) -> String {
        "refinement-filter-\(group.filterID)"
    }

    private func revealActiveRefinement(using proxy: ScrollViewProxy, animated: Bool) {
        guard let target = activeRefinementScrollID else { return }
        let reveal = { proxy.scrollTo(target, anchor: nil) }
        guard animated else {
            reveal()
            return
        }
        if reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase) {
            reveal()
            return
        }
        withAnimation(.easeInOut(duration: 0.20), reveal)
    }

    private var countLabel: String {
        switch store.loadState {
        case .loading:
            return PPMarketplaceText.localized("Loading")
        case .offline, .failed:
            return PPMarketplaceText.localized("filterPPAction")
        case .empty, .content:
            return store.resultCountText
        }
    }

    private var filtersControl: some View {
        let pending = store.isRefreshing || store.isReplacingContext
        let active = store.activeFilterCount
        let activeDescription = PPMarketplaceText.formatted(
            "dataview_filters_active_count_accessibility_format", active
        )
        return Button(action: store.beginFilterEditing) {
            VStack(spacing: PPSpace.xxs) {
                HStack(spacing: PPSpace.xs) {
                    if pending {
                        ProgressView().tint(PPMarketplaceBagStyle.berry)
                    } else {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .semibold))
                    }
                    if active > 0 {
                        Text(verbatim: active.formatted())
                            .font(HomeFont.bold(14))
                            .monospacedDigit()
                    }
                }
                .frame(minHeight: 22)
                resultSummary
            }
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : PPMarketplaceBagStyle.berry)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
        .layoutPriority(1)
        .disabled(store.isReplacingContext)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPMarketplaceText.localized("filterPPAction"))
        .accessibilityValue([countLabel, activeDescription, pending ? PPMarketplaceText.localized("marketplace_refreshing") : ""]
            .filter { !$0.isEmpty }.joined(separator: " · "))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
        .accessibilityIdentifier("pp.marketplace.filters")
    }

    private var resultSummary: some View {
        Group {
            if #available(iOS 16.0, *) {
                Text(countLabel)
                    .contentTransition(interactionMotionIsDisabled ? .identity : .numericText())
            } else {
                Text(countLabel)
                    .id(countLabel)
                    .transition(interactionMotionIsDisabled ? .identity : .opacity)
            }
        }
        .font(HomeFont.bold(16))
        .lineLimit(stacksTools ? nil : 2)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .animation(interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.selection, value: countLabel)
    }

    private func filterChipTitle(_ group: PPFilterGroup) -> String {
        guard group.isActive(),
              let selected = group.options.first(where: { $0.value == group.selectedValue }) else {
            return group.title
        }
        return selected.title
    }

    private func activeIconName(for group: PPFilterGroup) -> String {
        if group.filterID == PPFilterIDAccessoryCategory { return "tag" }
        if group.isActive(),
           let selected = group.options.first(where: { $0.value == group.selectedValue }),
           let icon = selected.iconName, !icon.isEmpty {
            return icon
        }
        return group.chipIconName ?? "slider.horizontal.3"
    }

    private func quickFilterButton(group: PPFilterGroup, width: CGFloat) -> some View {
        let filterID = group.filterID
        let fallbackIcon = group.chipIconName ?? "slider.horizontal.3"

        return PPMenuHelper(
            items: {
                let liveGroup = store.currentFilterState.groups.first(where: { $0.filterID == filterID })
                let selectedValue = liveGroup?.selectedValue ?? group.selectedValue
                let resolvedFallback = liveGroup?.chipIconName ?? fallbackIcon
                return store.quickFilterOptions(for: filterID).map { option in
                    let iconName: String
                    if let optionIcon = option.iconName, !optionIcon.isEmpty {
                        iconName = optionIcon
                    } else {
                        iconName = resolvedFallback
                    }
                    return PPMenuHelperItem(
                        id: String(option.value),
                        title: option.title,
                        systemImage: iconName,
                        isSelected: option.value == selectedValue
                    )
                }
            },
            accessibilityLabel: group.title,
            accessibilityValue: filterChipTitle(group),
            accessibilityIdentifier: "pp.marketplace.filter.\(filterID)",
            onPresentationChange: { isPresented in
                updatePresentedMenu(id: filterID, isPresented: isPresented)
            },
            onSelect: { item in
                guard let value = Int(item.id) else { return }
                store.applyQuickFilter(groupID: filterID, value: value)
            }
        ) {
            PPMarketplaceRefinementLabel(
                icon: activeIconName(for: group),
                title: filterID == PPFilterIDAccessoryCategory ? PPMarketplaceText.localized("marketplace_filter_category") : group.title,
                minimumWidth: width,
                selected: group.isActive(),
                isMenuPresented: presentedMenuID == filterID
            )
        }
        .disabled(store.isReplacingContext)
        .id(refinementRailID(for: group))
    }

    private func updatePresentedMenu(id: String, isPresented: Bool) {
        let nextID: String? = isPresented ? id : (presentedMenuID == id ? nil : presentedMenuID)
        guard presentedMenuID != nextID else { return }
        if interactionMotionIsDisabled {
            presentedMenuID = nextID
        } else {
            withAnimation(PPMarketplaceMenuMotion.selection) {
                presentedMenuID = nextID
            }
        }
    }

    private var selectedProviderTitle: String {
        guard let providerID = store.selectedProviderID,
              let provider = store.providerOptions.first(where: { $0.providerID == providerID }) else {
            return PPMarketplaceText.localized("dataview_filter_by_provider")
        }
        return provider.title
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : (availableWidth < 380 ? PPSpace.xs : PPSpace.md)
    }

    private func setPetChoicesExpanded(_ nextExpanded: Bool) {
        if nextExpanded {
            hasLoadedPetChoicesArt = true
        }
        let targetProgress: CGFloat = (nextExpanded && !showsPinnedBackControl) ? 1 : 0
        if interactionMotionIsDisabled {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                showsPetChoices = nextExpanded
                railRevealProgress = targetProgress
            }
        } else {
            withAnimation(PPMarketplaceMenuMotion.railVisibility) {
                showsPetChoices = nextExpanded
                railRevealProgress = targetProgress
            }
        }
    }

    private var interactionMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || (scenePhase != .active && (!isApplicationActive || UIApplication.shared.applicationState != .active))
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRefinementLabel: View {
    let icon: String
    let title: String
    let minimumWidth: CGFloat
    let selected: Bool
    let isMenuPresented: Bool

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let highlighted = selected || isMenuPresented
        VStack(spacing: PPSpace.xxs) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: highlighted ? .semibold : .regular))
                .frame(height: 22)
            Text(title)
                .font(HomeFont.bold(16))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: true, vertical: true)
        }
        .foregroundStyle(highlighted ? PPMarketplaceBagStyle.berry : Color.ppTextPrimary)
        .padding(.horizontal, PPSpace.xs)
        .frame(minWidth: minimumWidth, minHeight: 48)
        .background {
            if isMenuPresented {
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    .fill(PPMarketplaceBagStyle.berry.opacity(contrast == .increased ? 0.18 : 0.09))
            }
        }
        .overlay(alignment: .bottom) {
            if selected {
                Capsule().fill(PPMarketplaceBagStyle.berry).frame(width: 18, height: 2)
                    .offset(y: 2)
            }
        }
        .contentShape(Rectangle())
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceUniversalCard: View {
    let record: PPMarketplaceItemRecord
    let section: PPDataSection
    let layout: PPMarketplaceLayout
    let bridge: PPMarketplaceDataViewBridge

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                PPUniversalCardView(
                    viewModel: record.viewModel,
                    delegate: bridge,
                    context: cellContext,
                    layoutMode: universalLayoutMode,
                    discountMode: .badge,
                    imageLoader: nil,
                    hideTopBadge: false,
                    showsSubtitle: true,
                    forceShowsOwnerMenuButton: true,
                    dataViewPresentation: true,
                    isHomePresentation: layout == .compact || layout == .showcase || (isProductCommerce && layout != .pinterest),
                    borderMode: .pordersForHomeView,
                    palette: marketplaceCardPalette,
                    onTap: nil,
                    onQuantityChange: { newQuantity in
                        bridge.changeQuantity(for: record.viewModel, quantity: newQuantity)
                    }
                )
            } else if let service = record.viewModel.modelObject as? ServiceModel, !record.viewModel.isOwner {
                // Keep the iOS 15 fallback; modern service discovery uses the
                // same service-only renderer as search and UniversalCell hosts.
                PPMarketplaceServiceCard(record: record, service: service, layout: layout, bridge: bridge)
            } else {
                PPMarketplaceCompatibilityCard(
                    viewModel: record.viewModel,
                    context: cellContext,
                    layout: layout,
                    bridge: bridge
                )
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("pp.marketplace.item.\(record.id)")
    }

    private var isProductCommerce: Bool {
        section == .accessories ||
        section == .food ||
        record.section == .accessories ||
        record.section == .food ||
        record.viewModel.modelContext == .forMarket ||
        record.viewModel.modelContext == .forFood ||
        record.viewModel.modelContext == .forContextAccessory ||
        PPUniversalCellSwiftUIBridge.usesQuantityControl(for: record.viewModel)
    }

    private var universalLayoutMode: PPManagerCellLayoutMode {
        if isProductCommerce {
            switch layout {
            case .pinterest:
                return .cellLayoutModePinterest
            case .compact:
                return .cellLayoutModeHorizontalRow
            case .focus:
                return .cellLayoutModeDataViewFullDetails
            case .showcase, .mosaic:
                return .cellLayoutModeVertical
            }
        }
        return layout.universalLayoutMode
    }

    private var marketplaceCardPalette: PPUniversalCardPalette {
        if isProductCommerce {
            return .purePets
        }
        let category = PPMarketplaceAccentPalette(accent: bridge.accentColor)
        var palette = PPUniversalCardPalette.purePets
        palette.primary = category.fill
        palette.primaryDarker = category.darker
        palette.primaryShiner = category.brighter
        palette.onPrimary = .white
        palette.accent = category.fill
        return palette
    }

    private var cellContext: PPCellContext {
        if isProductCommerce {
            return .forMarket
        }
        return record.viewModel.modelContext
    }
}

// Service discovery shares the detail's care-note hierarchy while the existing
// bridge remains the sole owner of routes, authentication and domain actions.
@available(iOS 15.0, *)
private struct PPMarketplaceServiceCard: View {
    let record: PPMarketplaceItemRecord
    let layout: PPMarketplaceLayout
    let bridge: PPMarketplaceDataViewBridge
    private let note: PPServiceViewerSnapshot
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var lastOpenedAt: TimeInterval = 0

    init(record: PPMarketplaceItemRecord, service: ServiceModel, layout: PPMarketplaceLayout, bridge: PPMarketplaceDataViewBridge) {
        self.record = record
        self.layout = layout
        self.bridge = bridge
        note = PPServiceViewerSnapshot(service: service)
    }

    private var compact: Bool { layout == .compact && !typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) {
                if compact {
                    HStack(alignment: .top, spacing: PPSpace.md) {
                        artwork
                        summary
                    }
                } else {
                    VStack(alignment: .leading, spacing: PPSpace.md) {
                        HStack(alignment: .top, spacing: PPSpace.md) {
                            artwork
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.forward")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Color.ppTextSecondary)
                                .accessibilityHidden(true)
                        }
                        summary
                    }
                }
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
            .accessibilityHint(PPServiceViewerL10n.text("service_note_open_hint"))
            .accessibilityAction(named: Text(PPMarketplaceText.localized("Details")), open)
            .accessibilityAction(named: Text(PPMarketplaceText.localized("Share"))) { bridge.share(item: record.viewModel) }
            .padding(PPSpace.md)

            Divider().padding(.horizontal, PPSpace.md)
            HStack(alignment: .center, spacing: PPSpace.sm) {
                if note.ratingValue > 0 && note.reviewCount > 0 {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(PPServiceViewerL10n.number(note.ratingValue, decimals: 1), systemImage: "star.fill")
                            .font(HomeFont.bold(14)).foregroundStyle(Color.ppAccentText)
                        Text(PPServiceViewerL10n.format("service_view_reviews_count_format", note.reviewCount))
                            .font(HomeFont.regular(12)).foregroundStyle(Color.ppTextSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(PPServiceViewerL10n.format("service_note_rating_format",
                        PPServiceViewerL10n.number(note.ratingValue, decimals: 1)))
                    .accessibilityValue(PPServiceViewerL10n.format("service_view_reviews_count_format", note.reviewCount))
                } else {
                    Text(PPServiceViewerL10n.text("service_view_no_reviews"))
                        .font(HomeFont.regular(12)).foregroundStyle(Color.ppTextSecondary)
                }
                Spacer(minLength: 4)
                Menu {
                    Button { bridge.share(item: record.viewModel) } label: {
                        Label(PPMarketplaceText.localized("Share"), systemImage: "square.and.arrow.up")
                    }
                    Button { bridge.toggleSaveForLater(for: record.viewModel) } label: {
                        Label(PPMarketplaceText.localized("saved_for_later"), systemImage: "bookmark")
                    }
                    if !note.ownerID.isEmpty && note.isLive {
                        Button { bridge.chat(about: record.viewModel) } label: {
                            Label(PPServiceViewerL10n.text("service_note_message_provider"), systemImage: "bubble.left.and.bubble.right")
                        }
                    }
                    Button(role: .destructive) { bridge.report(item: record.viewModel) } label: {
                        Label(PPMarketplaceText.localized("report"), systemImage: "flag")
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.ppTextPrimary).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(PPServiceViewerL10n.format("service_note_actions_format", note.title))
            }
            .padding(.leading, PPSpace.md).padding(.trailing, PPSpace.xs).padding(.vertical, PPSpace.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator.opacity(0.5),
                              lineWidth: contrast == .increased ? 1.5 : 0.5)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(note.category.isEmpty ? note.serviceTypeText : note.category)
                .font(HomeFont.bold(13)).foregroundStyle(Color.ppAccentText)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            Text(note.title).font(HomeFont.bold(compact ? 20 : 24))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
            Text(note.price).font(HomeFont.bold(18)).foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Label(PPServiceViewerL10n.text(note.isLive ? "Serv_Available" : "Serv_Unavailable"),
                  systemImage: note.isLive ? "checkmark.circle" : "clock")
                .font(HomeFont.medium(13)).foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
    }

    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous).fill(Color.ppPrimary.opacity(0.08))
            if note.hasImage {
                PPAccessoryRemoteImageView(urlString: note.imageURL, blurHash: note.blurHash,
                    contentMode: .fill, accessibilityLabel: note.title,
                    cacheKey: "service.discovery.\(note.serviceID)", displaySize: CGSize(width: 64, height: 64))
            } else { symbol }
        }
        .frame(width: compact ? 64 : 56, height: compact ? 64 : 56)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var symbol: some View {
        Image(systemName: note.symbol).font(.system(size: 24, weight: .light)).foregroundStyle(Color.ppAccentText)
    }

    private var accessibilitySummary: String {
        [note.category.isEmpty ? note.serviceTypeText : note.category, note.title, note.price,
         PPServiceViewerL10n.text(note.isLive ? "Serv_Available" : "Serv_Unavailable")].joined(separator: ", ")
    }

    private func open() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastOpenedAt > 0.4 else { return }
        lastOpenedAt = now
        bridge.open(item: record.viewModel)
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceFocusCarousel: View {
    let records: [PPMarketplaceItemRecord]
    let revision: UUID
    let bridge: PPMarketplaceDataViewBridge
    let loadMore: (PPMarketplaceItemRecord) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedID: String?
    @State private var previousIDs: [String] = []

    var body: some View {
        TabView(selection: $selectedID) {
            ForEach(records) { record in
                PPMarketplaceUniversalCard(
                    record: record,
                    section: record.section,
                    layout: .focus,
                    bridge: bridge
                )
                .padding(.horizontal, PPSpace.xs)
                .tag(Optional(record.id))
                .onAppear {
                    loadMore(record)
                }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .frame(
            height: PPMarketplaceContentGeometry.focusHeight(
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
            )
        )
        .onAppear {
            previousIDs = records.map(\.id)
            if selectedID == nil {
                selectedID = records.first?.id
            }
        }
        .onChange(of: revision) { _ in
            let ids = records.map(\.id)
            defer { previousIDs = ids }
            if let selectedID, ids.contains(selectedID) {
                return
            }
            guard !ids.isEmpty else {
                self.selectedID = nil
                return
            }
            let previousIndex = selectedID.flatMap {
                previousIDs.firstIndex(of: $0)
            } ?? 0
            self.selectedID = ids[min(previousIndex, ids.count - 1)]
        }
        .accessibilityLabel(
            PPMarketplaceText.localized("marketplace_focus_layout_accessibility")
        )
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceLoadingState: View {
    let layout: PPMarketplaceLayout
    let availableWidth: CGFloat
    let section: PPDataSection

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            HStack(spacing: PPSpace.sm) {
                ProgressView()
                    .tint(Color(uiColor: UIColor(named: "AppPrimaryColor") ?? .systemPink))
                Text(PPMarketplaceText.localized("marketplace_loading_title"))
                    .font(HomeFont.headline())
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
            }
            .accessibilityElement(children: .combine)

            if layout == .compact || layout == .showcase {
                LazyVStack(
                    spacing: PPMarketplaceContentGeometry.listSpacing(
                        for: layout
                    )
                ) {
                    ForEach(Array(PPMarketplaceSkeletonSlot.allCases.prefix(4).enumerated()), id: \.element.id) { index, _ in
                        PPMarketplaceSkeletonCard(
                            horizontal: layout == .compact
                                && !dynamicTypeSize.isAccessibilitySize,
                            catalog: section != .ads,
                            minimumHeight: skeletonMinimumHeight,
                            ordinal: index
                        )
                    }
                }
            } else if layout == .pinterest {
                HStack(alignment: .top, spacing: PPMarketplaceContentGeometry.mosaicCellSpacing) {
                    ForEach(0..<skeletonColumnCount, id: \.self) { column in
                        LazyVStack(spacing: PPMarketplaceContentGeometry.mosaicLineSpacing) {
                            ForEach(Array(PPMarketplaceSkeletonSlot.allCases.enumerated()).filter { $0.offset % skeletonColumnCount == column }, id: \.element.id) { entry in
                                PPMarketplaceSkeletonCard(
                                    horizontal: false,
                                    catalog: section != .ads,
                                    minimumHeight: skeletonMinimumHeight + CGFloat(entry.offset % 3) * 24,
                                    ordinal: entry.offset
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                }
            } else if layout == .mosaic {
                LazyVGrid(
                    columns: skeletonColumns,
                    spacing: PPMarketplaceContentGeometry.mosaicLineSpacing
                ) {
                    ForEach(Array(PPMarketplaceSkeletonSlot.allCases.enumerated()), id: \.element.id) { index, _ in
                        PPMarketplaceSkeletonCard(
                            horizontal: false,
                            catalog: section != .ads,
                            minimumHeight: skeletonMinimumHeight,
                            ordinal: index
                        )
                    }
                }
            } else {
                PPMarketplaceSkeletonCard(
                    horizontal: false,
                    catalog: section != .ads,
                    minimumHeight: skeletonMinimumHeight,
                    ordinal: 0
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_loading_title"))
    }

    private var skeletonColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: PPMarketplaceContentGeometry.mosaicCellSpacing),
            count: skeletonColumnCount
        )
    }

    private var skeletonColumnCount: Int {
        PPMarketplaceContentGeometry.mosaicColumnCount(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var skeletonMinimumHeight: CGFloat {
        if #available(iOS 16.0, *), !dynamicTypeSize.isAccessibilitySize,
           layout == .mosaic || layout == .pinterest {
            let width = PPMarketplaceContentGeometry.mosaicColumnWidth(
                availableWidth: availableWidth, columnCount: skeletonColumnCount
            )
            return max(240, width + (section == .ads ? 76 : 124))
        }
        switch layout {
        case .pinterest:
            return dynamicTypeSize.isAccessibilitySize ? 500 : 280
        case .compact:
            return dynamicTypeSize.isAccessibilitySize ? 540 : 184
        case .showcase:
            return dynamicTypeSize.isAccessibilitySize ? 520 : 340
        case .mosaic:
            return dynamicTypeSize.isAccessibilitySize ? 500 : 280
        case .focus:
            return PPMarketplaceContentGeometry.focusHeight(
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
            )
        }
    }
}

@available(iOS 15.0, *)
private enum PPMarketplaceSkeletonSlot: String, CaseIterable, Identifiable {
    case primary
    case secondary
    case tertiary
    case quaternary
    case quinary
    case senary

    var id: String { rawValue }
}

@available(iOS 15.0, *)
private struct PPMarketplaceSkeletonCard: View {
    let horizontal: Bool
    let catalog: Bool
    let minimumHeight: CGFloat
    var ordinal: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var isRevealed = false

    private var skeletonMotionDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
    }

    var body: some View {
        let resolved = skeletonMotionDisabled || isRevealed
        Group {
            if #available(iOS 16.0, *) {
                PPUniversalSkeletonCard(
                    horizontal: horizontal,
                    catalog: catalog,
                    cardRadius: PPUniversalCardMetrics.cornerRadius,
                    mediaTopRadius: horizontal ? PPUniversalCardMetrics.cornerRadius - 6 : PPUniversalCardMetrics.cornerRadius,
                    mediaBottomRadius: PPUniversalCardMetrics.mediaCornerRadius,
                    allowsShimmer: false
                )
                .padding(.horizontal, PPUniversalCardMetrics.horizontalInset)
                .padding(.vertical, PPUniversalCardMetrics.verticalInset)
                .frame(height: minimumHeight)
            } else {
                compatibilityCard
            }
        }
        .opacity(resolved ? 1 : 0)
        .offset(y: resolved ? 0 : 12)
        .scaleEffect(resolved ? 1 : 0.976, anchor: .top)
        .animation(
            skeletonMotionDisabled
                ? nil
                : .spring(response: 0.38, dampingFraction: 0.86)
                    .delay(Double(min(max(ordinal, 0), 5)) * 0.028),
            value: isRevealed
        )
        .onAppear {
            guard !isRevealed else { return }
            if skeletonMotionDisabled {
                isRevealed = true
            } else {
                DispatchQueue.main.async {
                    isRevealed = true
                }
            }
        }
    }

    private var compatibilityCard: some View {
        Group {
            if horizontal {
                HStack(spacing: PPSpace.md) {
                    skeletonMedia
                        .frame(
                            width: 128,
                            height: max(1, minimumHeight - (PPSpace.sm * 2))
                        )
                    skeletonCopy
                }
                .padding(PPSpace.sm)
            } else {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    skeletonMedia
                        .frame(height: max(190, minimumHeight * 0.68))
                    skeletonCopy
                        .padding(.horizontal, PPSpace.sm)
                        .padding(.bottom, PPSpace.sm)
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: minimumHeight,
            alignment: .topLeading
        )
        .background(
            Color.ppMarketplaceSurface,
            in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(Color.ppMarketplaceSeparator.opacity(0.18), lineWidth: 1)
        }
        .redacted(reason: .placeholder)
    }

    private var skeletonMedia: some View {
        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            .fill(Color(uiColor: .tertiarySystemFill))
    }

    private var skeletonCopy: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(PPMarketplaceText.localized("marketplace_skeleton_title"))
                .font(HomeFont.bold(16))
            Text(PPMarketplaceText.localized("marketplace_skeleton_subtitle"))
                .font(HomeFont.medium(14))
            Text(PPMarketplaceText.localized("marketplace_skeleton_price"))
                .font(HomeFont.bold(18))
        }
        .foregroundStyle(Color.ppMarketplaceTextSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceEmptyState: View {
    let hasFilters: Bool
    let accent: UIColor
    let clearAction: () -> Void
    let retryAction: () -> Void

    var body: some View {
        PPMarketplaceStateSurface(
            icon: hasFilters ? "line.3.horizontal.decrease.circle" : "pawprint.circle",
            title: PPMarketplaceText.localized(
                hasFilters
                    ? "marketplace_filtered_empty_title"
                    : "marketplace_empty_title"
            ),
            message: PPMarketplaceText.localized(
                hasFilters
                    ? "marketplace_filtered_empty_message"
                    : "marketplace_empty_message"
            ),
            actionTitle: PPMarketplaceText.localized(
                hasFilters
                    ? "marketplace_clear_filters"
                    : "empty_retry_button"
            ),
            accent: accent,
            action: hasFilters ? clearAction : retryAction
        )
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceRecoveryKind: Equatable {
    case offline
    case failed
}

@available(iOS 15.0, *)
struct PPMarketplaceRecoveryState: View {
    let kind: PPMarketplaceRecoveryKind
    let message: String
    let accent: UIColor
    let retryAction: () -> Void

    var body: some View {
        PPMarketplaceStateSurface(
            icon: kind == .offline ? "wifi.slash" : "exclamationmark.arrow.triangle.2.circlepath",
            title: PPMarketplaceText.localized(
                kind == .offline
                    ? "marketplace_offline_title"
                    : "marketplace_error_title"
            ),
            message: message.isEmpty
                ? PPMarketplaceText.localized(
                    kind == .offline
                        ? "marketplace_offline_message"
                        : "marketplace_error_message"
                )
                : message,
            actionTitle: PPMarketplaceText.localized("empty_retry_button"),
            accent: accent,
            action: retryAction
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceStateSurface: View {
    let icon: String
    let title: String
    let message: String
    let actionTitle: String
    let accent: UIColor
    let action: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var accentPalette: PPMarketplaceAccentPalette {
        PPMarketplaceAccentPalette(accent: accent)
    }

    var body: some View {
        VStack(spacing: PPSpace.lg) {
            ZStack {
                Circle()
                    .fill(Color(uiColor: accent).opacity(0.10))
                Image(systemName: icon)
                    .font(.system(size: 31, weight: .semibold))
                    .foregroundStyle(Color(uiColor: accent))
                    .symbolRenderingMode(.hierarchical)
            }
            .frame(width: 82, height: 82)
            .accessibilityHidden(true)

            VStack(spacing: PPSpace.sm) {
                Text(title)
                    .font(HomeFont.bold(20))
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(HomeFont.medium(15))
                    .foregroundStyle(Color.ppMarketplaceTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: action) {
                Label(actionTitle, systemImage: "arrow.clockwise")
                    .font(HomeFont.bold(16))
                    .foregroundStyle(accentPalette.onAccent)
                    .padding(.horizontal, PPSpace.xl)
                    .frame(minHeight: 50)
                    .background(
                        accentPalette.fill,
                        in: Capsule(style: .continuous)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PPSpace.xl)
        .padding(.vertical, PPSpace.xxxl)
        .frame(maxWidth: .infinity)
        .background(
            Color.ppMarketplaceSurface,
            in: RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
                .strokeBorder(
                    contrast == .increased
                        ? Color.ppMarketplaceTextPrimary
                        : Color.ppMarketplaceSeparator.opacity(0.22),
                    lineWidth: contrast == .increased ? 2 : 1
                )
        }
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceUpdateErrorBanner: View {
    let message: String
    let retry: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(alignment: .top, spacing: PPSpace.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.orange)
                    .padding(.top, PPSpace.xs)
                    .accessibilityHidden(true)

                Text(message)
                    .font(HomeFont.medium(14))
                    .foregroundStyle(Color.ppMarketplaceTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PPSpace.xs)

                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    PPMarketplaceText.localized("marketplace_dismiss")
                )
            }

            Button(action: retry) {
                Label(
                    PPMarketplaceText.localized("empty_retry_button"),
                    systemImage: "arrow.clockwise"
                )
                .font(HomeFont.bold(14))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    Color.orange.opacity(0.10),
                    in: Capsule(style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(PPSpace.md)
        .background(.regularMaterial, in: RoundedRectangle(
            cornerRadius: PPCorner.medium,
            style: .continuous
        ))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1.0 : 0.965)
            .animation(
                reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.78),
                value: configuration.isPressed
            )
    }
}
