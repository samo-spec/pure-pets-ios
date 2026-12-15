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

/// Isolated kinetic driver observing scroll travel without re-evaluating collection cells.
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
                if candidateHeight >= 40, candidateHeight <= 420 {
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
            let nextUnderflow = min(max((travel - heroSpan) / 34.0, 0), 1)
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
        rect.maxY - min(6.0, max(0, rect.height * 0.45))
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
    let accent: Color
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

        PPMarketplaceTopDeckBackground(
            accent: accent,
            isRightToLeft: isRightToLeft
        )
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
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

    @Environment(\.colorSchemeContrast) private var contrast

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

            ZStack(alignment: .bottom) {
                // Matching opaque backing as the dock approaches its pin edge.
                PPMarketplaceTopDeckBackground(accent: accent, isRightToLeft: isRightToLeft)
                    .opacity(isPinned ? 1 : collapseProgress)
                    .clipShape(canopyClip)

                PPMarketplaceLivingApertureStrokeShape(
                    isRightToLeft: isRightToLeft,
                    amplitude: amplitude
                )
                .stroke(
                    contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator.opacity(0.52),
                    lineWidth: contrast == .increased ? 2 : 0.75
                )
            }
            .frame(width: proxy.size.width, height: canopyHeight)
            .offset(y: -topExtension)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
    static func metrics(
        availableWidth: CGFloat,
        isAccessibilitySize: Bool,
        layoutDirection: LayoutDirection
    ) -> PPMarketplaceHeroControlLayoutMetrics {
        // HStack keeps Category on the semantic leading edge and Search on
        // the semantic trailing edge. RTL therefore mirrors placement while
        // preserving the same independent tap targets and stable geometry.
        _ = layoutDirection
        return PPMarketplaceHeroControlLayoutMetrics(
            spacing: PPSpace.md,
            searchButtonSize: 50,
            categoryMinimumHeight: isAccessibilitySize ? 76 : 58,
            usesCompactHeader: isAccessibilitySize || availableWidth < 360
        )
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceContentGeometry {
    static let mosaicCellSpacing: CGFloat = 10
    static let mosaicLineSpacing: CGFloat = 10

    static func mosaicColumnCount(
        availableWidth: CGFloat,
        horizontalSizeClass: UserInterfaceSizeClass?,
        isAccessibilitySize: Bool
    ) -> Int {
        let usableWidth = max(0, availableWidth - (mosaicCellSpacing * 2))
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

@available(iOS 15.0, *)
struct PPMarketplaceHero: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let availableWidth: CGFloat
    let showsBackControl: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var heroMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    var body: some View {
        // A field guide: orientation first, then the animal and its breed.
        // The taxonomy is the heading itself, with no second selection owner.
        VStack(alignment: .leading, spacing: PPSpace.md) {
            topContextRail
            browseCommands
        }
        .padding(.horizontal, horizontalInset)
        .padding(.top, PPSpace.xs)
        .padding(.bottom, PPSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var topContextRail: some View {
        HStack(alignment: .center, spacing: PPSpace.sm) {
            backControl
            PPMarketplaceSmartContextPill(
                store: store,
                action: store.beginFilterEditing
            )
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private var backControl: some View {
        PPMarketplaceBackControl(
            accent: .ppTextPrimary,
            isRightToLeft: store.isRightToLeft,
            isEmbedded: false,
            action: store.goBack
        )
        .opacity(showsBackControl ? 1 : 0)
        .allowsHitTesting(showsBackControl)
        .accessibilityHidden(!showsBackControl)
    }

    @ViewBuilder
    private var browseCommands: some View {
        if heroControlMetrics.usesCompactHeader || dynamicTypeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                categoryCommand
                searchCommand(expanded: true)
            }
        } else {
            HStack(alignment: .center, spacing: PPSpace.md) {
                categoryCommand
                    .layoutPriority(1)
                searchCommand(expanded: false)
            }
        }
    }

    private var categoryCommand: some View {
        VStack(alignment: .leading, spacing: 2) {
            mainKindMenu
            HStack(alignment: .center, spacing: PPSpace.xs) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(uiColor: store.accentColor).opacity(0.8))
                    .scaleEffect(x: store.isRightToLeft ? -1 : 1, y: 1)
                    .frame(width: PPSpace.md)
                    .animation(heroMotionIsDisabled ? nil : PPMarketplaceMenuMotion.contextMorph, value: store.accentColor)
                    .accessibilityHidden(true)
                subKindMenu
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("pp.marketplace.category")
        .disabled(store.isReplacingContext)
        .opacity(store.isReplacingContext ? 0.55 : 1)
    }

    private var mainKindMenu: some View {
        let isPresented = store.activeQuickFilterMenuID == "main-kind"
        return Button {
            store.toggleQuickFilterMenu(for: "main-kind")
        } label: {
            categoryMenuLabel(
                text: store.currentMainKindTitle,
                primary: true,
                isMenuPresented: isPresented
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel(PPMarketplaceText.formatted(
            "marketplace_category_main_kind_format",
            store.currentMainKindTitle
        ))
        .accessibilityValue(store.currentMainKindTitle)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_main_kind_hint")
        )
        .accessibilityIdentifier("pp.marketplace.category.main-kind")
        .anchorPreference(
            key: PPMarketplaceQuickFilterAnchorKey.self,
            value: .bounds
        ) { ["main-kind": $0] }
    }

    private var subKindMenu: some View {
        let isPresented = store.activeQuickFilterMenuID == "sub-kind"
        return Button {
            store.toggleQuickFilterMenu(for: "sub-kind")
        } label: {
            categoryMenuLabel(
                text: store.currentSubKindTitle,
                primary: false,
                isMenuPresented: isPresented
            )
        }
        .buttonStyle(.plain)
        .disabled(store.isReplacingContext)
        .accessibilityLabel(PPMarketplaceText.formatted(
            "marketplace_category_subkind_format",
            store.currentSubKindTitle
        ))
        .accessibilityValue(store.currentSubKindTitle)
        .accessibilityHint(
            PPMarketplaceText.localized("marketplace_category_subkind_hint")
        )
        .accessibilityIdentifier("pp.marketplace.category.subkind")
        .anchorPreference(
            key: PPMarketplaceQuickFilterAnchorKey.self,
            value: .bounds
        ) { ["sub-kind": $0] }
    }

    private func categoryMenuLabel(
        text: String,
        primary: Bool,
        isMenuPresented: Bool
    ) -> some View {
        HStack(spacing: PPSpace.xs) {
            Text(text)
                .id(text)
                .transition(
                    heroMotionIsDisabled
                        ? .identity
                        : .opacity.combined(with: .offset(y: 3))
                )
                .font(primary ? HomeFont.bold(26) : HomeFont.medium(15))
                .foregroundStyle(
                    primary
                        ? Color.ppTextPrimary
                        : Color.ppTextSecondary
                )
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (primary ? 2 : 1))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Image(systemName: "chevron.down")
                .font(.system(size: primary ? 11 : 9, weight: .bold))
                .foregroundStyle(
                    isMenuPresented
                        ? Color(uiColor: store.accentColor)
                        : (primary ? Color.ppTextPrimary.opacity(0.7) : Color.ppTextSecondary.opacity(0.8))
                )
                .rotationEffect(.degrees(isMenuPresented ? 180 : 0))
                .accessibilityHidden(true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, primary ? 2 : 1)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .animation(
            heroMotionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
            value: "\(text)|\(isMenuPresented)"
        )
    }

    private func searchCommand(expanded: Bool) -> some View {
        Button(action: store.openSearch) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(
                        width: heroControlMetrics.searchButtonSize,
                        height: heroControlMetrics.searchButtonSize
                    )
                    .accessibilityHidden(true)
                if expanded {
                    Text(PPMarketplaceText.localized("marketplace_search_title"))
                        .font(HomeFont.bold(15))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, PPSpace.base)
                        .padding(.vertical, PPSpace.sm)
                }
            }
            .foregroundStyle(Color.white)
            .background(
                Color(uiColor: store.accentColor),
                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            }
            .shadow(color: Color(uiColor: store.accentColor).opacity(0.16), radius: 4, x: 0, y: 2)
            .animation(heroMotionIsDisabled ? nil : PPMarketplaceMenuMotion.contextMorph, value: store.accentColor)
            .contentShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        }
        .buttonStyle(PPMarketplacePressStyle(
            reduceMotion: reduceMotion || switchControlEnabled || voiceOverEnabled
        ))
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_search_title"))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_search_hint"))
        .accessibilityIdentifier("pp.marketplace.search")
    }

    private var heroControlMetrics: PPMarketplaceHeroControlLayoutMetrics {
        PPMarketplaceHeroControlLayoutPolicy.metrics(
            availableWidth: availableWidth,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
            layoutDirection: store.isRightToLeft ? .rightToLeft : .leftToRight
        )
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceBackControl: View {
    let accent: UIColor
    let isRightToLeft: Bool
    var isEmbedded = false
    var isCollapsed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isRightToLeft ? "chevron.right" : "chevron.left")
                .font(.system(size: isCollapsed ? 15 : 17, weight: .bold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: isCollapsed ? 34 : 44, height: isCollapsed ? 34 : 44)
                .ppNavigationControlSurface()
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPMarketplaceText.localized("Back"))
        .accessibilityIdentifier("pp.marketplace.back")
    }
}

// MARK: - Context and field-guide controls

/// The historical identifier and filter action remain stable. Context is a
/// bridge-owned snapshot; changing its words never schedules animation work.
@available(iOS 15.0, *)
private struct PPMarketplaceSmartContextPill: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast

    private var context: PPMarketplaceNavigationContext {
        store.navigationContext
    }

    private var pillMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    private var contextTransitionKey: String {
        "\(store.currentSection.rawValue)|\(context.title)|\(context.subtitle)|\(context.systemImageName)"
    }

    var body: some View {
        Button {
            guard !store.isReplacingContext else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: PPSpace.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.title)
                        .font(HomeFont.bold(15))
                        .foregroundStyle(Color.ppTextPrimary)
                    if !context.subtitle.isEmpty {
                        Text(context.subtitle)
                            .font(HomeFont.medium(13))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }
                .id("context-copy-\(contextTransitionKey)")
                .transition(
                    pillMotionIsDisabled
                        ? .identity
                        : .opacity.combined(with: .offset(y: 4))
                )
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PPSpace.xs)

                Image(systemName: context.systemImageName.isEmpty
                      ? store.currentSectionDescriptor.iconName
                      : context.systemImageName)
                    .id("context-icon-\(store.currentSection.rawValue)-\(context.systemImageName)")
                    .transition(
                        pillMotionIsDisabled
                            ? .identity
                            : .opacity.combined(with: .scale(scale: 0.78))
                    )
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(uiColor: store.accentColor))
                    .accessibilityHidden(true)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.ppTextSecondary.opacity(0.8))
                    .accessibilityHidden(true)
            }
            .animation(
                pillMotionIsDisabled ? nil : PPMarketplaceMenuMotion.contextMorph,
                value: contextTransitionKey
            )
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(minHeight: 44)
            .background(
                Color.ppSurface,
                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                    .strokeBorder(
                        contrast == .increased ? Color.ppTextPrimary : Color.ppSeparator.opacity(0.5),
                        lineWidth: contrast == .increased ? 1 : 0.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        }
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: pillMotionIsDisabled))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            context.accessibilityLabel.isEmpty ? context.title : context.accessibilityLabel
        )
        .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
        .accessibilityIdentifier("pp.data.filters.smartDockedPill")
        .disabled(store.isReplacingContext)
        .opacity(store.isReplacingContext ? 0.55 : 1)
    }
}

