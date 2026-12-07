import SwiftUI
import UIKit

enum PPProductCardActionMetrics {
    /// Fixed across add / options / progress / quantity at each text size.
    static func height(for size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .accessibility1: return 60
        case .accessibility2: return 68
        case .accessibility3: return 80
        case .accessibility4: return 92
        case .accessibility5: return 104
        default: return 44
        }
    }
}

/// A single, quiet action surface for Home product cards. Both direct-add and
/// option-selection paths use this label; cart authority stays with the caller.
struct PPProductCardActionLabel: View {
    let title: String
    let symbol: String
    let height: CGFloat
    var tint: Color = .ppPrimary
    var isProcessing = false
    var prominent = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                if isProcessing {
                    ProgressView().tint(prominent ? .white : tint)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .id(symbol)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)

            Text(title)
                .font(.custom("Beiruti-Medium", size: 15, relativeTo: .callout))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(prominent ? Color.white : tint)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            if prominent {
                RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius, style: .continuous)
                    .fill(Color.ppPrimary)
            } else {
                PPProductCardActionSurface(tint: tint)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: symbol)
    }
}

struct PPProductCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(PPProductCardPressFeedback(isPressed: configuration.isPressed))
    }
}

/// Shared by the direct-add and universal-card styles. Read the environment in
/// an installed modifier rather than manually invoking another ButtonStyle.
struct PPProductCardPressFeedback: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(isPressed ? 0.86 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.9),
                       value: isPressed)
    }
}

private struct PPProductCardActionSurface: View {
    let tint: Color
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius, style: .continuous)
            .fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.075))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: PPUniversalCardMetrics.actionCornerRadius, style: .continuous)
                        .strokeBorder(tint.opacity(0.65), lineWidth: 1)
                }
            }
    }
}

private enum AddToCartFlightAnchor: Hashable {
    case addIcon
    case cart
    case quantityIncrease
    case quantityStatus
    case quantityDecrease
}

private enum CartQuantityDirection: Equatable {
    case none
    case increase
    case decrease
}

private struct AddToCartFlightAnchorPreferenceKey: PreferenceKey {
    static var defaultValue: [AddToCartFlightAnchor: Anchor<CGRect>] = [:]

