//
//  PPOrderDetailsMissionControlViews.swift
//  Pure Pets
//

import MapKit
import SwiftUI

private enum PPOrderMissionColorRole {
    
    static var journeyHistory: Color { .ppTextSecondary }
    static var commerce: Color { .ppQuickActionShopping }
    static var financialMetadata: Color { .ppTextSecondary }
    static var location: Color { .ppInfo }
    static var fulfillmentOperations: Color { .ppQuickActionServices }
    static var support: Color { .ppQuickActionCommunity }
    static var primaryAction: Color { .ppPrimary }

    static func action(
        kind: String,
        isDestructive: Bool,
        fallback: Color
    ) -> Color {
        if isDestructive { return .ppError }
        switch kind {
        case "track":
            return .ppInfo
        case "requests":
            return .ppQuickActionCommunity
        case "support":
            return .ppQuickActionServices
        case "return", "replacement":
            return commerce
        case "refund", "complaint":
            return .ppWarning
        case "cancel":
            return .ppError
        default:
            return fallback
        }
    }
}

@available(iOS 17.0, *)
struct PPOrderDetailsMissionControlScreen: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var didCopyOtp = false

    var body: some View {
        ZStack {
            Color.ppBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                navigationHeader
                    .padding(.horizontal, contentInset)
                    .padding(.top, PPSpace.sm)
                    .padding(.bottom, PPSpace.md)
                    .zIndex(1)

                ScrollView {
                    VStack(spacing: PPSpace.lg) {
                    if store.state.isInitialLoading {
                        PPOrderMissionLoadingView()
                    } else if !store.state.errorMessage.isEmpty &&
                                store.state.orderID.isEmpty {
                        PPOrderMissionFatalErrorView(
                            message: store.state.errorMessage,
                            retry: store.refresh
                        )
                    } else {
                        if !store.state.errorMessage.isEmpty || store.state.isOffline {
                            connectivityBanner
                        }
                        adaptiveMissionLayout
                    }
                    }
                    .padding(.horizontal, contentInset)
                    .padding(.top, PPSpace.base)
                    .padding(.bottom, 128)
                }
                .refreshable { store.refresh() }
            }

            if store.isCommandRunning {
                PPOrderMissionCommandOverlay()
            }
        }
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

    private enum HeroMetric {
        static let statusEmblem: CGFloat = 60
        static let statusSymbol: CGFloat = 22
        static let statusRail: CGFloat = 3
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
                Text(store.state.screenTitle.isEmpty
                     ? PPOrderMissionText("order_details_title")
                     : store.state.screenTitle)
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.85)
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

            navigationHeaderButton(
                symbol: "square.and.arrow.up",
                accessibilityLabel: PPOrderMissionText("Share"),
                action: store.share
            )

            navigationHeaderButton(
                symbol: "headphones",
                fill: PPOrderMissionColorRole.support.opacity(0.16),
                stroke: PPOrderMissionColorRole.support.opacity(0.32),
                accessibilityLabel: PPOrderMissionText("cart_support_menu_title"),
                action: { store.activeSheet = .support }
            )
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
        if !store.state.isAuthorized ||
            (!store.state.errorMessage.isEmpty && !store.state.isOffline) {
            return "order_mission_unavailable"
        }
        return store.state.isOffline
            ? "order_mission_offline"
            : "order_mission_live"
    }

    private var connectionColor: Color {
        if store.state.isInitialLoading { return Color.ppTextTertiary }
        if !store.state.isAuthorized ||
            (!store.state.errorMessage.isEmpty && !store.state.isOffline) {
            return store.state.errorMessage.isEmpty
                ? Color.ppTextTertiary
                : Color.ppError
        }
        return store.state.isOffline ? Color.ppWarning : Color.ppSuccess
    }

    @ViewBuilder
    private var adaptiveMissionLayout: some View {
        if horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: PPSpace.lg) {
                VStack(spacing: PPSpace.lg) {
                    hero
                    if store.state.isDeliveryOtpActive {
                        deliveryOtpCard
                    }
                    deliveryWorkspaceSection
                    timelineSection
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: PPSpace.lg) {
                    fulfillmentAndItemsSection
                    financialSection
                    supportActivitySection
                    commandDeck
                }
                .frame(width: 390)
            }
        } else {
            VStack(spacing: PPSpace.lg) {
                hero
                if store.state.isDeliveryOtpActive {
                    deliveryOtpCard
                }
                deliveryWorkspaceSection
                timelineSection
                fulfillmentAndItemsSection
                financialSection
                supportActivitySection
                commandDeck
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            heroReferenceStrip
            heroStatusChapter
            heroJourneySurface
        }
        .padding(PPSpace.base)
        .modifier(
            PPOrderMissionGlassCard(
                accent: accent,
                emphasis: true,
                usesAccentBorder: false
            )
        )
    }

    private var deliveryOtpCard: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 40, height: 40)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 12,
                        fill: Color.ppPrimary.opacity(0.12),
                        stroke: Color.ppPrimary.opacity(0.24)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(PPOrderMissionText("order_delivery_otp_eyebrow"))
                        .font(PPOrderMissionTypography.caption(11.5))
                        .tracking(store.isRightToLeft ? 0 : 0.9)
                        .foregroundStyle(Color.ppTextTertiary)
                    Text(PPOrderMissionText("order_delivery_otp_title"))
                        .font(PPOrderMissionTypography.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                }

                Spacer(minLength: 0)

                Button(action: copyDeliveryOtp) {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyOtp ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                        Text(PPOrderMissionText(didCopyOtp ? "order_delivery_otp_copied" : "order_delivery_otp_copy_action"))
                            .font(PPOrderMissionTypography.caption(12))
                    }
                    .padding(.horizontal, PPSpace.md)
                    .padding(.vertical, PPSpace.xs)
                    .background(
                        didCopyOtp ? Color.ppSuccess.opacity(0.15) : Color.ppSecondarySurface,
                        in: Capsule()
                    )
                    .foregroundStyle(didCopyOtp ? Color.ppSuccess : Color.ppPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPOrderMissionText("order_delivery_otp_copy_action"))
            }

            // OTP Digits display (pinned LTR so verification digits never reverse in Arabic RTL)
            Button(action: copyDeliveryOtp) {
                HStack(spacing: PPSpace.sm) {
                    Spacer(minLength: 0)
                    // OTP slots are fixed positions; offset remains stable while digit values change.
                    ForEach(Array(store.state.deliveryOtp.enumerated()), id: \.offset) { index, char in
                        Text(String(char))
                            .font(.system(size: 26, weight: .bold, design: .monospaced))
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(Color.ppPrimary)
                            .frame(minWidth: 32, maxWidth: 44, minHeight: 52)
                            .ppOrderMissionSquircleSurface(
                                cornerRadius: PPCorner.medium,
                                fill: Color.ppBackground,
                                stroke: Color.ppPrimary.opacity(0.35),
                                lineWidth: 1.5
                            )
                        if index == 2 && store.state.deliveryOtp.count == 6 {
                            Spacer()
                                .frame(width: 8)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, PPSpace.xs)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(PPOrderMissionText("order_delivery_otp_title")): \(store.state.deliveryOtp)")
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
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary, emphasis: true))
    }

    private var courierTitleBlock: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: "person.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(PPOrderMissionColorRole.location)
                .frame(width: 38, height: 38)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 11,
                    fill: PPOrderMissionColorRole.location.opacity(0.12),
                    stroke: PPOrderMissionColorRole.location.opacity(0.24)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(PPOrderMissionText("order_courier_info_eyebrow"))
                    .font(PPOrderMissionTypography.caption(11.5))
                    .tracking(store.isRightToLeft ? 0 : 0.9)
                    .foregroundStyle(Color.ppTextTertiary)

                Text(PPOrderMissionText("order_courier_info_title"))
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var courierCallButton: some View {
        Button {
            let phone = store.state.deliveryDriverPhone
            let clean = phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
            if let url = URL(string: "tel://\(clean)"), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text(PPOrderMissionText("order_courier_call_action"))
                    .font(PPOrderMissionTypography.caption(12.5))
            }
            .padding(.horizontal, PPSpace.md)
            .frame(minHeight: 44)
            .background(Color.ppPrimary.opacity(0.12), in: Capsule())
            .foregroundStyle(Color.ppPrimary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPOrderMissionText("order_courier_call_action"))
    }

    @ViewBuilder
    private var courierHeader: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                courierTitleBlock
                if !store.state.deliveryDriverPhone.isEmpty {
                    courierCallButton
                }
            }
        } else {
            HStack(spacing: PPSpace.md) {
                courierTitleBlock
                Spacer(minLength: 0)
                if !store.state.deliveryDriverPhone.isEmpty {
                    courierCallButton
                }
            }
        }
    }

    private var courierCompanyLine: String {
        String(
            format: PPOrderMissionText("order_courier_company_line"),
            locale: Locale.current,
            arguments: [
                PPOrderMissionText("order_courier_company_prefix"),
                store.state.deliveryCompanyName
            ]
        )
    }

    @ViewBuilder
    private var courierInfoContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            courierHeader

            VStack(alignment: .leading, spacing: PPSpace.xs) {
                if !store.state.deliveryDriverName.isEmpty {
                    HStack(spacing: PPSpace.sm) {
                        Image(systemName: "person.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                        Text(store.state.deliveryDriverName)
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !store.state.deliveryCompanyName.isEmpty {
                    HStack(spacing: PPSpace.sm) {
                        Image(systemName: "building.2.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                        Text(courierCompanyLine)
                            .font(PPOrderMissionTypography.caption(13))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, PPSpace.xs)
        }
    }

    private var deliveryWorkspaceSection: some View {
        PPOrderMissionSection(
            eyebrow: PPOrderMissionText("order_mission_delivery_group_eyebrow"),
            title: PPOrderMissionText("order_mission_delivery_group_title"),
            symbol: "truck.box.fill",
            accent: PPOrderMissionColorRole.location
        ) {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                if store.state.hasCourierInfo {
                    courierInfoContent
                    Divider().overlay(Color.ppSeparator)
                }
                destinationContent
            }
        }
    }

    private func copyDeliveryOtp() {
        guard !store.state.deliveryOtp.isEmpty else { return }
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
        Button(action: store.copyReference) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: "doc.text")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(width: 36, height: 36)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 10,
                        fill: Color.ppSecondarySurface
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    Text(PPOrderMissionText("order_mission_eyebrow"))
                        .font(PPOrderMissionTypography.caption(11))
                        .tracking(store.isRightToLeft ? 0 : 0.9)
                        .foregroundStyle(Color.ppTextTertiary)

                    Text(verbatim: "#\(store.state.reference)")
                        .font(PPOrderMissionTypography.headline(18))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .environment(\.layoutDirection, .leftToRight)
                }

                Spacer(minLength: PPSpace.sm)

                Image(systemName: "doc.on.doc")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PPOrderMissionColorRole.primaryAction)
                    .frame(width: 32, height: 32)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 9,
                        fill: PPOrderMissionColorRole.primaryAction.opacity(0.10)
                    )
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.xs)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.ppSeparator)
                    .frame(height: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(PPOrderMissionText("OrderID")) \(store.state.reference)"
        )
        .accessibilityHint(
            PPOrderMissionText("order_mission_copy_reference")
        )
    }

    @ViewBuilder
    private var heroStatusChapter: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    heroStatusEmblem
                    heroStatusCopy
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.base) {
                    heroStatusEmblem
                    heroStatusCopy
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(PPSpace.base)
        .background(
            Color.ppForeground,
            in: RoundedRectangle(
                cornerRadius: PPCorner.medium,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: PPCorner.medium,
                style: .continuous
            )
            .strokeBorder(Color.ppBorder.opacity(0.65), lineWidth: 0.75)
        }
        .overlay(alignment: .leading) {
            Capsule()
                .fill(accent)
                .frame(width: HeroMetric.statusRail)
                .padding(.vertical, PPSpace.md)
        }
    }

    private var heroStatusEmblem: some View {
        Image(systemName: store.state.statusSymbol)
            .font(.system(size: HeroMetric.statusSymbol, weight: .bold))
            .foregroundStyle(accent)
            .frame(
                width: HeroMetric.statusEmblem,
                height: HeroMetric.statusEmblem
            )
            .background(
                accent.opacity(0.14),
                in: RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: PPCorner.medium,
                    style: .continuous
                )
                .stroke(accent.opacity(0.28), lineWidth: 1)
            )
            .symbolEffect(
                .bounce,
                value: reduceMotion ? 0 : store.state.statusRevision
            )
            .accessibilityHidden(true)
    }

    private var heroStatusCopy: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(store.state.statusTitle)
                .font(PPOrderMissionTypography.display(31))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(store.state.statusHint)
                .font(PPOrderMissionTypography.body())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(store.state.statusTitle). \(store.state.statusHint)"
        )
    }

    private var heroJourneySurface: some View {
        Group {
            if #available(iOS 17.0, *) {
                PPOrderLivingHandoffRail(
                    statusKey: store.state.statusKey,
                    statusTitle: store.state.statusTitle,
                    statusHint: store.state.statusHint,
                    updatedAtText: store.state.updatedAtText,
                    fallbackStatusSymbol: store.state.statusSymbol,
                    accent: accent,
                    isRightToLeft: store.isRightToLeft,
                    presentation: .hero,
                    titleForStep: { key, fallback in
                        Self.stepTitle(for: key, fallback: fallback)
                    }
                )
                .id(store.state.orderID)
            } else {
                // Older layout: show the actual update, not an invented
                // completion percentage derived from a status enum.
                Label(store.state.updatedAtText, systemImage: "clock.arrow.circlepath")
                    .font(PPOrderMissionTypography.caption())
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, PPSpace.xs)
        .padding(.vertical, PPSpace.xs)
    }

    private var timelineSection: some View {
        PPOrderMissionSection(
            eyebrow: PPOrderMissionText("order_mission_journey_eyebrow"),
            title: PPOrderMissionText("order_tracking_title"),
            symbol: "point.topleft.down.to.point.bottomright.curvepath",
            accent: PPOrderMissionColorRole.journeyHistory
        ) {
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
                        ForEach(Array(store.state.timeline.suffix(4).enumerated()), id: \.element.id) {
                            index, event in
                            PPOrderMissionTimelineRow(
                                event: event,
                                accent: PPOrderMissionColorRole.journeyHistory,
                                isLast: index == min(3, store.state.timeline.count - 1)
                            )
                        }
                    }
                }
            }

            Button {
                store.activeSheet = .timeline
            } label: {
                PPOrderMissionDisclosureLabel(
                    title: PPOrderMissionText("order_mission_open_timeline"),
                    symbol: "arrow.up.forward"
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var fulfillmentAndItemsSection: some View {
        PPOrderMissionSection(
            eyebrow: PPOrderMissionText("order_mission_fulfillment_group_eyebrow"),
            title: PPOrderMissionText("order_mission_fulfillment_group_title"),
            symbol: "square.3.layers.3d",
            accent: PPOrderMissionColorRole.fulfillmentOperations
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

            if !store.state.fulfillmentErrorMessage.isEmpty ||
                store.state.fulfillmentSummary.isPartial {
                PPOrderMissionInlineNotice(
                    symbol: "exclamationmark.triangle",
                    text: store.state.fulfillmentErrorMessage.isEmpty
                        ? PPOrderMissionText("order_mission_partial")
                        : store.state.fulfillmentErrorMessage,
                    color: Color.ppWarning
                )
            }

            ForEach(
                Array(store.state.fulfillments.enumerated()),
                id: \.element.id
            ) { index, fulfillment in
                VStack(spacing: 0) {
                    if index > 0 {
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

            if store.state.fulfillments.isEmpty &&
                !store.state.fulfillmentLoading {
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

            if !store.state.reviewChanges.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPOrderMissionText("order_review_updated_title"))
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
            if store.state.items.isEmpty && store.state.reviewChanges.isEmpty {
                PPOrderMissionInlineEmpty(
                    symbol: "shippingbox",
                    title: PPOrderMissionText("order_details_no_items")
                )
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(
                        Array(store.state.items.enumerated()),
                        id: \.element.id
                    ) { index, item in
                        VStack(spacing: 0) {
                            if index > 0 {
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
        PPOrderMissionSection(
            eyebrow: PPOrderMissionText("order_mission_finance_eyebrow"),
            title: PPOrderMissionText("order_mission_settlement"),
            symbol: "creditcard",
            accent: PPOrderMissionColorRole.financialMetadata
        ) {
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
                        key: PPOrderMissionText("order_review_original"),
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
                    key: PPOrderMissionText("Total"),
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
        PPOrderMissionSection(
            eyebrow: PPOrderMissionText("order_mission_support_eyebrow"),
            title: PPOrderMissionText("order_requests_history_title"),
            symbol: "tray.full",
            accent: PPOrderMissionColorRole.support
        ) {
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

            Button {
                store.activeSheet = .requests
            } label: {
                PPOrderMissionDisclosureLabel(
                    title: PPOrderMissionText("order_mission_open_requests"),
                    symbol: "arrow.up.forward"
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var commandDeck: some View {
        PPOrderMissionCommandOrbit(
            actions: store.state.actions.filter(\.isVisible),
            accent: PPOrderMissionColorRole.primaryAction,
            handle: store.handle
        )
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
        let border = contrast == .increased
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
        let border = contrast == .increased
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

struct PPOrderMissionSection<Content: View>: View {
    let eyebrow: String
    let title: String
    let symbol: String
    let accent: Color
    @ViewBuilder let content: Content
    @Environment(\.layoutDirection) private var layoutDirection

    init(
        eyebrow: String,
        title: String,
        symbol: String,
        accent: Color,
        @ViewBuilder content: () -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.symbol = symbol
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 38, height: 38)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 11,
                        fill: accent.opacity(0.18),
                        stroke: accent.opacity(0.32)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(eyebrow)
                        .font(PPOrderMissionTypography.caption(11))
                        .tracking(layoutDirection == .rightToLeft ? 0 : 0.9)
                        .foregroundStyle(Color.ppTextTertiary)
                    Text(title)
                        .font(PPOrderMissionTypography.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
            }
            content
        }
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: accent))
    }
}

struct PPOrderMissionTimelineRow: View {
    let event: PPOrderMissionTimelineEvent
    let accent: Color
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            VStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(accent.opacity(0.18))
                    Image(systemName: event.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accent)
                }
                .frame(width: 32, height: 32)
                if !isLast {
                    Rectangle()
                        .fill(accent.opacity(0.32))
                        .frame(width: 1.5, height: 42)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                if !event.subtitle.isEmpty {
                    Text(event.subtitle)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(event.dateText)
                    .font(PPOrderMissionTypography.caption(12))
                    .foregroundStyle(Color.ppTextTertiary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PPOrderMissionItemRow: View {
    let item: PPOrderMissionItem
    let accent: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: PPSpace.md) {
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
            Spacer(minLength: PPSpace.sm)
            VStack(alignment: .trailing, spacing: PPSpace.xs) {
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
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(
            item.canOpen
                ? PPOrderMissionText("order_mission_open_item")
                : ""
        )
    }
}

private struct PPOrderMissionKeyValue: View {
    let key: String
    let value: String
    var emphasized = false
    var forceLeftToRight = false

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Text(key)
                .font(PPOrderMissionTypography.callout())
                .foregroundStyle(Color.ppTextSecondary)
            Spacer(minLength: PPSpace.sm)
            Text(value)
                .font(
                    emphasized
                        ? PPOrderMissionTypography.headline()
                        : PPOrderMissionTypography.callout()
                )
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.trailing)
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

private struct PPOrderMissionFulfillmentSummaryView: View {
    let summary: PPOrderMissionFulfillmentSummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: PPSpace.sm) {
            summaryMetric(
                value: summary.total,
                title: PPOrderMissionText("order_mission_total_groups"),
                color: .ppInfo
            )
            summaryMetric(
                value: summary.pending,
                title: PPOrderMissionText("fulfillment_summary_pending"),
                color: summary.pending > 0 ? .ppWarning : .ppTextTertiary
            )
            summaryMetric(
                value: summary.completed,
                title: PPOrderMissionText("fulfillment_summary_completed"),
                color: summary.completed > 0 ? .ppSuccess : .ppTextTertiary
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

struct PPOrderMissionFulfillmentRow: View {
    let fulfillment: PPOrderMissionFulfillment

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let color = Color(uiColor: fulfillment.statusColor)
        HStack(spacing: PPSpace.md) {
            Text(String(format: "%02d", fulfillment.sequence))
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(color)
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: 32, height: 32)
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
            Spacer(minLength: PPSpace.sm)
            VStack(alignment: .trailing, spacing: 2) {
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

private struct PPOrderMissionCommandOrbit: View {
    let actions: [PPOrderMissionAction]
    let accent: Color
    let handle: (PPOrderMissionAction) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleActions: [PPOrderMissionAction] {
        actions.filter(\.isVisible)
    }

    private var readyActions: [PPOrderMissionAction] {
        visibleActions.filter(\.isEligible)
    }

    private var lockedActions: [PPOrderMissionAction] {
        visibleActions.filter { !$0.isEligible }
    }

    /// Highest-value next step, derived purely from the bridge action contract.
    /// Return/replacement tiles are only visible for delivered-like orders, so
    /// their presence re-prioritizes the hero toward after-delivery workflows.
    private var heroAction: PPOrderMissionAction? {
        heroRanking.lazy.compactMap { kind in
            readyActions.first { $0.kind == kind }
        }.first
    }

    private var heroRanking: [String] {
        let deliveredLike = visibleActions.contains {
            $0.kind == "return" || $0.kind == "replacement"
        }
        // Let customers follow their order or get help before offering
        // destructive/dispute actions. Eligibility still comes from the bridge.
        return deliveredLike
            ? ["track", "support", "return", "replacement", "refund", "complaint", "cancel"]
            : ["track", "support", "cancel", "complaint", "refund", "return", "replacement"]
    }

    private var gridActions: [PPOrderMissionAction] {
        guard let hero = heroAction else { return readyActions }
        return readyActions.filter { $0.id != hero.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            deckHeader
            if visibleActions.isEmpty {
                emptyDeck
            } else {
                if let hero = heroAction {
                    PPOrderMissionHeroCommand(
                        action: hero,
                        accent: accent,
                        handle: { perform($0) }
                    )
                }
                if !gridActions.isEmpty {
                    readyGrid
                }
                if !lockedActions.isEmpty {
                    lockedSection
                }
                deckFooter
            }
        }
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: accent))
        .accessibilityElement(children: .contain)
    }

    private var deckHeader: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: "command")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(accent)
                .frame(width: 38, height: 38)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 11,
                    fill: LinearGradient(
                        colors: [accent.opacity(0.24), accent.opacity(0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    stroke: accent.opacity(0.32)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(PPOrderMissionText("order_mission_command_eyebrow"))
                    .font(PPOrderMissionTypography.caption(11))
                    .tracking(layoutDirection == .rightToLeft ? 0 : 0.9)
                    .foregroundStyle(Color.ppTextTertiary)
                Text(PPOrderMissionText("order_mission_command_deck"))
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
            }

            Spacer(minLength: PPSpace.sm)

            readinessPill
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            String(
                format: PPOrderMissionText("order_mission_command_ready_a11y"),
                readyActions.count,
                visibleActions.count
            )
        )
    }

    private var readinessPill: some View {
        let count = readyActions.count
        let isReady = count > 0
        let tint = isReady ? accent : Color.ppTextTertiary
        return HStack(spacing: PPSpace.xs) {
            Circle()
                .fill(isReady ? tint : Color.ppTextTertiary)
                .frame(width: 6, height: 6)
            Text(
                isReady
                    ? String(
                        format: PPOrderMissionText("order_mission_command_ready_format"),
                        count
                    )
                    : PPOrderMissionText("order_mission_command_none_ready")
            )
            .font(PPOrderMissionTypography.caption(12))
            .foregroundStyle(Color.ppTextPrimary)
        }
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, 6)
        .background(tint.opacity(0.14), in: Capsule())
        .overlay(Capsule().stroke(tint.opacity(0.30), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var readyGrid: some View {
        LazyVGrid(
            columns: dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible())]
                : [GridItem(.flexible()), GridItem(.flexible())],
            spacing: PPSpace.md
        ) {
            ForEach(gridActions) { action in
                Button {
                    perform(action)
                } label: {
                    PPOrderMissionActionTile(action: action, accent: accent)
                }
                .buttonStyle(PPOrderMissionCommandPressStyle())
                .accessibilityValue(PPOrderMissionText("order_mission_available"))
                .accessibilityHint(action.message)
            }
        }
    }

    private var lockedSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ppTextTertiary)
                    .accessibilityHidden(true)
                Text(PPOrderMissionText("order_mission_command_locked_title"))
                    .font(PPOrderMissionTypography.caption(11.5))
                    .tracking(layoutDirection == .rightToLeft ? 0 : 0.9)
                    .foregroundStyle(Color.ppTextTertiary)
                Spacer(minLength: 0)
                Text(
                    String(
                        format: PPOrderMissionText("order_mission_command_unavailable_format"),
                        lockedActions.count
                    )
                )
                .font(PPOrderMissionTypography.caption(12))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
            }
            ForEach(lockedActions) { action in
                PPOrderMissionLockedRow(action: action)
            }
        }
        .padding(PPSpace.md)
        .background(
            Color.ppSurfaceOverlay,
            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.ppBorder.opacity(0.80), lineWidth: 0.75)
        }
        .accessibilityElement(children: .contain)
    }

    private var deckFooter: some View {
        VStack(spacing: PPSpace.sm) {
            Rectangle()
                .fill(Color.ppSeparator)
                .frame(height: 1)
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.ppTextTertiary)
                    .accessibilityHidden(true)
                Text(PPOrderMissionText("order_mission_command_footer"))
                    .font(PPOrderMissionTypography.caption(11.5))
                    .foregroundStyle(Color.ppTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private var emptyDeck: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: "command")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ppTextTertiary)
                .frame(width: 40, height: 40)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 12,
                    fill: Color.ppSurfaceOverlay
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(PPOrderMissionText("order_mission_command_empty_title"))
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                Text(PPOrderMissionText("order_mission_command_empty_message"))
                    .font(PPOrderMissionTypography.caption())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(PPSpace.md)
        .background(
            Color.ppSurfaceOverlay,
            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.ppBorder.opacity(0.80), lineWidth: 0.75)
        }
        .accessibilityElement(children: .combine)
    }

    private func perform(_ action: PPOrderMissionAction) {
        if !reduceMotion {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        handle(action)
    }
}

private struct PPOrderMissionHeroCommand: View {
    let action: PPOrderMissionAction
    let accent: Color
    let handle: (PPOrderMissionAction) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme

    private var actionColor: Color {
        PPOrderMissionColorRole.action(
            kind: action.kind,
            isDestructive: action.isDestructive,
            fallback: accent
        )
    }

    var body: some View {
        let color = actionColor
        let shape = RoundedRectangle(
            cornerRadius: PPCorner.medium,
            style: .continuous
        )
        let iconShape = RoundedRectangle(
            cornerRadius: PPCorner.verysmall + 4,
            style: .continuous
        )

        Button {
            if !reduceMotion {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            handle(action)
        } label: {
            HStack(spacing: PPSpace.md) {
                Image(systemName: action.v6Symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 48, height: 48)
                    .background(
                        color.opacity(colorScheme == .dark ? 0.22 : 0.12),
                        in: iconShape
                    )
                    .overlay(
                        iconShape.stroke(color.opacity(colorScheme == .dark ? 0.38 : 0.22), lineWidth: 1)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(PPOrderMissionText("order_mission_command_primary_eyebrow"))
                        .font(PPOrderMissionTypography.caption(10.5))
                        .tracking(layoutDirection == .rightToLeft ? 0 : 1.0)
                        .foregroundStyle(color)
                    Text(action.v6Title)
                        .font(PPOrderMissionTypography.headline(18))
                        .foregroundStyle(Color.ppTextPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    Text(action.v6Subtitle)
                        .font(PPOrderMissionTypography.caption(12))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                }

                Spacer(minLength: PPSpace.sm)

                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 32, height: 32)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 9,
                        fill: color.opacity(0.12),
                        stroke: color.opacity(0.22)
                    )
                    .accessibilityHidden(true)
            }
            .padding(PPSpace.base)
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            .background(
                Color.ppForeground,
                in: shape
            )
            .overlay(
                shape.strokeBorder(
                    color.opacity(colorScheme == .dark ? 0.35 : 0.22),
                    lineWidth: 1.2
                )
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(color)
                    .frame(width: 3.5)
                    .padding(.vertical, PPSpace.md)
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(PPOrderMissionCommandPressStyle())
        .accessibilityLabel(action.v6Title)
        .accessibilityHint(action.v6Subtitle)
    }
}

private struct PPOrderMissionActionTile: View {
    let action: PPOrderMissionAction
    let accent: Color

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection

    private var actionColor: Color {
        PPOrderMissionColorRole.action(
            kind: action.kind,
            isDestructive: action.isDestructive,
            fallback: accent
        )
    }

    var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: PPCorner.medium,
            style: .continuous
        )
        let iconShape = RoundedRectangle(
            cornerRadius: PPCorner.verysmall + 3,
            style: .continuous
        )
        let color = actionColor

        HStack(spacing: PPSpace.sm + 2) {
            Image(systemName: action.v6Symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(
                    color.opacity(colorScheme == .dark ? 0.22 : 0.10),
                    in: iconShape
                )
                .overlay(
                    iconShape.stroke(color.opacity(colorScheme == .dark ? 0.38 : 0.22), lineWidth: 1)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(action.v6Title)
                    .font(PPOrderMissionTypography.headline(14))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.85)

                Text(action.v6Subtitle)
                    .font(PPOrderMissionTypography.caption(11))
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.80)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.sm + 2)
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(
            Color.ppForeground,
            in: shape
        )
        .overlay(
            shape.strokeBorder(
                color.opacity(colorScheme == .dark ? 0.30 : 0.18),
                lineWidth: 1
            )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.14 : 0.035),
            radius: 8,
            x: 0,
            y: 3
        )
    }
}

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
                        .font(PPOrderMissionTypography.caption(11.5))
                        .foregroundStyle(Color.ppTextTertiary)
                        .lineLimit(2)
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
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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

    private var primaryLine: String {
        if !state.destinationStreet.isEmpty { return state.destinationStreet }
        if !state.destinationLocality.isEmpty { return state.destinationLocality }
        return PPOrderMissionText(state.hasCoordinate
            ? "order_mission_pinned_destination"
            : "order_mission_address_unavailable")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                Label {
                    Text(PPOrderMissionText("DeliveryLocation"))
                        .font(PPOrderMissionTypography.headline(15))
                        .foregroundStyle(Color.ppTextSecondary)
                } icon: {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Color.ppPrimary)
                }
                .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(primaryLine)
                        .font(PPOrderMissionTypography.title(25))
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
            .padding(.vertical, PPSpace.md)

            if state.hasCoordinate {
                PPOrderMissionMap(
                    latitude: state.latitude,
                    longitude: state.longitude,
                    annotationTitle: primaryLine
                )
                .frame(maxWidth: .infinity)
                .frame(height: 132)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: PPCorner.medium,
                        style: .continuous
                    )
                )
            }

            if state.hasCoordinate || state.addressEditable || hasPendingChange || state.addressEditChecking ||
                state.addressEditRetryable || !state.addressEditMessage.isEmpty || state.isDeliveryStarted {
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
                            Image(systemName: state.isOffline ? "wifi.slash" :
                                (state.addressEditRetryable ? "info.circle" : "lock"))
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
                    PPOrderMissionText(hasPendingChange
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
        if state.hasCoordinate {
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
        guard !isInstalled || annotation.coordinate.latitude != latitude ||
            annotation.coordinate.longitude != longitude else { return }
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