private enum PPMarketplaceMenuTypography {
    // Matches PPSearchChoiceButton: GM.boldFontWithSize(PPFontHeadline).
    // GM resolves to Beiruti-Bold at the requested size + 1pt.
    static let option = Font.custom("Beiruti-Bold", size: 17, relativeTo: .body)
    static let rail = Font.custom("Beiruti-Bold", size: 16, relativeTo: .body)
    static let supporting = Font.custom("Beiruti-Medium", size: 16, relativeTo: .body)
}

private enum PPMarketplaceMenuMotion {
    static let presentation = Animation.spring(response: 0.24, dampingFraction: 0.84)
    static let dismissal = Animation.spring(response: 0.20, dampingFraction: 0.95)
    static let selection = Animation.spring(response: 0.22, dampingFraction: 0.86)
    static let section = Animation.spring(response: 0.26, dampingFraction: 0.88)
    static let contextMorph = Animation.spring(response: 0.28, dampingFraction: 0.90)
    static let press = Animation.easeOut(duration: 0.10)
    static let selectionConfirmDelay: TimeInterval = 0.11
    static let shortcutCommitDelay: TimeInterval = 0.09

    static func rowEntrance(index: Int) -> Animation {
        Animation.spring(response: 0.22, dampingFraction: 0.88)
            .delay(Double(min(max(index, 0), 7)) * 0.014)
    }

