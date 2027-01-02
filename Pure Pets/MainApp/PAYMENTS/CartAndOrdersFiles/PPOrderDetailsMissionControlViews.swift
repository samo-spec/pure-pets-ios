//
//  PPOrderDetailsMissionControlViews.swift
//  Pure Pets
//

import MapKit
import SwiftUI

private enum PPOrderMissionColorRole {
    static var journeyHistory: Color { .ppTextSecondary }
    static var commerce: Color { .ppQuickActionShopping }
    static var fulfillmentOperations: Color { .ppQuickActionServices }
    static var support: Color { .ppQuickActionCommunity }
    static var primaryAction: Color { .ppPrimary }

    // The warm backdrop belongs to the illustrated neighbourhood only.
    static func sky(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 41 / 255, green: 34 / 255, blue: 42 / 255)
            : Color(red: 1, green: 243 / 255, blue: 231 / 255)
    }
}

@available(iOS 17.0, *)
struct PPOrderDetailsMissionControlScreen: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var didCopyOtp = false
    @State private var selectedPane: Pane = .delivery
    @State private var isSheetRaised = false
    @State private var entranceRevealed = false
    @State private var entranceSettledWithoutMotion = false
    @State private var entranceInFlight = false
    @State private var revealedOrderID: String?
    @State private var entranceTask: Task<Void, Never>?

    private enum SheetAnchor: Hashable {
        case overview, details
    }

    private enum SheetLayout {
        static let overlap: CGFloat = 27
        static let radius: CGFloat = 32
        static let handleWidth: CGFloat = 40
        static let handleHeight: CGFloat = 5
        static let scrollClearance: CGFloat = 128
    }

    private enum Pane: String, CaseIterable {
        case delivery, summary, help

        var title: String {
            switch self {
            case .delivery: return PPOrderMissionText("order_neighbourhood_delivery")
            case .summary: return PPOrderMissionText("order_neighbourhood_summary")
            case .help: return PPOrderMissionText("order_neighbourhood_help")
            }
        }
    }

    var body: some View {
        ZStack {
            Color.ppForeground.ignoresSafeArea()

            VStack(spacing: 0) {
                navigationHeader
                    .padding(.horizontal, contentInset)
                    .padding(.top, PPSpace.sm)
                    .padding(.bottom, PPSpace.sm)
                    .background {
                        headerBackground
                            .ignoresSafeArea(edges: .top)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isSheetRaised)
                    }
                    .overlay(alignment: .bottom) {
                        if isSheetRaised && !usesColumns {
                            Divider().overlay(Color.ppSeparator)
                        }
                    }
                    .zIndex(1)

                adaptiveMissionLayout
                    .onAppear {
                        startEntranceIfNeeded()
                    }
                    .onChange(of: canRevealOrderContent) { _, ready in
                        if ready {
                            startEntranceIfNeeded()
                        }
                    }
                    .onChange(of: store.state.orderID) { _, _ in
                        selectedPane = .delivery
                        didCopyOtp = false
                        revealedOrderID = nil
                        startEntranceIfNeeded()
                    }
                    .onChange(of: store.state.deliveryOtp) { _, _ in
                        didCopyOtp = false
                    }
                    .onChange(of: reduceMotion) { _, enabled in
                        if enabled { settleEntranceImmediately() }
                    }
                    .onChange(of: voiceOverEnabled) { _, enabled in
                        if enabled { settleEntranceImmediately() }
                    }
                    .onChange(of: switchControlEnabled) { _, enabled in
                        if enabled { settleEntranceImmediately() }
                    }
                    .onReceive(
                        NotificationCenter.default.publisher(
                            for: UIApplication.willResignActiveNotification
                        )
                    ) { _ in
                        if entranceInFlight { settleEntranceImmediately() }
                    }
                    .onDisappear {
                        cancelEntranceTask()
                    }
            }

            if store.isCommandRunning {
                PPOrderMissionCommandOverlay()
            }
        }
        // Beiruti is the screen-wide default; semantic hierarchy below
        // continues to select the existing regular/medium/bold styles.
        .font(PPOrderMissionTypography.body())
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
        .environment(\.locale, Locale(identifier: store.languageCode))
        .sheet(item: $store.activeSheet, onDismiss: store.sheetDidDismiss) {
            PPOrderMissionSheetRoot(sheet: $0, store: store)
                .presentationBackground(.regularMaterial)
                .presentationCornerRadius(PPCorner.hero)
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("LanguageDidChangeNotification")
            )
        ) { _ in store.updateLanguage() }
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("PPLanguageDidChangeNotification")
            )
        ) { _ in store.updateLanguage() }
    }

    private var accent: Color {
        Color(uiColor: store.state.statusColor)
    }

    private var canRevealOrderContent: Bool {
        !store.state.isInitialLoading && store.state.isAuthorized && !store.state.orderID.isEmpty
    }

    private var entranceMotionSuppressed: Bool {
        reduceMotion || voiceOverEnabled || switchControlEnabled || entranceSettledWithoutMotion
    }

    private var isEntranceVisible: Bool {
        entranceRevealed || entranceMotionSuppressed
    }

    private func entranceSpring(
        response: Double,
        dampingFraction: Double,
        delay: Double = 0
    ) -> Animation? {
        guard !entranceMotionSuppressed else { return nil }
        let spring = Animation.spring(response: response, dampingFraction: dampingFraction)
        return delay > 0 ? spring.delay(delay) : spring
    }

    private func startEntranceIfNeeded() {
        guard canRevealOrderContent else { return }
        let currentOrderID = store.state.orderID
        guard revealedOrderID != currentOrderID else { return }
        revealedOrderID = currentOrderID

        guard !reduceMotion,
              !voiceOverEnabled,
              !switchControlEnabled,
              UIApplication.shared.applicationState == .active
        else {
            settleEntranceImmediately()
            return
        }

        cancelEntranceTask()
        var resetTransaction = Transaction(animation: nil)
        resetTransaction.disablesAnimations = true
        withTransaction(resetTransaction) {
            entranceSettledWithoutMotion = false
            entranceRevealed = false
            entranceInFlight = true
        }
        entranceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 30_000_000)
            guard !Task.isCancelled else { return }
            guard canRevealOrderContent,
                  revealedOrderID == currentOrderID,
                  !entranceMotionSuppressed,
                  UIApplication.shared.applicationState == .active
            else {
                settleEntranceImmediately()
                return
            }
            entranceRevealed = true
            try? await Task.sleep(nanoseconds: 520_000_000)
            guard !Task.isCancelled else { return }
            entranceInFlight = false
            entranceTask = nil
        }
    }

    private func settleEntranceIfInFlight() {
        guard entranceInFlight else { return }
        settleEntranceImmediately()
    }

    private func settleEntranceImmediately() {
        cancelEntranceTask()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            entranceSettledWithoutMotion = true
            entranceRevealed = true
            entranceInFlight = false
        }
    }

    private func cancelEntranceTask() {
        entranceTask?.cancel()
        entranceTask = nil
    }

    private var usesColumns: Bool {
        horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
    }

    private var headerBackground: Color {
        usesColumns || isSheetRaised ? Color.ppForeground : PPOrderMissionColorRole.sky(colorScheme)
    }

    private var unavailableMessage: String {
        if !store.state.errorMessage.isEmpty { return store.state.errorMessage }
        return PPOrderMissionText(
            store.state.isOffline
                ? "order_mission_offline_no_cache"
                : "order_mission_permission_denied")
    }

    private var contentInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xl : PPSpace.base
    }

    private var navigationHeader: some View {
        HStack(spacing: PPSpace.sm) {
            navigationHeaderButton(
                symbol: store.closeSymbol,
                fontWeight: .bold,
                accessibilityLabel: closeAccessibilityLabel,
                action: store.close
            )

            VStack(alignment: .leading, spacing: 1) {
                Text(
                    store.state.screenTitle.isEmpty
                        ? PPOrderMissionText("order_details_title")
                        : store.state.screenTitle
                )
                .font(PPOrderMissionTypography.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: PPSpace.xs) {
                    Circle()
                        .fill(connectionColor)
                        .frame(width: 6, height: 6)
                    Text(PPOrderMissionText(connectionKey))
                        .font(PPOrderMissionTypography.caption(12))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: PPSpace.sm)

            if store.state.isAuthorized && !store.state.orderID.isEmpty {
                navigationHeaderButton(
                    symbol: "square.and.arrow.up",
                    accessibilityLabel: PPOrderMissionText("Share"),
                    action: store.share
                )
                navigationHeaderButton(
                    symbol: "headphones",
                    accessibilityLabel: PPOrderMissionText("cart_support_menu_title"),
                    action: { store.activeSheet = .support }
                )
            }
        }
    }

    private func navigationHeaderButton(
        symbol: String,
        fontWeight: Font.Weight = .semibold,
        fill: Color = Color.ppSurfaceElevated,
        stroke: Color = Color.ppSurfaceBorder,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: fontWeight))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 13,
                    fill: fill,
                    stroke: stroke
                )
                .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var closeAccessibilityLabel: String {
        switch store.closeSymbol {
        case "xmark":
            return PPOrderMissionText("Close")
        case "house.fill":
            return PPOrderMissionText("home")
        default:
            return PPOrderMissionText("Back")
        }
    }

    private var connectionKey: String {
        if store.state.isInitialLoading { return "order_mission_connecting" }
        if !store.state.isAuthorized || (!store.state.errorMessage.isEmpty && !store.state.isOffline) {
            return "order_mission_unavailable"
        }
        return store.state.isOffline
            ? "order_mission_offline"
            : "order_mission_live"
    }

    private var connectionColor: Color {
        if store.state.isInitialLoading { return Color.ppTextTertiary }
        if !store.state.isAuthorized || (!store.state.errorMessage.isEmpty && !store.state.isOffline) {
            return store.state.errorMessage.isEmpty
                ? Color.ppTextTertiary
                : Color.ppError
        }
        return store.state.isOffline ? Color.ppWarning : Color.ppSuccess
    }

    private var adaptiveMissionLayout: some View {
        GeometryReader { viewport in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: PPSpace.base) {
                        if store.state.isInitialLoading {
                            PPOrderMissionLoadingView()
                        } else if !store.state.isAuthorized || store.state.orderID.isEmpty {
                            PPOrderMissionFatalErrorView(
                                message: unavailableMessage,
                                retry: store.refresh
                            )
                        } else {
                            orderContainers(scroll: scroll, viewportHeight: viewport.size.height)
                        }
                    }
                    .padding(.horizontal, contentInset)
                    .padding(.top, usesColumns ? PPSpace.base : 0)
                    .padding(.bottom, SheetLayout.scrollClearance)
                    .id(SheetAnchor.overview)
                }
                .background {
                    missionScrollBackdrop(viewportHeight: viewport.size.height)
                }
                .scrollContentBackground(.hidden)
                .ppOrderDetailsScrollActivity { active in
                    if active { settleEntranceIfInFlight() }
                }
                .refreshable { store.refresh() }
            }
        }
    }

    private func missionScrollBackdrop(viewportHeight: CGFloat) -> some View {
        let topFill = (!usesColumns && !isSheetRaised)
            ? PPOrderMissionColorRole.sky(colorScheme)
            : Color.ppForeground
        return ZStack(alignment: .top) {
            Color.ppForeground
            topFill
                .frame(height: max(viewportHeight * 0.65, 360))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isSheetRaised)
        }
        .ignoresSafeArea(edges: .horizontal)
    }

    @ViewBuilder
    private func orderContainers(scroll: ScrollViewProxy, viewportHeight: CGFloat) -> some View {
        if usesColumns {
            HStack(alignment: .top, spacing: PPSpace.xl) {
                VStack(spacing: PPSpace.lg) {
                    VStack(spacing: PPSpace.base) {
                        hero
                        primaryOrderButton
                        orderConnectivityNotice
                    }
                    Group {
                        if store.state.isDeliveryOtpActive {
                            deliveryOtpCard
                        }
                        deliveryWorkspaceSection
                        Divider().overlay(Color.ppSeparator)
                        timelineSection
                    }
                    .opacity(isEntranceVisible ? 1 : 0)
                    .offset(y: isEntranceVisible ? 0 : 14)
                    .animation(
                        entranceSpring(response: 0.42, dampingFraction: 0.90, delay: 0.08),
                        value: isEntranceVisible
                    )
                }
                .frame(minWidth: 0, maxWidth: .infinity)

                VStack(spacing: PPSpace.lg) {
                    fulfillmentAndItemsSection
                    financialSection
                    Divider().overlay(Color.ppSeparator)
                    commandDeck
                    supportActivitySection
                }
                .frame(minWidth: 0, maxWidth: .infinity)
                .opacity(isEntranceVisible ? 1 : 0)
                .offset(y: isEntranceVisible ? 0 : 18)
                .animation(
                    entranceSpring(response: 0.44, dampingFraction: 0.92, delay: 0.11),
                    value: isEntranceVisible
                )
            }
        } else {
            VStack(spacing: -SheetLayout.overlap) {
                hero
                .visualEffect { overview, geometry in
                    // Pin the overview behind the sheet without publishing scroll offsets.
                    // Oversized text can scroll its excess height into view before pinning.
                    let frame = geometry.frame(in: .scrollView(axis: .vertical))
                    let overflow = max(0, frame.height - viewportHeight)
                    return overview.offset(y: max(0, -frame.minY - overflow))
                }
                .allowsHitTesting(!isSheetRaised)
                .accessibilityHidden(isSheetRaised)

                VStack(spacing: 0) {
                    sheetHandle(scroll: scroll)
                    VStack(spacing: PPSpace.lg) {
                        primaryOrderButton
                        orderConnectivityNotice
                        if store.state.isDeliveryOtpActive {
                            deliveryOtpCard
                        }
                        panePicker
                        switch selectedPane {
                        case .delivery:
                            deliveryWorkspaceSection
                            Divider().overlay(Color.ppSeparator)
                            timelineSection
                        case .summary:
                            fulfillmentAndItemsSection
                            financialSection
                        case .help:
                            commandDeck
                            Divider().overlay(Color.ppSeparator)
                            supportActivitySection
                        }
                    }
                }
                .padding(.horizontal, contentInset)
                .frame(
                    maxWidth: .infinity,
                    minHeight: max(0, viewportHeight - SheetLayout.scrollClearance),
                    alignment: .top
                )
                .background {
                    UnevenRoundedRectangle(
                        topLeadingRadius: SheetLayout.radius,
                        topTrailingRadius: SheetLayout.radius,
                        style: .continuous
                    )
                    .fill(Color.ppForeground)
                    .shadow(
                        color: sheetShadow,
                        radius: 12, y: -5
                    )
                    // Cover the scroll clearance below short panes, even above a tall overview.
                    .padding(.bottom, -SheetLayout.scrollClearance)
                }
                .padding(.horizontal, -contentInset)
                .zIndex(1)
                .id(SheetAnchor.details)
                .onGeometryChange(for: Bool.self) { geometry in
                    geometry.frame(in: .scrollView(axis: .vertical)).minY <= 1
                } action: { raised in
                    isSheetRaised = raised
                }
                .opacity(isEntranceVisible ? 1 : 0)
                .offset(y: isEntranceVisible ? 0 : 24)
                .animation(
                    entranceSpring(response: 0.44, dampingFraction: 0.92, delay: 0.09),
                    value: isEntranceVisible
                )
                .onDisappear { isSheetRaised = false }
            }
        }
    }

    @ViewBuilder
    private var orderConnectivityNotice: some View {
        if !store.state.errorMessage.isEmpty || store.state.isOffline {
            connectivityBanner.padding(.top, PPSpace.sm)
        }
    }

    private var sheetShadow: Color {
        if contrast == .increased { return .clear }
        return Color.black.opacity(colorScheme == .dark ? 0.16 : 0.06)
    }

    private func sheetHandle(scroll: ScrollViewProxy) -> some View {
        Button {
            moveSheet(to: isSheetRaised ? .overview : .details, scroll: scroll)
        } label: {
            Capsule()
                .fill(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
                .frame(width: SheetLayout.handleWidth, height: SheetLayout.handleHeight)
                .offset(y: -7)
                .frame(width: 120, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPOrderMissionText("order_details_title"))
        .accessibilityValue(PPOrderMissionText(isSheetRaised ? "Expanded" : "Collapsed"))
        .accessibilityIdentifier("order.details.sheetHandle")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: moveSheet(to: .details, scroll: scroll)
            case .decrement: moveSheet(to: .overview, scroll: scroll)
            @unknown default: break
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 17, coordinateSpace: .global)
                .onEnded { gesture in
                    let delta = gesture.translation
                    guard abs(delta.height) >= 17, abs(delta.height) > abs(delta.width) else { return }
                    moveSheet(to: delta.height < 0 ? .details : .overview, scroll: scroll)
                }
        )
    }

    private func moveSheet(to anchor: SheetAnchor, scroll: ScrollViewProxy) {
        settleEntranceIfInFlight()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
            scroll.scrollTo(anchor, anchor: .top)
        }
    }

    private var hero: some View {
        VStack(spacing: PPSpace.sm) {
            heroReferenceStrip
                .opacity(isEntranceVisible ? 1 : 0)
                .offset(y: isEntranceVisible ? 0 : 8)
                .animation(
                    entranceSpring(response: 0.34, dampingFraction: 0.90),
                    value: isEntranceVisible
                )
            heroStatusCopy
                .opacity(isEntranceVisible ? 1 : 0)
                .offset(y: isEntranceVisible ? 0 : 12)
                .animation(
                    entranceSpring(response: 0.36, dampingFraction: 0.90, delay: 0.02),
                    value: isEntranceVisible
                )
            PPOrderNeighbourhood(
                state: store.state,
                accent: accent,
                hasSeparateDeliveries: hasSeparateDeliveries,
                isEntered: isEntranceVisible,
                animatesEntrance: !entranceMotionSuppressed
            )
            .id(store.state.orderID)
        }
        .padding(.horizontal, contentInset)
        .padding(.bottom, PPSpace.lg + (usesColumns ? 0 : SheetLayout.overlap))
        .padding(.top, usesColumns ? PPSpace.sm : 0)
        .frame(maxWidth: .infinity)
        .background(
            PPOrderMissionColorRole.sky(colorScheme),
            in: RoundedRectangle(cornerRadius: usesColumns ? PPCorner.hero : 0, style: .continuous)
        )
        .padding(.horizontal, usesColumns ? 0 : -contentInset)
    }

    @ViewBuilder
    private var primaryOrderButton: some View {
        if let action = primaryAction {
            Button {
                settleEntranceIfInFlight()
                store.handle(action)
            } label: {
                Label(
                    action.v6Title,
                    systemImage: action.kind == "track"
                        ? "point.topleft.down.to.point.bottomright.curvepath" : action.v6Symbol
                )
                .font(PPOrderMissionTypography.headline())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.base)
                .padding(.vertical, PPSpace.sm)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(
                    Color(
                        uiColor: PPOrderStatusContrastingForegroundColor(
                            UIColor.ppPrimary,
                            UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
                        ))
                )
                .background(
                    Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(PPOrderMissionCommandPressStyle())
            .accessibilityIdentifier("order.primary.\(action.kind)")
        }
    }

    private var hasSeparateDeliveries: Bool {
        let summary = store.state.fulfillmentSummary
        return summary.isPartial || summary.missing > 0 || summary.total > 1 || summary.visible > 1
            || store.state.fulfillments.count > 1
    }

    private var panePicker: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PPSpace.xxs))
            : AnyLayout(HStackLayout(spacing: PPSpace.xxs))
        return layout {
            ForEach(Pane.allCases, id: \.self) { pane in
                let selected = selectedPane == pane
                Button {
                    settleEntranceIfInFlight()
                    selectedPane = pane
                } label: {
                    Text(pane.title)
                        .font(PPOrderMissionTypography.headline(16))
                        .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, PPSpace.xs)
                        .padding(.vertical, PPSpace.xs)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                                    .fill(Color.ppForeground)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                                            .strokeBorder(contrast == .increased ? Color.ppTextPrimary : Color.ppBorder)
                                    }
                                    .transition(.opacity)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("order.pane.\(pane.rawValue)")
            }
        }
        .padding(PPSpace.xs)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selectedPane)
        .accessibilityElement(children: .contain)
    }

    private var deliveryOtpCard: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xs))
            : AnyLayout(HStackLayout(spacing: PPSpace.sm))
        return VStack(alignment: .leading, spacing: PPSpace.sm) {
            layout {
                Text(PPOrderMissionText("order_delivery_otp_title"))
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button(action: copyDeliveryOtp) {
                    Label(
                        PPOrderMissionText(didCopyOtp ? "order_delivery_otp_copied" : "order_delivery_otp_copy_action"),
                        systemImage: didCopyOtp ? "checkmark" : "doc.on.doc"
                    )
                    .font(PPOrderMissionTypography.headline(15))
                    .foregroundStyle(didCopyOtp ? Color.ppSuccess : Color.ppAccentText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            // Keep the complete code left-to-right, including on narrow screens and in Arabic.
            Button(action: copyDeliveryOtp) {
                Text(verbatim: store.state.formattedDeliveryOtp)
                    .font(PPOrderMissionTypography.title(28))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(
                        Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    )
                    .contentShape(Rectangle())
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.vertical, PPSpace.xs)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(PPOrderMissionText("order_delivery_otp_title"))
            .accessibilityValue(store.state.deliveryOtp.map { String($0) }.joined(separator: " "))
            .accessibilityHint(PPOrderMissionText("order_delivery_otp_copy_action"))

            // Helper text
            HStack(alignment: .top, spacing: PPSpace.sm) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.ppTextSecondary)
                    .padding(.top, 1)
                Text(PPOrderMissionText("order_delivery_otp_hint"))
                    .font(PPOrderMissionTypography.caption(12.5))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.xs)
        }
        .padding(PPSpace.base)
        .background(
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.ppBorder)
        )
    }

    private var isActiveDeliveryStage: Bool {
        let activeStatuses: Set<String> = [
            "ready_for_delivery",
            "delivery_partner_assigned",
            "delivery_assigned",
            "awaiting_handover",
            "picked_up",
            "handed_over",
            "on_the_way",
            "in_transit",
            "out_for_delivery"
        ]
        return activeStatuses.contains(store.state.statusKey)
    }

    private var courierInitials: String {
        let parts = store.state.deliveryDriverName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
        guard let first = parts.first else { return "" }
        let firstChar = String(first.prefix(1)).uppercased()
        if parts.count > 1, let last = parts.last {
            return firstChar + String(last.prefix(1)).uppercased()
        }
        return firstChar
    }

    private var courierAvatarFallback: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(colorScheme == .dark ? 0.24 : 0.13))
            if !courierInitials.isEmpty {
                Text(courierInitials)
                    .font(PPOrderMissionTypography.headline(17))
                    .foregroundStyle(accent)
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
            }
        }
    }

    private var courierAvatar: some View {
        let side: CGFloat = 48
        return ZStack(alignment: .bottomTrailing) {
            Group {
                if !store.state.deliveryDriverAvatarURL.isEmpty {
                    AppRemoteImage(
                        urlString: store.state.deliveryDriverAvatarURL,
                        cacheKey: store.state.deliveryDriverID.isEmpty
                            ? nil
                            : "order-courier-\(store.state.deliveryDriverID)",
                        displaySize: CGSize(width: side, height: side),
                        contentMode: .fill,
                        fadeDuration: 0.18,
                        showsRetryAction: false
                    ) {
                        PPPeekabooAvatar(name: store.state.deliveryDriverName)
                    } failurePlaceholder: {
                        courierAvatarFallback
                    }
                } else {
                    courierAvatarFallback
                }
            }
            .frame(width: side, height: side)
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(
                        contrast == .increased ? Color.ppTextPrimary : accent.opacity(0.32),
                        lineWidth: contrast == .increased ? 1.5 : 1.25
                    )
            }

            if !store.state.isOffline && isActiveDeliveryStage {
                Circle()
                    .fill(Color.ppSuccess)
                    .frame(width: 11, height: 11)
                    .overlay {
                        Circle()
                            .stroke(Color.ppForeground, lineWidth: 2)
                    }
                    .offset(x: 1, y: 1)
            }
        }
        .accessibilityHidden(true)
    }

    private var sanitizedDriverPhone: String {
        let phone = store.state.deliveryDriverPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        guard !digits.isEmpty else { return "" }
        return phone.hasPrefix("+") ? "+" + digits : digits
    }

    private var canCallDriver: Bool {
        let clean = sanitizedDriverPhone
        guard !clean.isEmpty, let url = URL(string: "tel://\(clean)") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    private var hasDriverContactActions: Bool {
        canCallDriver || !sanitizedDriverPhone.isEmpty || store.state.canChatWithDriver
    }

    private var courierWhatsAppInk: Color {
        if contrast == .increased { return Color.ppTextPrimary }
        return colorScheme == .dark
            ? Color.ppSuccess
            : Color(red: 16 / 255, green: 118 / 255, blue: 52 / 255)
    }

    private var courierTitleBlock: some View {
        HStack(spacing: PPSpace.md) {
            courierAvatar
            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                Text(
                    store.state.deliveryDriverName.isEmpty
                        ? PPOrderMissionText("order_courier_info_title")
                        : store.state.deliveryDriverName
                )
                .font(PPOrderMissionTypography.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
                if !store.state.deliveryDriverName.isEmpty {
                    Text(PPOrderMissionText("order_courier_info_title"))
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var courierCallButton: some View {
        let phone = store.state.deliveryDriverPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        let clean = phone.hasPrefix("+") ? "+" + digits : digits
        if !digits.isEmpty, let url = URL(string: "tel://\(clean)"), UIApplication.shared.canOpenURL(url) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                UIApplication.shared.open(url)
            } label: {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(PPOrderMissionText("Call"))
                        .font(PPOrderMissionTypography.headline(14.5))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.md)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: PPCorner.small,
                    fill: Color.ppPrimary.opacity(colorScheme == .dark ? 0.22 : 0.11),
                    stroke: contrast == .increased ? Color.ppTextPrimary : Color.ppPrimary.opacity(0.24),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
                .contentShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
            }
            .buttonStyle(PPOrderMissionCommandPressStyle())
            .accessibilityLabel(PPOrderMissionText("order_courier_call_action"))
            .accessibilityIdentifier("order.courier.call")
        }
    }

    @ViewBuilder
    private var courierWhatsAppButton: some View {
        if !sanitizedDriverPhone.isEmpty {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.openDriverWhatsApp()
            } label: {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "ellipsis.message.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(PPOrderMissionText("WhatsApp"))
                        .font(PPOrderMissionTypography.headline(14.5))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.md)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(courierWhatsAppInk)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: PPCorner.small,
                    fill: Color.ppSuccess.opacity(colorScheme == .dark ? 0.20 : 0.11),
                    stroke: contrast == .increased ? Color.ppTextPrimary : Color.ppSuccess.opacity(0.28),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
                .contentShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
            }
            .buttonStyle(PPOrderMissionCommandPressStyle())
            .accessibilityLabel(PPOrderMissionText("order_courier_whatsapp_action"))
            .accessibilityIdentifier("order.courier.whatsapp")
        }
    }

    @ViewBuilder
    private var courierChatButton: some View {
        if store.state.canChatWithDriver {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.openDriverChat()
            } label: {
                HStack(spacing: PPSpace.xs) {
                    if store.isOpeningDriverChat {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Color.ppPrimary)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(PPOrderMissionText("Chat"))
                        .font(PPOrderMissionTypography.headline(14.5))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.md)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Color.ppTextPrimary)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: PPCorner.small,
                    fill: Color.ppSecondarySurface,
                    stroke: contrast == .increased ? Color.ppTextPrimary : Color.ppBorder,
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
                .contentShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
            }
            .buttonStyle(PPOrderMissionCommandPressStyle())
            .disabled(store.isOpeningDriverChat)
            .accessibilityLabel(PPOrderMissionText("order_courier_chat_action"))
            .accessibilityIdentifier("order.courier.chat")
        }
    }

    @ViewBuilder
    private var courierContactActions: some View {
        if hasDriverContactActions {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: PPSpace.xs) {
                    courierCallButton
                    courierWhatsAppButton
                    courierChatButton
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    courierCallButton
                    courierWhatsAppButton
                    courierChatButton
                }
            }
        }
    }

    @ViewBuilder
    private var courierHeader: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                courierTitleBlock
            }
        } else {
            HStack(spacing: PPSpace.md) {
                courierTitleBlock
                Spacer(minLength: 0)
            }
        }
    }

    private var courierCompanyLine: String {
        String(
            format: PPOrderMissionText("order_courier_company_line"),
            locale: Locale.current,
            arguments: [
                PPOrderMissionText("order_courier_company_prefix"),
                store.state.deliveryCompanyName,
            ]
        )
    }

    @ViewBuilder
    private var courierInfoContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            courierHeader
            if !store.state.deliveryCompanyName.isEmpty
                && store.state.deliveryCompanyName != store.state.deliveryDriverName
            {
                Text(courierCompanyLine)
                    .font(PPOrderMissionTypography.caption(14))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 48 + PPSpace.md)
            }
            courierContactActions
        }
    }

    private var deliveryWorkspaceSection: some View {
        PPOrderMissionSection(
            eyebrow: usesColumns ? PPOrderMissionText("order_mission_delivery_group_eyebrow") : nil,
            title: usesColumns ? PPOrderMissionText("order_mission_delivery_group_title") : nil
        ) {
            if hasSeparateDeliveries && !usesColumns {
                Button {
                    selectedPane = .summary
                } label: {
                    PPOrderMissionDisclosureLabel(
                        title: PPOrderMissionText("order_neighbourhood_parcels"),
                        symbol: "chevron.forward"
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("order.viewDeliveries")
            }
            if store.state.hasCourierInfo || !store.state.deliveryDriverPhone.isEmpty {
                courierInfoContent
                Divider().overlay(Color.ppSeparator)
            }
            destinationContent
        }
    }

    private func copyDeliveryOtp() {
        guard store.state.isAuthorized, store.state.isDeliveryOtpActive else { return }
        UIPasteboard.general.string = store.state.deliveryOtp
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if reduceMotion {
            didCopyOtp = true
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                didCopyOtp = true
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if reduceMotion {
                didCopyOtp = false
            } else {
                withAnimation {
                    didCopyOtp = false
                }
            }
        }
    }

    private var heroReferenceStrip: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xxs))
            : AnyLayout(HStackLayout(spacing: PPSpace.sm))
        return layout {
            if !store.state.reference.isEmpty && store.state.reference != "—" {
                Button(action: store.copyReference) {
                    HStack(spacing: PPSpace.xs) {
                        Text(verbatim: "#\(store.state.reference)")
                            .font(PPOrderMissionTypography.headline(15))
                            .environment(\.layoutDirection, .leftToRight)
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(PPOrderMissionText("OrderID")) \(store.state.reference)")
                .accessibilityHint(PPOrderMissionText("order_mission_copy_reference"))
                .accessibilityIdentifier("order.copyReference")
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            if !store.state.updatedAtText.isEmpty && store.state.updatedAtText != "—" {
                Text(
                    String(
                        format: PPOrderMissionText("order_neighbourhood_updated"),
                        store.state.updatedAtText
                    )
                )
                .font(PPOrderMissionTypography.caption(13))
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Color.ppTextSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heroStatusCopy: some View {
        VStack(spacing: PPSpace.xs) {
            Text(store.state.statusTitle)
                .font(PPOrderMissionTypography.display(31))
                .foregroundStyle(Color.ppTextPrimary)
            if !store.state.statusHint.isEmpty {
                Text(store.state.statusHint)
                    .font(PPOrderMissionTypography.body())
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("order.status")
    }

    private var milestones: some View {
        PPOrderLivingHandoffRail(
            statusKey: store.state.statusKey,
            statusTitle: store.state.statusTitle,
            statusHint: store.state.statusHint,
            updatedAtText: store.state.updatedAtText,
            fallbackStatusSymbol: store.state.statusSymbol,
            accent: accent,
            isRightToLeft: store.isRightToLeft,
            presentation: .compact,
            showsFooter: false,
            animatesContinuously: false,
            titleForStep: { key, fallback in
                Self.stepTitle(for: key, fallback: fallback)
            }
        )
        .id(store.state.orderID)
    }

    private var timelineSection: some View {
        PPOrderMissionSection(title: PPOrderMissionText("order_tracking_title")) {
            if !hasSeparateDeliveries && !store.state.isOffline && store.state.errorMessage.isEmpty {
                milestones
            }
            if store.state.timelineLoading && store.state.timeline.isEmpty {
                ProgressView()
                    .tint(PPOrderMissionColorRole.primaryAction)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .accessibilityLabel(PPOrderMissionText("Loading"))
            } else {
                if !store.state.timelineErrorMessage.isEmpty {
                    PPOrderMissionInlineNotice(
                        symbol: "wifi.exclamationmark",
                        text: store.state.timelineErrorMessage,
                        color: Color.ppWarning
                    )
                }
                if store.state.timeline.isEmpty {
                    if store.state.timelineErrorMessage.isEmpty {
                        PPOrderMissionInlineEmpty(
                            symbol: "clock",
                            title: PPOrderMissionText(
                                "order_tracking_empty_subtitle"
                            )
                        )
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.state.timeline.suffix(3).reversed().enumerated()), id: \.element.id) {
                            index, event in
                            PPOrderMissionTimelineRow(
                                event: event,
                                accent: index == 0 ? accent : PPOrderMissionColorRole.journeyHistory,
                                isLast: index == min(2, store.state.timeline.count - 1),
                                emphasis: index == 0 ? .latest : .compact
                            )
                        }
                    }
                }
            }

            historyLink(kind: "track", title: PPOrderMissionText("order_mission_open_timeline"))
        }
    }

    @ViewBuilder
    private func historyLink(kind: String, title: String) -> some View {
        if let action = visibleActions.first(where: { $0.kind == kind }) {
            Button {
                store.handle(action)
            } label: {
                PPOrderMissionDisclosureLabel(
                    title: title,
                    symbol: action.isEligible ? "chevron.forward" : "lock.fill"
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(action.isEligible ? "" : action.message)
            .accessibilityIdentifier("order.history.\(kind)")
        }
    }

    private var fulfillmentAndItemsSection: some View {
        PPOrderMissionSection(
            eyebrow: usesColumns ? PPOrderMissionText("order_mission_fulfillment_group_eyebrow") : nil,
            title: usesColumns ? PPOrderMissionText("order_mission_fulfillment_group_title") : nil
        ) {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                if store.state.hasFulfillmentData {
                    fulfillmentContent
                    Divider().overlay(Color.ppSeparator)
                }
                manifestContent
            }
        }
    }

    @ViewBuilder
    private var fulfillmentContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Label {
                Text(PPOrderMissionText("fulfillment_section_title"))
                    .font(PPOrderMissionTypography.headline(15))
                    .foregroundStyle(Color.ppTextSecondary)
            } icon: {
                Image(systemName: "chart.bar.fill")
                    .foregroundStyle(PPOrderMissionColorRole.fulfillmentOperations)
            }
            .accessibilityAddTraits(.isHeader)

            PPOrderMissionFulfillmentSummaryView(
                summary: store.state.fulfillmentSummary
            )

            if store.state.fulfillmentLoading {
                ProgressView(PPOrderMissionText("fulfillment_loading"))
                    .font(PPOrderMissionTypography.callout())
                    .tint(PPOrderMissionColorRole.primaryAction)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !store.state.fulfillmentErrorMessage.isEmpty || store.state.fulfillmentSummary.isPartial {
                PPOrderMissionInlineNotice(
                    symbol: "exclamationmark.triangle",
                    text: store.state.fulfillmentErrorMessage.isEmpty
                        ? PPOrderMissionText("order_mission_partial")
                        : store.state.fulfillmentErrorMessage,
                    color: Color.ppWarning
                )
            }

            ForEach(store.state.fulfillments) { fulfillment in
                VStack(spacing: 0) {
                    if fulfillment.id != store.state.fulfillments.first?.id {
                        Divider()
                            .overlay(Color.ppSeparator)
                            .padding(.leading, PPSpace.sm)
                    }
                    Button {
                        store.activeSheet = .fulfillment(fulfillment)
                    } label: {
                        PPOrderMissionFulfillmentRow(
                            fulfillment: fulfillment
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.state.fulfillments.isEmpty && !store.state.fulfillmentLoading {
                PPOrderMissionInlineEmpty(
                    symbol: "square.3.layers.3d.slash",
                    title: PPOrderMissionText(
                        "fulfillment_not_available"
                    )
                )
            }
        }
    }

    private var manifestContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Label {
                Text(PPOrderMissionText("order_items_section_title"))
                    .font(PPOrderMissionTypography.headline(15))
                    .foregroundStyle(Color.ppTextSecondary)
            } icon: {
                Image(systemName: "shippingbox")
                    .foregroundStyle(PPOrderMissionColorRole.commerce)
            }
            .accessibilityAddTraits(.isHeader)

            if !store.state.reviewChanges.isEmpty || !store.state.reviewRefund.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPOrderMissionText(store.state.reviewChanges.isEmpty
                        ? "order_refund_summary_title" : "order_review_updated_title"))
                        .font(PPOrderMissionTypography.headline())
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(store.state.reviewChanges.enumerated()), id: \.offset) { _, text in
                        Text(text).fixedSize(horizontal: false, vertical: true)
                    }
                    if !store.state.reviewRefund.isEmpty {
                        Text(store.state.reviewRefund).font(PPOrderMissionTypography.headline())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Color.ppTextPrimary)
                Divider().overlay(Color.ppSeparator)
            }
            if store.state.items.isEmpty && store.state.reviewChanges.isEmpty && store.state.reviewRefund.isEmpty {
                PPOrderMissionInlineEmpty(
                    symbol: "shippingbox",
                    title: PPOrderMissionText("order_details_no_items")
                )
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(store.state.items) { item in
                        VStack(spacing: 0) {
                            if item.id != store.state.items.first?.id {
                                Divider()
                                    .overlay(Color.ppSeparator)
                                    .padding(.leading, PPSpace.sm)
                            }
                            Button {
                                store.openItem(item)
                            } label: {
                                PPOrderMissionItemRow(
                                    item: item,
                                    accent: PPOrderMissionColorRole.primaryAction
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(!item.canOpen)
                        }
                    }
                }
            }
        }
    }

    private var financialSection: some View {
        PPOrderMissionSection(title: PPOrderMissionText("order_mission_settlement")) {
            VStack(spacing: PPSpace.md) {
                PPOrderMissionKeyValue(
                    key: PPOrderMissionText("OrderDate"),
                    value: store.state.createdAtText
                )
                PPOrderMissionKeyValue(
                    key: PPOrderMissionText("PaymentMethod"),
                    value: store.state.paymentText
                )
                Divider().overlay(Color.ppSeparator)
                if !store.state.reviewOriginal.isEmpty {
                    PPOrderMissionKeyValue(
                        key: PPOrderMissionText(store.state.reviewRefund.isEmpty ? "order_review_original" : "order_review_captured"),
                        value: store.state.reviewOriginal,
                        forceLeftToRight: true
                    )
                }
                PPOrderMissionKeyValue(
                    key: PPOrderMissionText("order_subtotal_label"),
                    value: store.state.subtotalText,
                    forceLeftToRight: true
                )
                PPOrderMissionKeyValue(
                    key: PPOrderMissionText("delivery_fee"),
                    value: store.state.shippingText,
                    forceLeftToRight: true
                )
                PPOrderMissionKeyValue(
                    key: PPOrderMissionText(store.state.reviewOriginal.isEmpty ? "Total" : "order_review_revised"),
                    value: store.state.totalText,
                    emphasized: true,
                    forceLeftToRight: true
                )
            }
        }
    }

    private var destinationContent: some View {
        PPOrderMissionDestinationCard(
            state: store.state,
            hasPendingChange: store.pendingAddressRetry != nil && store.state.isAuthorized,
            changeAddress: store.presentAddresses,
            openMap: store.openMap,
            retryEligibility: store.retryAddressEligibility
        )
    }

    private var supportActivitySection: some View {
        PPOrderMissionSection(title: PPOrderMissionText("order_requests_history_title")) {
            if store.state.supportLoading && store.state.requests.isEmpty {
                ProgressView()
                    .tint(PPOrderMissionColorRole.primaryAction)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .accessibilityLabel(PPOrderMissionText("Loading"))
            } else {
                if !store.state.supportErrorMessage.isEmpty {
                    PPOrderMissionInlineNotice(
                        symbol: "wifi.exclamationmark",
                        text: store.state.supportErrorMessage,
                        color: Color.ppWarning
                    )
                }
                if let request = store.state.requests.first {
                    Button {
                        store.presentRequest(request)
                    } label: {
                        PPOrderMissionRequestPreview(request: request)
                    }
                    .buttonStyle(.plain)
                } else if store.state.supportErrorMessage.isEmpty {
                    PPOrderMissionInlineEmpty(
                        symbol: "checkmark.shield",
                        title: PPOrderMissionText(
                            "order_mission_no_support_activity"
                        )
                    )
                }
            }

            historyLink(kind: "requests", title: PPOrderMissionText("order_mission_open_requests"))
        }
    }

    private var visibleActions: [PPOrderMissionAction] {
        store.state.actions.filter(\.isVisible)
    }

    private var heroRanking: [String] {
        let deliveredLike = visibleActions.contains {
            $0.kind == "return" || $0.kind == "replacement"
        }
        return deliveredLike
            ? ["track", "support", "return", "replacement", "refund", "complaint", "cancel"]
            : ["track", "support", "cancel", "complaint", "refund", "return", "replacement"]
    }

    // The app's existing eligibility decisions remain authoritative on every update.
    private var primaryAction: PPOrderMissionAction? {
        let eligible = visibleActions.filter { $0.isEligible && !$0.isDestructive }
        for kind in heroRanking where kind == "track" || kind == "support" {
            if let action = eligible.first(where: { $0.kind == kind }) { return action }
        }
        return nil
    }

    private var gridActions: [PPOrderMissionAction] {
        let primaryID = primaryAction?.id
        let rank = heroRanking
        return visibleActions.filter {
            $0.isEligible && $0.id != primaryID && $0.kind != "requests"
        }
        .sorted { first, second in
            if first.isDestructive != second.isDestructive { return !first.isDestructive }
            return (rank.firstIndex(of: first.kind) ?? rank.count) < (rank.firstIndex(of: second.kind) ?? rank.count)
        }
    }

    @ViewBuilder
    private var commandDeck: some View {
        let ready = gridActions
        let locked = visibleActions.filter { !$0.isEligible }
        if !ready.isEmpty || !locked.isEmpty {
            PPOrderMissionSection(title: PPOrderMissionText("order_neighbourhood_actions")) {
                ForEach(ready) { action in
                    Button(role: action.isDestructive ? .destructive : nil) {
                        store.handle(action)
                    } label: {
                        HStack(spacing: PPSpace.md) {
                            Image(systemName: action.v6Symbol)
                                .font(.system(size: 17, weight: .medium))
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                                Text(action.v6Title)
                                    .font(PPOrderMissionTypography.headline(17))
                                if !action.v6Subtitle.isEmpty {
                                    Text(action.v6Subtitle)
                                        .font(PPOrderMissionTypography.caption(14))
                                        .foregroundStyle(Color.ppTextSecondary)
                                }
                            }
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.ppTextSecondary)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(action.isDestructive ? Color.ppError : Color.ppTextPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PPOrderMissionCommandPressStyle())
                    .accessibilityLabel(action.v6Title)
                    .accessibilityHint(action.v6Subtitle)
                    .accessibilityIdentifier("order.action.\(action.kind)")
                }
                if !locked.isEmpty {
                    Text(PPOrderMissionText("order_mission_command_locked_title"))
                        .font(PPOrderMissionTypography.headline(15))
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(locked) { action in
                        PPOrderMissionLockedRow(action: action)
                    }
                }
            }
        }
    }

    private var connectivityBanner: some View {
        PPOrderMissionInlineNotice(
            symbol: store.state.isOffline ? "wifi.slash" : "exclamationmark.triangle",
            text: store.state.isOffline
                ? PPOrderMissionText("order_mission_cached_state")
                : store.state.errorMessage,
            color: store.state.isOffline ? Color.ppWarning : Color.ppError
        )
    }

    private static func stepTitle(for key: String, fallback: String) -> String {
        switch key {
        case "checkout_card_payment_pending":
            return PPOrderMissionText("checkout_card_payment_pending_title")
        case "checkout_card_payment_cancelled":
            return PPOrderMissionText("checkout_card_payment_cancelled_title")
        case "checkout_card_payment_failed":
            return PPOrderMissionText("checkout_card_payment_failed_title")
        case "pending":
            return PPOrderMissionText("order_placed_title")
        case "preparing_for_shipment":
            return PPOrderMissionText("Preparing for Shipment")
        case "ready_for_delivery":
            return PPOrderMissionText("Ready for Delivery")
        case "delivery_partner_assigned":
            return PPOrderMissionText("Delivery Partner Assigned")
        case "on_the_way":
            return PPOrderMissionText("On the Way")
        case "delivered":
            return PPOrderMissionText("Delivered")
        case "completed":
            return PPOrderMissionText("Completed")
        default:
            let localized = PPOrderMissionText(key)
            return localized == key ? fallback : localized
        }
    }
}

/// This is a milestone illustration. All geographic information stays in the destination map.
@available(iOS 17.0, *)
private struct PPOrderNeighbourhood: View {
    let state: PPOrderMissionState
    let accent: Color
    let hasSeparateDeliveries: Bool
    var isEntered = true
    var animatesEntrance = false

    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @State private var isVisible = false
    @State private var applicationActive = false

    private enum Stop: Equatable {
        case store, awaitingPickup, collected, onTheWay, home, unavailable

        var marker: CGFloat {
            switch self {
            case .store, .awaitingPickup: return 0.18
            case .collected: return 0.35
            case .onTheWay: return 0.55
            case .home: return 0.83
            case .unavailable: return 0.5
            }
        }

        var scooter: CGFloat? {
            switch self {
            case .awaitingPickup: return 0.38
            case .collected: return 0.41
            case .onTheWay: return 0.55
            default: return nil
            }
        }
    }

    private var stop: Stop {
        guard !hasSeparateDeliveries, state.errorMessage.isEmpty,
            state.fulfillmentErrorMessage.isEmpty
        else { return .unavailable }
        switch state.statusKey {
        case "pending", "preparing_for_shipment", "ready_for_delivery": return .store
        case "delivery_partner_assigned", "delivery_assigned", "awaiting_handover": return .awaitingPickup
        case "picked_up", "handed_over": return .collected
        case "on_the_way", "in_transit", "out_for_delivery":
            return state.fulfillments.first?.status == "handed_over" ? .collected : .onTheWay
        case "delivered", "completed": return .home
        default: return .unavailable
        }
    }

    var body: some View {
        VStack(spacing: PPSpace.xs) {
            GeometryReader { proxy in
                visibleStreet(size: proxy.size, rtl: direction == .rightToLeft)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .aspectRatio(2.45, contentMode: .fit)
            .padding(.top, 16)

            if !dynamicTypeSize.isAccessibilitySize && stop != .unavailable {
                HStack(spacing: 0) {
                    Text(PPOrderMissionText("order_neighbourhood_store"))
                        .frame(maxWidth: .infinity)
                    Spacer().frame(maxWidth: .infinity)
                    Text(PPOrderMissionText("order_neighbourhood_home"))
                        .frame(maxWidth: .infinity)
                }
                .font(PPOrderMissionTypography.headline(14))
                .foregroundStyle(Color.ppTextPrimary)
                .opacity(isEntered ? 1 : 0)
                .offset(y: isEntered ? 0 : 6)
                .animation(
                    entranceAnimation(response: 0.36, dampingFraction: 0.90, delay: 0.08),
                    value: isEntered
                )
            }
        }
        .frame(maxWidth: 450)
        .accessibilityHidden(true)
    }

    private func entranceAnimation(
        response: Double,
        dampingFraction: Double,
        delay: Double
    ) -> Animation? {
        guard animatesEntrance, !reduceMotion, !voiceOverEnabled, !switchControlEnabled else {
            return nil
        }
        let spring = Animation.spring(response: response, dampingFraction: dampingFraction)
        return delay > 0 ? spring.delay(delay) : spring
    }

    @ViewBuilder
    private func visibleStreet(size: CGSize, rtl: Bool) -> some View {
        let content = street(size: size, rtl: rtl)
            .onAppear {
                isVisible = true
                applicationActive = UIApplication.shared.applicationState == .active
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            ) { _ in
                applicationActive = true
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            ) { _ in
                applicationActive = false
            }
            .onDisappear { isVisible = false }

        if #available(iOS 18.0, *) {
            content
                .onScrollVisibilityChange(threshold: 0.5) { isVisible = $0 }
        } else {
            content
        }
    }

    private var statusPulseAllowed: Bool {
        isVisible && applicationActive && !reduceMotion &&
            !voiceOverEnabled && !switchControlEnabled &&
            !state.isOffline && stop != .unavailable
    }

    private func street(size: CGSize, rtl: Bool) -> some View {
        let width = size.width
        let height = size.height
        let sky = PPOrderMissionColorRole.sky(colorScheme)
        let stage = stop
        let sign: CGFloat = rtl ? -1 : 1
        let movement: Animation? =
            reduceMotion || stage == .unavailable
            ? nil : .easeInOut(duration: 0.42)
        return ZStack(alignment: .bottom) {
            if stage != .unavailable {
                Ellipse()
                    .fill(Color.ppTextPrimary.opacity(0.13))
                    .frame(width: width * 0.73, height: height * 0.13)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: height * 0.065))
                            path.addLine(to: CGPoint(x: width * 0.73, y: height * 0.065))
                        }
                        .stroke(sky, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    }
                    .offset(y: -height * 0.08)
                    .opacity(isEntered ? 1 : 0)
                    .scaleEffect(x: isEntered ? 1 : 0.92, y: 1, anchor: .center)
                    .animation(
                        entranceAnimation(response: 0.40, dampingFraction: 0.90, delay: 0.04),
                        value: isEntered
                    )
            }
            miniature(.bottomTrailing, side: width * 0.33)
                .offset(x: -sign * width * 0.35)
                .opacity(isEntered ? 1 : 0)
                .scaleEffect(isEntered ? 1 : 0.95, anchor: .bottom)
                .offset(y: isEntered ? 0 : 8)
                .animation(
                    entranceAnimation(response: 0.42, dampingFraction: 0.90, delay: 0.05),
                    value: isEntered
                )
            miniature(.bottomLeading, side: width * 0.33)
                .offset(x: sign * width * 0.35)
                .opacity(isEntered ? 1 : 0)
                .scaleEffect(isEntered ? 1 : 0.95, anchor: .bottom)
                .offset(y: isEntered ? 0 : 8)
                .animation(
                    entranceAnimation(response: 0.42, dampingFraction: 0.90, delay: 0.07),
                    value: isEntered
                )
            if let position = stage.scooter {
                miniature(.topTrailing, side: width * 0.21)
                    .scaleEffect(x: rtl ? 1 : -1, y: 1)
                    .offset(x: sign * width * (position - 0.5), y: -height * 0.01)
                    .animation(movement, value: state.statusRevision)
                    .opacity(isEntered ? 1 : 0)
                    .offset(x: isEntered ? 0 : -sign * 14)
                    .animation(
                        entranceAnimation(response: 0.42, dampingFraction: 0.88, delay: 0.08),
                        value: isEntered
                    )
            }
            let markerFill = Color(uiColor: PPOrderStatusMarkerColorForKey(state.statusKey))
            let visibleScooterTop = width * 0.21 * 0.89 + height * 0.01
            let markerYOffset: CGFloat = stage == .onTheWay
                ? -(visibleScooterTop + 12)
                : (36 - height)
            ZStack {
                if statusPulseAllowed && isEntered && stage != .home {
                    PPOrderStatusPulse(color: markerFill)
                }
                animatedMarker(stage: stage, sky: sky, markerFill: markerFill)
            }
            .offset(x: sign * width * (stage.marker - 0.5), y: markerYOffset)
            .animation(movement, value: state.statusRevision)
            .opacity(isEntered ? 1 : 0)
            .scaleEffect(isEntered ? 1 : 0.86, anchor: .bottom)
            .offset(y: isEntered ? 0 : -10)
            .animation(
                entranceAnimation(response: 0.38, dampingFraction: 0.80, delay: 0.11),
                value: isEntered
            )
        }
        .frame(width: width, height: height, alignment: .bottom)
    }

    // Clip the original 2×2 artwork in place so all three portraits share one cached asset.
    private func miniature(_ quadrant: Alignment, side: CGFloat) -> some View {
        Image("OrderNeighbourhood")
            .resizable()
            .frame(width: side * 2, height: side * 2)
            .frame(width: side, height: side, alignment: quadrant)
            .clipped()
    }

    @ViewBuilder
    private func animatedMarker(stage: Stop, sky: Color, markerFill: Color) -> some View {
        if statusPulseAllowed && isEntered && stage != .home {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let elapsed = context.date.timeIntervalSinceReferenceDate
                let cycle = elapsed.truncatingRemainder(dividingBy: 2.2) / 2.2
                let wave = sin(cycle * .pi * 2)
                let lift = 0.5 - 0.5 * cos(cycle * .pi * 2)
                let floatOffset = CGFloat(-5.2 * lift)
                let breatheScale = CGFloat(1.0 + 0.065 * lift)
                let symbolScale = CGFloat(1.0 + 0.08 * lift)
                let iconTilt = Angle.degrees(3.2 * wave)
                let sheenPhase = elapsed.truncatingRemainder(dividingBy: 2.6) / 2.6
                let sheenX = CGFloat(-32 + 64 * sheenPhase)
                let sheenOpacity = sheenPhase < 0.52 ? 0.34 * sin((sheenPhase / 0.52) * .pi) : 0

                ZStack {
                    if contrast != .increased {
                        Ellipse()
                            .fill(markerFill.opacity(0.22 - 0.09 * lift))
                            .frame(width: 14 - 4 * lift, height: 3.5)
                            .offset(y: 21)
                            .allowsHitTesting(false)
                    }

                    marker(
                        stage: stage,
                        sky: sky,
                        markerFill: markerFill,
                        sheenOffset: sheenX,
                        sheenOpacity: sheenOpacity,
                        iconTilt: iconTilt,
                        symbolScale: symbolScale
                    )
                    .scaleEffect(breatheScale)
                    .shadow(
                        color: contrast == .increased
                            ? .clear
                            : markerFill.opacity(0.32 + 0.20 * lift),
                        radius: 6 + 5 * lift,
                        x: 0,
                        y: 3 + 3 * lift
                    )
                    .offset(y: floatOffset)
                }
            }
        } else {
            marker(stage: stage, sky: sky, markerFill: markerFill)
        }
    }

    private func marker(
        stage: Stop,
        sky: Color,
        markerFill: Color,
        sheenOffset: CGFloat = 0,
        sheenOpacity: Double = 0,
        iconTilt: Angle = .zero,
        symbolScale: CGFloat = 1
    ) -> some View {
        let symbol = hasSeparateDeliveries ? "shippingbox.fill" : (stage == .home ? "checkmark" : state.statusSymbol)
        return ZStack {
            Rectangle().fill(markerFill)
                .frame(width: 10, height: 10)
                .rotationEffect(.degrees(45))
                .offset(y: 14)
            Circle()
                .fill(markerFill)
                .overlay {
                    if sheenOpacity > 0.005 {
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(sheenOpacity), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 16, height: 42)
                        .rotationEffect(.degrees(22))
                        .offset(x: sheenOffset)
                        .allowsHitTesting(false)
                    }
                }
                .clipShape(Circle())
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.ppForeground)
                .scaleEffect(symbolScale)
                .rotationEffect(iconTilt)
        }
        .frame(width: 34, height: 34)
        .background(Circle().fill(sky).padding(-3))
    }
}

