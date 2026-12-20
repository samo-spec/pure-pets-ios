//  PPCartFloatingBarView.swift
//  Pure Pets

import SwiftUI
import UIKit

/// The scroll inset includes only content above the system guide. A host with
/// a small or missing guide still keeps controls clear of the screen corners.
enum PPCartBarLayout {
    static let topPadding: CGFloat = 14
    static let minimumBottomGap: CGFloat = PPSpace.xxl

    static func additionalClearance(above safeAreaBottom: CGFloat) -> CGFloat {
        max(0, minimumBottomGap - max(0, safeAreaBottom)
            - PPBottomDecisionBarGeometry.bottomBreathingRoom)
    }

    static func minimumHeight(above safeAreaBottom: CGFloat) -> CGFloat {
        topPadding + PPBottomDecisionBarGeometry.controlHeight
            + PPBottomDecisionBarGeometry.bottomBreathingRoom
            + additionalClearance(above: safeAreaBottom)
    }
}

/// One permanent review action while the current source has a nonempty cart.
/// Only the background crosses the safe-area boundary. The root measures the
/// content above that boundary for the product list's trailing spacer.
public struct PPCartFloatingBarView: View {
    public let state: PPCartFloatingBarState
    public let bottomSafeAreaInset: CGFloat
    public let onTap: () -> Void

