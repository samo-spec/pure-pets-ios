//  PPCartFloatingBarView.swift
//  Pure Pets

import SwiftUI

/// One permanent review action while the current source has a nonempty cart.
/// Only the background crosses the safe-area boundary. The root measures the
/// content above that boundary for the product list's trailing spacer.
public struct PPCartFloatingBarView: View {
    public let state: PPCartFloatingBarState
    public let onTap: () -> Void

    private let copy: PPCartFloatingBarCopy

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .headline) private var symbolSize: CGFloat = 20

    public init(state: PPCartFloatingBarState, onTap: @escaping () -> Void) {
        self.state = state
        self.onTap = onTap
        self.copy = PPCartFloatingBarCopy(state: state)
    }

    public var body: some View {
        Button(action: onTap) {
            content
                .frame(maxWidth: 600)
                .padding(.horizontal, PPSpace.base)
                .padding(.top, PPBottomDecisionBarGeometry.contentPadding)
                .padding(.bottom, PPBottomDecisionBarGeometry.bottomBreathingRoom)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPCartFloatingBarPressStyle())
        .background {
            Color.ppSurfaceElevated
                .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(contrast == .increased ? Color.ppTextPrimary : Color.ppSurfaceBorder)
                .frame(height: contrast == .increased ? 1 : 1 / displayScale)
                .ignoresSafeArea(.container, edges: .horizontal)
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
    }

    @ViewBuilder
    private var content: some View {
        if #available(iOS 16.0, *), !dynamicTypeSize.isAccessibilitySize {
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
        Text(verbatim: copy.totalLabel + " · " + copy.count)
            .font(contextFont)
            .foregroundStyle(secondaryInk)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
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
    let reviewAction: String
    let reviewTotal: String
    let openHint: String

    init(state: PPCartFloatingBarState) {
        totalLabel = Self.localized("Total")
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