// Rendering is scoped to the visible marker. Radiates dual status beacons and breathing aura.
private struct PPOrderStatusPulse: View {
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSinceReferenceDate
            let phase1 = elapsed.truncatingRemainder(dividingBy: 2.2) / 2.2
            let phase2 = (phase1 + 0.5).truncatingRemainder(dividingBy: 1.0)
            let ease1 = 1 - pow(1 - phase1, 3)
            let ease2 = 1 - pow(1 - phase2, 3)
            let auraLift = 0.5 - 0.5 * cos(phase1 * .pi * 2)

            ZStack {
                Circle()
                    .fill(color.opacity(0.16 + 0.16 * auraLift))
                    .frame(width: 42 + 10 * auraLift, height: 42 + 10 * auraLift)

                Circle()
                    .strokeBorder(
                        color.opacity(0.56 * sin(.pi * phase1)),
                        lineWidth: 2.2
                    )
                    .frame(width: 36 + 34 * ease1, height: 36 + 34 * ease1)

                Circle()
                    .strokeBorder(
                        color.opacity(0.38 * sin(.pi * phase2)),
                        lineWidth: 1.6
                    )
                    .frame(width: 36 + 28 * ease2, height: 36 + 28 * ease2)
            }
            .offset(y: -2.6)
        }
        .frame(width: 34, height: 34)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PPOrderMissionGlassCard: ViewModifier {
    let accent: Color
    var emphasis = false
    var usesAccentBorder = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: emphasis ? PPCorner.hero : PPCorner.card,
            style: .continuous
        )
        let border =
            contrast == .increased
            ? Color.ppTextPrimary.opacity(0.52)
            : (emphasis && usesAccentBorder
                ? accent.opacity(0.24)
                : Color.ppBorder.opacity(0.80))

        content
            .background(
                Color.ppForeground,
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    border,
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            }
            .shadow(
                color: contrast == .increased
                    ? .clear
                    : Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04),
                radius: emphasis ? 16 : 10,
                x: 0,
                y: emphasis ? 7 : 3
            )
    }
}