    static func menuTransition(for placement: PPMarketplaceMenuPlacement) -> AnyTransition {
        .asymmetric(
            insertion: .opacity
                .combined(with: .scale(scale: 0.84, anchor: placement.anchorPoint))
                .combined(with: .offset(y: placement.originOffsetY)),
            removal: .opacity
                .combined(with: .scale(scale: 0.88, anchor: placement.anchorPoint))
                .combined(with: .offset(y: placement.originOffsetY * 0.6))
        )
    }

    static let checkmarkTransition = AnyTransition.opacity
        .combined(with: .scale(scale: 0.55))

    static let selectionTransition = AnyTransition.opacity
        .combined(with: .scale(scale: 0.84))

    static let textTransition = AnyTransition.opacity
        .combined(with: .offset(y: 3))
}

private struct PPMarketplaceMenuPlacement {
    let size: CGSize
    let center: CGPoint
    let anchorPoint: UnitPoint
    let originOffsetY: CGFloat
}

@available(iOS 15.0, *)
private struct PPMarketplaceMenuOptionPressStyle: ButtonStyle {
    let motionIsDisabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !shouldReduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(
                shouldReduceMotion ? nil : PPMarketplaceMenuMotion.press,
                value: configuration.isPressed
            )
    }

    private var shouldReduceMotion: Bool {
        motionIsDisabled || reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePopoverChromeModifier: ViewModifier {
    let label: String
    let identifier: String
    let dismiss: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let cornerRadius: CGFloat = 28

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(reduceTransparency ? Color.ppSurface : Color.ppSurface.opacity(0.92))
                    .overlay {
                        if !reduceTransparency {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(.regularMaterial)
                                .opacity(0.42)
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.52),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: contrast == .increased ? .clear : Color.black.opacity(0.13),
                radius: 22,
                y: 11
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityAction(.escape) { dismiss() }
            .accessibilityIdentifier(identifier)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePopoverOptionRow: View {
    let rowIndex: Int
    let iconName: String
    let title: String
    let isSelected: Bool
    let accent: UIColor
    let selectionNamespace: Namespace.ID
    let motionIsDisabled: Bool
    let accessibilityIdentifier: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hasAppeared = false

    private var rowCornerRadius: CGFloat { 16 }

    var body: some View {
        let shouldStagger = !motionIsDisabled && rowIndex < 8

        Button(action: action) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: iconName)
                    .font(.system(size: 17, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color(uiColor: accent) : Color.ppTextPrimary)
                    .frame(width: 22)
                    .scaleEffect(isSelected && !motionIsDisabled ? 1.05 : 1.0)
                    .accessibilityHidden(true)

                Text(title)
                    .font(PPMarketplaceMenuTypography.option)
                    .foregroundStyle(isSelected ? Color(uiColor: accent) : Color.ppTextPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PPSpace.sm)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(uiColor: accent))
                        .transition(
                            motionIsDisabled
                                ? .identity
                                : PPMarketplaceMenuMotion.checkmarkTransition
                        )
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, PPSpace.md)
            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 64 : 52)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: rowCornerRadius, style: .continuous)
                        .fill(
                            Color(uiColor: accent).opacity(
                                colorScheme == .dark ? 0.19 : 0.10
                            )
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: rowCornerRadius, style: .continuous)
                                .strokeBorder(
                                    contrast == .increased
                                        ? Color(uiColor: accent)
                                        : Color(uiColor: accent).opacity(0.24),
                                    lineWidth: contrast == .increased ? 1.5 : 0.8
                                )
                        }
                        .matchedGeometryEffect(
                            id: "marketplace.popover.selectionPill",
                            in: selectionNamespace
                        )
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMarketplaceMenuOptionPressStyle(motionIsDisabled: motionIsDisabled))
        .opacity(shouldStagger && !hasAppeared ? 0.01 : 1)
        .offset(y: shouldStagger && !hasAppeared ? 6 : 0)
        .onAppear {
            guard shouldStagger else {
                hasAppeared = true
                return
            }
            withAnimation(PPMarketplaceMenuMotion.rowEntrance(index: rowIndex)) {
                hasAppeared = true
            }
        }
        .onDisappear {
            hasAppeared = false
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct PPMarketplaceQuickChoice: Identifiable {
    let id: String
    let title: String
    let iconName: String
}

@available(iOS 15.0, *)
private struct PPMarketplaceQuickChoicePopover: View {
    let menuID: String
    let menuTitle: String
    let options: [PPMarketplaceQuickChoice]
    let selectedID: String
    let accent: UIColor
    let motionIsDisabled: Bool
    let dismiss: () -> Void
    let select: (String) -> Void

    @Namespace private var selectionNamespace
    @State private var pendingSelectionID: String?
    @State private var commitWorkItem: DispatchWorkItem?

    private var effectiveSelectedID: String {
        pendingSelectionID ?? selectedID
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    let isSelected = option.id == effectiveSelectedID
                    PPMarketplacePopoverOptionRow(
                        rowIndex: index,
                        iconName: option.iconName,
                        title: option.title,
                        isSelected: isSelected,
                        accent: accent,
                        selectionNamespace: selectionNamespace,
                        motionIsDisabled: motionIsDisabled,
                        accessibilityIdentifier: "pp.marketplace.quick-choice-menu.\(menuID).option.\(option.id)"
                    ) {
                        handleTap(optionID: option.id)
                    }
                }
            }
            .padding(.vertical, 8)
            .animation(
                motionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
                value: effectiveSelectedID
            )
        }
        .modifier(
            PPMarketplacePopoverChromeModifier(
                label: menuTitle,
                identifier: "pp.marketplace.quick-choice-menu.\(menuID)",
                dismiss: dismiss
            )
        )
        .onChange(of: menuID) { _ in
            cancelPendingCommit()
        }
        .onChange(of: selectedID) { _ in
            pendingSelectionID = nil
        }
        .onDisappear {
            cancelPendingCommit()
        }
    }

    private func handleTap(optionID: String) {
        cancelPendingCommit()
        guard optionID != selectedID else {
            dismiss()
            return
        }
        guard !motionIsDisabled else {
            select(optionID)
            return
        }
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(PPMarketplaceMenuMotion.selection) {
            pendingSelectionID = optionID
        }
        let work = DispatchWorkItem { [optionID] in
            commitWorkItem = nil
            select(optionID)
        }
        commitWorkItem = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + PPMarketplaceMenuMotion.shortcutCommitDelay,
            execute: work
        )
    }

    private func cancelPendingCommit() {
        commitWorkItem?.cancel()
        commitWorkItem = nil
        pendingSelectionID = nil
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceQuickFilterAnchorKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(
        value: inout [String: Anchor<CGRect>],
        nextValue: () -> [String: Anchor<CGRect>]
    ) {
        value.merge(nextValue()) { _, next in next }
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceQuickFilterOverlay: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let anchors: [String: Anchor<CGRect>]
    let motionIsDisabled: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var isSuppressingMenuAnimation = false

    var body: some View {
        GeometryReader { proxy in
            let animationsDisabled = shouldReduceMotion || isSuppressingMenuAnimation

            ZStack(alignment: .topLeading) {
                if let filterID = store.activeQuickFilterMenuID,
                   anchors[filterID] != nil {
                    dismissalSurface
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .transition(animationsDisabled ? .identity : .opacity)
                        .zIndex(0)
                }

                if let filterID = store.activeQuickFilterMenuID,
                   let anchor = anchors[filterID] {
                    let placement = resolvedPlacement(
                        filterID: filterID,
                        anchorRect: proxy[anchor],
                        containerSize: proxy.size
                    )
                    menuContent(
                        filterID: filterID,
                        placement: placement
                    )
                    .id(filterID)
                    .transition(
                        animationsDisabled
                            ? .identity
                            : PPMarketplaceMenuMotion.menuTransition(for: placement)
                    )
                    .zIndex(1)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .animation(
                animationsDisabled
                    ? nil
                    : (store.activeQuickFilterMenuID == nil
                        ? PPMarketplaceMenuMotion.dismissal
                        : PPMarketplaceMenuMotion.presentation),
                value: store.activeQuickFilterMenuID
            )
            .transaction { transaction in
                if animationsDisabled {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                dismissQuickFilterMenuWithoutAnimation()
            }
            .onDisappear {
                dismissQuickFilterMenuWithoutAnimation()
            }
        }
    }

    private var shouldReduceMotion: Bool {
        motionIsDisabled || reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }

    private var scrimOpacity: Double {
        if reduceTransparency {
            return 0.14
        }
        return colorScheme == .dark ? 0.24 : 0.08
    }

    private func dismissQuickFilterMenuWithoutAnimation() {
        isSuppressingMenuAnimation = true
        store.dismissQuickFilterMenu(animated: false)
        DispatchQueue.main.async {
            isSuppressingMenuAnimation = false
        }
    }

    private func resolvedPlacement(
        filterID: String,
        anchorRect: CGRect,
        containerSize: CGSize
    ) -> PPMarketplaceMenuPlacement {
        let count: Int
        if filterID == "main-kind" {
            count = store.mainKindChoices.count
        } else if filterID == "sub-kind" {
            count = store.subKindChoices.count
        } else if filterID == "layout" {
            count = PPMarketplaceLayout.allCases.count
        } else if filterID == "provider" {
            count = store.providerOptions.count + 1
        } else {
            count = max(1, store.quickFilterOptions(for: filterID).count)
        }
        let size = resolvedMenuSize(optionCount: count, containerSize: containerSize)
        let center = menuCenter(anchor: anchorRect, menuSize: size, containerSize: containerSize)
        let frameMinX = center.x - (size.width / 2)
        let opensBelow = center.y >= anchorRect.midY
        let rawAnchorX = (anchorRect.midX - frameMinX) / max(1, size.width)
        let clampedAnchorX = min(max(rawAnchorX, 0.10), 0.90)
        return PPMarketplaceMenuPlacement(
            size: size,
            center: center,
            anchorPoint: UnitPoint(x: clampedAnchorX, y: opensBelow ? 0.04 : 0.96),
            originOffsetY: opensBelow ? -10 : 10
        )
    }

    @ViewBuilder
    private func menuContent(
        filterID: String,
        placement: PPMarketplaceMenuPlacement
    ) -> some View {
        let confirmDelay: TimeInterval = shouldReduceMotion ? 0 : PPMarketplaceMenuMotion.selectionConfirmDelay

        if filterID == "main-kind" {
            let options = store.mainKindChoices.map {
                PPMarketplaceQuickChoice(
                    id: String($0.id),
                    title: $0.title,
                    iconName: "pawprint.fill"
                )
            }
            PPMarketplaceQuickChoicePopover(
                menuID: filterID,
                menuTitle: store.currentMainKindTitle,
                options: options,
                selectedID: String(store.currentMainKindID),
                accent: store.accentColor,
                motionIsDisabled: shouldReduceMotion,
                dismiss: { store.dismissQuickFilterMenu() }
            ) { value in
                guard let id = Int(value),
                      let choice = store.mainKindChoices.first(where: { $0.id == id }) else {
                    return
                }
                store.dismissQuickFilterMenu()
                store.applyMainKindShortcut(choice)
            }
            .frame(width: placement.size.width, height: placement.size.height)
            .position(x: placement.center.x, y: placement.center.y)
        } else if filterID == "sub-kind" {
            let options = store.subKindChoices.map {
                PPMarketplaceQuickChoice(
                    id: String($0.id),
                    title: $0.title,
                    iconName: "tag.fill"
                )
            }
            PPMarketplaceQuickChoicePopover(
                menuID: filterID,
                menuTitle: store.currentSubKindTitle,
                options: options,
                selectedID: String(store.currentSubKindID),
                accent: store.accentColor,
                motionIsDisabled: shouldReduceMotion,
                dismiss: { store.dismissQuickFilterMenu() }
            ) { value in
                guard let id = Int(value),
                      let choice = store.subKindChoices.first(where: { $0.id == id }) else {
                    return
                }
                store.dismissQuickFilterMenu()
                store.applySubKindShortcut(choice)
            }
            .frame(width: placement.size.width, height: placement.size.height)
            .position(x: placement.center.x, y: placement.center.y)
        } else if filterID == "layout" {
            let options = PPMarketplaceLayout.allCases.map {
                PPMarketplaceQuickChoice(
                    id: String($0.rawValue),
                    title: PPMarketplaceText.localized($0.titleKey),
                    iconName: $0.iconName
                )
            }
            PPMarketplaceQuickChoicePopover(
                menuID: filterID,
                menuTitle: PPMarketplaceText.localized(store.layout.titleKey),
                options: options,
                selectedID: String(store.layout.rawValue),
                accent: store.accentColor,
                motionIsDisabled: shouldReduceMotion,
                dismiss: { store.dismissQuickFilterMenu() }
            ) { value in
                guard let rawValue = Int(value),
                      let layout = PPMarketplaceLayout(rawValue: rawValue) else {
                    return
                }
                store.selectLayout(layout, dismissAfter: confirmDelay)
            }
            .frame(width: placement.size.width, height: placement.size.height)
            .position(x: placement.center.x, y: placement.center.y)
        } else if filterID == "provider", !store.providerOptions.isEmpty {
            PPMarketplaceProviderQuickFilterPopover(
                store: store,
                motionIsDisabled: shouldReduceMotion,
                dismissDelay: confirmDelay
            )
            .frame(width: placement.size.width, height: placement.size.height)
            .position(x: placement.center.x, y: placement.center.y)
        } else if let group = store.currentFilterState.groups.first(where: { $0.filterID == filterID }) {
            let options = store.quickFilterOptions(for: filterID)
            if !options.isEmpty {
                PPMarketplaceQuickFilterPopover(
                    groupID: filterID,
                    groupTitle: group.title,
                    options: options,
                    selectedValue: group.selectedValue,
                    fallbackIcon: group.chipIconName ?? "slider.horizontal.3",
                    accent: store.accentColor,
                    motionIsDisabled: shouldReduceMotion,
                    dismiss: { store.dismissQuickFilterMenu() },
                    select: { value in
                        store.applyQuickFilter(
                            groupID: filterID,
                            value: value,
                            dismissAfter: confirmDelay
                        )
                    }
                )
                .frame(width: placement.size.width, height: placement.size.height)
                .position(x: placement.center.x, y: placement.center.y)
            }
        }
    }

    private var dismissalSurface: some View {
        Button(action: { store.dismissQuickFilterMenu() }) {
            Color.black.opacity(scrimOpacity)
                .contentShape(Rectangle())
                .ignoresSafeArea()
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    private func resolvedMenuSize(
        optionCount: Int,
        containerSize: CGSize
    ) -> CGSize {
        let availableWidth = max(0, containerSize.width - 24)
        let preferredWidth = max(196, containerSize.width * 0.62)
        let width = min(340, min(preferredWidth, availableWidth))
        let rowHeight: CGFloat = dynamicTypeSize.isAccessibilitySize ? 68 : 56
        let desiredHeight = CGFloat(optionCount) * rowHeight + 16
        let maximumHeight = max(120, min(containerSize.height - 24, 480))
        return CGSize(width: width, height: min(desiredHeight, maximumHeight))
    }

    private func menuCenter(
        anchor: CGRect,
        menuSize: CGSize,
        containerSize: CGSize
    ) -> CGPoint {
        let halfWidth = menuSize.width / 2
        let minimumX = halfWidth + 12
        let maximumX = max(minimumX, containerSize.width - halfWidth - 12)
        let proposedX = store.isRightToLeft
            ? anchor.minX - halfWidth - 8
            : anchor.maxX + halfWidth + 8
        let x = min(max(proposedX, minimumX), maximumX)

        let halfHeight = menuSize.height / 2
        let minimumY = halfHeight + 12
        let maximumY = max(minimumY, containerSize.height - halfHeight - 12)
        let below = anchor.maxY + halfHeight + 8
        let above = anchor.minY - halfHeight - 8
        let proposedY = below <= maximumY
            ? below
            : (above >= minimumY ? above : containerSize.height / 2)
        let y = min(max(proposedY, minimumY), maximumY)

        return CGPoint(x: x, y: y)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceQuickFilterPopover: View {
    let groupID: String
    let groupTitle: String
    let options: [PPFilterOption]
    let selectedValue: Int
    let fallbackIcon: String
    let accent: UIColor
    let motionIsDisabled: Bool
    let dismiss: () -> Void
    let select: (Int) -> Void

    @Namespace private var selectionNamespace

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                    let isSelected = option.value == selectedValue
                    PPMarketplacePopoverOptionRow(
                        rowIndex: index,
                        iconName: resolvedIcon(for: option),
                        title: option.title,
                        isSelected: isSelected,
                        accent: accent,
                        selectionNamespace: selectionNamespace,
                        motionIsDisabled: motionIsDisabled,
                        accessibilityIdentifier: "pp.marketplace.quick-filter-menu.\(groupID).option.\(option.value)"
                    ) {
                        select(option.value)
                    }
                }
            }
            .padding(.vertical, 8)
            .animation(
                motionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
                value: selectedValue
            )
        }
        .modifier(
            PPMarketplacePopoverChromeModifier(
                label: groupTitle,
                identifier: "pp.marketplace.quick-filter-menu.\(groupID)",
                dismiss: dismiss
            )
        )
    }

    private func resolvedIcon(for option: PPFilterOption) -> String {
        guard let icon = option.iconName, !icon.isEmpty else {
            return fallbackIcon
        }
        return icon
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceProviderQuickFilterPopover: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let motionIsDisabled: Bool
    let dismissDelay: TimeInterval

    @Namespace private var selectionNamespace

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                PPMarketplacePopoverOptionRow(
                    rowIndex: 0,
                    iconName: "square.grid.2x2.fill",
                    title: PPMarketplaceText.localized("marketplace_all_providers"),
                    isSelected: store.selectedProviderID == nil,
                    accent: store.accentColor,
                    selectionNamespace: selectionNamespace,
                    motionIsDisabled: motionIsDisabled,
                    accessibilityIdentifier: "pp.marketplace.quick-filter-menu.provider.option.all"
                ) {
                    store.selectProvider(nil, dismissAfter: dismissDelay)
                }

                ForEach(Array(store.providerOptions.enumerated()), id: \.element.providerID) { index, provider in
                    PPMarketplacePopoverOptionRow(
                        rowIndex: index + 1,
                        iconName: "storefront.fill",
                        title: provider.title,
                        isSelected: store.selectedProviderID == provider.providerID,
                        accent: store.accentColor,
                        selectionNamespace: selectionNamespace,
                        motionIsDisabled: motionIsDisabled,
                        accessibilityIdentifier: "pp.marketplace.quick-filter-menu.provider.option.\(provider.providerID)"
                    ) {
                        store.selectProvider(provider.providerID, dismissAfter: dismissDelay)
                    }
                }
            }
            .padding(.vertical, 8)
            .animation(
                motionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
                value: store.selectedProviderID ?? "all"
            )
        }
        .modifier(
            PPMarketplacePopoverChromeModifier(
                label: PPMarketplaceText.localized("marketplace_providers_title"),
                identifier: "pp.marketplace.quick-filter-menu.provider",
                dismiss: { store.dismissQuickFilterMenu() }
            )
        )
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceCurrentDock: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let showsPinnedBackControl: Bool
    let statusBarHeight: CGFloat
    var seamDriver: PPMarketplaceSeamDriver? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var sectionSelectionNamespace
    @State private var lastRefinementSignature = ""

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            sectionRail
            actionRail
        }
        .padding(.bottom, PPMarketplaceTopDeckMetrics.dockBottomPadding)
        .background {
            PPMarketplaceCurrentDockBackground(
                isPinned: showsPinnedBackControl,
                statusBarHeight: statusBarHeight,
                isRightToLeft: store.isRightToLeft,
                accent: Color(uiColor: store.accentColor),
                seamDriver: seamDriver
            )
        }
        .zIndex(4)
    }

    private var sectionRail: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.xs) {
                    ForEach(store.sections) { descriptor in
                        let selected = descriptor.rawValue == store.currentSection.rawValue
                        Button {
                            store.selectSection(descriptor)
                        } label: {
                            PPMarketplaceRefinementLabel(
                                icon: descriptor.iconName,
                                title: PPMarketplaceText.localized(descriptor.titleKey),
                                selected: selected,
                                accent: Color(uiColor: store.accentColor),
                                selectionNamespace: sectionSelectionNamespace,
                                selectionEffectID: "marketplace.section.selectionPill"
                            )
                        }
                        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
                        .disabled(store.isReplacingContext)
                        .zIndex(selected ? 1 : 0)
                        .accessibilityLabel(PPMarketplaceText.localized(descriptor.titleKey))
                        .accessibilityHint(PPMarketplaceText.localized("marketplace_section_select_hint"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("pp.marketplace.section.\(descriptor.rawValue)")
                        .id(sectionRailID(for: descriptor))
                    }
                }
                .padding(.leading, horizontalInset)
                .padding(.trailing, PPSpace.xs)
                .padding(.vertical, PPSpace.xxs)
                .animation(
                    interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.section,
                    value: store.currentSection.rawValue
                )
                .transaction { transaction in
                    if interactionMotionIsDisabled {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
            }
            .onAppear {
                DispatchQueue.main.async {
                    revealSelectedSection(using: proxy, animated: false)
                }
            }
            .onChange(of: store.currentSection.rawValue) { _ in
                revealSelectedSection(using: proxy, animated: !interactionMotionIsDisabled)
            }
        }
    }

    private var actionRail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PPSpace.xs) {
                if showsPinnedBackControl {
                    PPMarketplaceBackControl(
                        accent: .ppTextPrimary,
                        isRightToLeft: store.isRightToLeft,
                        isEmbedded: false,
                        isCollapsed: true,
                        action: store.goBack
                    )
                }

                filtersControl
                refinementDivider
                refinementRail
                    .layoutPriority(1)

                if !dynamicTypeSize.isAccessibilitySize {
                    refinementDivider
                    resultSummary
                }
            }
            .frame(minHeight: 44)

            if dynamicTypeSize.isAccessibilitySize {
                resultSummary
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.bottom, PPSpace.xs)
            }
        }
        .padding(.horizontal, PPSpace.xs)
        .padding(.vertical, PPSpace.xxs)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.35),
                              lineWidth: contrast == .increased ? 1 : 0.5)
        }
        .padding(.horizontal, horizontalInset)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(PPMarketplaceText.localized("marketplace_browse_controls"))
    }

    private var refinementDivider: some View {
        Rectangle()
            .fill(Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.55))
            .frame(width: 1, height: 20)
            .accessibilityHidden(true)
    }

    private var resultSummary: some View {
        HStack(spacing: PPSpace.xs) {
            Group {
                if #available(iOS 16.0, *) {
                    Text(store.resultCountText)
                        .contentTransition(interactionMotionIsDisabled ? .identity : .numericText())
                } else {
                    Text(store.resultCountText)
                        .id(store.resultCountText)
                        .transition(interactionMotionIsDisabled ? .identity : .opacity)
                }
            }
            .font(HomeFont.medium(12))
            .foregroundStyle(Color.ppTextSecondary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
            .accessibilityLabel(store.resultCountText)

            if store.isRefreshing {
                ProgressView()
                    .tint(Color(uiColor: store.accentColor))
                    .frame(width: 18, height: 18)
                    .transition(interactionMotionIsDisabled ? .identity : .scale(scale: 0.75).combined(with: .opacity))
                    .accessibilityLabel(PPMarketplaceText.localized("marketplace_refreshing"))
            }
        }
        .animation(
            interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
            value: "\(store.resultCountText)|\(store.isRefreshing)"
        )
        .padding(.horizontal, PPSpace.xs)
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
            insertion: .opacity.combined(with: .offset(x: physicalDirection * 14)),
            removal: .opacity.combined(with: .offset(x: -physicalDirection * 10))
        )
    }

    private var refinementRail: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.xxs) {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id("refinement-start")
                        .accessibilityHidden(true)

                    ForEach(store.currentFilterState.groups, id: \.filterID) { group in
                        quickFilterButton(group: group)
                    }

                    if store.bridge.sectionSupportsProviderFilter(store.currentSection),
                       !store.providerOptions.isEmpty {
                        Button {
                            store.toggleQuickFilterMenu(for: "provider")
                        } label: {
                            PPMarketplaceRefinementLabel(
                                icon: "storefront.fill",
                                title: selectedProviderTitle,
                                selected: store.selectedProviderID != nil,
                                isMenuPresented: store.activeQuickFilterMenuID == "provider",
                                accent: Color(uiColor: store.accentColor)
                            )
                        }
                        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
                        .disabled(store.isReplacingContext)
                        .accessibilityLabel(PPMarketplaceText.localized("dataview_filter_by_provider"))
                        .accessibilityValue(selectedProviderTitle)
                        .accessibilityIdentifier("pp.marketplace.provider")
                        .anchorPreference(
                            key: PPMarketplaceQuickFilterAnchorKey.self,
                            value: .bounds
                        ) { ["provider": $0] }
                        .id("refinement-provider")
                    }

                    Button {
                        store.toggleQuickFilterMenu(for: "layout")
                    } label: {
                        PPMarketplaceRefinementLabel(
                            icon: store.layout.iconName,
                            title: PPMarketplaceText.localized(store.layout.titleKey),
                            selected: false,
                            isMenuPresented: store.activeQuickFilterMenuID == "layout",
                            accent: Color(uiColor: store.accentColor)
                        )
                    }
                    .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
                    .disabled(store.isReplacingContext)
                    .accessibilityLabel(PPMarketplaceText.localized(store.layout.titleKey))
                    .accessibilityValue(PPMarketplaceText.localized(store.layout.titleKey))
                    .accessibilityIdentifier("pp.marketplace.layout")
                    .anchorPreference(
                        key: PPMarketplaceQuickFilterAnchorKey.self,
                        value: .bounds
                    ) { ["layout": $0] }
                    .id("refinement-layout")
                }
                .id("refinement-section-\(store.currentSection.rawValue)")
                .transition(refinementRailTransition)
                .padding(.horizontal, 2)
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
                        if reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active {
                            reset()
                        } else {
                            withAnimation(.easeInOut(duration: 0.18), reset)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func sectionRailID(for descriptor: PPMarketplaceSectionDescriptor) -> String {
        "marketplace-section-\(descriptor.rawValue)"
    }

    private func revealSelectedSection(using proxy: ScrollViewProxy, animated: Bool) {
        let reveal = {
            proxy.scrollTo(sectionRailID(for: store.currentSectionDescriptor), anchor: nil)
        }
        guard animated else {
            reveal()
            return
        }
        if reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active {
            reveal()
            return
        }
        withAnimation(PPMarketplaceMenuMotion.section, reveal)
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
        if reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active {
            reveal()
            return
        }
        withAnimation(.easeInOut(duration: 0.20), reveal)
    }

    private var filterButtonVisualSize: CGFloat { 36 }

    private var filterButtonIconSize: CGFloat { 17 }

    private var filterButtonCornerRadius: CGFloat { PPCorner.small }

    private var filtersControl: some View {
        Button(action: store.beginFilterEditing) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: filterButtonIconSize, weight: .bold))
                .foregroundStyle(store.activeFilterCount > 0 ? Color.white : Color.ppTextPrimary)
                .frame(width: filterButtonVisualSize, height: filterButtonVisualSize)
                .background(
                    store.activeFilterCount > 0 ? Color(uiColor: store.accentColor) : Color.clear,
                    in: RoundedRectangle(cornerRadius: filterButtonCornerRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: filterButtonCornerRadius, style: .continuous)
                        .strokeBorder(
                            store.activeFilterCount > 0
                                ? Color.clear
                                : (contrast == .increased ? Color.ppTextPrimary : Color.clear),
                            lineWidth: contrast == .increased ? 1 : 0.5
                        )
                }
                .overlay(alignment: .topTrailing) {
                    if store.activeFilterCount > 0 {
                        Text(verbatim: "\(store.activeFilterCount)")
                            .id(store.activeFilterCount)
                            .font(HomeFont.bold(10))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(store.accentPalette.darker, in: Capsule())
                            .offset(x: store.isRightToLeft ? -2 : 2, y: -2)
                            .transition(
                                interactionMotionIsDisabled
                                    ? .identity
                                    : .scale(scale: 0.60).combined(with: .opacity)
                            )
                    }
                }
                .animation(
                    interactionMotionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
                    value: store.activeFilterCount
                )
                .frame(width: 44, height: 44)
                .contentShape(RoundedRectangle(cornerRadius: filterButtonCornerRadius, style: .continuous))
        }
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
        .disabled(store.isReplacingContext)
        .opacity(store.isReplacingContext ? 0.55 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPMarketplaceText.localized("filterPPAction"))
        .accessibilityValue(PPMarketplaceText.formatted(
            "dataview_filters_active_count_accessibility_format",
            store.activeFilterCount
        ))
        .accessibilityHint(PPMarketplaceText.localized("marketplace_filters_open_hint"))
        .accessibilityIdentifier("pp.marketplace.filters")
    }

    private func filterChipTitle(_ group: PPFilterGroup) -> String {
        guard group.isActive(),
              let selected = group.options.first(where: { $0.value == group.selectedValue }) else {
            return group.title
        }
        return selected.title
    }

    private func activeIconName(for group: PPFilterGroup) -> String {
        if group.isActive(),
           let selected = group.options.first(where: { $0.value == group.selectedValue }),
           let icon = selected.iconName, !icon.isEmpty {
            return icon
        }
        return group.chipIconName ?? "slider.horizontal.3"
    }

    private func quickFilterButton(group: PPFilterGroup) -> some View {
        let filterID = group.filterID
        let menuIsPresented = store.activeQuickFilterMenuID == filterID

        return Button {
            store.toggleQuickFilterMenu(for: filterID)
        } label: {
            PPMarketplaceRefinementLabel(
                icon: activeIconName(for: group),
                title: filterChipTitle(group),
                selected: group.isActive(),
                isMenuPresented: menuIsPresented,
                accent: Color(uiColor: store.accentColor)
            )
        }
        .buttonStyle(PPMarketplacePressStyle(reduceMotion: interactionMotionIsDisabled))
        .disabled(store.isReplacingContext)
        .accessibilityLabel(group.title)
        .accessibilityValue(filterChipTitle(group))
        .accessibilityIdentifier("pp.marketplace.filter.\(filterID)")
        .anchorPreference(
            key: PPMarketplaceQuickFilterAnchorKey.self,
            value: .bounds
        ) { [filterID: $0] }
        .id(refinementRailID(for: group))
    }

    private var selectedProviderTitle: String {
        guard let providerID = store.selectedProviderID,
              let provider = store.providerOptions.first(where: { $0.providerID == providerID }) else {
            return PPMarketplaceText.localized("dataview_filter_by_provider")
        }
        return provider.title
    }

    private var horizontalInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
    }

    private var interactionMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceOptionalMatchedGeometryModifier: ViewModifier {
    let effectID: String?
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let effectID, let namespace {
            content.matchedGeometryEffect(id: effectID, in: namespace)
        } else {
            content
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceRefinementLabel: View {
    let icon: String
    let title: String
    let selected: Bool
    var isMenuPresented = false
    var accent: Color = Color.ppPrimary
    var selectionNamespace: Namespace.ID? = nil
    var selectionEffectID: String? = nil

    /// A compact, semi-squared silhouette shared by section and refinement rails.
    private let railCornerRadius: CGFloat = 12.0

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: selected ? "checkmark.circle.fill" : icon)
                .id(selected ? "selected-checkmark" : icon)
                .transition(
                    motionIsDisabled
                        ? .identity
                        : PPMarketplaceMenuMotion.selectionTransition
                )
                .font(.system(size: selected ? 16 : 15, weight: .semibold))
                .accessibilityHidden(true)

            Text(title)
                .id(title)
                .transition(
                    motionIsDisabled
                        ? .identity
                        : PPMarketplaceMenuMotion.textTransition
                )
                .font(PPMarketplaceMenuTypography.rail)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isEmphasized ? accent : Color.ppTextPrimary)
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.sm)
        .frame(minHeight: 46)
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 260 : nil)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: railCornerRadius, style: .continuous)
                    .fill(Color.ppSurface.opacity(0.82))
                    .overlay {
                        RoundedRectangle(cornerRadius: railCornerRadius, style: .continuous)
                            .strokeBorder(
                                contrast == .increased
                                    ? Color.ppTextPrimary
                                    : Color.ppSeparator.opacity(0.42),
                                lineWidth: contrast == .increased ? 1.5 : 0.8
                            )
                    }

                if usesTravellingPill ? selected : isEmphasized {
                    RoundedRectangle(cornerRadius: railCornerRadius, style: .continuous)
                        .fill(accent.opacity(0.10))
                        .overlay {
                            RoundedRectangle(cornerRadius: railCornerRadius, style: .continuous)
                                .strokeBorder(
                                    contrast == .increased
                                        ? Color.ppTextPrimary
                                        : accent.opacity(isMenuPresented ? 0.44 : 0.28),
                                    lineWidth: contrast == .increased ? 1.5 : (isMenuPresented ? 1.1 : 0.9)
                                )
                        }
                        .shadow(
                            color: isMenuPresented && contrast != .increased
                                ? accent.opacity(0.14)
                                : .clear,
                            radius: 8,
                            y: 3
                        )
                        .modifier(
                            PPMarketplaceOptionalMatchedGeometryModifier(
                                effectID: selectionEffectID,
                                namespace: selectionNamespace
                            )
                        )
                        .transition(motionIsDisabled ? .identity : .opacity)
                }
            }
        }
        .scaleEffect(isMenuPresented && !motionIsDisabled ? 1.03 : 1.0)
        .animation(
            motionIsDisabled ? nil : PPMarketplaceMenuMotion.selection,
            value: labelAnimationKey
        )
        .contentShape(RoundedRectangle(cornerRadius: railCornerRadius, style: .continuous))
    }

    private var usesTravellingPill: Bool {
        selectionNamespace != nil && selectionEffectID != nil
    }

    private var isEmphasized: Bool {
        selected || isMenuPresented
    }

    private var labelAnimationKey: String {
        "\(selected)|\(isMenuPresented)|\(icon)|\(title)"
    }

    private var motionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled || scenePhase != .active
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
        .onChange(of: records.map(\.id)) { ids in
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
                    ForEach(PPMarketplaceSkeletonSlot.allCases.prefix(4)) { _ in
                        PPMarketplaceSkeletonCard(
                            horizontal: layout == .compact
                                && !dynamicTypeSize.isAccessibilitySize,
                            minimumHeight: skeletonMinimumHeight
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
                                    minimumHeight: skeletonMinimumHeight + CGFloat(entry.offset % 3) * 24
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
                    ForEach(PPMarketplaceSkeletonSlot.allCases) { _ in
                        PPMarketplaceSkeletonCard(
                            horizontal: false,
                            minimumHeight: skeletonMinimumHeight
                        )
                    }
                }
            } else {
                PPMarketplaceSkeletonCard(
                    horizontal: false,
                    minimumHeight: skeletonMinimumHeight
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
    let minimumHeight: CGFloat

    var body: some View {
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
            .opacity(configuration.isPressed ? 0.78 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
