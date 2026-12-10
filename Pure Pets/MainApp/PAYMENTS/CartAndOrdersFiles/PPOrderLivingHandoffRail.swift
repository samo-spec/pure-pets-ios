//
//  PPOrderLivingHandoffRail.swift
//  Pure Pets
//
//  Standalone presentation component for local integration.
//  IMPORTANT: This file does not own order lifecycle state.
//  Feed it the canonical customer-facing statusKey from the local app.
//

import SwiftUI
import UIKit

@available(iOS 15.0, *)
struct PPOrderLivingHandoffRail: View {
    enum Presentation {
        case hero
        case compact
        case companion

        var railHeight: CGFloat {
            switch self {
            case .hero: return 62
            case .compact: return 48
            case .companion: return 28
            }
        }

        var activeDiameter: CGFloat {
            switch self {
            case .hero: return 44
            case .compact: return 36
            case .companion: return 28
            }
        }


    }

    struct JourneyStep: Identifiable, Hashable {
        let key: String
        let symbol: String
        let fallbackTitle: String

        var id: String { key }
    }

    let statusKey: String
    let statusTitle: String
    let statusHint: String
    let updatedAtText: String
    let fallbackStatusSymbol: String
    let accent: Color
    let presentation: Presentation
    private let companionForeground: Color
    let showsFooter: Bool
    /// Lists can retain status-change transitions without running a timeline per row.
    let animatesContinuously: Bool
    private let layoutDirectionOverride: LayoutDirection?

    /// Optional title resolver. Use this to keep localization owned by the local app.
    let titleForStep: ((String, String) -> String)?

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @State private var companionVisible = false
    @State private var companionApplicationActive = false
    @State private var canonicalVisible = false
    @Environment(\.colorScheme) private var colorScheme

    init(
        statusKey: String,
        statusTitle: String,
        statusHint: String = "",
        updatedAtText: String = "",
        fallbackStatusSymbol: String = "clock.fill",
        accent: Color,
        isRightToLeft: Bool? = nil,
        presentation: Presentation = .hero,
        companionForeground: Color = .white,
        showsFooter: Bool = true,
        animatesContinuously: Bool = true,
        titleForStep: ((String, String) -> String)? = nil
    ) {
        self.statusKey = statusKey
        self.statusTitle = statusTitle
        self.statusHint = statusHint
        self.updatedAtText = updatedAtText
        self.fallbackStatusSymbol = fallbackStatusSymbol
        self.accent = accent
        self.presentation = presentation
        self.companionForeground = companionForeground
        self.showsFooter = showsFooter
        self.animatesContinuously = animatesContinuously
        self.layoutDirectionOverride = isRightToLeft.map {
            $0 ? .rightToLeft : .leftToRight
        }
        self.titleForStep = titleForStep
    }

    private static let journeySteps: [JourneyStep] = [
        .init(
            key: "pending",
            symbol: "bag.badge.plus",
            fallbackTitle: "Order placed"
        ),
        .init(
            key: "preparing_for_shipment",
            symbol: "shippingbox",
            fallbackTitle: "Preparing"
        ),
        .init(
            key: "ready_for_delivery",
            symbol: "shippingbox.fill",
            fallbackTitle: "Ready"
        ),
        .init(
            key: "delivery_partner_assigned",
            symbol: "person.crop.circle.badge.checkmark",
            fallbackTitle: "Partner assigned"
        ),
        .init(
            key: "on_the_way",
            symbol: "location.fill",
            fallbackTitle: "On the way"
        ),
        .init(
            key: "delivered",
            symbol: "house.fill",
            fallbackTitle: "Delivered"
        ),
        .init(
            key: "completed",
            symbol: "checkmark.seal.fill",
            fallbackTitle: "Completed"
        )
    ]