    static func reduce(
        value: inout [AddToCartFlightAnchor: Anchor<CGRect>],
        nextValue: () -> [AddToCartFlightAnchor: Anchor<CGRect>]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

public struct AnimatedAddToCartOutcome: Equatable {
    public let cartCount: Int
    public let addedQuantity: Int

    public init(cartCount: Int, addedQuantity: Int) {
        self.cartCount = max(0, cartCount)
        self.addedQuantity = max(0, addedQuantity)
    }
}

/// A production-ready add-to-cart control with an async-safe, causal success animation.
///
/// The supplied action returns the authoritative cart quantity. The button keeps the
/// previous quantity visible while work is in flight, then updates it when the item
/// visually lands in the cart. Supplying ``QuantityMode`` turns the same owner into
/// the signature add → confirmation → quantity control while preserving the
/// caller's cart state and business logic.
public struct AnimatedAddToCartButton: View {
    public enum PresentationStyle: Equatable {
        case standard
        case accessoryDecisionRail
        /// Matches the compact 50pt commerce-holder rail while retaining the
        /// shared cart destination required for the add-to-cart flight.
        case commerceHolder
        /// Home's full-width, flat product action, shared with variant products.
        case productCard
    }

    /// Optional externally-owned quantity state for the signature one-control flow.
    ///
    /// The component never mutates cart or inventory state directly. Each action
    /// emits an intent, and the caller updates `quantity` from its authoritative
    /// store. A value of zero shows the add state; a positive value shows the
    /// quantity state.
    public struct QuantityMode {
        fileprivate let quantity: Binding<Int>
        fileprivate let minimumQuantity: Int
        fileprivate let maximumQuantity: Int
        fileprivate let inCartTitle: String
        fileprivate let quantityAccessibilityValue: (Int) -> String
        fileprivate let increaseAccessibilityLabel: String
        fileprivate let decreaseAccessibilityLabel: String
        fileprivate let removeAccessibilityLabel: String
        fileprivate let increaseAccessibilityIdentifier: String?
        fileprivate let decreaseAccessibilityIdentifier: String?
        fileprivate let removeAccessibilityIdentifier: String?
        fileprivate let isEnabled: Bool
        fileprivate let canRemove: Bool
        fileprivate let controlHeight: CGFloat
        fileprivate let minimumHitHeight: CGFloat
        fileprivate let onIncrement: @MainActor () -> Void
        fileprivate let onDecrement: @MainActor () -> Void
        fileprivate let onRemove: @MainActor () -> Void

        public init(
            quantity: Binding<Int>,
            minimumQuantity: Int = 1,
            maximumQuantity: Int = 99,
            inCartTitle: String,
            quantityAccessibilityValue: @escaping (Int) -> String,
            increaseAccessibilityLabel: String,
            decreaseAccessibilityLabel: String,
            removeAccessibilityLabel: String,
            increaseAccessibilityIdentifier: String? = nil,
            decreaseAccessibilityIdentifier: String? = nil,
            removeAccessibilityIdentifier: String? = nil,
            isEnabled: Bool = true,
            canRemove: Bool = true,
            controlHeight: CGFloat = 40,
            minimumHitHeight: CGFloat? = nil,
            onIncrement: @escaping @MainActor () -> Void,
            onDecrement: @escaping @MainActor () -> Void,
            onRemove: @escaping @MainActor () -> Void
        ) {
            let safeMinimum = max(1, minimumQuantity)

            self.quantity = quantity
            self.minimumQuantity = safeMinimum
            self.maximumQuantity = max(safeMinimum, maximumQuantity)
            self.inCartTitle = inCartTitle
            self.quantityAccessibilityValue = quantityAccessibilityValue
            self.increaseAccessibilityLabel = increaseAccessibilityLabel
            self.decreaseAccessibilityLabel = decreaseAccessibilityLabel
            self.removeAccessibilityLabel = removeAccessibilityLabel
            self.increaseAccessibilityIdentifier =
                increaseAccessibilityIdentifier
            self.decreaseAccessibilityIdentifier =
                decreaseAccessibilityIdentifier
            self.removeAccessibilityIdentifier =
                removeAccessibilityIdentifier
            self.isEnabled = isEnabled
            self.canRemove = canRemove
            let safeControlHeight = max(34, controlHeight)
            self.controlHeight = safeControlHeight
            self.minimumHitHeight = max(
                safeControlHeight,
                minimumHitHeight ?? safeControlHeight
            )
            self.onIncrement = onIncrement
            self.onDecrement = onDecrement
            self.onRemove = onRemove
        }
    }

    @Binding private var cartCount: Int

    private let title: String
    private let addingTitle: String
    private let addedTitle: String
    private let retryTitle: String
    private let tint: Color
    private let itemSymbol: String
    private let isEnabled: Bool
    private let presentationStyle: PresentationStyle
    private let onCartTap: (() -> Void)?
    private let quantityMode: QuantityMode?
    private let onAdd: @MainActor () async throws -> AnimatedAddToCartOutcome

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.isHomeFeedShelf) private var isHomeFeedShelf

    @Namespace private var cartControlMorph
    @State private var phase: Phase = .idle
    @State private var displayedCount: Int
    @State private var flightProgress: CGFloat = 0
    @State private var cartImpact: CGFloat = 0
    @State private var badgeScale: CGFloat = 1
    @State private var lastAddedQuantity = 0
    @State private var actionTask: Task<Void, Never>?
    @State private var displayedQuantity: Int
    @State private var quantityDirection: CartQuantityDirection = .none
    @State private var quantityFlightProgress: CGFloat = 0
    @State private var quantityImpact: CGFloat = 0
    @State private var quantityImpulseID = 0
    @State private var showsQuantityFlight = false
    @State private var quantityMotionTask: Task<Void, Never>?
    @State private var failureShakeProgress: CGFloat = 0

    private let cornerRadius: CGFloat

    public init(
        cartCount: Binding<Int>,
        title: String = "Add to Cart",
        addingTitle: String = "Adding…",
        addedTitle: String = "Added",
        retryTitle: String = "Try Again",
        tint: Color = .ppPrimary,
        itemSymbol: String = "shippingbox.fill",
        isEnabled: Bool = true,
        cornerRadius: CGFloat = 20,
        presentationStyle: PresentationStyle = .standard,
        onCartTap: (() -> Void)? = nil,
        quantityMode: QuantityMode? = nil,
        onAdd: @escaping @MainActor () async throws -> AnimatedAddToCartOutcome
    ) {
        self._cartCount = cartCount
        self.title = title
        self.addingTitle = addingTitle
        self.addedTitle = addedTitle
        self.retryTitle = retryTitle
        self.tint = tint
        self.itemSymbol = itemSymbol
        self.isEnabled = isEnabled
        self.cornerRadius = cornerRadius
        self.presentationStyle = presentationStyle
        self.onCartTap = onCartTap
        self.quantityMode = quantityMode
        self.onAdd = onAdd
        self._displayedCount = State(initialValue: max(0, cartCount.wrappedValue))
        self._displayedQuantity = State(
            initialValue: max(0, quantityMode?.quantity.wrappedValue ?? 0)
        )
    }

    private var buttonShape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: cornerRadius,
            style: .continuous
        )
    }

    public var body: some View {
        ZStack {
            if isHomeFeedShelf && presentationStyle == .productCard {
                // A hidden stepper otherwise contributes its minimum width to the resting button.
                if showsQuantityControl {
                    quantityControl
                } else {
                    productCardAddButton
                }
            } else if quantityMode != nil {
                signatureQuantityAction
            } else {
                legacyAddControl
            }
        }
        .animation(quantityControlTransitionAnimation, value: showsQuantityControl)
        .overlayPreferenceValue(AddToCartFlightAnchorPreferenceKey.self) { anchors in
            GeometryReader { proxy in
                ZStack {
                    flightLayer(
                        in: proxy.size,
                        anchors: anchors,
                        proxy: proxy
                    )

                    quantityFlightLayer(
                        in: proxy.size,
                        anchors: anchors,
                        proxy: proxy
                    )
                }
            }
            .allowsHitTesting(false)
        }
        .onChange(of: cartCount) { newCount in
            guard !phase.locksInteraction else { return }
            displayedCount = max(0, newCount)
        }
        .onChange(of: authoritativeQuantity) { newQuantity in
            handleQuantityChange(newQuantity)
        }
        .onAppear {
            displayedQuantity = authoritativeQuantity
        }
        .onDisappear {
            actionTask?.cancel()
            actionTask = nil
            quantityMotionTask?.cancel()
            quantityMotionTask = nil
        }
    }

    private var signatureQuantityAction: some View {
        ZStack {
            primaryAddButton(signature: true)
                .opacity(showsQuantityControl ? 0 : 1)
                .scaleEffect(
                    x: reduceMotion || !showsQuantityControl ? 1 : 1.012,
                    y: reduceMotion || !showsQuantityControl ? 1 : 0.91
                )
                .allowsHitTesting(!showsQuantityControl)
                .accessibilityHidden(showsQuantityControl)
                .zIndex(showsQuantityControl ? 0 : 1)

            quantityControl
                .opacity(showsQuantityControl ? 1 : 0)
                .scaleEffect(
                    x: reduceMotion || showsQuantityControl ? 1 : 0.988,
                    y: reduceMotion || showsQuantityControl ? 1 : 0.91
                )
                .allowsHitTesting(showsQuantityControl)
                .accessibilityHidden(!showsQuantityControl)
                .zIndex(showsQuantityControl ? 1 : 0)
        }
    }

    @ViewBuilder
    private var legacyAddControl: some View {
        switch presentationStyle {
        case .standard:
            HStack(spacing: 10) {
                primaryAddButton(signature: false)

                cartButton
            }
            .padding(.trailing, 2)
        case .accessoryDecisionRail:
            accessoryDecisionRailControl
        case .commerceHolder:
            commerceHolderControl
        case .productCard:
            primaryAddButton(signature: false)
        }
    }

    private var accessoryDecisionRailControl: some View {
        HStack(spacing: PPSpace.sm) {
            primaryAddButton(signature: false)
                .frame(maxWidth: .infinity)

            cartButton
        }
        .padding(PPSpace.xs)
        .background {
            buttonShape
                .fill(
                    Color.ppSecondarySurface.opacity(
                        colorScheme == .dark ? 0.72 : 0.62
                    )
                )
        }
        .overlay {
            buttonShape.strokeBorder(
                tint.opacity(colorScheme == .dark ? 0.24 : 0.12),
                lineWidth: 1
            )
        }
    }

    private var commerceHolderControl: some View {
        HStack(spacing: PPSpace.sm) {
            primaryAddButton(signature: false)
                .frame(maxWidth: .infinity)

            cartButton
        }
    }

    @ViewBuilder
    private func primaryAddButton(signature: Bool) -> some View {
        if presentationStyle == .productCard {
            productCardAddButton
        } else {
            traditionalAddButton(signature: signature)
        }
    }

    private var productCardAddButton: some View {
        Button(action: beginAdd) {
            PPProductCardActionLabel(
                title: currentTitle,
                symbol: phase == .success ? "checkmark" : (phase == .failure ? "arrow.clockwise" : "cart.badge.plus"),
                height: signatureControlHeight,
                tint: phase == .failure ? .ppError : tint,
                isProcessing: phase == .processing || phase == .flying,
                prominent: false
            )
        }
        .buttonStyle(PPProductCardButtonStyle())
        .disabled(!isEnabled || phase.locksInteraction)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(currentTitle)
        .accessibilityHint(accessibilityHint)
    }

    private func traditionalAddButton(signature: Bool) -> some View {
        Button(action: beginAdd) {
            ZStack {
                buttonShape
                    .fill(
                        LinearGradient(
                            colors: buttonSurfaceColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                buttonShape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                buttonForeground.opacity(
                                    isEnabled ? 0.34 : 0.10
                                ),
                                buttonForeground.opacity(
                                    isEnabled ? 0.08 : 0.04
                                ),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )

                phaseSurfaceGlow

                HStack(
                    spacing: usesCompactSignatureControl
                        ? PPSpace.sm
                        : PPSpace.md
                ) {
                    leadingStatus
                        .modifier(
                            CartControlMorphModifier(
                                id: "cart-control-action",
                                namespace: cartControlMorph,
                                isSource: !showsQuantityControl,
                                isEnabled: !reduceMotion &&
                                    quantityMode != nil
                            )
                        )

                    phaseTitle

                    Spacer(minLength: signature ? PPSpace.xs : PPSpace.sm)
                }
                .foregroundStyle(buttonForeground)
                .padding(
                    .horizontal,
                    signature
                        ? (usesCompactSignatureControl
                            ? PPSpace.sm
                            : PPSpace.lg)
                        : (usesDecisionRailAppearance
                            ? PPSpace.base
                            : 14)
                )
            }
            .frame(
                maxWidth: signature ? .infinity : nil,
                minHeight: signature ? signatureControlHeight : legacyControlHeight,
                maxHeight: signature ? signatureControlHeight : nil
            )
            .contentShape(buttonShape)
        }
        .buttonStyle(CartPressStyle(reduceMotion: reduceMotion))
        .frame(
            minHeight: signature ? signatureHitHeight : nil
        )
        .contentShape(Rectangle())
        .modifier(
            CartFailureShakeEffect(
                progress: failureShakeProgress,
                amplitude: reduceMotion ? 0 : 5
            )
        )
        .disabled(!isEnabled || phase.locksInteraction)
        .shadow(
            color: signature && isEnabled
                ? tint.opacity(colorScheme == .dark ? 0.22 : 0.18)
                : .clear,
            radius: signature
                ? (usesCompactSignatureControl ? 8 : 15)
                : 0,
            y: signature
                ? (usesCompactSignatureControl ? 4 : 8)
                : 0
        )
        .accessibilityLabel(currentTitle)
        .accessibilityHint(accessibilityHint)
    }

    private var phaseTitle: some View {
        ZStack(alignment: .leading) {
            Text(currentTitle)
                .font(PPAccessoryTypography.bodyBold)
                .multilineTextAlignment(.leading)
                .lineLimit(
                    usesDecisionRailAppearance &&
                        dynamicTypeSize.isAccessibilitySize
                        ? 2
                        : 1
                )
                .minimumScaleFactor(0.78)
                .id(currentTitle)
                .transition(phaseTitleTransition)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .animation(phaseTitleAnimation, value: currentTitle)
        .layoutPriority(1)
    }

    private var phaseTitleTransition: AnyTransition {
        guard !reduceMotion else {
            return .opacity
        }

        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 6)),
            removal: .opacity.combined(with: .offset(y: -4))
        )
    }

    @ViewBuilder
    private var phaseSurfaceGlow: some View {
        switch phase {
        case .processing, .flying:
            buttonShape
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.18),
                            Color.clear,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .transition(.opacity)
        case .success:
            buttonShape
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.22),
                            Color.clear,
                        ],
                        center: .leading,
                        startRadius: 0,
                        endRadius: 90
                    )
                )
                .transition(.opacity)
        case .idle, .failure:
            EmptyView()
        }
    }

    private var authoritativeQuantity: Int {
        max(0, quantityMode?.quantity.wrappedValue ?? 0)
    }

    private var showsQuantityControl: Bool {
        quantityMode != nil &&
            authoritativeQuantity > 0 &&
            phase == .idle
    }

    private var signatureControlHeight: CGFloat {
        let preferredHeight = quantityMode?.controlHeight ?? 40
        let accessibilityMinimum: CGFloat = dynamicTypeSize.isAccessibilitySize
            ? 52
            : 32

        return max(preferredHeight, accessibilityMinimum)
    }

    private var signatureHitHeight: CGFloat {
        let preferredHeight = quantityMode?.minimumHitHeight
            ?? signatureControlHeight
        let accessibilityMinimum: CGFloat = dynamicTypeSize.isAccessibilitySize
            ? 52
            : min(32, preferredHeight)
        return max(preferredHeight, accessibilityMinimum)
    }

    private var quantityActionSize: CGFloat {
        presentationStyle == .productCard ? min(52, signatureControlHeight) : signatureControlHeight
    }

    private var usesCompactSignatureControl: Bool {
        signatureControlHeight < 58
    }

    private var legacyControlHeight: CGFloat {
        switch presentationStyle {
        case .standard:
            return 52
        case .accessoryDecisionRail:
            return dynamicTypeSize.isAccessibilitySize
                ? 72
                : PPBottomDecisionBarGeometry.controlHeight
        case .commerceHolder:
            return dynamicTypeSize.isAccessibilitySize
                ? 64
                : PPBottomDecisionBarGeometry.controlHeight - PPSpace.sm
        case .productCard:
            return PPProductCardActionMetrics.height(for: dynamicTypeSize)
        }
    }

    private var usesDecisionRailAppearance: Bool {
        presentationStyle == .accessoryDecisionRail ||
            presentationStyle == .commerceHolder
    }

    private var decisionRailUtilityControlSize: CGFloat {
        presentationStyle == .commerceHolder
            ? PPBottomDecisionBarGeometry.controlHeight - PPSpace.sm
            : PPBottomDecisionBarGeometry.utilityControlSize
    }

    private var decisionRailUtilityOuterPadding: CGFloat {
        presentationStyle == .commerceHolder ? 0 : PPSpace.xs
    }

    @ViewBuilder
    private var quantityControl: some View {
        if let quantityMode {
            let shape = RoundedRectangle(
                cornerRadius: cornerRadius,
                style: .continuous
            )

            HStack(spacing: 2) {
                if presentationStyle == .commerceHolder || presentationStyle == .productCard {
                    quantityActionButton(
                        isIncrease: false,
                        mode: quantityMode
                    )

                    quantityRailDivider

                    quantityStatus(mode: quantityMode)

                    quantityRailDivider

                    quantityActionButton(
                        isIncrease: true,
                        mode: quantityMode
                    )
                } else {
                    quantityActionButton(
                        isIncrease: true,
                        mode: quantityMode
                    )

                    quantityRailDivider

                    quantityStatus(mode: quantityMode)

                    quantityRailDivider

                    quantityActionButton(
                        isIncrease: false,
                        mode: quantityMode
                    )
                }
            }
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: signatureHitHeight)
            .background {
                Group {
                    if presentationStyle == .productCard {
                        shape.fill(Color.ppPrimary)
                    } else if presentationStyle == .commerceHolder {
                        shape.fill(Color.ppSecondarySurface)
                    } else {
                        ZStack {
                            shape.fill(Color.ppForeground)
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(
                                            colorScheme == .dark ? 0.18 : 0.10
                                        ),
                                        tint.opacity(
                                            colorScheme == .dark ? 0.08 : 0.035
                                        ),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                }
                .frame(height: signatureControlHeight)
            }
            .overlay {
                Group {
                    if presentationStyle == .productCard {
                        Color.clear
                    } else if presentationStyle == .commerceHolder {
                        shape.strokeBorder(
                            Color.ppSurfaceBorder.opacity(
                                colorScheme == .dark ? 0.90 : 0.78
                            ),
                            lineWidth: 1
                        )
                    } else {
                        ZStack {
                            shape.strokeBorder(
                                tint.opacity(
                                    colorScheme == .dark ? 0.38 : 0.24
                                ),
                                lineWidth: 1.25
                            )

                            shape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(
                                                colorScheme == .dark ? 0.10 : 0.72
                                            ),
                                            Color.clear,
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.75
                                )
                        }
                    }
                }
                .frame(height: signatureControlHeight)
            }
            .shadow(
                color: presentationStyle == .commerceHolder || presentationStyle == .productCard
                    ? .clear
                    : tint.opacity(colorScheme == .dark ? 0.14 : 0.11),
                radius: presentationStyle == .commerceHolder
                    ? 0
                    : (usesCompactSignatureControl ? 8 : 14),
                y: presentationStyle == .commerceHolder
                    ? 0
                    : (usesCompactSignatureControl ? 4 : 7)
            )
            .contentShape(shape)
            .opacity(quantityMode.isEnabled ? 1 : 0.62)
        }
    }

    private var quantityRailDivider: some View {
        Capsule(style: .continuous)
            .fill(
                presentationStyle == .productCard
                    ? Color.white.opacity(0.24)
                    : tint.opacity(colorScheme == .dark ? 0.20 : 0.12)
            )
            .frame(width: 1, height: max(18, signatureControlHeight - 20))
            .accessibilityHidden(true)
    }

    private func quantityActionButton(
        isIncrease: Bool,
        mode: QuantityMode
    ) -> some View {
        let isRemove = !isIncrease &&
            displayedQuantity <= mode.minimumQuantity
        let canIncrement = displayedQuantity < mode.maximumQuantity
        let canDecrease = displayedQuantity > mode.minimumQuantity ||
            mode.canRemove
        let isActionEnabled = mode.isEnabled &&
            (isIncrease ? canIncrement : canDecrease)
        let symbol = isIncrease
            ? "plus"
            : (isRemove ? "trash" : "minus")
        let accessibilityLabel = isIncrease
            ? mode.increaseAccessibilityLabel
            : (
                isRemove
                    ? mode.removeAccessibilityLabel
                    : mode.decreaseAccessibilityLabel
            )
        let accessibilityIdentifier = isIncrease
            ? mode.increaseAccessibilityIdentifier
            : (
                isRemove
                    ? mode.removeAccessibilityIdentifier
                    : mode.decreaseAccessibilityIdentifier
            )
        let actionTint = presentationStyle == .productCard
            ? Color.white
            : (isRemove ? Color.ppError : tint)
        let visualSize = max(
            30,
            min(38, quantityActionSize - 8)
        )
        let anchorKey: AddToCartFlightAnchor = isIncrease
            ? .quantityIncrease
            : .quantityDecrease

        return Button {
            if isIncrease {
                performQuantityAction(
                    direction: .increase,
                    action: mode.onIncrement
                )
            } else if isRemove {
                performQuantityAction(
                    direction: .decrease,
                    action: mode.onRemove
                )
            } else {
                performQuantityAction(
                    direction: .decrease,
                    action: mode.onDecrement
                )
            }
        } label: {
            ZStack {
                Image(systemName: symbol)
                    .font(
                        .system(
                            size: isRemove ? 15 : 17,
                            weight: .semibold
                        )
                    )
                    .id(symbol)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.5).combined(with: .opacity)
                    )
            }
            .frame(width: visualSize, height: visualSize)
            .frame(width: quantityActionSize, height: quantityActionSize)
            .foregroundStyle(actionTint)
            .contentShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
        }
        .buttonStyle(
            QuantityActionPressStyle(
                tint: actionTint,
                reduceMotion: reduceMotion
            )
        )
        .frame(
            minWidth: presentationStyle == .productCard ? quantityActionSize : signatureHitHeight,
            minHeight: signatureHitHeight
        )
        .contentShape(Rectangle())
        .disabled(!isActionEnabled)
        .opacity(isActionEnabled ? 1 : 0.38)
        .animation(quantitySymbolAnimation, value: symbol)
        .modifier(
            CartControlMorphModifier(
                id: "cart-control-action",
                namespace: cartControlMorph,
                isSource: showsQuantityControl,
                isEnabled: !reduceMotion && isIncrease
            )
        )
        .anchorPreference(
            key: AddToCartFlightAnchorPreferenceKey.self,
            value: .bounds
        ) { anchor in
            [anchorKey: anchor]
        }
        .accessibilityLabel(accessibilityLabel)
        .modifier(
            CartAccessibilityIdentifierModifier(
                identifier: accessibilityIdentifier
            )
        )
        .accessibilitySortPriority(
            isIncrease ? 3 : 1
        )
    }

    private func quantityStatus(mode: QuantityMode) -> some View {
        Group {
            if onCartTap != nil {
                Button {
                    onCartTap?()
                } label: {
                    quantityStatusLabel(mode: mode)
                }
                .buttonStyle(CartPressStyle(reduceMotion: reduceMotion))
            } else {
                quantityStatusLabel(mode: mode)
            }
        }
        .frame(maxWidth: .infinity, minHeight: signatureHitHeight)
        .contentShape(Rectangle())
        .anchorPreference(
            key: AddToCartFlightAnchorPreferenceKey.self,
            value: .bounds
        ) { anchor in
            [.quantityStatus: anchor]
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode.inCartTitle)
        .accessibilityValue(
            mode.quantityAccessibilityValue(displayedQuantity)
        )
        .accessibilitySortPriority(2)
        .accessibilityAdjustableAction { adjustment in
            guard mode.isEnabled else { return }

            switch adjustment {
            case .increment where displayedQuantity < mode.maximumQuantity:
                performQuantityAction(
                    direction: .increase,
                    action: mode.onIncrement
                )
            case .decrement where displayedQuantity > mode.minimumQuantity:
                performQuantityAction(
                    direction: .decrease,
                    action: mode.onDecrement
                )
            case .decrement where mode.canRemove:
                performQuantityAction(
                    direction: .decrease,
                    action: mode.onRemove
                )
            default:
                break
            }
        }
    }

    private func quantityStatusLabel(mode: QuantityMode) -> some View {
        let compactHomeCount = isHomeFeedShelf && presentationStyle == .productCard
        return Group {
            if compactHomeCount {
                Text(PPAccessoryViewerL10n.integer(displayedQuantity))
                    .font(.custom("Beiruti-Bold", size: 16, relativeTo: .callout))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(Color.white)
            } else {
                fullQuantityStatusLabel(mode: mode)
            }
        }
    }

    private func fullQuantityStatusLabel(mode: QuantityMode) -> some View {
        HStack(spacing: usesCompactSignatureControl ? 5 : 7) {
            Image(systemName: "cart.fill")
                .font(
                    .system(
                        size: usesCompactSignatureControl ? 12 : 14,
                        weight: .semibold
                    )
                )
                .scaleEffect(
                    reduceMotion || presentationStyle == .commerceHolder
                        ? 1
                        : 1 + (0.08 * quantityImpact)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: -1) {
                if !usesCompactSignatureControl {
                    Text(mode.inCartTitle)
                        .font(PPAccessoryTypography.captionBold)
                        .foregroundStyle(
                            Color.ppTextSecondary
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }

                ZStack {
                    Text(
                        PPAccessoryViewerL10n.integer(
                            displayedQuantity
                        )
                    )
                    .font(
                        .custom(
                            "Beiruti-Bold",
                            size: usesCompactSignatureControl ? 16 : 18,
                            relativeTo: .callout
                        )
                    )
                    .monospacedDigit()
                    .id(displayedQuantity)
                    .transition(quantityNumberTransition)
                }
                .frame(minWidth: 20, alignment: .leading)
            }
        }
        .padding(.horizontal, usesCompactSignatureControl ? 9 : 12)
        .frame(
            minWidth: usesCompactSignatureControl ? 52 : 68,
            minHeight: max(30, signatureControlHeight - 10)
        )
        .background {
            if presentationStyle == .commerceHolder {
                Color.clear
            } else {
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
                .fill(
                    Color.ppForeground.opacity(
                        colorScheme == .dark ? 0.88 : 0.96
                    )
                )
                .overlay {
                    RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                    .fill(
                        tint.opacity(
                            colorScheme == .dark ? 0.09 : 0.045
                        )
                    )
                }
            }
        }
        .overlay {
            if presentationStyle != .commerceHolder {
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
                .strokeBorder(
                    tint.opacity(
                        0.18 + (0.16 * quantityImpact)
                    ),
                    lineWidth: 1
                )
            }
        }
        .clipped()
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity, alignment: .center)
        .scaleEffect(
            x: reduceMotion || presentationStyle == .commerceHolder
                ? 1
                : 1 + (0.045 * quantityImpact),
            y: reduceMotion || presentationStyle == .commerceHolder
                ? 1
                : 1 - (0.055 * quantityImpact)
        )
        .offset(
            y: reduceMotion || presentationStyle == .commerceHolder
                ? 0
                : -1.5 * quantityImpact
        )
        .rotationEffect(
            .degrees(
                reduceMotion || presentationStyle == .commerceHolder
                    ? 0
                    : Double(
                        quantityDirection == .increase ? -0.8 : 0.8
                    ) * Double(quantityImpact)
            )
        )
        .shadow(
            color: presentationStyle == .commerceHolder
                ? .clear
                : tint.opacity(0.12 * quantityImpact),
            radius: presentationStyle == .commerceHolder
                ? 0
                : 6 * quantityImpact,
            y: presentationStyle == .commerceHolder
                ? 0
                : 3 * quantityImpact
        )
        .animation(quantityNumberAnimation, value: displayedQuantity)
        .animation(quantityImpactAnimation, value: quantityImpact)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var cartButton: some View {
        if usesDecisionRailAppearance {
            Button(action: {
                onCartTap?()
            }) {
                accessoryDecisionRailCartIndicator
            }
            .buttonStyle(CartPressStyle(reduceMotion: reduceMotion))
            .disabled(!isEnabled && onCartTap == nil)
        } else if #available(iOS 26.0, *) {
            ZStack(alignment: .topTrailing) {
                PPAccessoryGlassButtonRepresentable(
                    symbol: "cart.fill",
                    tint: isEnabled ? tint : Color.ppTextSecondary,
                    action: { onCartTap?() }
                )
                .frame(width: 52, height: 52)
                .scaleEffect(
                    x: 1 + (0.06 * cartImpact),
                    y: 1 - (0.12 * cartImpact),
                    anchor: .center
                )
                .rotationEffect(
                    .degrees(Double(-3 * direction * cartImpact))
                )
                .offset(x: 3 * direction * cartImpact)
                .anchorPreference(
                    key: AddToCartFlightAnchorPreferenceKey.self,
                    value: .bounds
                ) { anchor in
                    [.cart: anchor]
                }

                if displayedCount > 0 {
                    Text(PPAccessoryViewerL10n.integer(displayedCount))
                        .font(PPAccessoryTypography.captionBold)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(
                            Capsule(style: .continuous)
                                .fill(tint)
                        )
                        .scaleEffect(badgeScale)
                        .offset(x: 6 * direction, y: -6)
                        .transition(.scale(scale: 0.55).combined(with: .opacity))
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(PPAccessoryViewerL10n.text("accessory_view_open_cart"))
        } else {
            Button(action: {
                onCartTap?()
            }) {
                cartIndicator
            }
            .buttonStyle(CartPressStyle(reduceMotion: reduceMotion))
            .disabled(!isEnabled && onCartTap == nil)
        }
    }

    private var accessoryDecisionRailCartIndicator: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                RoundedRectangle(
                    cornerRadius: max(PPCorner.small, cornerRadius - PPSpace.xs),
                    style: .continuous
                )
                .fill(Color.ppForeground)

                RoundedRectangle(
                    cornerRadius: max(PPCorner.small, cornerRadius - PPSpace.xs),
                    style: .continuous
                )
                .fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.08))

                Image(systemName: "cart.fill")
                    .font(.system(size: 18, weight: .bold))
            }
            .frame(
                width: decisionRailUtilityControlSize,
                height: decisionRailUtilityControlSize
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: max(PPCorner.small, cornerRadius - PPSpace.xs),
                    style: .continuous
                )
                .strokeBorder(
                    tint.opacity(colorScheme == .dark ? 0.34 : 0.18),
                    lineWidth: 1
                )
            }
            .foregroundStyle(isEnabled ? tint : Color.ppTextSecondary)
            .scaleEffect(
                x: 1 + (0.05 * cartImpact),
                y: 1 - (0.10 * cartImpact),
                anchor: .center
            )
            .rotationEffect(
                .degrees(Double(-2.5 * direction * cartImpact))
            )
            .offset(x: 2 * direction * cartImpact)
            .anchorPreference(
                key: AddToCartFlightAnchorPreferenceKey.self,
                value: .bounds
            ) { anchor in
                [.cart: anchor]
            }

            if displayedCount > 0 {
                Text(PPAccessoryViewerL10n.integer(displayedCount))
                    .font(PPAccessoryTypography.captionBold)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint)
                    )
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                Color.ppElevatedSurface.opacity(0.92),
                                lineWidth: 1.5
                            )
                    }
                    .scaleEffect(badgeScale)
                    .offset(x: 5 * direction, y: -5)
                    .transition(
                        .scale(scale: 0.55).combined(with: .opacity)
                    )
            }
        }
        .frame(
            width: decisionRailUtilityControlSize + decisionRailUtilityOuterPadding,
            height: decisionRailUtilityControlSize + decisionRailUtilityOuterPadding
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            PPAccessoryViewerL10n.text("accessory_view_open_cart")
        )
    }

    private var leadingStatus: some View {
        ZStack {
            Circle()
                .fill(
                    buttonForeground.opacity(
                        isEnabled
                            ? (phase == .success ? 0.24 : 0.15)
                            : 0.08
                    )
                )

            Circle()
                .strokeBorder(
                    buttonForeground.opacity(
                        phase == .success ? 0.40 : 0.16
                    ),
                    lineWidth: 0.75
                )

            ZStack {
                switch phase {
                case .idle:
                    Image(
                        systemName: quantityMode == nil
                            ? "plus"
                            : "cart.badge.plus"
                    )
                    .font(.system(size: 12, weight: .bold))

                case .processing, .flying:
                    ProgressView()
                        .controlSize(.small)
                        .tint(buttonForeground)

                case .success:
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))

                case .failure:
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .id(phase.visualID)
            .transition(
                reduceMotion
                    ? .opacity
                    : .scale(scale: 0.58).combined(with: .opacity)
            )
        }
        .frame(width: 28, height: 28)
        .scaleEffect(
            reduceMotion || phase != .success ? 1 : 1.06
        )
        .animation(statusPhaseAnimation, value: phase)
        .anchorPreference(
            key: AddToCartFlightAnchorPreferenceKey.self,
            value: .bounds
        ) { anchor in
            [.addIcon: anchor]
        }
        .accessibilityHidden(true)
    }

    private var cartIndicator: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                Image(systemName: "cart.fill")
                    .font(.system(size: 16, weight: .bold))
            }
            .frame(width: 52, height: 52)
            .background(
                Circle()
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.6),
                                Color.white.opacity(0.15)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
            .foregroundStyle(isEnabled ? tint : Color.ppTextSecondary)
            .scaleEffect(
                x: 1 + (0.06 * cartImpact),
                y: 1 - (0.12 * cartImpact),
                anchor: .center
            )
            .rotationEffect(
                .degrees(Double(-3 * direction * cartImpact))
            )
            .offset(x: 3 * direction * cartImpact)
            .anchorPreference(
                key: AddToCartFlightAnchorPreferenceKey.self,
                value: .bounds
            ) { anchor in
                [.cart: anchor]
            }

            if displayedCount > 0 {
                Text(PPAccessoryViewerL10n.integer(displayedCount))
                    .font(PPAccessoryTypography.captionBold)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint)
                    )
                    .scaleEffect(badgeScale)
                    .offset(x: 6 * direction, y: -6)
                    .transition(.scale(scale: 0.55).combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(PPAccessoryViewerL10n.text("accessory_view_open_cart"))
    }

    @ViewBuilder
    private func flightLayer(
        in size: CGSize,
        anchors: [AddToCartFlightAnchor: Anchor<CGRect>],
        proxy: GeometryProxy
    ) -> some View {
        if phase == .flying {
            let progress = max(0, min(1, flightProgress))
            let startPoint = flightPoint(
                for: anchors[.addIcon],
                fallback: fallbackPoint(leading: 32, vertical: size.height / 2, in: size.width),
                proxy: proxy
            )
            let endPoint = flightPoint(
                for: anchors[.cart],
                fallback: fallbackPoint(leading: size.width - 32, vertical: size.height / 2, in: size.width),
                proxy: proxy
            )

            let startLeading = leadingOffset(for: startPoint, in: size.width)
            let endLeading = leadingOffset(for: endPoint, in: size.width)

            let currentLeading = startLeading + ((endLeading - startLeading) * progress)
            let baselineY = startPoint.y + ((endPoint.y - startPoint.y) * progress)
            let arc = CGFloat(sin(Double(progress) * .pi)) * min(
                causalFlightArcHeight,
                size.height * 0.34
            )
            let y = baselineY - arc

            let currentPoint = pointFromLeading(currentLeading, vertical: y, in: size.width)
            let fade = progress < 0.82
                ? CGFloat(1)
                : max(0, 1 - ((progress - 0.82) / 0.18))

            ZStack {
                Circle()
                    .fill(Color.white)

                Image(systemName: itemSymbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 28, height: 28)
            .scaleEffect(1 - (0.12 * progress))
            .rotationEffect(.degrees(Double(progress * 18 * direction)))
            .position(currentPoint)
            .opacity(Double(fade))
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func quantityFlightLayer(
        in size: CGSize,
        anchors: [AddToCartFlightAnchor: Anchor<CGRect>],
        proxy: GeometryProxy
    ) -> some View {
        if showsQuantityFlight,
           !reduceMotion,
           quantityDirection != .none {
            let progress = max(0, min(1, quantityFlightProgress))
            let isIncrease = quantityDirection == .increase
            let startAnchor = isIncrease
                ? anchors[.quantityIncrease]
                : anchors[.quantityStatus]
            let endAnchor = isIncrease
                ? anchors[.quantityStatus]
                : anchors[.quantityDecrease]
            let startFallback = fallbackPoint(
                leading: isIncrease ? 31 : size.width / 2,
                vertical: size.height / 2,
                in: size.width
            )
            let endFallback = fallbackPoint(
                leading: isIncrease ? size.width / 2 : size.width - 31,
                vertical: size.height / 2,
                in: size.width
            )
            let startPoint = flightPoint(
                for: startAnchor,
                fallback: startFallback,
                proxy: proxy
            )
            let endPoint = flightPoint(
                for: endAnchor,
                fallback: endFallback,
                proxy: proxy
            )
            let x = startPoint.x + ((endPoint.x - startPoint.x) * progress)
            let baselineY = startPoint.y +
                ((endPoint.y - startPoint.y) * progress)
            let arc = CGFloat(sin(Double(progress) * .pi)) *
                min(16, size.height * 0.32)
            let y = baselineY + (isIncrease ? -arc : arc)
            let fade = progress < 0.78
                ? CGFloat(1)
                : max(0, 1 - ((progress - 0.78) / 0.22))

            ZStack {
                Circle()
                    .fill(Color.ppForeground)

                Circle()
                    .strokeBorder(
                        (isIncrease ? tint : Color.ppError)
                            .opacity(0.42),
                        lineWidth: 1
                    )

                Image(systemName: itemSymbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(
                        isIncrease ? tint : Color.ppError
                    )
            }
            .frame(width: 20, height: 20)
            .shadow(
                color: (isIncrease ? tint : Color.ppError).opacity(0.24),
                radius: 5,
                y: 3
            )
            .scaleEffect(
                isIncrease
                    ? max(
                        0.18,
                        0.72 + (
                            0.28 *
                                CGFloat(sin(Double(progress) * .pi))
                        )
                    )
                    : max(0.18, 0.92 - (0.70 * progress))
            )
            .rotationEffect(
                .degrees(Double((isIncrease ? 24 : -20) * progress))
            )
            .id(quantityImpulseID)
            .position(x: x, y: y)
            .opacity(Double(fade))
            .accessibilityHidden(true)
        }
    }

    private var currentTitle: String {
        switch phase {
        case .idle:
            title
        case .processing, .flying:
            addingTitle
        case .success:
            lastAddedQuantity > 0
                ? PPAccessoryViewerL10n.formatted(
                    "accessory_view_added_quantity_format",
                    PPAccessoryViewerL10n.integer(lastAddedQuantity)
                )
                : addedTitle
        case .failure:
            retryTitle
        }
    }

    private var accessibilityHint: Text {
        if !isEnabled {
            return Text(
                PPAccessoryViewerL10n.text(
                    "accessory_view_item_unavailable"
                )
            )
        }

        if phase == .failure {
            return Text(
                PPAccessoryViewerL10n.text(
                    "accessory_view_add_retry_hint"
                )
            )
        }

        return Text(
            PPAccessoryViewerL10n.text(
                "accessory_view_add_to_cart_hint"
            )
        )
    }

    private var buttonSurfaceColors: [Color] {
        guard isEnabled else {
            return [
                Color.ppSecondarySurface,
                Color.ppTextSecondary.opacity(0.22),
            ]
        }

        if usesDecisionRailAppearance {
            switch phase {
            case .failure:
                return [
                    Color.ppForeground,
                    Color.ppError.opacity(
                        colorScheme == .dark ? 0.20 : 0.10
                    ),
                ]
            case .success:
                return [
                    Color.ppForeground,
                    Color.ppSuccess.opacity(
                        colorScheme == .dark ? 0.20 : 0.10
                    ),
                ]
            case .idle, .processing, .flying:
                return [
                    Color.ppForeground,
                    tint.opacity(colorScheme == .dark ? 0.18 : 0.08),
                ]
            }
        }

        if phase == .failure {
            return [
                Color.ppError.opacity(0.94),
                Color.ppError,
            ]
        }

        if phase == .success {
            return [
                tint,
                tint.opacity(colorScheme == .dark ? 0.80 : 0.88),
            ]
        }

        return [
            tint.opacity(colorScheme == .dark ? 0.88 : 0.96),
            tint,
        ]
    }

    private var buttonForeground: Color {
        guard isEnabled else { return Color.ppTextSecondary }
        guard usesDecisionRailAppearance else {
            return .white
        }

        switch phase {
        case .failure:
            return Color.ppError
        case .success:
            return Color.ppSuccess
        case .idle, .processing, .flying:
            return tint
        }
    }

    private var causalFlightDuration: Double {
        usesDecisionRailAppearance ? 0.52 : 0.78
    }

    private var causalFlightLandingDelay: UInt64 {
        usesDecisionRailAppearance ? 410 : 620
    }

    private var causalSuccessHoldDuration: UInt64 {
        usesDecisionRailAppearance ? 720 : 1_100
    }

    private var causalFlightArcHeight: CGFloat {
        usesDecisionRailAppearance ? 18 : 22
    }

    private var quantityControlTransitionAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.16)
            : .interpolatingSpring(
                mass: 0.72,
                stiffness: 285,
                damping: 25,
                initialVelocity: 0
            )
    }

    private var phaseTitleAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.14)
            : .timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    }

    private var quantitySymbolAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .easeOut(duration: 0.24)
    }

    private var quantityImpactAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.16)
            : .interpolatingSpring(
                mass: 0.68,
                stiffness: 250,
                damping: 20,
                initialVelocity: 0
            )
    }

    private var statusPhaseAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.14)
            : .interpolatingSpring(
                mass: 0.64,
                stiffness: 270,
                damping: 19,
                initialVelocity: 0
            )
    }

    private var quantityNumberAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.14)
            : .timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    }

    private var quantityNumberTransition: AnyTransition {
        guard !reduceMotion, presentationStyle != .commerceHolder else {
            return .opacity
        }

        let sign: CGFloat = quantityDirection == .decrease ? -1 : 1

        return .asymmetric(
            insertion: .modifier(
                active: QuantityNumberTransitionModifier(
                    offset: 14 * sign,
                    angle: 18 * Double(sign),
                    opacity: 0,
                    blur: 1.2
                ),
                identity: QuantityNumberTransitionModifier(
                    offset: 0,
                    angle: 0,
                    opacity: 1,
                    blur: 0
                )
            ),
            removal: .modifier(
                active: QuantityNumberTransitionModifier(
                    offset: -14 * sign,
                    angle: -18 * Double(sign),
                    opacity: 0,
                    blur: 1.2
                ),
                identity: QuantityNumberTransitionModifier(
                    offset: 0,
                    angle: 0,
                    opacity: 1,
                    blur: 0
                )
            )
        )
    }

    private var isRightToLeft: Bool {
        layoutDirection == .rightToLeft || Language.isRTL()
    }

    private var direction: CGFloat {
        isRightToLeft ? -1 : 1
    }

    private func leadingOffset(for point: CGPoint, in width: CGFloat) -> CGFloat {
        isRightToLeft ? (width - point.x) : point.x
    }

    private func pointFromLeading(_ leading: CGFloat, vertical: CGFloat, in width: CGFloat) -> CGPoint {
        CGPoint(
            x: isRightToLeft ? (width - leading) : leading,
            y: vertical
        )
    }

    private func fallbackPoint(leading: CGFloat, vertical: CGFloat, in width: CGFloat) -> CGPoint {
        pointFromLeading(leading, vertical: vertical, in: width)
    }

    private func flightPoint(
        for anchor: Anchor<CGRect>?,
        fallback: CGPoint,
        proxy: GeometryProxy
    ) -> CGPoint {
        guard let anchor else {
            return fallback
        }

        let rect = proxy[anchor]
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    @MainActor
    private func performQuantityAction(
        direction: CartQuantityDirection,
        action: @MainActor () -> Void
    ) {
        quantityMotionTask?.cancel()
        quantityDirection = direction
        quantityImpulseID += 1

        if presentationStyle == .commerceHolder || presentationStyle == .productCard {
            showsQuantityFlight = false
            quantityFlightProgress = 0
            quantityImpact = 0
            action()
            return
        }

        guard !reduceMotion else {
            quantityImpact = 0.55
            action()
            withAnimation(.easeOut(duration: 0.18)) {
                quantityImpact = 0
            }
            return
        }

        showsQuantityFlight = true
        quantityFlightProgress = 0
        quantityImpact = 0

        action()

        withAnimation(
            .timingCurve(0.22, 1, 0.36, 1, duration: 0.36)
        ) {
            quantityFlightProgress = 1
        }

        withAnimation(.easeOut(duration: 0.10)) {
            quantityImpact = 1
        }

        quantityMotionTask = Task { @MainActor in
            do {
                try await sleep(milliseconds: 100)

                withAnimation(
                    .interpolatingSpring(
                        mass: 0.68,
                        stiffness: 250,
                        damping: 20,
                        initialVelocity: 0
                    )
                ) {
                    quantityImpact = 0
                }

                try await sleep(milliseconds: 260)
                showsQuantityFlight = false
                quantityFlightProgress = 0
            } catch {
                showsQuantityFlight = false
                quantityFlightProgress = 0
                quantityImpact = 0
            }
        }
    }

    private func handleQuantityChange(_ newQuantity: Int) {
        let safeQuantity = max(0, newQuantity)
        guard safeQuantity != displayedQuantity else { return }

        quantityDirection = safeQuantity > displayedQuantity
            ? .increase
            : .decrease

        withAnimation(quantityNumberAnimation) {
            displayedQuantity = safeQuantity
        }
    }

    private func beginAdd() {
        guard isEnabled, !phase.locksInteraction else { return }

        actionTask?.cancel()
        actionTask = Task { @MainActor in
            resetMotion()
            failureShakeProgress = 0

            withAnimation(.easeOut(duration: 0.16)) {
                phase = .processing
            }

            do {
                let outcome = try await onAdd()
                try Task.checkCancellation()
                lastAddedQuantity = outcome.addedQuantity

                if reduceMotion {
                    try await playReducedSuccess(outcome: outcome)
                } else if quantityMode != nil {
                    try await playSignatureSuccess(outcome: outcome)
                } else {
                    try await playCausalSuccess(outcome: outcome)
                }
            } catch is CancellationError {
                resetMotion()
                phase = .idle
            } catch {
                failureShakeProgress = 0
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    phase = .failure
                }
                if !reduceMotion {
                    withAnimation(
                        .timingCurve(
                            0.22,
                            0.70,
                            0.25,
                            1,
                            duration: 0.34
                        )
                    ) {
                        failureShakeProgress = 1
                    }
                }

                UIAccessibility.post(
                    notification: .announcement,
                    argument: PPAccessoryViewerL10n.text(
                        "accessory_view_add_failure_announcement"
                    )
                )
            }
        }
    }

    @MainActor
    private func playSignatureSuccess(
        outcome: AnimatedAddToCartOutcome
    ) async throws {
        let newCount = outcome.cartCount
        cartCount = newCount

        withAnimation(
            .interpolatingSpring(
                mass: 0.72,
                stiffness: 240,
                damping: 19,
                initialVelocity: 0
            )
        ) {
            displayedCount = newCount
            phase = .success
        }

        announceSuccess(outcome: outcome)

        try await sleep(milliseconds: 520)

        withAnimation(.easeOut(duration: 0.24)) {
            displayedCount = max(0, cartCount)
            phase = .idle
        }

        PPAddToCartSuccessToast.show(
            title: PPAccessoryViewerL10n.text("AddedToCart")
        )
    }

    @MainActor
    private func playCausalSuccess(
        outcome: AnimatedAddToCartOutcome
    ) async throws {
        let newCount = outcome.cartCount
        flightProgress = 0
        phase = .flying
        cartCount = newCount

        withAnimation(
            .timingCurve(
                0.20,
                0.78,
                0.18,
                1,
                duration: causalFlightDuration
            )
        ) {
            flightProgress = 1
        }

        try await sleep(milliseconds: causalFlightLandingDelay)

        withAnimation(.easeIn(duration: 0.18)) {
            cartImpact = 1
            badgeScale = 0.86
        }

        try await sleep(milliseconds: 160)

        withAnimation(
            .interpolatingSpring(
                mass: 0.75,
                stiffness: 220,
                damping: 18,
                initialVelocity: 0
            )
        ) {
            displayedCount = newCount
            phase = .success
            cartImpact = 0
            badgeScale = 1.18
        }

        announceSuccess(outcome: outcome)

        try await sleep(milliseconds: 240)

        withAnimation(
            .interpolatingSpring(
                mass: 0.65,
                stiffness: 240,
                damping: 20,
                initialVelocity: 0
            )
        ) {
            badgeScale = 1
        }

        try await sleep(milliseconds: causalSuccessHoldDuration)

        withAnimation(.easeOut(duration: 0.32)) {
            displayedCount = max(0, cartCount)
            phase = .idle
        }

        resetMotion()

        PPAddToCartSuccessToast.show(
            title: PPAccessoryViewerL10n.text("AddedToCart")
        )
    }

    @MainActor
    private func playReducedSuccess(
        outcome: AnimatedAddToCartOutcome
    ) async throws {
        let newCount = outcome.cartCount
        cartCount = newCount

        withAnimation(.easeOut(duration: 0.16)) {
            displayedCount = newCount
            phase = .success
        }

        announceSuccess(outcome: outcome)

        try await sleep(milliseconds: 700)

        withAnimation(.easeOut(duration: 0.16)) {
            displayedCount = max(0, cartCount)
            phase = .idle
        }

        PPAddToCartSuccessToast.show(
            title: PPAccessoryViewerL10n.text("AddedToCart")
        )
    }

    @MainActor
    private func announceSuccess(outcome: AnimatedAddToCartOutcome) {
        let announcement = PPAccessoryViewerL10n.formatted(
            "accessory_view_added_announcement_format",
            PPAccessoryViewerL10n.integer(outcome.addedQuantity),
            PPAccessoryViewerL10n.integer(outcome.cartCount)
        )

        UIAccessibility.post(
            notification: .announcement,
            argument: announcement
        )
    }

    @MainActor
    private func resetMotion() {
        flightProgress = 0
        cartImpact = 0
        badgeScale = 1
        failureShakeProgress = 0
    }

    private func sleep(milliseconds: UInt64) async throws {
        try await Task<Never, Never>.sleep(
            nanoseconds: milliseconds * 1_000_000
        )
    }

    private enum Phase: Hashable {
        case idle
        case processing
        case flying
        case success
        case failure

        var visualID: String {
            switch self {
            case .idle:
                return "idle"
            case .processing, .flying:
                return "processing"
            case .success:
                return "success"
            case .failure:
                return "failure"
            }
        }

        var locksInteraction: Bool {
            switch self {
            case .processing, .flying, .success:
                true
            case .idle, .failure:
                false
            }
        }
    }
}