    private let copy: PPCartFloatingBarCopy
    private let additionalClearance: CGFloat
    private let confirmingAddition: Bool

    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .headline) private var symbolSize: CGFloat = 20

    public init(
        state: PPCartFloatingBarState,
        bottomSafeAreaInset: CGFloat = 0,
        consumedSafeAreaInset: CGFloat = 0,
        confirmingAddition: Bool = false,
        onTap: @escaping () -> Void
    ) {
        self.state = state
        self.bottomSafeAreaInset = max(0, bottomSafeAreaInset)
        self.additionalClearance = PPCartBarLayout.additionalClearance(
            above: max(0, consumedSafeAreaInset) + max(0, bottomSafeAreaInset)
        )
        self.confirmingAddition = confirmingAddition
        self.onTap = onTap
        self.copy = PPCartFloatingBarCopy(state: state)
    }

    public var body: some View {
        Button(action: onTap) {
            content
                .frame(maxWidth: 600)
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(.top, PPCartBarLayout.topPadding)
                .padding(.bottom, PPBottomDecisionBarGeometry.bottomBreathingRoom)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPCartFloatingBarPressStyle())
        .padding(.bottom, bottomSafeAreaInset + additionalClearance)
        .background {
            PPCartShelf()
                .fill(Color.ppSurfaceElevated)
                .overlay {
                    PPCartShelf(edgeOnly: true)
                        .stroke(
                            contrast == .increased ? Color.ppTextPrimary : Color.ppSurfaceBorder,
                            lineWidth: contrast == .increased ? 1 : 1 / displayScale
                        )
                }
                .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .environment(\.layoutDirection, copy.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, copy.locale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: copy.reviewAction))
        .accessibilityValue(Text(verbatim: copy.accessibilityValue))
        .accessibilityHint(Text(verbatim: copy.openHint))
        .accessibilityIdentifier("floating-cart")
        .task(id: confirmingAddition ? state.itemCount : 0) {
            guard confirmingAddition, UIAccessibility.isVoiceOverRunning else { return }
            // Let back-to-back additions settle before speaking the live value.
            do { try await Task.sleep(nanoseconds: 180_000_000) } catch { return }
            UIAccessibility.post(
                notification: .announcement,
                argument: copy.addedLabel + ". " + copy.accessibilityValue
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if #available(iOS 16.0, *), dynamicTypeSize < .xxLarge {
            ViewThatFits(in: .horizontal) {
                // Compare ideal widths before allowing wrapping. Keep the
                // action anchored as the product quantities and total change.
                HStack(spacing: PPSpace.md) {
                    VStack(alignment: .leading, spacing: PPSpace.xxs) {
                        summaryLabel
                        uncompressedAmount
                    }
                    .fixedSize(horizontal: true, vertical: true)
                    Spacer(minLength: 0)
                    reviewAction(fullWidth: false)
                        .fixedSize(horizontal: true, vertical: true)
                }
                stackedContent
            }
        } else {
            stackedContent
        }
    }

    private var stackedContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if #available(iOS 16.0, *) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                        summaryLabel.fixedSize(horizontal: true, vertical: true)
                        Spacer(minLength: 0)
                        uncompressedAmount.fixedSize(horizontal: true, vertical: true)
                    }
                    stackedSummary
                }
            } else {
                stackedSummary
            }
            reviewAction(fullWidth: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var stackedSummary: some View {
        VStack(alignment: .leading, spacing: PPSpace.xxs) {
            summaryLabel
            flexibleAmount
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summaryLabel: some View {
        // Measure both phrases so confirming an add never reflows the button.
        ZStack(alignment: .leading) {
            Text(verbatim: copy.totalLabel + " · " + copy.count)
                .font(legibilityWeight == .bold ? summaryBold : .ppBeirutiMedium(size: 16, relativeTo: .subheadline))
                .foregroundStyle(secondaryInk)
                .opacity(confirmingAddition ? 0 : 1)
                .animation(labelFade(appearing: !confirmingAddition), value: confirmingAddition)
            Text(verbatim: copy.addedLabel + " · " + copy.count)
                .font(summaryBold)
                .foregroundStyle(confirmationInk)
                .opacity(confirmingAddition ? 1 : 0)
                .animation(labelFade(appearing: confirmingAddition), value: confirmingAddition)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func labelFade(appearing: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.075).delay(appearing ? 0.075 : 0)
    }

    private var summaryBold: Font {
        .ppBeirutiBold(size: 16, relativeTo: .subheadline)
    }

    private var confirmationInk: Color {
        if contrast == .increased { return .ppTextPrimary }
        return colorScheme == .dark ? .ppSuccess : .ppCarePrimaryAction
    }

    @ViewBuilder
    private var uncompressedAmount: some View {
        if let amount = copy.amount {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                amountText(amount)
                currencyLabel
            }
        } else {
            amountUnavailable
        }
    }

    @ViewBuilder
    private var flexibleAmount: some View {
        if let amount = copy.amount {
            if #available(iOS 16.0, *) {
                ViewThatFits(in: .horizontal) {
                    uncompressedAmount
                        .fixedSize(horizontal: true, vertical: true)
                    stackedCurrency(amount: amount)
                }
            } else {
                stackedCurrency(amount: amount)
            }
        } else {
            amountUnavailable
        }
    }

    private func stackedCurrency(amount: String) -> some View {
        PPCartFloatingBarAmountFit {
            amountText(amount)
        } currency: {
            currencyLabel
        } fallback: {
            amountUnavailable
        }
        // Discard measurements when glyphs or their Dynamic Type scale change.
        // This identity belongs only to the readout, never the cart Button.
        .id(amount)
        .id(dynamicTypeSize)
    }

    @ViewBuilder
    private func amountText(_ amount: String) -> some View {
        let readout = Text(verbatim: amount)
            .font(.ppBeirutiBold(size: 28, relativeTo: .title))
            .monospacedDigit()
            .foregroundStyle(Color.ppTextPrimary)
            .environment(\.layoutDirection, .leftToRight)

        if #available(iOS 17.0, *), !reduceMotion {
            readout
                .contentTransition(.numericText(value: state.totalAmount))
                .animation(.easeOut(duration: 0.18), value: state.totalAmount)
        } else {
            readout
        }
    }

    private var currencyLabel: some View {
        Text(verbatim: copy.currency)
            .font(contextFont)
            .foregroundStyle(secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var amountUnavailable: some View {
        Text(verbatim: copy.reviewTotal)
            .font(.ppBeirutiBold(size: 23, relativeTo: .title3))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func reviewAction(fullWidth: Bool) -> some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "cart.fill")
                .font(.system(size: symbolSize, weight: .semibold))
                .fixedSize()
                .opacity(confirmingAddition ? 0 : 1)
                .overlay {
                    if confirmingAddition {
                        PPCartAdditionMark()
                            .frame(width: symbolSize, height: symbolSize)
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: confirmingAddition)
                .accessibilityHidden(true)
            Text(verbatim: copy.reviewAction)
                .font(.ppBeirutiBold(size: 19, relativeTo: .headline))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.sm)
        .frame(
            minWidth: fullWidth ? nil : 168,
            maxWidth: fullWidth ? .infinity : nil,
            minHeight: PPBottomDecisionBarGeometry.controlHeight
        )
        .background {
            RoundedRectangle(
                cornerRadius: PPBottomDecisionBarGeometry.controlRadius,
                style: .continuous
            )
            .fill(contrast == .increased ? Color.ppPrimaryDarker : Color.ppPrimary)
        }
    }

    private var contextFont: Font {
        legibilityWeight == .bold
            ? .ppBeirutiBold(size: 15, relativeTo: .subheadline)
            : .ppBeirutiMedium(size: 15, relativeTo: .subheadline)
    }

    private var secondaryInk: Color {
        contrast == .increased ? .ppTextPrimary : .ppTextSecondary
    }
}

/// The border follows the two upper corners. The background alone continues
/// down to the physical bottom edge, with no second pair of rounded corners.
private struct PPCartShelf: Shape {
    var edgeOnly = false

    func path(in rect: CGRect) -> Path {
        let r = min(26, min(rect.height, rect.width / 2))
        let k = r * 0.36
        let x = rect.minX, y = rect.minY, end = rect.maxX
        var p = Path()
        p.move(to: CGPoint(x: x, y: y + r))
        p.addCurve(to: CGPoint(x: x + r, y: y),
                   control1: CGPoint(x: x, y: y + k), control2: CGPoint(x: x + k, y: y))
        p.addLine(to: CGPoint(x: end - r, y: y))
        p.addCurve(to: CGPoint(x: end, y: y + r),
                   control1: CGPoint(x: end - k, y: y), control2: CGPoint(x: end, y: y + k))
        if !edgeOnly {
            p.addLine(to: CGPoint(x: end, y: rect.maxY))
            p.addLine(to: CGPoint(x: x, y: rect.maxY))
            p.closeSubpath()
        }
        return p
    }
}

/// Shares the cart glyph's footprint. The button label and hit target stay put.
private struct PPCartAdditionMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Path { path in
                path.move(to: CGPoint(x: side * 0.10, y: side * 0.50))
                path.addLine(to: CGPoint(x: side * 0.38, y: side * 0.76))
                path.addLine(to: CGPoint(x: side * 0.93, y: side * 0.18))
            }
            .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
            .stroke(.white, style: StrokeStyle(lineWidth: side * 0.145, lineCap: .round, lineJoin: .round))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.27), value: drawn)
            .onAppear { drawn = true }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