    private static func normalizedKey(_ key: String) -> String {
        key
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

    private var normalizedStatusKey: String { Self.normalizedKey(statusKey) }

    /// The Home button reads the same canonical position as the visual rail.
    static func stageDescription(for statusKey: String) -> String? {
        let key = normalizedKey(statusKey)
        guard let index = journeySteps.firstIndex(where: { $0.key == key }) else { return nil }
        let format = Language.get("home_living_order_stage_format", alter: "Step %1$d of %2$d") ?? "Step %1$d of %2$d"
        return String(format: format, index + 1, journeySteps.count)
    }

    private var currentIndex: Int? {
        Self.journeySteps.firstIndex { $0.key == normalizedStatusKey }
    }

    private var isRTL: Bool {
        if let layoutDirectionOverride {
            return layoutDirectionOverride == .rightToLeft
        }
        return Language.isRTL() || layoutDirection == .rightToLeft
    }

    private var resolvedLayoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    private var footerNextStatusFont: Font {
        .custom("Beiruti-Bold", size: presentation == .hero ? 14 : 12.5, relativeTo: .caption)
    }

    private var footerTimeFont: Font {
        .custom("Beiruti-Medium", size: presentation == .hero ? 13 : 11.5, relativeTo: .caption)
    }

    var body: some View {
        Group {
            if presentation == .companion {
                if let currentIndex {
                    visibleCompanionStages(currentIndex)
                        .onAppear { companionApplicationActive = UIApplication.shared.applicationState == .active }
                        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in companionApplicationActive = true }
                        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in companionApplicationActive = false }
                }
            } else if let currentIndex {
                visibleCanonicalRail(currentIndex)
            } else {
                exceptionRail
            }
        }
        .environment(\.layoutDirection, resolvedLayoutDirection)
    }

    /// Bind the local timeline to actual scroll visibility on newer iOS.
    /// Older systems use the lazy view lifecycle; the Home scroll gate
    /// additionally suspends work during dragging and deceleration.
    @ViewBuilder
    private func visibleCompanionStages(_ current: Int) -> some View {
        if #available(iOS 18.0, *) {
            companionStages(current)
                .onAppear { companionVisible = true }
                .onScrollVisibilityChange(threshold: 0.5) { visible in
                    companionVisible = visible
                }
                .onDisappear { companionVisible = false }
        } else {
            companionStages(current)
                .onAppear { companionVisible = true }
                .onDisappear { companionVisible = false }
        }
    }

    /// Filled segments are confirmed handoffs, not elapsed time. Only the
    /// current marker breathes; future steps never animate or fill early.
    private func companionStages(_ current: Int) -> some View {
        let terminal = normalizedStatusKey == "delivered" || normalizedStatusKey == "completed"
        let alive = animatesContinuously && companionVisible && !reduceMotion &&
            !voiceOverEnabled && !switchControlEnabled && !terminal && companionApplicationActive

        return HStack(spacing: 5) {
            ForEach(Self.journeySteps.indices, id: \.self) { index in
                ZStack {
                    Capsule()
                        .fill(index <= current ? companionForeground : Color.clear)
                        .overlay {
                            Capsule().strokeBorder(companionForeground.opacity(contrast == .increased ? 1 : 0.75), lineWidth: 1)
                        }
                        .frame(height: 4)
                    if index == current {
                        Group {
                            if alive {
                                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { frame in
                                    let phase = frame.date.timeIntervalSinceReferenceDate
                                        .truncatingRemainder(dividingBy: 2.4) / 2.4
                                    let breath = (1 - cos(phase * 2 * .pi)) / 2
                                    companionMarker(index: index, breath: breath, terminal: false)
                                }
                            } else {
                                companionMarker(index: index, breath: 0, terminal: terminal)
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: presentation.railHeight)
        .animation(reduceMotion || !companionVisible || !animatesContinuously || !companionApplicationActive || voiceOverEnabled || switchControlEnabled
                   ? nil : .easeOut(duration: 0.22), value: current)
        .accessibilityHidden(true)
    }

    private func companionMarker(index: Int, breath: Double, terminal: Bool) -> some View {
        let diameter = presentation.activeDiameter
        return ZStack {
            Circle()
                .strokeBorder(companionForeground.opacity(0.48 * (1 - breath)), lineWidth: 1.2)
                .scaleEffect(CGFloat(1 + 0.24 * breath))
                .opacity(terminal ? 0 : 1)
            Circle().fill(accent)
            Circle()
                .strokeBorder(companionForeground.opacity(contrast == .increased ? 1 : 0.55 + 0.45 * breath),
                              lineWidth: contrast == .increased ? 1.5 : 1)
            Circle()
                .fill(companionForeground)
                .frame(width: diameter * 0.86, height: diameter * 0.86)
                .scaleEffect(CGFloat((0.76 + 0.14 * breath) / 0.86))
            Image(systemName: terminal ? "checkmark" : Self.journeySteps[index].symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent)
                .scaleEffect(CGFloat(1 + 0.08 * breath))
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func visibleCanonicalRail(_ current: Int) -> some View {
        if #available(iOS 18.0, *) {
            canonicalRail(currentIndex: current)
                .onAppear { canonicalVisible = true }
                .onScrollVisibilityChange(threshold: 0.5) { canonicalVisible = $0 }
                .onDisappear { canonicalVisible = false }
        } else {
            canonicalRail(currentIndex: current)
                .onAppear { canonicalVisible = true }
                .onDisappear { canonicalVisible = false }
        }
    }

    private var canonicalMotionAllowed: Bool {
        animatesContinuously && canonicalVisible && !reduceMotion &&
            !voiceOverEnabled && !switchControlEnabled && scenePhase == .active
    }

    /// Seven authoritative handoffs, fixed spatial addresses. Only the
    /// acknowledged stage advances the filled track; ambient motion stays
    /// inside the current marker and cannot imply a future delivery event.
    private func canonicalRail(currentIndex: Int) -> some View {
        VStack(spacing: presentation == .hero ? 8 : 5) {
            GeometryReader { proxy in
                let width = max(1, proxy.size.width)
                let count = Self.journeySteps.count
                let diameter = min(presentation.activeDiameter, width / CGFloat(count) * 0.88)
                let inset = min(width / 2, diameter / 2 + 2)
                let stride = max(0, width - 2 * inset) / CGFloat(count - 1)
                let y = presentation.railHeight / 2
                let start = isRTL ? width - inset : inset
                let direction: CGFloat = isRTL ? -1 : 1
                let currentX = start + direction * stride * CGFloat(currentIndex)
                let end = start + direction * stride * CGFloat(count - 1)
                let terminal = normalizedStatusKey == "delivered" || normalizedStatusKey == "completed"
                let alive = canonicalMotionAllowed && !terminal

                ZStack {
                    connector(from: start, to: end, y: y, color: Color.ppSeparator.opacity(contrast == .increased ? 1 : 0.70), height: 3)
                    if currentIndex > 0 {
                        connector(from: start, to: currentX, y: y, color: accent.opacity(0.82), height: 3)
                    }

                    ForEach(Self.journeySteps.indices, id: \.self) { index in
                        milestone(completed: index < currentIndex, current: index == currentIndex, diameter: diameter)
                            .position(x: start + direction * stride * CGFloat(index), y: y)
                    }

                    Group {
                        if alive {
                            // One inexpensive local timeline; no moving parcel, timer
                            // or animation on an unconfirmed future segment.
                            TimelineView(.animation(minimumInterval: 1.0 / 18.0)) { frame in
                                let phase = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
                                let breath = (1 - cos(phase * 2 * .pi)) / 2
                                currentMarker(symbol: Self.journeySteps[currentIndex].symbol, diameter: diameter, breath: breath, terminal: false)
                            }
                        } else {
                            currentMarker(symbol: Self.journeySteps[currentIndex].symbol, diameter: diameter, breath: 0, terminal: terminal)
                        }
                    }
                    .position(x: currentX, y: y)
                    .zIndex(2)
                }
                // Absolute coordinates are mirrored exactly once; SF symbols
                // still receive the resolved language direction.
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(height: presentation.railHeight)
            if showsFooter { footer(currentIndex: currentIndex) }
        }
        .animation(canonicalMotionAllowed ? .spring(response: 0.42, dampingFraction: 0.91) : nil, value: currentIndex)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusTitle)
        .accessibilityValue(isRTL ? "\(currentIndex + 1) من \(Self.journeySteps.count)" : "\(currentIndex + 1) of \(Self.journeySteps.count)")
        .accessibilityHint(statusHint)
    }

    private func milestone(completed: Bool, current: Bool, diameter: CGFloat) -> some View {
        let size = min(17, diameter * 0.48)
        return ZStack {
            Circle().fill(completed ? accent : Color.ppSurfaceElevated)
            if completed {
                Image(systemName: "checkmark")
                    .font(.system(size: max(5, size * 0.48), weight: .bold))
                    .foregroundStyle(contrastingInk)
            } else {
                Circle().strokeBorder(Color.ppTextSecondary.opacity(contrast == .increased ? 0.9 : 0.48), lineWidth: 1.25)
            }
        }
        .frame(width: size, height: size)
        .opacity(current ? 0 : 1)
        .accessibilityHidden(true)
    }

    private var contrastingInk: Color {
        // Match the actual semantic status color, including dark appearance.
        Color(uiColor: PPOrderStatusContrastingForegroundColor(
            UIColor(accent), UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        ))
    }

    private func currentMarker(symbol: String, diameter: CGFloat, breath: Double, terminal: Bool) -> some View {
        ZStack {
            Circle()
                .fill(Color.ppSurfaceElevated)
            Circle()
                .strokeBorder(accent.opacity(contrast == .increased ? 1 : 0.48 + 0.30 * breath), lineWidth: contrast == .increased ? 2 : 1.5)
            Circle()
                .fill(accent)
                .frame(width: diameter * CGFloat(0.76 + 0.06 * breath), height: diameter * CGFloat(0.76 + 0.06 * breath))
            Image(systemName: terminal ? "checkmark" : symbol)
                .font(.system(size: max(7, diameter * 0.36), weight: .semibold))
                .foregroundStyle(contrastingInk)
                .environment(\.layoutDirection, resolvedLayoutDirection)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func footer(currentIndex: Int) -> some View {
        if !updatedAtText.isEmpty || currentIndex < Self.journeySteps.count - 1 {
            HStack(spacing: 8) {
                if !updatedAtText.isEmpty {
                    Label(
                        updatedAtText,
                        systemImage: "clock.arrow.circlepath"
                    )
                    .font(footerTimeFont)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if currentIndex < Self.journeySteps.count - 1 {
                    let next = Self.journeySteps[currentIndex + 1]

                    HStack(spacing: 5) {
                        Text(resolvedTitle(for: next))
                            .font(footerNextStatusFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        Image(systemName: isRTL ? "arrow.left" : "arrow.forward")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(accent)
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
        }
    }

    private var exceptionRail: some View {
        // Unknown, delayed, cancelled and returned states do not inherit a
        // successful journey or animated forward motion.
        VStack(spacing: 7) {
            currentMarker(symbol: fallbackStatusSymbol, diameter: presentation.activeDiameter, breath: 0, terminal: false)
                .frame(maxWidth: .infinity)
                .frame(height: presentation.railHeight)
            if showsFooter && !updatedAtText.isEmpty {
                Label(updatedAtText, systemImage: "clock.arrow.circlepath")
                    .font(footerTimeFont)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusTitle)
        .accessibilityValue(statusHint)
    }

    private func connector(
        from: CGFloat,
        to: CGFloat,
        y: CGFloat,
        color: Color,
        height: CGFloat
    ) -> some View {
        Capsule()
            .fill(color)
            .frame(
                width: max(1, abs(to - from)),
                height: height
            )
            .position(
                x: (from + to) / 2,
                y: y
            )
            .accessibilityHidden(true)
    }

    private func resolvedTitle(
        for step: JourneyStep
    ) -> String {
        titleForStep?(
            step.key,
            step.fallbackTitle
        ) ?? step.fallbackTitle
    }

}