private struct PPOrderMissionInsetSurface: ViewModifier {
    let accent: Color
    var prominence: CGFloat = 0.12

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: PPCorner.medium,
            style: .continuous
        )
        let border =
            contrast == .increased
            ? Color.ppTextPrimary.opacity(0.52)
            : Color.ppBorder.opacity(0.80)

        content
            .background(
                Color.ppSecondarySurface,
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    border,
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            }
    }
}

private struct PPOrderMissionSection<Content: View>: View {
    let eyebrow: String?
    let title: String?
    let content: Content

    init(eyebrow: String? = nil, title: String?, @ViewBuilder content: () -> Content) {
        self.eyebrow = eyebrow
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if let title {
                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    if let eyebrow {
                        Text(eyebrow)
                            .font(PPOrderMissionTypography.caption(12))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                    Text(title)
                        .font(PPOrderMissionTypography.headline(20))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PPOrderMissionTimelineRow: View {
    enum Emphasis { case full, latest, compact }

    let event: PPOrderMissionTimelineEvent
    let accent: Color
    let isLast: Bool
    var emphasis: Emphasis = .full

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: event.symbol)
                .font(.system(size: emphasis == .latest ? 17 : 13, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 34, height: 34)
                .background(accent.opacity(emphasis == .latest ? 0.15 : 0.07), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(event.title)
                    .font(
                        emphasis == .latest ? PPOrderMissionTypography.headline() : PPOrderMissionTypography.callout(16)
                    )
                    .foregroundStyle(Color.ppTextPrimary)
                if emphasis != .compact && !event.subtitle.isEmpty {
                    Text(event.subtitle)
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                if !event.dateText.isEmpty && event.dateText != "—" {
                    Text(event.dateText)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, isLast ? 0 : PPSpace.base)
        .background(alignment: .leading) {
            if !isLast {
                Rectangle()
                    .fill(Color.ppSeparator)
                    .frame(width: 1.5)
                    .frame(width: 34)
                    .padding(.top, 34)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionItemRow: View {
    let item: PPOrderMissionItem
    let accent: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.md))
        return layout {
            AppRemoteImage(
                urlString: item.imageURL,
                cacheKey: item.itemID,
                displaySize: CGSize(width: 62, height: 62),
                contentMode: .fill,
                showsRetryAction: false
            )
            .frame(width: 62, height: 62)
            .background(Color.ppSecondarySurface)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(item.name)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.optionsSummary.isEmpty {
                    Text(item.optionsSummary)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.ppSecondarySurface)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                Text(
                    String(
                        format: PPOrderMissionText("order_mission_quantity_format"),
                        item.quantity
                    )
                )
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: PPSpace.sm)
            }
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: PPSpace.xs) {
                Text(item.lineTotalText)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                    .environment(\.layoutDirection, .leftToRight)
                if item.canOpen {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                }
            }
        }
        .padding(.vertical, PPSpace.sm)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(
            item.canOpen
                ? PPOrderMissionText("order_mission_open_item")
                : ""
        )
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionKeyValue: View {
    let key: String
    let value: String
    var emphasized = false
    var forceLeftToRight = false

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PPSpace.sm))
        return layout {
            Text(key)
                .font(PPOrderMissionTypography.callout())
                .foregroundStyle(Color.ppTextSecondary)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: PPSpace.sm)
            }
            Text(value)
                .font(
                    emphasized
                        ? PPOrderMissionTypography.headline()
                        : PPOrderMissionTypography.callout()
                )
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
                .environment(
                    \.layoutDirection,
                    forceLeftToRight ? .leftToRight : layoutDirection
                )
        }
        .accessibilityElement(children: .combine)
    }
}

struct PPOrderMissionDisclosureLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: PPSpace.sm) {
            Text(title)
                .font(PPOrderMissionTypography.callout())
            Spacer(minLength: PPSpace.sm)
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
        }
        .foregroundStyle(Color.ppPrimary)
        .frame(minHeight: 44)
    }
}

@available(iOS 17.0, *)
struct PPOrderMissionInlineEmpty: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ppTextTertiary)
                .frame(width: 36, height: 36)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 10,
                    fill: Color.ppSecondarySurface
                )
                .accessibilityHidden(true)
            Text(title)
                .font(PPOrderMissionTypography.callout())
                .foregroundStyle(Color.ppTextSecondary)
            Spacer(minLength: 0)
        }
        .padding(PPSpace.sm)
        .accessibilityElement(children: .combine)
    }
}

struct PPOrderMissionInlineNotice: View {
    let symbol: String
    let text: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(text)
                .font(PPOrderMissionTypography.callout())
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(PPSpace.md)
        .background(
            color.opacity(0.14),
            in: RoundedRectangle(
                cornerRadius: PPCorner.small,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                .stroke(color.opacity(0.26), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionFulfillmentSummaryView: View {
    let summary: PPOrderMissionFulfillmentSummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.sm))
        let split = summary.total > 1
        let pending = split ? summary.pending + summary.accepted + summary.ready + summary.inDelivery : summary.pending
        let arrived = split ? summary.delivered + summary.completed : summary.completed
        return layout {
            summaryMetric(
                value: summary.total,
                title: PPOrderMissionText("order_mission_total_groups"),
                color: .ppInfo
            )
            summaryMetric(
                value: pending,
                title: PPOrderMissionText(split ? "fulfillment_status_unknown" : "fulfillment_summary_pending"),
                color: pending > 0 ? .ppWarning : .ppTextTertiary
            )
            summaryMetric(
                value: arrived,
                title: PPOrderMissionText(split ? "Delivered" : "fulfillment_summary_completed"),
                color: arrived > 0 ? .ppSuccess : .ppTextTertiary
            )
        }
    }

    private func summaryMetric(
        value: Int,
        title: String,
        color: Color
    ) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(value)")
                .font(PPOrderMissionTypography.headline(20))
                .foregroundStyle(color)
            Text(title)
                .font(PPOrderMissionTypography.caption(11))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.vertical, PPSpace.xs)
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
struct PPOrderMissionFulfillmentRow: View {
    let fulfillment: PPOrderMissionFulfillment

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let color = Color(uiColor: fulfillment.statusColor)
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.md))
        return layout {
            Text(String(format: "%02d", fulfillment.sequence))
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(color)
                .environment(\.layoutDirection, .leftToRight)
                .frame(minWidth: 32, minHeight: 32)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 9,
                    fill: color.opacity(0.18),
                    stroke: color.opacity(0.3)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(fulfillment.ownerTitle)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(
                    verbatim: "\(fulfillment.statusTitle) • \(fulfillment.itemCountText)"
                )
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: PPSpace.sm)
            }
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(fulfillment.subtotalText)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                    .environment(\.layoutDirection, .leftToRight)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
            }
        }
        .padding(.vertical, PPSpace.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionRequestPreview: View {
    let request: PPOrderMissionRequest

    private var supportColor: Color { PPOrderMissionColorRole.support }

    var body: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(supportColor)
                .frame(width: 38, height: 38)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 11,
                    fill: supportColor.opacity(0.16),
                    stroke: supportColor.opacity(0.30)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(request.typeTitle)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                Text(
                    verbatim: "\(request.statusTitle) • \(request.createdAtText)"
                )
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
            }
            Spacer(minLength: PPSpace.sm)
            Image(systemName: "chevron.forward")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(supportColor)
        }
        .padding(PPSpace.sm)
        .modifier(PPOrderMissionInsetSurface(accent: supportColor))
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionLockedRow: View {
    let action: PPOrderMissionAction

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.ppTextTertiary)
                .frame(width: 24, height: 24)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 7,
                    fill: Color.ppSurfaceElevated,
                    stroke: Color.ppSurfaceBorder
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextSecondary)
                if !action.message.isEmpty {
                    Text(action.message)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct PPOrderMissionCommandPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                configuration.isPressed && !reduceMotion ? 0.975 : 1
            )
            .opacity(configuration.isPressed ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct PPOrderMissionLoadingView: View {
    var body: some View {
        VStack(spacing: PPSpace.lg) {
            ProgressView()
                .controlSize(.large)
                .tint(Color.ppPrimary)
            Text(PPOrderMissionText("Loading"))
                .font(PPOrderMissionTypography.body())
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 380)
        .accessibilityElement(children: .combine)
    }
}

private struct PPOrderMissionFatalErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: PPSpace.base) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.ppError)
            Text(PPOrderMissionText("order_mission_load_failed_title"))
                .font(PPOrderMissionTypography.title())
                .foregroundStyle(Color.ppTextPrimary)
            Text(message)
                .font(PPOrderMissionTypography.body())
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
            Button(action: retry) {
                Label(
                    PPOrderMissionText("KLang_Retry"),
                    systemImage: "arrow.clockwise"
                )
                .font(PPOrderMissionTypography.headline())
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(PPGradient.hero)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: PPCorner.medium,
                        style: .continuous
                    )
                )
            }
            .buttonStyle(.plain)
        }
        .padding(PPSpace.xl)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppError))
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, minHeight: 420)
    }
}