// MARK: - Complete monetary readouts, including the iOS 15 fallback

private struct PPCartFloatingBarAmountMeasurement: Equatable {
    var availableWidth: CGFloat = 0
    var numberWidth: CGFloat = 0
}

private struct PPCartFloatingBarAmountMeasurementKey: PreferenceKey {
    static let defaultValue = PPCartFloatingBarAmountMeasurement()

    static func reduce(
        value: inout PPCartFloatingBarAmountMeasurement,
        nextValue: () -> PPCartFloatingBarAmountMeasurement
    ) {
        let next = nextValue()
        value.availableWidth = max(value.availableWidth, next.availableWidth)
        value.numberWidth = max(value.numberWidth, next.numberWidth)
    }
}

/// Geometry is presentation state only. Measure the exact SwiftUI glyphs at
/// their current Dynamic Type size before permitting any numeric fitting.
/// The localized fallback remains readable while a measurement is pending.
private struct PPCartFloatingBarAmountFit<Number: View, Currency: View, Fallback: View>: View {
    private let number: Number
    private let currency: Currency
    private let fallback: Fallback

    @State private var measurement = PPCartFloatingBarAmountMeasurement()

    private let minimumScale: CGFloat = 0.55

    init(
        @ViewBuilder number: () -> Number,
        @ViewBuilder currency: () -> Currency,
        @ViewBuilder fallback: () -> Fallback
    ) {
        self.number = number()
        self.currency = currency()
        self.fallback = fallback()
    }

    private var canShowCompleteNumber: Bool {
        measurement.availableWidth > 0 && measurement.numberWidth > 0
            && measurement.numberWidth * minimumScale + 2 <= measurement.availableWidth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if canShowCompleteNumber {
                number
                    .lineLimit(1)
                    .minimumScaleFactor(minimumScale)
                currency
            } else {
                fallback
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PPCartFloatingBarAmountMeasurementKey.self,
                    value: PPCartFloatingBarAmountMeasurement(availableWidth: proxy.size.width)
                )
            }
            .allowsHitTesting(false)
        }
        .background(alignment: .leading) {
            number
                .fixedSize(horizontal: true, vertical: true)
                .hidden()
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: PPCartFloatingBarAmountMeasurementKey.self,
                            value: PPCartFloatingBarAmountMeasurement(numberWidth: proxy.size.width)
                        )
                    }
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .onPreferenceChange(PPCartFloatingBarAmountMeasurementKey.self) { next in
            guard next != measurement else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                measurement = next
            }
        }
    }
}

