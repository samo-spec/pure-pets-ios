//
//  PPOrderDetailsMissionControlSheets.swift
//  Pure Pets
//

import PhotosUI
import SwiftUI

@available(iOS 17.0, *)
struct PPOrderMissionSheetRoot: View {
    let sheet: PPOrderMissionSheet
    @ObservedObject var store: PPOrderDetailsMissionControlStore

    var body: some View {
        Group {
            switch sheet {
            case .timeline:
                PPOrderMissionTimelineSheet(store: store)
            case .requests:
                PPOrderMissionRequestsSheet(store: store)
            case let .request(request):
                PPOrderMissionRequestDetailsSheet(
                    request: request,
                    store: store
                )
            case .support:
                PPOrderMissionSupportSheet(store: store)
            case .supportConversationComposer:
                PPOrderMissionSupportConversationSheet(store: store)
            case let .composer(action):
                PPOrderMissionComposerSheet(action: action, store: store)
            case .addresses:
                PPOrderMissionAddressesSheet(store: store)
            case let .fulfillment(fulfillment):
                PPOrderMissionFulfillmentSheet(
                    fulfillment: fulfillment,
                    store: store
                )
            }
        }
        .font(PPOrderMissionTypography.body())
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
        .environment(\.locale, Locale(identifier: store.languageCode))
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionTimelineSheet: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var detent: PresentationDetent = .large
    @State private var expandedMap = false
    @State private var raised = false

    private enum Anchor: Hashable { case route, events }
    private static let overlap: CGFloat = 27

    private var state: PPOrderMissionState { store.state }
    private var accent: Color { Color(uiColor: state.statusColor) }
    private var transition: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.3) }

    var body: some View {
        let route = PPOrderTimelineRoute(state: state)
        GeometryReader { screen in
            let height = mapHeight(in: screen.size)
            ZStack(alignment: .top) {
                if let route {
                    PPOrderRouteArtwork(route: route, expanded: expandedMap, locality: state.destinationLocality)
                        .frame(height: height)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                VStack(spacing: 0) {
                    header(floating: route != nil && !raised)
                    GeometryReader { viewport in
                        let headerHeight = screen.size.height - viewport.size.height
                        ScrollViewReader { scroll in
                            ScrollView {
                                VStack(spacing: 0) {
                                    if route != nil {
                                        routeControls(scroll)
                                            .frame(
                                                height: max(64, height - headerHeight - Self.overlap),
                                                alignment: .bottom
                                            )
                                            .id(Anchor.route)
                                    }
                                    panel(scroll, hasMap: route != nil, height: viewport.size.height)
                                        .id(Anchor.events)
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                }
            }
        }
        .background(Color.ppForeground.ignoresSafeArea())
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: route != nil) { _, visible in
            if !visible {
                expandedMap = false
                raised = false
            }
        }
        .onChange(of: detent) { _, value in
            if value == .medium { expandedMap = false }
        }
    }

    private func mapHeight(in size: CGSize) -> CGFloat {
        if expandedMap { return max(385, size.height * 0.68) }
        if typeSize.isAccessibilitySize { return 330 }
        if size.height < 530 { return 295 }
        return min(440, max(295, size.height * 0.41))
    }

    private func header(floating: Bool) -> some View {
        HStack(spacing: PPSpace.sm) {
            if !typeSize.isAccessibilitySize {
                Color.clear.frame(width: 64, height: 1)
                Spacer(minLength: 0)
            }
            Text(PPOrderMissionText("order_tracking_title"))
                .font(PPOrderMissionTypography.headline())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.md)
                .padding(.vertical, PPSpace.sm)
                .background(Color.ppForeground, in: Capsule())
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Text(PPOrderMissionText("Done"))
                    .font(PPOrderMissionTypography.headline(16))
                    .padding(.horizontal, PPSpace.sm)
                    .frame(minWidth: 64, minHeight: 44)
                    .background(Color.ppForeground, in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, PPSpace.base)
        .padding(.top, PPSpace.base)
        .padding(.bottom, PPSpace.sm)
        .background(floating ? Color.clear : Color.ppForeground)
        .zIndex(1)
    }

    private func routeControls(_ scroll: ScrollViewProxy) -> some View {
        HStack(alignment: .bottom, spacing: PPSpace.md) {
            Button {
                withAnimation(transition) {
                    detent = .large
                    expandedMap.toggle()
                    scroll.scrollTo(Anchor.route, anchor: .top)
                }
            } label: {
                Image(systemName: expandedMap ? "arrow.down.right.and.arrow.up.left" : "viewfinder")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44)
                    .background(Color.ppForeground, in: Circle())
                    .shadow(color: .black.opacity(0.09), radius: 5, y: 2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityLabel(
                PPOrderMissionText(
                    expandedMap ? "order_neighbourhood_collapse_map" : "order_neighbourhood_expand_map"
                )
            )
            .accessibilityIdentifier("order.timeline.resizeRoute")
            Spacer(minLength: 0)
            Text(PPOrderMissionText("order_tracking_illustrative_route"))
                .font(PPOrderMissionTypography.caption())
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, PPSpace.xs)
                .background(Color.ppForeground, in: RoundedRectangle(cornerRadius: PPCorner.verysmall))
                .accessibilitySortPriority(1)
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.bottom, PPSpace.md)
    }

    private func panel(_ scroll: ScrollViewProxy, hasMap: Bool, height: CGFloat) -> some View {
        // Lift an identical first entry into the summary, keeping its own event time.
        // A payment, support update or distinct note remains a separate history entry.
        let latest = state.timeline.last
        let merged =
            !state.statusTitle.isEmpty && latest?.title == state.statusTitle && latest?.subtitle == state.statusHint
        let events = state.timeline.dropLast(merged ? 1 : 0).reversed()
        return VStack(spacing: 0) {
            if hasMap { handle(scroll) }
            VStack(alignment: .leading, spacing: PPSpace.lg) {
                if state.isOffline {
                    PPOrderMissionInlineNotice(
                        symbol: "wifi.slash", text: PPOrderMissionText("order_mission_cached_state"),
                        color: Color.ppWarning
                    )
                }
                if !state.statusTitle.isEmpty {
                    summary(date: merged ? latest?.dateText ?? "" : state.updatedAtText, hasMap: hasMap)
                }
                if state.timeline.isEmpty {
                    emptyHistory
                } else {
                    if !state.timelineErrorMessage.isEmpty {
                        PPOrderMissionInlineNotice(
                            symbol: "wifi.exclamationmark", text: state.timelineErrorMessage, color: Color.ppWarning
                        )
                        retryButton
                    }
                    if !events.isEmpty {
                        Text(PPOrderMissionText(merged ? "order_tracking_earlier" : "order_tracking_updates"))
                            .font(PPOrderMissionTypography.headline())
                            .foregroundStyle(Color.ppTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        LazyVStack(spacing: 0) {
                            ForEach(events) { event in
                                PPOrderMissionTimelineRow(
                                    event: event, accent: Color.ppTextSecondary,
                                    isLast: event.id == state.timeline.first?.id, emphasis: .full
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.top, hasMap ? 0 : PPSpace.base)
            .padding(.bottom, PPSpace.xxl)
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
        .background {
            let radius: CGFloat = hasMap && !raised ? 32 : 0
            UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
                .fill(Color.ppForeground)
                .shadow(
                    color: hasMap && !raised && contrast != .increased ? .black.opacity(0.07) : .clear,
                    radius: 12, y: -5)
        }
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.frame(in: .scrollView(axis: .vertical)).minY <= 1
        } action: { atTop in
            raised = atTop
        }
    }

    private func handle(_ scroll: ScrollViewProxy) -> some View {
        Button {
            move(to: raised ? .route : .events, scroll: scroll)
        } label: {
            Capsule()
                .fill(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
                .frame(width: 40, height: 5)
                .offset(y: -7)
                .frame(width: 120, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("order.timeline.sheetHandle")
        .accessibilityLabel(PPOrderMissionText("order_tracking_toggle_accessibility_label"))
        .accessibilityHint(PPOrderMissionText("order_tracking_toggle_accessibility_hint"))
        .accessibilityValue(
            PPOrderMissionText(raised ? "order_tracking_toggle_expanded" : "order_tracking_toggle_collapsed")
        )
        .highPriorityGesture(
            DragGesture(minimumDistance: 17, coordinateSpace: .global)
                .onEnded { value in
                    let delta = value.translation
                    guard abs(delta.height) >= 17, abs(delta.height) > abs(delta.width) else { return }
                    move(to: delta.height < 0 ? .events : .route, scroll: scroll)
                }
        )
    }

    private func move(to anchor: Anchor, scroll: ScrollViewProxy) {
        withAnimation(transition) {
            scroll.scrollTo(anchor, anchor: .top)
        }
    }

    private func summary(date: String, hasMap: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PPSpace.sm) {
                    reference
                    Spacer(minLength: PPSpace.sm)
                    timestamp(date)
                }
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    reference
                    timestamp(date)
                }
            }
            .font(PPOrderMissionTypography.caption(14))
            .foregroundStyle(Color.ppTextSecondary)
            HStack(alignment: .center, spacing: PPSpace.md) {
                Text(state.statusTitle)
                    .font(PPOrderMissionTypography.title(27))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize && !state.statusSymbol.isEmpty {
                    Image(systemName: state.statusSymbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color(uiColor: PPOrderStatusMarkerColorForKey(state.statusKey)))
                        .frame(width: 48, height: 48)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: PPCorner.medium))
                        .accessibilityHidden(true)
                }
            }
            if !state.statusHint.isEmpty {
                Text(state.statusHint)
                    .font(PPOrderMissionTypography.body())
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if hasMap && state.statusKey != "delivery_delayed" {
                let step = Int((min(1, max(0, state.statusProgress)) * 7).rounded())
                HStack(spacing: 5) {
                    ForEach(0..<7, id: \.self) { index in
                        Capsule()
                            .fill(index < step ? accent : Color.ppSeparator)
                            .frame(height: index == step - 1 ? 7 : 5)
                    }
                }
                .accessibilityHidden(true)
            } else {
                Divider().overlay(Color.ppSeparator)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var reference: some View {
        if !state.reference.isEmpty && state.reference != "—" {
            Text(verbatim: state.reference).environment(\.layoutDirection, .leftToRight)
        }
    }

    @ViewBuilder private func timestamp(_ date: String) -> some View {
        if !date.isEmpty && date != "—" { Text(date) }
    }

    @ViewBuilder private var emptyHistory: some View {
        if state.timelineLoading {
            ProgressView()
                .tint(accent)
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityLabel(PPOrderMissionText("Loading"))
        } else {
            let failed = !state.timelineErrorMessage.isEmpty
            PPOrderMissionSheetEmptyState(
                symbol: failed ? "wifi.exclamationmark" : "clock.arrow.circlepath",
                title: failed ? state.timelineErrorMessage : PPOrderMissionText("order_tracking_empty_subtitle"),
                actionTitle: PPOrderMissionText("KLang_Retry"),
                action: store.refresh
            )
        }
    }

    private var retryButton: some View {
        Button(PPOrderMissionText("KLang_Retry"), action: store.refresh)
            .font(PPOrderMissionTypography.headline())
            .foregroundStyle(Color.ppPrimary)
            .frame(minHeight: 44)
            .disabled(state.timelineLoading)
    }
}

// The route is a milestone illustration, never a geographic track or courier location.
private enum PPOrderTimelineRoute {
    case planned, collected, underway, arrived

    init?(state: PPOrderMissionState) {
        let parcels = state.fulfillmentSummary
        guard state.isAuthorized, !state.isOffline, state.errorMessage.isEmpty,
            state.fulfillmentErrorMessage.isEmpty, !parcels.isPartial, parcels.missing == 0,
            parcels.total <= 1, parcels.visible <= 1, state.fulfillments.count <= 1,
            state.hasCoordinate || !state.destinationStreet.isEmpty || !state.destinationLocality.isEmpty
        else { return nil }

        switch state.statusKey {
        case "pending", "preparing_for_shipment", "ready_for_delivery", "delivery_partner_assigned",
            "delivery_assigned", "awaiting_handover", "delivery_delayed":
            self = .planned
        case "picked_up", "handed_over": self = .collected
        case "on_the_way", "in_transit", "out_for_delivery":
            self = state.fulfillments.first?.status == "handed_over" ? .collected : .underway
        case "delivered", "completed": self = .arrived
        default: return nil
        }
    }

    // The stops are anchored to bends in Design B, not a distance estimate.
    var strokeEnd: CGFloat {
        switch self {
        case .planned: return 0
        case .collected: return 0.05
        case .underway: return 0.54
        case .arrived: return 1
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderRouteArtwork: View {
    let route: PPOrderTimelineRoute
    let expanded: Bool
    let locality: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ink: Color {
        if route == .arrived { return scheme == .dark ? Color(hex: 0x80DF9B) : Color(hex: 0x168341) }
        return scheme == .dark ? Color(hex: 0xD899FF) : Color(hex: 0x8735B4)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // Keep the lowest turn clear of the label, even with large Arabic text.
            let widthScale = size.width / (expanded ? 353 : 414)
            let heightScale = typeSize.isAccessibilitySize ? max(0, size.height - 174) / 190 : size.height / 365
            let scale = min(widthScale, heightScale)
            let x = (size.width - 414 * scale) / 2
            let y = (size.height - 365 * scale) / 2
            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: x, ty: y)
            let road = Self.routePath.applying(transform)
            let outline = Color.ppForeground
            ZStack(alignment: .topLeading) {
                streets(size: size, transform: transform)
                mapLabels(scale: scale, x: x, y: y)
                road.stroke(outline, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                road.stroke(
                    ink.opacity(contrast == .increased ? 1 : 0.82),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [4, 6])
                )
                road.trim(from: 0, to: route.strokeEnd)
                    .stroke(ink, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: route.strokeEnd)
                pin("storefront", color: Color(hex: 0x322D40))
                    .position(x: x + 345 * scale, y: y + 127 * scale - 20)
                pin("house", color: Color(hex: 0xC32651))
                    .position(x: x + 72 * scale, y: y + 254 * scale - 20)
                if route == .underway {
                    Image(systemName: "location.fill")
                        .font(.system(size: 16, weight: .bold))
                        .rotationEffect(.degrees(-115))
                        .foregroundStyle(outline)
                        .frame(width: 36, height: 36)
                        .background(ink, in: Circle())
                        .overlay(Circle().stroke(outline, lineWidth: 3))
                        .position(x: x + 211 * scale, y: y + 179 * scale)
                }
            }
        }
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
    }

    // Use the order's locality only. Never draw sample addresses or invented roads as real labels.
    @ViewBuilder private func mapLabels(scale: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        let area = locality.split(separator: "·").first?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let area, !area.isEmpty {
            Text(verbatim: area)
                .font(PPOrderMissionTypography.headline(17))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 140 * scale)
                .position(x: x + 96 * scale, y: y + 125 * scale)
                .dynamicTypeSize(...DynamicTypeSize.large)
        }
    }

    private func pin(_ symbol: String, color: Color) -> some View {
        let marker = Path { path in
            path.move(to: CGPoint(x: 1, y: 20))
            path.addArc(
                center: CGPoint(x: 20, y: 20), radius: 19,
                startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            path.addQuadCurve(to: CGPoint(x: 20, y: 43), control: CGPoint(x: 39, y: 32))
            path.addQuadCurve(to: CGPoint(x: 1, y: 20), control: CGPoint(x: 1, y: 32))
        }
        return ZStack {
            marker.fill(color)
            marker.stroke(.white, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .offset(y: -2)
        }
        .frame(width: 40, height: 44)
    }

    // One cached set of paths for the whole neighbourhood. No map tiles, timers or location requests.
    private func streets(size: CGSize, transform: CGAffineTransform) -> some View {
        let dark = scheme == .dark
        let street = Color(hex: dark ? 0x4A4B53 : 0xFFFFFF)
        let edge = Color(hex: dark ? 0x29292B : 0xDEDDD5)
        return Canvas(opaque: true) { context, bounds in
            context.fill(Path(CGRect(origin: .zero, size: bounds)), with: .color(street))
            context.concatenate(transform)
            let city = Self.city
            var grid = context
            grid.translateBy(x: 206, y: 180)
            grid.rotate(by: .degrees(-20))
            grid.translateBy(x: -206, y: -180)
            grid.fill(city.blocks, with: .color(Color(hex: dark ? 0x303135 : 0xEEECE7)))
            grid.fill(city.roofs, with: .color(Color(hex: dark ? 0x36363A : 0xE5E2DC)))
            grid.fill(city.parks, with: .color(Color(hex: dark ? 0x263F37 : 0xC6E7CE)))
            grid.fill(city.trees, with: .color(Color(hex: 0x5CAA74).opacity(0.22)))
            for (index, line) in Self.roads.enumerated() {
                context.stroke(line, with: .color(edge), lineWidth: index == 1 ? 15 : 9)
                context.stroke(line, with: .color(street), lineWidth: index == 1 ? 12 : 7)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    // Original 414 × 365 route geometry, from the shop to the delivery pin.
    private static let routePath = Path { path in
        path.move(to: CGPoint(x: 345, y: 127))
        path.addLine(to: CGPoint(x: 316, y: 139))
        path.addQuadCurve(to: CGPoint(x: 311, y: 147), control: CGPoint(x: 310, y: 141))
        path.addLine(to: CGPoint(x: 317, y: 178))
        path.addQuadCurve(to: CGPoint(x: 312, y: 187), control: CGPoint(x: 319, y: 184))
        path.addLine(to: CGPoint(x: 246, y: 212))
        path.addQuadCurve(to: CGPoint(x: 236, y: 208), control: CGPoint(x: 240, y: 214))
        path.addLine(to: CGPoint(x: 221, y: 180))
        path.addQuadCurve(to: CGPoint(x: 213, y: 178), control: CGPoint(x: 219, y: 176))
        path.addLine(to: CGPoint(x: 157, y: 200))
        path.addQuadCurve(to: CGPoint(x: 153, y: 208), control: CGPoint(x: 150, y: 202))
        path.addLine(to: CGPoint(x: 167, y: 244))
        path.addQuadCurve(to: CGPoint(x: 163, y: 251), control: CGPoint(x: 169, y: 249))
        path.addLine(to: CGPoint(x: 82, y: 280))
        path.addLine(to: CGPoint(x: 72, y: 254))
    }

    private static let roads: [Path] = [
        Path { p in
            p.move(to: CGPoint(x: -5, y: 165))
            p.addQuadCurve(to: CGPoint(x: 152, y: 72), control: CGPoint(x: 112, y: 88))
            p.addQuadCurve(to: CGPoint(x: 436, y: 11), control: CGPoint(x: 192, y: 56))
        },
        Path { $0.addLines([CGPoint(x: -5, y: 315), CGPoint(x: 448, y: 150)]) },
        Path { p in
            p.addLines([CGPoint(x: 300, y: 425), CGPoint(x: 147, y: 41)])
            p.addQuadCurve(to: CGPoint(x: 96, y: -20), control: CGPoint(x: 127, y: 20))
        },
        Path { $0.addLines([CGPoint(x: -30, y: 252), CGPoint(x: 426, y: 90)]) },
        Path { $0.addLines([CGPoint(x: -10, y: 10), CGPoint(x: 117, y: 375)]) },
        Path { $0.addLines([CGPoint(x: 230, y: -10), CGPoint(x: 394, y: 412)]) },
        Path { $0.addLines([CGPoint(x: -60, y: 405), CGPoint(x: 450, y: 226)]) },
    ]

    private struct City {
        var blocks = Path()
        var roofs = Path()
        var parks = Path()
        var trees = Path()
    }

    private static let city: City = {
        var result = City()
        var seed = 711
        func next() -> CGFloat {
            seed = seed * 16_807 % 2_147_483_647
            return CGFloat(seed) / 2_147_483_647
        }
        for row in -3..<10 {
            for column in -3..<9 {
                let x = CGFloat(column * 64)
                let y = CGFloat(row * 51)
                let lot = CGRect(x: x + 2, y: y + 2, width: 59, height: 46)
                let corner = CGSize(width: 4, height: 4)
                if next() < 0.075 {
                    result.parks.addRoundedRect(in: lot, cornerSize: corner)
                    for _ in 0..<10 {
                        let r = 1 + 3 * next()
                        let cx = x + 7 + 46 * next()
                        let cy = y + 5 + 35 * next()
                        result.trees.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
                    }
                } else {
                    result.blocks.addRoundedRect(in: lot, cornerSize: corner)
                    for i in 0..<4 {
                        for j in 0..<3 where next() < 0.86 {
                            let rect = CGRect(
                                x: x + CGFloat(5 + i * 14), y: y + CGFloat(5 + j * 14),
                                width: 5 + 7 * next(), height: 6 + 6 * next())
                            result.roofs.addRoundedRect(in: rect, cornerSize: CGSize(width: 1, height: 1))
                        }
                    }
                }
            }
        }
        return result
    }()
}

@available(iOS 17.0, *)
private struct PPOrderMissionRequestsSheet: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: PPSpace.md) {
                    if store.state.supportLoading &&
                        store.state.requests.isEmpty {
                        ProgressView()
                            .tint(Color.ppPrimary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .accessibilityLabel(PPOrderMissionText("Loading"))
                    } else if !store.state.supportErrorMessage.isEmpty &&
                                store.state.requests.isEmpty {
                        PPOrderMissionSheetEmptyState(
                            symbol: "wifi.exclamationmark",
                            title: store.state.supportErrorMessage,
                            actionTitle: PPOrderMissionText("KLang_Retry"),
                            action: store.refresh
                        )
                    } else if store.state.requests.isEmpty {
                        PPOrderMissionSheetEmptyState(
                            symbol: "tray",
                            title: PPOrderMissionText(
                                "order_requests_empty_title"
                            ),
                            subtitle: PPOrderMissionText(
                                "order_requests_empty_subtitle"
                            ),
                            actionTitle: PPOrderMissionText(
                                "order_action_support_case"
                            )
                        ) {
                            store.presentSupportComposer()
                        }
                    } else {
                        if !store.state.supportErrorMessage.isEmpty {
                            PPOrderMissionInlineNotice(
                                symbol: "wifi.exclamationmark",
                                text: store.state.supportErrorMessage,
                                color: Color.ppWarning
                            )
                        }
                        ForEach(store.state.requests) { request in
                            Button {
                                store.presentRequest(request)
                            } label: {
                                PPOrderMissionRequestCard(request: request)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(PPSpace.base)
            }
            .background(Color.ppBackground)
            .navigationTitle(
                PPOrderMissionText("order_requests_history_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.presentSupportComposer()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(
                        PPOrderMissionText("order_action_support_case")
                    )
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Done")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

@available(iOS 17.0, *)
private struct PPOrderCaseStatusStyle {
    let color: Color
    let badgeSymbol: String
    let stageIndex: Int // 0 = submitted, 1 = under review / settlement, 2 = resolved/final
    let isTerminal: Bool
    let isNegativeOutcome: Bool
    let guidanceKey: String

    static func resolve(for request: PPOrderMissionRequest) -> PPOrderCaseStatusStyle {
        switch request.status.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "approved", "completed", "refunded", "partially_refunded":
            return PPOrderCaseStatusStyle(
                color: Color.ppSuccess,
                badgeSymbol: "checkmark.seal.fill",
                stageIndex: 2,
                isTerminal: true,
                isNegativeOutcome: false,
                guidanceKey: "order_case_guidance_resolved"
            )
        case "rejected", "settlement_failed":
            return PPOrderCaseStatusStyle(
                color: Color.ppError,
                badgeSymbol: "xmark.octagon.fill",
                stageIndex: 2,
                isTerminal: true,
                isNegativeOutcome: true,
                guidanceKey: "order_case_guidance_rejected"
            )
        case "cancelled", "closed":
            return PPOrderCaseStatusStyle(
                color: Color.ppTextSecondary,
                badgeSymbol: "archivebox.fill",
                stageIndex: 2,
                isTerminal: true,
                isNegativeOutcome: false,
                guidanceKey: "order_case_guidance_closed"
            )
        case "pending_settlement":
            return PPOrderCaseStatusStyle(
                color: Color.ppInfo,
                badgeSymbol: "banknote.fill",
                stageIndex: 1,
                isTerminal: false,
                isNegativeOutcome: false,
                guidanceKey: "order_case_guidance_settlement"
            )
        case "settlement_retryable":
            return PPOrderCaseStatusStyle(
                color: Color.ppWarning,
                badgeSymbol: "exclamationmark.triangle.fill",
                stageIndex: 1,
                isTerminal: false,
                isNegativeOutcome: false,
                guidanceKey: "order_case_guidance_settlement"
            )
        default:
            return PPOrderCaseStatusStyle(
                color: Color.ppWarning,
                badgeSymbol: "clock.badge.checkmark",
                stageIndex: 1,
                isTerminal: false,
                isNegativeOutcome: false,
                guidanceKey: "order_case_guidance_pending_review"
            )
        }
    }

    static func typeSymbol(for type: String) -> String {
        switch type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "cancel": return "xmark.seal.fill"
        case "return": return "arrow.uturn.backward.circle.fill"
        case "refund": return "banknote.fill"
        case "replacement": return "arrow.triangle.2.circlepath.circle.fill"
        case "complaint": return "exclamationmark.bubble.fill"
        default: return "shield.lefthalf.filled"
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionRequestDetailsSheet: View {
    let request: PPOrderMissionRequest
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var hasPresentedContent = false
    @State private var entranceTask: Task<Void, Never>?
    @State private var copiedCaseID = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var previewAttachment: PPOrderMissionAttachment?

    private var currentRequest: PPOrderMissionRequest {
        store.state.requests.first {
            $0.requestID == request.requestID
        } ?? request
    }

    private var statusStyle: PPOrderCaseStatusStyle {
        PPOrderCaseStatusStyle.resolve(for: currentRequest)
    }

    private func normalizedSummary(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var hasSubstantiveAdminReview: Bool {
        let review = currentRequest.adminReviewSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !review.isEmpty else { return false }
        return normalizedSummary(review) != normalizedSummary(currentRequest.statusTitle)
    }

    private var hasSubstantiveResolution: Bool {
        let resolution = resolutionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolution.isEmpty else { return false }
        let normRes = normalizedSummary(resolution)
        if normRes == normalizedSummary(currentRequest.statusTitle) { return false }
        if hasSubstantiveAdminReview && normRes == normalizedSummary(currentRequest.adminReviewSummary) {
            return false
        }
        return true
    }

    private var hasSubmissionArtifacts: Bool {
        !currentRequest.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !currentRequest.itemSnapshots.isEmpty ||
            !currentRequest.itemIDs.isEmpty ||
            !currentRequest.attachments.isEmpty
    }

    private var shortCaseReference: String {
        let raw = currentRequest.requestID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "" }
        if raw.count <= 10 { return "#\(raw.uppercased())" }
        return "#\(raw.suffix(8).uppercased())"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.base) {
                    requestHeroDossier

                    if showsCancellationJourney {
                        PPOrderMissionCancellationJourney(
                            stages: cancellationStages,
                            accent: statusStyle.color
                        )
                    } else if hasSubstantiveAdminReview || hasSubstantiveResolution {
                        verdictAndResponseSection
                    }

                    if hasSubmissionArtifacts {
                        submissionDossierSection
                    }

                    timelineSection
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PPSpace.base)
                .padding(.top, PPSpace.md)
                .padding(.bottom, PPSpace.xl)
            }
            .background(Color.ppBackground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if store.state.isAuthorized && !store.state.orderID.isEmpty {
                    followUpActionBar
                }
            }
            .opacity(contentEntranceOpacity)
            .offset(y: contentEntranceOffset)
            .onAppear(perform: beginContentEntranceIfNeeded)
            .onChange(of: shouldReduceEntranceMotion) { isReduced in
                guard isReduced else { return }
                entranceTask?.cancel()
                entranceTask = nil
                var transaction = Transaction()
                transaction.animation = nil
                withTransaction(transaction) {
                    hasPresentedContent = true
                }
            }
            .onDisappear {
                entranceTask?.cancel()
                entranceTask = nil
                copyFeedbackTask?.cancel()
                copyFeedbackTask = nil
                hasPresentedContent = false
            }
            .fullScreenCover(item: $previewAttachment) { attachment in
                PPOrderMissionAttachmentLightbox(attachment: attachment)
            }
            .navigationTitle(
                PPOrderMissionText("order_mission_request_details")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Done")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: 1. Case Verdict & Progress Hero Dossier

    private var requestHeroDossier: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    requestIdentity
                    PPOrderMissionStatusChip(
                        title: currentRequest.statusTitle,
                        color: statusStyle.color
                    )
                }
            } else {
                HStack(alignment: .top, spacing: PPSpace.md) {
                    requestIdentity
                    Spacer(minLength: PPSpace.sm)
                    PPOrderMissionStatusChip(
                        title: currentRequest.statusTitle,
                        color: statusStyle.color
                    )
                }
            }

            if !showsCancellationJourney {
                caseProgressTrack
            }

            if !statusStyle.isTerminal || (!hasSubstantiveAdminReview && !hasSubstantiveResolution) {
                HStack(alignment: .top, spacing: PPSpace.sm) {
                    Image(systemName: statusStyle.badgeSymbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(statusStyle.color)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    Text(PPOrderMissionText(statusStyle.guidanceKey))
                        .font(PPOrderMissionTypography.callout(14))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, PPSpace.md)
                .padding(.vertical, PPSpace.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    statusStyle.color.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                )
            }

            if !shortCaseReference.isEmpty || !currentRequest.createdAtText.isEmpty {
                Divider()
                    .overlay(Color.ppSeparator)
                caseMetadataStrip
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: statusStyle.color, emphasis: true))
    }

    private var requestIdentity: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: PPOrderCaseStatusStyle.typeSymbol(for: currentRequest.type))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(statusStyle.color)
                .frame(width: 48, height: 48)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 14,
                    fill: statusStyle.color.opacity(0.12),
                    stroke: statusStyle.color.opacity(0.22)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(currentRequest.typeTitle)
                    .font(PPOrderMissionTypography.title(22))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if !currentRequest.reasonTitle.isEmpty {
                    Text(currentRequest.reasonTitle)
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var caseProgressSteps: [(index: Int, title: String)] {
        [
            (0, PPOrderMissionText("order_case_stage_submitted")),
            (1, PPOrderMissionText("order_case_stage_review")),
            (2, PPOrderMissionText("order_case_stage_outcome"))
        ]
    }

    @ViewBuilder
    private var caseProgressTrack: some View {
        let activeStage = statusStyle.stageIndex
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                ForEach(caseProgressSteps, id: \.index) { step in
                    let isDone = step.index < activeStage || (step.index == activeStage && statusStyle.isTerminal)
                    let isCurrent = step.index == activeStage && !statusStyle.isTerminal
                    HStack(spacing: PPSpace.sm) {
                        stageDot(isDone: isDone, isCurrent: isCurrent)
                        Text(step.title)
                            .font(isCurrent || isDone ? PPOrderMissionTypography.callout() : PPOrderMissionTypography.caption())
                            .foregroundStyle(isCurrent || isDone ? Color.ppTextPrimary : Color.ppTextTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(caseProgressSteps, id: \.index) { step in
                    let isDone = step.index < activeStage || (step.index == activeStage && statusStyle.isTerminal)
                    let isCurrent = step.index == activeStage && !statusStyle.isTerminal
                    VStack(spacing: 6) {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(step.index == 0 ? Color.clear : (step.index <= activeStage ? statusStyle.color : Color.ppSeparator))
                                .frame(height: 2)
                            stageDot(isDone: isDone, isCurrent: isCurrent)
                            Rectangle()
                                .fill(step.index == 2 ? Color.clear : (step.index < activeStage ? statusStyle.color : Color.ppSeparator))
                                .frame(height: 2)
                        }
                        Text(step.title)
                            .font(PPOrderMissionTypography.caption(12))
                            .foregroundStyle(isCurrent || isDone ? Color.ppTextPrimary : Color.ppTextTertiary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(PPOrderMissionText("order_request_status_title"))
            .accessibilityValue(currentRequest.statusTitle)
        }
    }

    private func stageDot(isDone: Bool, isCurrent: Bool) -> some View {
        ZStack {
            if isDone {
                Circle()
                    .fill(statusStyle.isNegativeOutcome && statusStyle.isTerminal ? Color.ppError : statusStyle.color)
                    .frame(width: 22, height: 22)
                Image(systemName: statusStyle.isNegativeOutcome && statusStyle.isTerminal ? "xmark" : "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.white)
            } else if isCurrent {
                Circle()
                    .fill(statusStyle.color.opacity(0.18))
                    .frame(width: 24, height: 24)
                Circle()
                    .fill(statusStyle.color)
                    .frame(width: 10, height: 10)
            } else {
                Circle()
                    .fill(Color.ppSecondarySurface)
                    .frame(width: 20, height: 20)
                Circle()
                    .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1.5)
                    .frame(width: 20, height: 20)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var caseMetadataStrip: some View {
        let metaLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PPSpace.sm))

        metaLayout {
            if !shortCaseReference.isEmpty {
                Button(action: copyCaseReference) {
                    HStack(spacing: 6) {
                        Image(systemName: copiedCaseID ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .bold))
                        Text(copiedCaseID ? PPOrderMissionText("order_case_id_copied") : shortCaseReference)
                            .font(PPOrderMissionTypography.caption())
                            .environment(\.layoutDirection, copiedCaseID ? (store.isRightToLeft ? .rightToLeft : .leftToRight) : .leftToRight)
                    }
                    .foregroundStyle(copiedCaseID ? Color.ppSuccess : Color.ppTextSecondary)
                    .padding(.horizontal, PPSpace.sm)
                    .frame(minHeight: 36)
                    .background(
                        (copiedCaseID ? Color.ppSuccess.opacity(0.12) : Color.ppSecondarySurface),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityLabel(PPOrderMissionText("order_case_copy_reference"))
                .accessibilityValue(currentRequest.requestID)
            }

            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: PPSpace.xs)
            }

            if !currentRequest.createdAtText.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.ppTextTertiary)
                        .accessibilityHidden(true)
                    Text(currentRequest.createdAtText)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyCaseReference() {
        let raw = currentRequest.requestID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        UIPasteboard.general.string = raw
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copyFeedbackTask?.cancel()
        withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8)) {
            copiedCaseID = true
        }
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                copiedCaseID = false
            }
        }
    }

    // MARK: 2. Substantive Team Review & Final Verdict (Zero Echo)

    private var verdictAndResponseSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if hasSubstantiveAdminReview {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    sectionHeader(
                        title: PPOrderMissionText("order_mission_admin_review"),
                        symbol: "person.badge.shield.checkmark",
                        tint: statusStyle.color
                    )
                    Text(currentRequest.adminReviewSummary)
                        .font(PPOrderMissionTypography.body())
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }

            if hasSubstantiveAdminReview && hasSubstantiveResolution {
                Divider().overlay(Color.ppSeparator)
            }

            if hasSubstantiveResolution {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    sectionHeader(
                        title: PPOrderMissionText("order_mission_resolution"),
                        symbol: "checkmark.seal",
                        tint: statusStyle.color
                    )
                    Text(resolutionText)
                        .font(PPOrderMissionTypography.body())
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: statusStyle.color, emphasis: true))
    }

    // MARK: 3. Unified Customer Submission Dossier

    private var submissionDossierSection: some View {
        let trimmedNotes = currentRequest.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasItems = !currentRequest.itemSnapshots.isEmpty || !currentRequest.itemIDs.isEmpty
        let hasAttachments = !currentRequest.attachments.isEmpty

        return VStack(alignment: .leading, spacing: PPSpace.base) {
            if !trimmedNotes.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    sectionHeader(
                        title: PPOrderMissionText("order_request_notes_title"),
                        symbol: "text.alignleft",
                        tint: Color.ppPrimary
                    )
                    HStack(alignment: .top, spacing: PPSpace.md) {
                        Capsule()
                            .fill(Color.ppPrimary.opacity(0.42))
                            .frame(width: 3)
                            .frame(minHeight: 22)
                            .accessibilityHidden(true)
                        Text(trimmedNotes)
                            .font(PPOrderMissionTypography.body())
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, PPSpace.xs)
                    .padding(.horizontal, PPSpace.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color.ppSecondarySurface.opacity(0.75),
                        in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    )
                }
                .accessibilityElement(children: .combine)
            }

            if !trimmedNotes.isEmpty && (hasItems || hasAttachments) {
                Divider().overlay(Color.ppSeparator)
            }

            if hasItems {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    sectionHeader(
                        title: PPOrderMissionText("order_request_items_title"),
                        symbol: "shippingbox",
                        tint: Color.ppPrimary
                    )
                    if !currentRequest.itemSnapshots.isEmpty {
                        VStack(spacing: PPSpace.sm) {
                            ForEach(
                                Array(currentRequest.itemSnapshots.enumerated()),
                                id: \.offset
                            ) { _, item in
                                HStack(spacing: PPSpace.sm) {
                                    Image(systemName: "shippingbox.fill")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Color.ppPrimary)
                                        .frame(width: 30, height: 30)
                                        .background(Color.ppPrimary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .accessibilityHidden(true)
                                    Text(item.name.isEmpty ? item.itemID : item.name)
                                        .font(PPOrderMissionTypography.callout())
                                        .foregroundStyle(Color.ppTextPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(
                                        String(
                                            format: PPOrderMissionText("order_mission_quantity_format"),
                                            item.quantity
                                        )
                                    )
                                    .font(PPOrderMissionTypography.caption())
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.ppSecondarySurface, in: Capsule())
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: PPSpace.xs) {
                            ForEach(currentRequest.itemIDs, id: \.self) { itemID in
                                Label(itemID, systemImage: "shippingbox")
                                    .font(PPOrderMissionTypography.callout())
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                }
            }

            if hasItems && hasAttachments {
                Divider().overlay(Color.ppSeparator)
            }

            if hasAttachments {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    sectionHeader(
                        title: PPOrderMissionText("order_request_attachments_title"),
                        symbol: "photo.on.rectangle.angled",
                        tint: Color.ppPrimary
                    )
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: PPSpace.sm) {
                            ForEach(currentRequest.attachments) { attachment in
                                Button {
                                    previewAttachment = attachment
                                } label: {
                                    ZStack(alignment: .bottomTrailing) {
                                        AppRemoteImage(
                                            urlString: attachment.url,
                                            cacheKey: attachment.url,
                                            displaySize: CGSize(width: 104, height: 104),
                                            contentMode: .fill
                                        )
                                        .frame(width: 104, height: 104)
                                        .clipShape(
                                            RoundedRectangle(
                                                cornerRadius: PPCorner.small,
                                                style: .continuous
                                            )
                                        )
                                        .overlay(
                                            RoundedRectangle(
                                                cornerRadius: PPCorner.small,
                                                style: .continuous
                                            )
                                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.75)
                                        )

                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.white)
                                            .padding(5)
                                            .background(Color.black.opacity(0.55), in: Circle())
                                            .padding(6)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(
                                    attachment.fileName.isEmpty
                                        ? PPOrderMissionText("order_request_attachments_title")
                                        : attachment.fileName
                                )
                                .accessibilityHint(PPOrderMissionText("order_case_tap_to_inspect_photo"))
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary))
    }

    // MARK: 4. Alive Case Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(spacing: PPSpace.sm) {
                sectionHeader(
                    title: PPOrderMissionText("order_request_timeline_title"),
                    symbol: "clock.arrow.circlepath",
                    tint: statusStyle.color
                )
                Spacer(minLength: PPSpace.xs)
                if !store.requestEvents.isEmpty {
                    Text("\(store.requestEvents.count)")
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.ppSecondarySurface, in: Capsule())
                }
            }

            if store.requestEventsLoading {
                HStack(spacing: PPSpace.sm) {
                    ProgressView()
                        .tint(statusStyle.color)
                    Text(PPOrderMissionText("Loading"))
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .center)
            } else if !store.requestEventsError.isEmpty {
                VStack(spacing: PPSpace.sm) {
                    PPOrderMissionInlineNotice(
                        symbol: "wifi.exclamationmark",
                        text: store.requestEventsError,
                        color: Color.ppWarning
                    )
                    Button(action: store.retryRequestEvents) {
                        Label(
                            PPOrderMissionText("KLang_Retry"),
                            systemImage: "arrow.clockwise"
                        )
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            Color.ppPrimary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }
            } else if store.requestEvents.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    // Honest server-backed submission milestone from the request document's createdAt.
                    if !currentRequest.createdAtText.isEmpty {
                        let submittedEvent = PPOrderMissionTimelineEvent(dictionary: [
                            "id": "submitted-\(currentRequest.requestID)",
                            "title": PPOrderMissionText("order_request_timeline_submitted"),
                            "subtitle": currentRequest.reasonTitle,
                            "status": currentRequest.status,
                            "symbol": "checkmark.circle.fill",
                            "dateText": currentRequest.createdAtText
                        ])
                        PPOrderMissionTimelineRow(
                            event: submittedEvent,
                            accent: statusStyle.color,
                            isLast: statusStyle.isTerminal,
                            emphasis: .latest
                        )
                    }
                    if !statusStyle.isTerminal {
                        let pendingEvent = PPOrderMissionTimelineEvent(dictionary: [
                            "id": "awaiting-\(currentRequest.requestID)",
                            "title": currentRequest.statusTitle,
                            "subtitle": PPOrderMissionText("order_case_timeline_awaiting_update"),
                            "status": currentRequest.status,
                            "symbol": "clock",
                            "dateText": ""
                        ])
                        PPOrderMissionTimelineRow(
                            event: pendingEvent,
                            accent: Color.ppTextTertiary,
                            isLast: true,
                            emphasis: .full
                        )
                    } else if currentRequest.createdAtText.isEmpty {
                        PPOrderMissionInlineEmpty(
                            symbol: "clock",
                            title: PPOrderMissionText("fulfillment_no_events")
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(
                        Array(store.requestEvents.enumerated()),
                        id: \.element.id
                    ) { index, event in
                        PPOrderMissionTimelineRow(
                            event: event,
                            accent: index == 0 ? statusStyle.color : Color.ppTextSecondary,
                            isLast: index == store.requestEvents.count - 1,
                            emphasis: index == 0 ? .latest : .full
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: statusStyle.color))
    }

    // MARK: 5. Sticky Support Follow-Up Bar

    private var followUpActionBar: some View {
        VStack(spacing: 0) {
            Divider().overlay(Color.ppSeparator)
            Button(action: store.chatWithSupport) {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 16, weight: .semibold))
                    Text(PPOrderMissionText("order_case_followup_chat"))
                        .font(PPOrderMissionTypography.headline(17))
                }
                .foregroundStyle(statusStyle.isTerminal ? Color.ppPrimary : Color.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background {
                    if statusStyle.isTerminal {
                        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                            .fill(Color.ppPrimary.opacity(0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                                    .strokeBorder(Color.ppPrimary.opacity(0.28), lineWidth: 1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                            .fill(PPGradient.hero)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, PPSpace.base)
            .padding(.top, PPSpace.sm)
            .padding(.bottom, PPSpace.sm)
        }
        .background(.ultraThinMaterial)
    }

    private func sectionHeader(title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(PPOrderMissionTypography.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var cancellationOutcomeText: String {
        if currentRequest.orderCancelled {
            return PPOrderMissionText("OrderCanceled")
        }
        switch currentRequest.cancellationDisposition {
        case "cancelled", "legacy_cancelled":
            return PPOrderMissionText("OrderCanceled")
        case "pending_review", "blocked_by_child_state",
             "blocked_by_compensation_state":
            return PPOrderMissionText(
                "order_mission_cancellation_pending_review"
            )
        case "existing_request":
            return PPOrderMissionText("order_existing_request_opened")
        default:
            return currentRequest.statusTitle
        }
    }

    private var resolutionText: String {
        currentRequest.resolutionSummary.isEmpty
            ? currentRequest.finalResolution
            : currentRequest.resolutionSummary
    }

    private var showsCancellationJourney: Bool {
        currentRequest.type == "cancel" ||
            !currentRequest.cancellationDisposition.isEmpty
    }

    private var cancellationStages: [PPOrderMissionCancellationStage] {
        var stages = [
            PPOrderMissionCancellationStage(
                id: "cancellation",
                title: PPOrderMissionText("order_mission_cancellation_outcome"),
                detail: cancellationOutcomeText,
                symbol: currentRequest.orderCancelled
                    ? "checkmark.shield"
                    : "clock.badge.questionmark"
            )
        ]

        if hasSubstantiveAdminReview {
            stages.append(
                PPOrderMissionCancellationStage(
                    id: "admin-review",
                    title: PPOrderMissionText("order_mission_admin_review"),
                    detail: currentRequest.adminReviewSummary,
                    symbol: "person.badge.shield.checkmark"
                )
            )
        }

        if hasSubstantiveResolution {
            stages.append(
                PPOrderMissionCancellationStage(
                    id: "resolution",
                    title: PPOrderMissionText("order_mission_resolution"),
                    detail: resolutionText,
                    symbol: "checkmark.seal"
                )
            )
        }

        return stages
    }

    private var shouldReduceEntranceMotion: Bool {
        reduceMotion || voiceOverEnabled || switchControlEnabled ||
            dynamicTypeSize.isAccessibilitySize
    }

    private var contentEntranceOpacity: Double {
        hasPresentedContent || shouldReduceEntranceMotion ? 1 : 0
    }

    private var contentEntranceOffset: CGFloat {
        hasPresentedContent || shouldReduceEntranceMotion ? 0 : 10
    }

    private func beginContentEntranceIfNeeded() {
        guard !hasPresentedContent else { return }
        entranceTask?.cancel()

        guard !shouldReduceEntranceMotion else {
            hasPresentedContent = true
            return
        }

        entranceTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                hasPresentedContent = true
            }
            entranceTask = nil
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionAttachmentLightbox: View {
    let attachment: PPOrderMissionAttachment
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var committedScale: CGFloat = 1.0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                AppRemoteImage(
                    urlString: attachment.url,
                    cacheKey: attachment.url,
                    displaySize: CGSize(width: 1200, height: 1200),
                    contentMode: .fit
                )
                .scaleEffect(scale)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = min(4.0, max(1.0, committedScale * value))
                        }
                        .onEnded { _ in
                            committedScale = scale
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        if scale > 1.05 {
                            scale = 1.0
                            committedScale = 1.0
                        } else {
                            scale = 2.2
                            committedScale = 2.2
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(attachment.fileName.isEmpty ? PPOrderMissionText("order_request_attachments_title") : attachment.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Close")) { dismiss() }
                        .foregroundStyle(Color.white)
                }
            }
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionCancellationStage: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
}

@available(iOS 17.0, *)
private struct PPOrderMissionCancellationJourney: View {
    let stages: [PPOrderMissionCancellationStage]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            ForEach(stages) { stage in
                PPOrderMissionCancellationStageRow(
                    stage: stage,
                    accent: accent,
                    isLast: stage.id == stages.last?.id
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: accent, emphasis: true))
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionCancellationStageRow: View {
    let stage: PPOrderMissionCancellationStage
    let accent: Color
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            VStack(spacing: 0) {
                Image(systemName: stage.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 36, height: 36)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 10,
                        fill: accent.opacity(0.11),
                        stroke: accent.opacity(0.22)
                    )
                    .accessibilityHidden(true)

                if !isLast {
                    Rectangle()
                        .fill(Color.ppSurfaceBorder)
                        .frame(width: 1, height: PPSpace.lg)
                        .padding(.vertical, 4)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(stage.title)
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(stage.detail)
                    .font(PPOrderMissionTypography.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionSupportSheet: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: PPSpace.md) {
                    PPOrderMissionSupportOption(
                        title: PPOrderMissionText("order_action_support_case"),
                        subtitle: PPOrderMissionText("order_action_support_hint"),
                        symbol: "square.and.pencil",
                        action: store.presentSupportComposer
                    )
                    PPOrderMissionSupportOption(
                        title: PPOrderMissionText(
                            "order_support_conversation_start_title"
                        ),
                        subtitle: PPOrderMissionText(
                            "order_support_conversation_start_subtitle"
                        ),
                        symbol: "message",
                        action: store.chatWithSupport
                    )
                }
                .padding(PPSpace.base)
            }
            .background(Color.ppBackground)
            .navigationTitle(
                PPOrderMissionText("cart_support_menu_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Done")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionSupportConversationSheet: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var isWholeOrderSelected = true
    @State private var selectedItemIDs: Set<String> = []
    @State private var selectedReasonCode: String?
    @State private var message = ""

    private var reasons: [PPOrderMissionReason] {
        [
            PPOrderMissionReason(dictionary: [
                "code": "order_question",
                "title": PPOrderMissionText("order_reason_order_question_title"),
                "subtitle": PPOrderMissionText("order_reason_order_question_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "missing_item",
                "title": PPOrderMissionText("order_reason_missing_item_title"),
                "subtitle": PPOrderMissionText("order_reason_missing_item_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "damaged_item",
                "title": PPOrderMissionText("order_reason_damaged_item_title"),
                "subtitle": PPOrderMissionText("order_reason_damaged_item_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "wrong_item",
                "title": PPOrderMissionText("order_reason_wrong_item_title"),
                "subtitle": PPOrderMissionText("order_reason_wrong_item_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "delivery_update",
                "title": PPOrderMissionText("order_reason_delivery_update_title"),
                "subtitle": PPOrderMissionText("order_reason_delivery_update_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "billing_question",
                "title": PPOrderMissionText("order_reason_billing_question_title"),
                "subtitle": PPOrderMissionText("order_reason_billing_question_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "return_refund_question",
                "title": PPOrderMissionText("order_support_conversation_reason_return_title"),
                "subtitle": PPOrderMissionText("order_support_conversation_reason_return_subtitle")
            ]),
            PPOrderMissionReason(dictionary: [
                "code": "other",
                "title": PPOrderMissionText("order_reason_other_title"),
                "subtitle": PPOrderMissionText("order_reason_other_subtitle")
            ])
        ]
    }

    private var orderReference: String {
        store.state.reference.isEmpty
            ? store.state.orderID
            : store.state.reference
    }

    private var selectedReason: PPOrderMissionReason? {
        reasons.first { $0.code == selectedReasonCode }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.lg) {
                    Text(PPOrderMissionText("order_support_conversation_subtitle"))
                        .font(PPOrderMissionTypography.body())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    orderSummary

                    productSelectionSection

                    reasonSection

                    messageSection

                    if selectedReasonCode == "return_refund_question" {
                        PPOrderMissionInlineNotice(
                            symbol: "info.circle",
                            text: PPOrderMissionText(
                                "order_support_conversation_return_notice"
                            ),
                            color: Color.ppWarning
                        )
                    }
                }
                .frame(maxWidth: 680)
                .padding(PPSpace.base)
                .frame(maxWidth: .infinity)
            }
            .background(Color.ppBackground)
            .navigationTitle(
                PPOrderMissionText("order_support_conversation_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(PPOrderMissionText("cancel")) {
                        dismiss()
                    }
                    .font(PPOrderMissionTypography.callout())
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actionBar
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
    }

    private var orderSummary: some View {
        HStack(alignment: .center, spacing: PPSpace.md) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(PPOrderMissionText("order_support_conversation_order_label"))
                    .font(PPOrderMissionTypography.caption())
                    .foregroundStyle(Color.ppTextSecondary)

                Text(orderReference)
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, .leftToRight)
                    .textSelection(.enabled)
            }

            Spacer(minLength: PPSpace.sm)

            if !store.state.statusTitle.isEmpty {
                Text(store.state.statusTitle)
                    .font(PPOrderMissionTypography.caption())
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary, emphasis: true))
        .accessibilityElement(children: .combine)
    }

    private var productSelectionSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            sectionHeading(
                PPOrderMissionText("order_support_conversation_products_title")
            )

            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    isWholeOrderSelected = true
                    selectedItemIDs.removeAll()
                }
            } label: {
                HStack(spacing: PPSpace.md) {
                    Image(
                        systemName: isWholeOrderSelected
                            ? "checkmark.circle.fill"
                            : "circle"
                    )
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(
                        isWholeOrderSelected
                            ? Color.ppPrimary
                            : Color.ppTextTertiary
                    )
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(PPOrderMissionText("order_support_conversation_entire_order"))
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppTextPrimary)
                        Text(PPOrderMissionText("order_support_conversation_entire_order_hint"))
                            .font(PPOrderMissionTypography.caption())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(PPSpace.md)
                .frame(minHeight: 64)
                .background(
                    isWholeOrderSelected
                        ? Color.ppPrimary.opacity(0.08)
                        : Color.ppSecondarySurface,
                    in: RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                    .stroke(
                        isWholeOrderSelected
                            ? Color.ppPrimary.opacity(0.38)
                            : Color.ppSurfaceBorder,
                        lineWidth: isWholeOrderSelected ? 1.2 : 0.7
                    )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                PPOrderMissionText("order_support_conversation_entire_order")
            )
            .accessibilityAddTraits(
                isWholeOrderSelected ? .isSelected : []
            )

            if store.state.items.isEmpty {
                PPOrderMissionInlineEmpty(
                    symbol: "shippingbox",
                    title: PPOrderMissionText("order_details_no_items")
                )
            } else {
                LazyVStack(spacing: PPSpace.sm) {
                    ForEach(store.state.items) { item in
                        let isSelected = !isWholeOrderSelected &&
                            selectedItemIDs.contains(item.id)

                        Button {
                            toggleProduct(item)
                        } label: {
                            PPOrderMissionSupportProductRow(
                                item: item,
                                isSelected: isSelected,
                                dynamicTypeSize: dynamicTypeSize
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            [
                                item.name,
                                String(
                                    format: PPOrderMissionText(
                                        "order_mission_quantity_format"
                                    ),
                                    item.quantity
                                ),
                                item.optionsSummary
                            ]
                            .filter { !$0.isEmpty }
                            .joined(separator: ", ")
                        )
                        .accessibilityAddTraits(
                            isSelected ? .isSelected : []
                        )
                    }
                }
            }
        }
    }

    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            sectionHeading(
                PPOrderMissionText("order_support_conversation_reason_title")
            )

            VStack(spacing: PPSpace.sm) {
                ForEach(reasons) { reason in
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                            selectedReasonCode = reason.code
                        }
                    } label: {
                        PPOrderMissionReasonRow(
                            reason: reason,
                            isSelected: reason.code == selectedReasonCode
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(reason.title)
                    .accessibilityHint(reason.subtitle)
                    .accessibilityAddTraits(
                        reason.code == selectedReasonCode ? .isSelected : []
                    )
                }
            }
        }
    }

    private var messageSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            sectionHeading(
                PPOrderMissionText("order_support_conversation_message_title")
            )

            TextField(
                PPOrderMissionText(
                    "order_support_conversation_message_placeholder"
                ),
                text: $message,
                axis: .vertical
            )
            .font(PPOrderMissionTypography.body())
            .foregroundStyle(Color.ppTextPrimary)
            .lineLimit(4...6)
            .textInputAutocapitalization(.sentences)
            .padding(PPSpace.md)
            .frame(minHeight: 112, alignment: .topLeading)
            .background(
                Color.ppSecondarySurface,
                in: RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
                .stroke(Color.ppSurfaceBorder, lineWidth: 0.7)
            )
            .accessibilityLabel(
                PPOrderMissionText("order_support_conversation_message_title")
            )
            .onChange(of: message) { _, value in
                if value.count > 800 {
                    message = String(value.prefix(800))
                }
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: PPSpace.sm) {
            Text(PPOrderMissionText("order_support_conversation_context_note"))
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 680, alignment: .leading)

            Button {
                guard let selectedReason else { return }
                store.startSupportConversation(
                    selectedItemIDs: selectedItemIDs,
                    wholeOrder: isWholeOrderSelected,
                    reasonTitle: selectedReason.title,
                    notes: message
                )
            } label: {
                HStack(spacing: PPSpace.md) {
                    Text(PPOrderMissionText("order_support_conversation_continue"))
                        .font(PPOrderMissionTypography.headline())
                    Spacer(minLength: 0)
                    Image(
                        systemName: layoutDirection == .rightToLeft
                            ? "arrow.left"
                            : "arrow.right"
                    )
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityHidden(true)
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, PPSpace.lg)
                .frame(maxWidth: 680, minHeight: 54)
                .background(
                    Color.ppPrimary,
                    in: RoundedRectangle(
                        cornerRadius: PPCorner.medium,
                        style: .continuous
                    )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(selectedReason == nil)
            .opacity(selectedReason == nil ? 0.52 : 1)
            .accessibilityHint(
                selectedReason == nil
                    ? PPOrderMissionText("order_support_conversation_choose_reason_hint")
                    : PPOrderMissionText("order_support_conversation_context_note")
            )
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.top, PPSpace.md)
        .padding(.bottom, PPSpace.sm)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.ppSurfaceBorder)
                .frame(height: 0.7)
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(PPOrderMissionTypography.headline())
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func toggleProduct(_ item: PPOrderMissionItem) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
            if isWholeOrderSelected {
                isWholeOrderSelected = false
                selectedItemIDs = [item.id]
            } else if selectedItemIDs.contains(item.id) {
                selectedItemIDs.remove(item.id)
                if selectedItemIDs.isEmpty {
                    isWholeOrderSelected = true
                }
            } else {
                selectedItemIDs.insert(item.id)
            }
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionSupportProductRow: View {
    let item: PPOrderMissionItem
    let isSelected: Bool
    let dynamicTypeSize: DynamicTypeSize

    var body: some View {
        HStack(spacing: PPSpace.md) {
            productImage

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
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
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

            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(
                    isSelected ? Color.ppPrimary : Color.ppTextTertiary
                )
                .accessibilityHidden(true)
        }
        .padding(PPSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected
                ? Color.ppPrimary.opacity(0.07)
                : Color.ppSecondarySurface,
            in: RoundedRectangle(
                cornerRadius: PPCorner.small,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: PPCorner.small,
                style: .continuous
            )
            .stroke(
                isSelected
                    ? Color.ppPrimary.opacity(0.36)
                    : Color.ppSurfaceBorder,
                lineWidth: isSelected ? 1.1 : 0.7
            )
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var productImage: some View {
        if item.imageURL.isEmpty {
            Image(systemName: "shippingbox")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.ppTextTertiary)
                .frame(width: 58, height: 58)
                .background(Color.ppSecondarySurface)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    )
                )
                .accessibilityHidden(true)
        } else {
            AppRemoteImage(
                urlString: item.imageURL,
                cacheKey: item.itemID.isEmpty ? item.id : item.itemID,
                displaySize: CGSize(width: 58, height: 58),
                contentMode: .fill,
                showsRetryAction: false
            )
            .frame(width: 58, height: 58)
            .background(Color.ppSecondarySurface)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: PPCorner.small,
                    style: .continuous
                )
            )
            .accessibilityHidden(true)
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionComposerSheet: View {
    let action: PPOrderMissionAction
    @ObservedObject var store: PPOrderDetailsMissionControlStore

    @Environment(\.dismiss) private var dismiss
    @State private var selectedReason: PPOrderMissionReason?
    @State private var notes = ""
    @State private var selectedItemIDs: Set<String> = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var isLoadingImages = false

    private var reasons: [PPOrderMissionReason] {
        store.reasons(for: action)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.lg) {
                    PPOrderMissionComposerIntro(action: action)

                    formSection(
                        title: PPOrderMissionText(
                            "order_request_reason_title"
                        ),
                        symbol: "list.bullet.rectangle"
                    ) {
                        if reasons.isEmpty {
                            Text(PPOrderMissionText("order_reason_other_title"))
                                .font(PPOrderMissionTypography.body())
                                .foregroundStyle(Color.ppTextSecondary)
                        } else {
                            VStack(spacing: PPSpace.sm) {
                                ForEach(reasons) { reason in
                                    Button {
                                        selectedReason = reason
                                        if !reason.requiresItemSelection {
                                            selectedItemIDs.removeAll()
                                        }
                                    } label: {
                                        PPOrderMissionReasonRow(
                                            reason: reason,
                                            isSelected: reason == selectedReason
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if selectedReason?.requiresItemSelection == true {
                        formSection(
                            title: PPOrderMissionText(
                                "order_request_items_title"
                            ),
                            symbol: "shippingbox"
                        ) {
                            if store.state.items.isEmpty {
                                PPOrderMissionInlineEmpty(
                                    symbol: "shippingbox",
                                    title: PPOrderMissionText(
                                        "order_details_no_items"
                                    )
                                )
                            } else {
                                ForEach(store.state.items) { item in
                                    Button {
                                        if selectedItemIDs.contains(item.itemID) {
                                            selectedItemIDs.remove(item.itemID)
                                        } else if !item.itemID.isEmpty {
                                            selectedItemIDs.insert(item.itemID)
                                        }
                                    } label: {
                                        PPOrderMissionSelectableItemRow(
                                            item: item,
                                            isSelected: selectedItemIDs.contains(
                                                item.itemID
                                            )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(item.itemID.isEmpty)
                                }
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    formSection(
                        title: PPOrderMissionText(
                            "order_request_notes_title"
                        ),
                        symbol: "text.alignleft"
                    ) {
                        TextEditor(text: $notes)
                            .font(PPOrderMissionTypography.body())
                            .frame(minHeight: 116)
                            .scrollContentBackground(.hidden)
                            .padding(PPSpace.sm)
                            .background(
                                Color.ppSecondarySurface,
                                in: RoundedRectangle(
                                    cornerRadius: PPCorner.small,
                                    style: .continuous
                                )
                            )
                            .accessibilityLabel(
                                PPOrderMissionText(
                                    "order_request_notes_title"
                                )
                            )
                    }

                    formSection(
                        title: PPOrderMissionText(
                            "order_request_attachments_title"
                        ),
                        symbol: "photo.on.rectangle.angled"
                    ) {
                        Text(
                            PPOrderMissionText(
                                "order_request_photos_optional"
                            )
                        )
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)

                        if !images.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: PPSpace.sm) {
                                    ForEach(Array(images.enumerated()), id: \.offset) {
                                        index, image in
                                        ZStack(alignment: .topTrailing) {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 96, height: 96)
                                                .clipShape(
                                                    RoundedRectangle(
                                                        cornerRadius: PPCorner.small,
                                                        style: .continuous
                                                    )
                                                )
                                            Button {
                                                images.remove(at: index)
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(Color.white)
                                                    .frame(width: 28, height: 28)
                                                    .ppOrderMissionSquircleSurface(
                                                        cornerRadius: 8,
                                                        fill: Color.black.opacity(0.7)
                                                    )
                                                    .frame(width: 44, height: 44)
                                                    .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .offset(x: 6, y: -6)
                                            .accessibilityLabel(
                                                PPOrderMissionText(
                                                    "order_mission_remove_photo"
                                                )
                                            )
                                        }
                                    }
                                }
                                .padding(.top, PPSpace.sm)
                            }
                        }

                        PhotosPicker(
                            selection: $pickerItems,
                            maxSelectionCount: max(1, 4 - images.count),
                            matching: .images
                        ) {
                            Label(
                                PPOrderMissionText("order_request_add_photos"),
                                systemImage: "plus"
                            )
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppPrimary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                Color.ppPrimary.opacity(0.09),
                                in: RoundedRectangle(
                                    cornerRadius: PPCorner.small,
                                    style: .continuous
                                )
                            )
                        }
                        .disabled(images.count >= 4 || isLoadingImages)
                        .onChange(of: pickerItems) { _, newItems in
                            loadImages(newItems)
                        }
                    }

                    Button(action: submit) {
                        HStack(spacing: PPSpace.sm) {
                            if store.isCommandRunning {
                                ProgressView().tint(Color.white)
                            } else {
                                Image(systemName: "arrow.up.circle.fill")
                            }
                            Text(
                                PPOrderMissionText(
                                    store.isCommandRunning
                                        ? "order_request_submitting"
                                        : "order_request_submit"
                                )
                            )
                        }
                        .font(PPOrderMissionTypography.headline())
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(PPGradient.hero)
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: PPCorner.medium,
                                style: .continuous
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmit || store.isCommandRunning)
                    .opacity(canSubmit ? 1 : 0.58)
                }
                .padding(PPSpace.base)
            }
            .background(Color.ppBackground)
            .navigationTitle(action.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("cancel")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                }
            }
        }
        .presentationDetents([.large])
    }

    private var canSubmit: Bool {
        let hasReason = reasons.isEmpty || selectedReason != nil
        let hasItems = selectedReason?.requiresItemSelection != true ||
            !selectedItemIDs.isEmpty
        return hasReason && hasItems && !isLoadingImages
    }

    private func submit() {
        store.submit(
            action: action,
            reason: selectedReason,
            notes: notes,
            selectedItemIDs: selectedItemIDs,
            images: images
        )
    }

    private func loadImages(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        isLoadingImages = true
        Task {
            var loaded: [UIImage] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { continue }
                loaded.append(image)
            }
            await MainActor.run {
                images = Array((images + loaded).prefix(4))
                pickerItems = []
                isLoadingImages = false
            }
        }
    }

    private func formSection<Content: View>(
        title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Label(title, systemImage: symbol)
                .font(PPOrderMissionTypography.headline())
                .foregroundStyle(Color.ppTextPrimary)
            content()
        }
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary))
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionAddressesSheet: View {
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: PPSpace.md) {
                    if !store.addressSaveError.isEmpty {
                        Text(store.addressSaveError)
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppTextPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityAddTraits(.isStaticText)
                    }
                    if store.isCommandRunning {
                        ProgressView(PPOrderMissionText("order_mission_address_saving"))
                            .frame(maxWidth: .infinity, minHeight: 100)
                    } else if let pending = store.pendingAddressRetry {
                        PPOrderMissionSheetEmptyState(
                            symbol: "arrow.clockwise", title: pending.address.title,
                            subtitle: pending.address.subtitle,
                            actionTitle: PPOrderMissionText("order_mission_retry_address_change"),
                            action: { store.confirmAddress(pending) }
                        )
                    } else if store.state.addressEditChecking {
                        ProgressView(PPOrderMissionText("order_mission_checking_address_edit"))
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else if store.state.isDeliveryStarted || !store.state.addressEditable {
                        if store.state.addressEditRetryable {
                            PPOrderMissionSheetEmptyState(
                                symbol: "wifi.exclamationmark", title: PPOrderMissionText("DeliveryLocation"),
                                subtitle: store.state.addressEditMessage, actionTitle: PPOrderMissionText("KLang_Retry"),
                                action: store.retryAddressEligibility
                            )
                        } else {
                            PPOrderMissionDeliveryLockedNotice(
                                description: store.state.isDeliveryStarted
                                    ? PPOrderMissionText("order_mission_address_locked_delivering_desc")
                                    : store.state.addressEditMessage
                            )
                        }
                    } else if store.addressesLoading {
                        ProgressView(PPOrderMissionText("Loading"))
                            .font(PPOrderMissionTypography.body())
                            .tint(Color.ppPrimary)
                            .frame(maxWidth: .infinity, minHeight: 220)
                    } else if !store.addressesError.isEmpty {
                        PPOrderMissionSheetEmptyState(
                            symbol: "wifi.exclamationmark",
                            title: PPOrderMissionText("addr_empty_title"),
                            subtitle: store.addressesError,
                            actionTitle: PPOrderMissionText("KLang_Retry"),
                            action: store.presentAddresses
                        )
                    } else if store.addresses.isEmpty {
                        PPOrderMissionSheetEmptyState(
                            symbol: "house.badge.plus",
                            title: PPOrderMissionText("addr_empty_title"),
                            subtitle: PPOrderMissionText("addr_empty_subtitle"),
                            actionTitle: PPOrderMissionText("addr_empty_btn_add"),
                            action: store.addAddress
                        )
                    } else {
                        ForEach(store.addresses) { address in
                            Button {
                                store.confirmAddressWithAlert(address)
                            } label: {
                                PPOrderMissionAddressRow(address: address, isCurrent: address.id == store.state.currentShippingAddressID)
                            }
                            .buttonStyle(.plain)
                            .disabled(
                                !address.isSelectable ||
                                address.id == store.state.currentShippingAddressID ||
                                store.state.isDeliveryStarted ||
                                !store.state.addressEditable
                            )
                            .accessibilityValue(
                                address.isSelectable
                                    ? PPOrderMissionText(
                                        "order_mission_available"
                                    )
                                    : address.availabilityMessage
                            )
                        }

                        Button(action: store.addAddress) {
                            Label(
                                PPOrderMissionText("addr_empty_btn_add"),
                                systemImage: "plus"
                            )
                            .font(PPOrderMissionTypography.callout())
                            .foregroundStyle(Color.ppPrimary)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(
                                Color.ppPrimary.opacity(0.09),
                                in: RoundedRectangle(
                                    cornerRadius: PPCorner.medium,
                                    style: .continuous
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(store.state.isDeliveryStarted || !store.state.addressEditable)
                    }
                }
                .padding(PPSpace.base)
            }
            .background(Color.ppBackground)
            .navigationTitle(
                PPOrderMissionText("order_mission_change_delivery_address")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Done")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                        .disabled(store.isCommandRunning)
                }
            }
        }
        .interactiveDismissDisabled(store.isCommandRunning)
        .presentationDetents([.medium, .large])
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionFulfillmentSheet: View {
    let fulfillment: PPOrderMissionFulfillment
    @ObservedObject var store: PPOrderDetailsMissionControlStore
    @Environment(\.dismiss) private var dismiss

    private var currentFulfillment: PPOrderMissionFulfillment? {
        if let current = store.state.fulfillments.first(
            where: { $0.id == fulfillment.id }
        ) {
            return current
        }
        return store.state.isInitialLoading || store.state.fulfillmentLoading
            ? fulfillment
            : nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let currentFulfillment {
                    let color = Color(uiColor: currentFulfillment.statusColor)
                    VStack(alignment: .leading, spacing: PPSpace.lg) {
                        HStack(alignment: .top) {
                            Text(String(format: "%02d", currentFulfillment.sequence))
                                .font(PPOrderMissionTypography.title(28))
                                .foregroundStyle(color)
                                .environment(\.layoutDirection, .leftToRight)
                            Spacer()
                            Image(systemName: "square.3.layers.3d")
                                .font(.system(size: 23, weight: .bold))
                                .foregroundStyle(color)
                                .frame(width: 54, height: 54)
                                .ppOrderMissionSquircleSurface(
                                    cornerRadius: 15,
                                    fill: color.opacity(0.11)
                                )
                                .accessibilityHidden(true)
                        }
                        Text(currentFulfillment.ownerTitle)
                            .font(PPOrderMissionTypography.display(30))
                            .foregroundStyle(Color.ppTextPrimary)
                        PPOrderMissionStatusChip(
                            title: currentFulfillment.statusTitle,
                            color: color
                        )
                    }
                    .padding(PPSpace.xl)
                    .modifier(PPOrderMissionGlassCard(accent: color, emphasis: true))

                    VStack(spacing: PPSpace.md) {
                        PPOrderMissionSheetKeyValue(
                            key: PPOrderMissionText("fulfillment_items_count_label"),
                            value: currentFulfillment.itemCountText
                        )
                        Divider().overlay(Color.ppSeparator)
                        PPOrderMissionSheetKeyValue(
                            key: PPOrderMissionText("order_subtotal_label"),
                            value: currentFulfillment.subtotalText,
                            emphasized: true,
                            forceLeftToRight: true
                        )
                    }
                    .padding(PPSpace.base)
                    .modifier(PPOrderMissionGlassCard(accent: color))

                    PPOrderMissionInlineNotice(
                        symbol: "shield.checkered",
                        text: PPOrderMissionText(
                            "order_mission_fulfillment_authority_note"
                        ),
                        color: color
                    )
                    .padding(PPSpace.base)
                } else {
                    PPOrderMissionSheetEmptyState(
                        symbol: "square.3.layers.3d.slash",
                        title: PPOrderMissionText(
                            "fulfillment_not_available"
                        ),
                        actionTitle: PPOrderMissionText("KLang_Retry"),
                        action: store.refresh
                    )
                    .padding(PPSpace.base)
                }
            }
            .background(Color.ppBackground)
            .navigationTitle(
                PPOrderMissionText("order_mission_fulfillment_details")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(PPOrderMissionText("Done")) { dismiss() }
                        .font(PPOrderMissionTypography.callout())
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

@available(iOS 17.0, *)
private struct PPOrderMissionRequestCard: View {
    let request: PPOrderMissionRequest

    private var statusStyle: PPOrderCaseStatusStyle {
        PPOrderCaseStatusStyle.resolve(for: request)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(alignment: .top, spacing: PPSpace.md) {
                Image(systemName: PPOrderCaseStatusStyle.typeSymbol(for: request.type))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(statusStyle.color)
                    .frame(width: 40, height: 40)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 12,
                        fill: statusStyle.color.opacity(0.11)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.typeTitle)
                        .font(PPOrderMissionTypography.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(request.reasonTitle)
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: PPSpace.sm)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ppTextTertiary)
            }
            HStack {
                PPOrderMissionStatusChip(
                    title: request.statusTitle,
                    color: statusStyle.color
                )
                Spacer()
                Text(request.createdAtText)
                    .font(PPOrderMissionTypography.caption())
                    .foregroundStyle(Color.ppTextTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: statusStyle.color))
        .accessibilityElement(children: .combine)
    }
}

private struct PPOrderMissionSupportOption: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PPSpace.md) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(width: 46, height: 46)
                    .ppOrderMissionSquircleSurface(
                        cornerRadius: 13,
                        fill: Color.ppPrimary.opacity(0.1)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(PPOrderMissionTypography.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(subtitle)
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: PPSpace.sm)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ppPrimary)
            }
            .padding(PPSpace.base)
            .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary))
        }
        .buttonStyle(.plain)
    }
}

private struct PPOrderMissionComposerIntro: View {
    let action: PPOrderMissionAction

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: action.symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 52, height: 52)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 15,
                    fill: Color.ppPrimary.opacity(0.1)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(action.title)
                    .font(PPOrderMissionTypography.title())
                    .foregroundStyle(Color.ppTextPrimary)
                Text(action.message)
                    .font(PPOrderMissionTypography.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PPSpace.lg)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary, emphasis: true))
    }
}

private struct PPOrderMissionReasonRow: View {
    let reason: PPOrderMissionReason
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isSelected ? Color.ppPrimary : Color.ppTextTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(reason.title)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                if !reason.subtitle.isEmpty {
                    Text(reason.subtitle)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(PPSpace.md)
        .background(
            isSelected
                ? Color.ppPrimary.opacity(0.08)
                : Color.ppSecondarySurface.opacity(0.72),
            in: RoundedRectangle(
                cornerRadius: PPCorner.small,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                .stroke(
                    isSelected
                        ? Color.ppPrimary.opacity(0.38)
                        : Color.ppSurfaceBorder,
                    lineWidth: isSelected ? 1.2 : 0.7
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PPOrderMissionSelectableItemRow: View {
    let item: PPOrderMissionItem
    let isSelected: Bool

    var body: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isSelected ? Color.ppPrimary : Color.ppTextTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(PPOrderMissionTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                Text(
                    String(
                        format: PPOrderMissionText(
                            "order_mission_quantity_format"
                        ),
                        item.quantity
                    )
                )
                .font(PPOrderMissionTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(PPSpace.md)
        .background(
            Color.ppSecondarySurface,
            in: RoundedRectangle(
                cornerRadius: PPCorner.small,
                style: .continuous
            )
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PPOrderMissionAddressRow: View {
    let address: PPOrderMissionAddress
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: PPSpace.md) {
            Image(systemName: isCurrent ? "mappin.circle.fill" : "mappin.circle")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 44, height: 44)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 13,
                    fill: Color.ppPrimary.opacity(0.09)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(address.title)
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                if !address.subtitle.isEmpty && address.subtitle != address.title {
                    Text(address.subtitle)
                        .font(PPOrderMissionTypography.callout())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if address.isDefault {
                    Text(PPOrderMissionText("Default"))
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppPrimary)
                }
                if !address.isSelectable {
                    Text(address.availabilityMessage)
                        .font(PPOrderMissionTypography.caption())
                        .foregroundStyle(Color.ppWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if isCurrent {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.ppSuccess)
                    .accessibilityHidden(true)
            }
        }
        .padding(PPSpace.base)
        .modifier(PPOrderMissionGlassCard(accent: Color.ppPrimary))
        .opacity(address.isSelectable ? 1 : 0.68)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct PPOrderMissionSheetKeyValue: View {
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
                .environment(
                    \.layoutDirection,
                    forceLeftToRight ? .leftToRight : layoutDirection
                )
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PPOrderMissionStatusChip: View {
    let title: String
    let color: Color

    var body: some View {
        Text(title)
            .font(PPOrderMissionTypography.caption())
            .foregroundStyle(color)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, 6)
            .background(color.opacity(0.1), in: Capsule())
    }
}

private struct PPOrderMissionSheetEmptyState: View {
    let symbol: String
    let title: String
    var subtitle: String = ""
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: PPSpace.md) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.ppTextTertiary)
                .frame(width: 70, height: 70)
                .ppOrderMissionSquircleSurface(
                    cornerRadius: 20,
                    fill: Color.ppSecondarySurface
                )
                .accessibilityHidden(true)
            Text(title)
                .font(PPOrderMissionTypography.title())
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(PPOrderMissionTypography.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: action) {
                Text(actionTitle)
                    .font(PPOrderMissionTypography.headline())
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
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
        .frame(maxWidth: .infinity, minHeight: 320)
        .accessibilityElement(children: .contain)
    }
}