private struct CartControlMorphModifier: ViewModifier {
    let id: String
    let namespace: Namespace.ID
    let isSource: Bool
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.matchedGeometryEffect(
                id: id,
                in: namespace,
                properties: .frame,
                anchor: .center,
                isSource: isSource
            )
        } else {
            content
        }
    }
}

private struct CartAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

private struct CartFailureShakeEffect: GeometryEffect {
    var progress: CGFloat
    let amplitude: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let decay = max(0, 1 - progress)
        let translation = sin(progress * .pi * 6) * amplitude * decay
        return ProjectionTransform(
            CGAffineTransform(
                translationX: translation,
                y: 0
            )
        )
    }
}

private struct QuantityNumberTransitionModifier: ViewModifier {
    let offset: CGFloat
    let angle: Double
    let opacity: Double
    let blur: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(y: offset)
            .rotation3DEffect(
                .degrees(angle),
                axis: (x: 1, y: 0, z: 0)
            )
            .opacity(opacity)
            .blur(radius: blur)
    }
}

private struct QuantityActionPressStyle: ButtonStyle {
    let tint: Color
    let reduceMotion: Bool

    private var pressAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.11)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                tint.opacity(configuration.isPressed ? 0.12 : 0),
                in: RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
            .scaleEffect(
                x: configuration.isPressed && !reduceMotion ? 1.025 : 1,
                y: configuration.isPressed && !reduceMotion ? 0.90 : 1
            )
            .offset(y: configuration.isPressed && !reduceMotion ? 1 : 0)
            .animation(pressAnimation, value: configuration.isPressed)
    }
}

private struct CartPressStyle: ButtonStyle {
    let reduceMotion: Bool

    private var pressAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.11)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                x: configuration.isPressed && !reduceMotion ? 1.008 : 1,
                y: configuration.isPressed && !reduceMotion ? 0.955 : 1
            )
            .offset(y: configuration.isPressed && !reduceMotion ? 1 : 0)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(pressAnimation, value: configuration.isPressed)
    }
}