// MARK: - App-language presentation, never cart arithmetic

private struct PPCartFloatingBarCopy {
    let isRTL: Bool
    let locale: Locale
    let count: String
    let amount: String?
    let currency: String
    let accessibilityValue: String

    let totalLabel: String
    let addedLabel: String
    let reviewAction: String
    let reviewTotal: String
    let openHint: String

    init(state: PPCartFloatingBarState) {
        totalLabel = Self.localized("Total")
        addedLabel = Self.localized("AddedToCart")
        reviewAction = Self.localized("checkout_review_cart_action")
        reviewTotal = Self.localized("floating_cart_review_total")
        openHint = Self.localized("a11y_btn_cart_hint")
        isRTL = Language.isRTL()
        locale = Locale(identifier: isRTL ? "ar_QA" : "en_QA")
        let formats = isRTL ? Self.arabicFormats : Self.englishFormats
        let quantity = max(0, state.itemCount)
        let exactCount = formats.count.string(from: NSNumber(value: quantity)) ?? String(quantity)

        let countKey: String
        switch quantity {
        case 0: countKey = "floating_cart_count_zero"
        case 1: countKey = "floating_cart_count_one"
        case 2: countKey = "floating_cart_count_two"
        default:
            let remainder = quantity % 100
            if isRTL && (3...10).contains(remainder) {
                countKey = "floating_cart_count_few"
            } else if isRTL && (11...99).contains(remainder) {
                countKey = "floating_cart_count_many"
            } else {
                countKey = "floating_cart_count_other"
            }
        }
        count = String(format: Self.localized(countKey), locale: locale, Self.isolatedNumber(exactCount))
        let displayCurrency = Self.localized("Rials")
        currency = displayCurrency

        // Format the supplied CartManager total; never substitute a made-up zero or
        // derive a subtotal. Excessively long values remain available to VoiceOver.
        let formattedAmount = state.totalAmount.isFinite && state.totalAmount >= 0
            ? formats.amount.string(from: NSNumber(value: state.totalAmount)) : nil
        amount = formattedAmount.flatMap { value in
            value.count <= 20 ? Self.isolatedNumber(value) : nil
        }
        let spokenAmount = formattedAmount.map {
            Self.isolatedNumber($0) + " " + displayCurrency
        } ?? reviewTotal
        accessibilityValue = String(
            format: Self.localized("floating_cart_accessibility_value"),
            locale: locale,
            count,
            spokenAmount
        )
    }

    private static func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? key
    }

    private static func isolatedNumber(_ value: String) -> String {
        "\u{2066}" + value + "\u{2069}"
    }

    /// Construct once per app language. These formatters are never mutated
    /// after construction, and no formatting runs inside the view's body.
    private struct Formats {
        let count: NumberFormatter
        let amount: NumberFormatter

        init(localeIdentifier: String) {
            let locale = Locale(identifier: localeIdentifier)
            count = NumberFormatter()
            count.locale = locale
            count.numberStyle = .decimal
            count.usesGroupingSeparator = false
            count.maximumFractionDigits = 0

            amount = NumberFormatter()
            amount.locale = locale
            amount.numberStyle = .decimal
            amount.minimumFractionDigits = 2
            amount.maximumFractionDigits = 2
            amount.usesGroupingSeparator = true
        }
    }

    private static let arabicFormats = Formats(localeIdentifier: "ar_QA")
    private static let englishFormats = Formats(localeIdentifier: "en_QA")
}

private struct PPCartFloatingBarPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(
            PPCartFloatingBarPressFeedback(isPressed: configuration.isPressed)
        )
    }
}

/// Environment is read by an installed modifier, including Reduce Motion
/// changes made while the cart is visible.
private struct PPCartFloatingBarPressFeedback: ViewModifier {
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? (isPressed ? 0.82 : 1) : 0.46)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: isPressed
            )
    }
}