private struct PPOrderMissionCommandOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.16).ignoresSafeArea()
            VStack(spacing: PPSpace.md) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Color.ppPrimary)
                Text(PPOrderMissionText("order_mission_executing_command"))
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
            }
            .padding(PPSpace.xl)
            .background(.regularMaterial)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.card,
                    style: .continuous
                )
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionDestinationCard: View {
    let state: PPOrderMissionState
    let hasPendingChange: Bool
    let changeAddress: () -> Void
    let openMap: () -> Void
    let retryEligibility: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mapExpanded = false

    private var canMap: Bool {
        state.hasCoordinate
            && CLLocationCoordinate2DIsValid(
                CLLocationCoordinate2D(latitude: state.latitude, longitude: state.longitude)
            ) && (state.latitude != 0 || state.longitude != 0)
    }

    private var primaryLine: String {
        if !state.destinationStreet.isEmpty { return state.destinationStreet }
        if !state.destinationLocality.isEmpty { return state.destinationLocality }
        return PPOrderMissionText(
            canMap
                ? "order_mission_pinned_destination"
                : "order_mission_address_unavailable")
    }

    private var destinationMap: some View {
        PPOrderMissionMap(
            latitude: state.latitude,
            longitude: state.longitude,
            annotationTitle: primaryLine
        )
        .frame(maxWidth: .infinity)
        .frame(height: mapExpanded ? 276 : 136)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .accessibilityHidden(true)
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    mapExpanded.toggle()
                }
            } label: {
                Image(
                    systemName: mapExpanded
                        ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                )
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.ppForeground, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("order.destination.resizeMap")
            .accessibilityLabel(
                PPOrderMissionText(
                    mapExpanded
                        ? "order_neighbourhood_collapse_map" : "order_neighbourhood_expand_map")
            )
            .padding(PPSpace.sm)
        }
        .padding(.bottom, PPSpace.md)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                Text(PPOrderMissionText("DeliveryLocation"))
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(primaryLine)
                        .font(PPOrderMissionTypography.headline(19))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Color.ppTextPrimary)
                    if !state.destinationStreet.isEmpty && !state.destinationLocality.isEmpty {
                        Text(state.destinationLocality)
                            .font(PPOrderMissionTypography.body())
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }
                .accessibilityElement(children: .combine)

                if !state.destinationRecipient.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                        Image(systemName: "person")
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                        recipientLayout {
                            Text(PPOrderMissionText("Recipient"))
                                .foregroundStyle(Color.ppTextSecondary)
                            Text(state.destinationRecipient)
                                .font(PPOrderMissionTypography.headline(15))
                                .foregroundStyle(Color.ppTextPrimary)
                        }
                    }
                    .font(PPOrderMissionTypography.callout())
                    .accessibilityElement(children: .combine)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, PPSpace.md)

            if canMap && !state.isOffline {
                destinationMap
            }

            if canMap || state.addressEditable || hasPendingChange || state.addressEditChecking
                || state.addressEditRetryable || !state.addressEditMessage.isEmpty || state.isDeliveryStarted
            {
                Divider().overlay(Color.ppSeparator)
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    if hasPendingChange && !state.isOffline {
                        Label(PPOrderMissionText("order_mission_address_service_error"), systemImage: "info.circle")
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, PPSpace.xs)
                    } else if state.addressEditChecking {
                        HStack(spacing: PPSpace.sm) {
                            ProgressView().controlSize(.small).accessibilityHidden(true)
                            Text(PPOrderMissionText("order_mission_checking_address_edit"))
                        }
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .padding(.vertical, PPSpace.xs)
                    } else if state.isDeliveryStarted {
                        deliveryLockedNotice
                    } else if !state.addressEditable && !state.addressEditMessage.isEmpty {
                        Label {
                            Text(state.addressEditMessage)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(
                                systemName: state.isOffline
                                    ? "wifi.slash" : (state.addressEditRetryable ? "info.circle" : "lock"))
                        }
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .padding(.vertical, PPSpace.xs)
                    }

                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: PPSpace.xs) { actions }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: PPSpace.base) { actions }
                                .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: PPSpace.xs) { actions }
                        }
                    }
                }
                .padding(.vertical, PPSpace.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .labelStyle(.titleAndIcon)
    }

    private var deliveryLockedNotice: some View {
        PPOrderMissionDeliveryLockedNotice(
            description: PPOrderMissionText("order_mission_address_locked_delivering_desc")
        )
    }

    private var recipientLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            return AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xxs))
        }
        return AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PPSpace.sm))
    }

    @ViewBuilder
    private var actions: some View {
        if state.addressEditable || (hasPendingChange && !state.isOffline) {
            Button(action: changeAddress) {
                Label(
                    PPOrderMissionText(
                        hasPendingChange
                            ? "order_mission_retry_address_change" : "order_mission_change_delivery_address"),
                    systemImage: hasPendingChange ? "arrow.clockwise" : "pencil"
                )
                .padding(.horizontal, PPSpace.md)
                .frame(minHeight: 44)
                .background(Color.ppPrimary.opacity(0.09), in: Capsule())
                .contentShape(Rectangle())
            }
            .font(PPOrderMissionTypography.headline(15))
            .foregroundStyle(Color.ppPrimary)
            .buttonStyle(.plain)
            .accessibilityHint(hasPendingChange ? "" : state.addressEditMessage)
            .accessibilityIdentifier(hasPendingChange ? "order.destination.verifyChange" : "order.destination.change")
        } else if state.isDeliveryStarted {
            Button(action: {}) {
                Label(
                    PPOrderMissionText("order_mission_change_delivery_address"),
                    systemImage: "lock.fill"
                )
                .padding(.horizontal, PPSpace.md)
                .frame(minHeight: 44)
                .background(Color.ppTextTertiary.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(Color.ppSeparator.opacity(0.6), lineWidth: 1))
                .contentShape(Rectangle())
            }
            .font(PPOrderMissionTypography.headline(15))
            .foregroundStyle(Color.ppTextTertiary)
            .buttonStyle(.plain)
            .disabled(true)
            .accessibilityHint(PPOrderMissionText("order_mission_address_locked_delivering_hint"))
            .accessibilityIdentifier("order.destination.changeDisabled")
        } else if state.addressEditRetryable {
            Button(action: retryEligibility) {
                Label(PPOrderMissionText("KLang_Retry"), systemImage: "arrow.clockwise")
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .font(PPOrderMissionTypography.headline(15))
            .foregroundStyle(Color.ppPrimary)
            .buttonStyle(.plain)
            .accessibilityIdentifier("order.destination.retry")
        }
        if canMap {
            Button(action: openMap) {
                Label(PPOrderMissionText("order_mission_open_maps"), systemImage: "map")
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .font(PPOrderMissionTypography.callout())
            .foregroundStyle(Color.ppTextPrimary)
            .buttonStyle(.plain)
            .accessibilityIdentifier("order.destination.openMaps")
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionMap: UIViewRepresentable {
    let latitude: Double
    let longitude: Double
    let annotationTitle: String

    final class Coordinator: NSObject, MKMapViewDelegate {
        let destination = MKPointAnnotation()

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard annotation === destination else { return nil }
            let marker = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
            marker.markerTintColor = .ppPrimary
            marker.glyphImage = UIImage(systemName: "shippingbox.fill")
            marker.titleVisibility = .hidden
            marker.subtitleVisibility = .hidden
            marker.animatesWhenAdded = false
            return marker
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.isScrollEnabled = false
        map.isZoomEnabled = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        map.preferredConfiguration = configuration
        map.delegate = context.coordinator
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinate = CLLocationCoordinate2D(
            latitude: latitude,
            longitude: longitude
        )
        let annotation = context.coordinator.destination
        if annotation.title != annotationTitle { annotation.title = annotationTitle }
        let isInstalled = map.annotations.contains { $0 === annotation }
        guard !isInstalled || annotation.coordinate.latitude != latitude || annotation.coordinate.longitude != longitude
        else { return }
        annotation.coordinate = coordinate
        if !isInstalled { map.addAnnotation(annotation) }
        map.setRegion(
            MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 720,
                longitudinalMeters: 720
            ),
            animated: false
        )
    }
}

@available(iOS 17.0, *)
extension View {
    /// Applies a continuous semi-square surface with optional hairline border across Order Details.
    func ppOrderMissionSquircleSurface<Fill: ShapeStyle>(
        cornerRadius: CGFloat,
        fill: Fill,
        stroke: Color? = nil,
        lineWidth: CGFloat = 1
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(fill, in: shape)
            .overlay {
                if let stroke {
                    shape.stroke(stroke, lineWidth: lineWidth)
                }
            }
    }
}

@available(iOS 17.0, *)
struct PPOrderMissionDeliveryLockedNotice: View {
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.sm) {
            Image(systemName: "box.truck.badge.clock.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppWarning)
                .frame(width: 32, height: 32)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 9,
                    fill: Color.ppWarning.opacity(0.14)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(PPOrderMissionText("order_mission_address_locked_title"))
                    .font(PPOrderMissionTypography.headline(14))
                    .foregroundStyle(Color.ppTextPrimary)

                Text(description)
                    .font(PPOrderMissionTypography.caption(12.5))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, PPSpace.xs + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .fill(Color.ppWarning.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                        .stroke(Color.ppWarning.opacity(0.20), lineWidth: 1)
                )
        )
        .padding(.vertical, PPSpace.xxs)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    @ViewBuilder
    func ppOrderDetailsScrollActivity(onChange: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollPhaseChange { _, phase in
                onChange(phase != .idle)
            }
        } else {
            self.simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { _ in onChange(true) }
            )
        }
    }
}
