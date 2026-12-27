//
//  PPNotificationsInboxView.swift
//  Pure Pets
//
//  Consumer notification timeline. The store remains the sole data/routing
//  owner; this view only changes grouping, hierarchy and interaction feedback.
//

import SwiftUI
import PPChatCellUI

private struct PPNotificationInboxSection: Identifiable {
    let id: String
    let titleKey: String
    let items: [PPNotificationInboxItem]
}

// MARK: - Inbox

struct PPNotificationsInboxView: View {
    @ObservedObject var store: PPNotificationsInboxStore

    /// Bottom clearance measured by the hosting controller from the root tab
    /// bar's Command Deck. The timeline stays clear of the persistent deck.
    let bottomClearance: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sections: [PPNotificationInboxSection] {
        var today: [PPNotificationInboxItem] = []
        var yesterday: [PPNotificationInboxItem] = []
        var earlier: [PPNotificationInboxItem] = []
        let calendar = Calendar.current

        for item in store.items {
            guard let timestamp = item.timestamp else {
                earlier.append(item)
                continue
            }
            if calendar.isDateInToday(timestamp) {
                today.append(item)
            } else if calendar.isDateInYesterday(timestamp) {
                yesterday.append(item)
            } else {
                earlier.append(item)
            }
        }

        return [
            PPNotificationInboxSection(id: "today", titleKey: "notifications_inbox_section_today", items: today),
            PPNotificationInboxSection(id: "yesterday", titleKey: "notifications_inbox_section_yesterday", items: yesterday),
            PPNotificationInboxSection(id: "earlier", titleKey: "notifications_inbox_section_earlier", items: earlier)
        ].filter { !$0.items.isEmpty }
    }

    var body: some View {
        GeometryReader { geometry in
            let clearance = max(PPHubMetrics.listBaseBottomInset, bottomClearance)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: PPSpace.lg) {
                    if store.items.isEmpty, store.state != .content {
                        PPNotificationsInboxStateView(state: store.state) {
                            store.reloadNotifications()
                        }
                        .frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - clearance - PPSpace.md))
                    } else {
                        ForEach(sections) { section in
                            sectionView(section)
                        }
                    }
                }
                .frame(maxWidth: 680 + 2 * PPSpace.screenMargin)
                .frame(maxWidth: .infinity)
                .padding(.top, PPSpace.md)
                .padding(.bottom, clearance)
            }
            .scrollIndicatorsHiddenCompat()
            .refreshable { await store.refresh() }
        }
        .onAppear {
            store.activate()
            store.handleHostDidAppear()
        }
        .alert(item: $store.reportReceipt) { receipt in
            Alert(title: Text(receipt.title), message: Text(receipt.subtitle),
                  dismissButton: .default(Text(PPHubText("Done"))))
        }
        .accessibilityIdentifier("notificationsHub.inbox")
    }

    private func sectionView(_ section: PPNotificationInboxSection) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(PPHubText(section.titleKey))
                    .font(.custom("Beiruti-Bold", size: 17, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: PPSpace.sm)

                let unreadCount = section.items.filter { !$0.isRead }.count
                if unreadCount > 0 {
                    Text(PPHubFormat("notifications_inbox_unread_count_format", "\(unreadCount)"))
                        .font(PPHubTypography.rowMeta())
                        .foregroundStyle(Color.ppAccentText)
                        .numericContentTransitionCompat()
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.88)))
                        .accessibilityLabel(PPHubFormat("notifications_inbox_unread_count_format", "\(unreadCount)"))
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: section.items.filter { !$0.isRead }.count)
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.bottom, PPSpace.xxs)
            .accessibilityIdentifier("notificationsHub.section.\(section.id)")

            VStack(spacing: 10) {
                ForEach(section.items) { item in
                    Button {
                        store.select(item)
                    } label: {
                        PPNotificationInboxRow(
                            item: item,
                            featured: item.id == store.items.first?.id,
                            metaText: store.metaText(for: item),
                            isRecentlyMarkedRead: store.recentlyRevealedReadDocumentIDs.contains(item.documentID)
                        )
                    }
                    .buttonStyle(PPNotificationInboxRowStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(accessibilityLabel(for: item))
                    .accessibilityValue(
                        item.isRead ? "" : PPHubText("notifications_inbox_accessibility_new")
                    )
                    .accessibilityHint(store.accessibilityHint(for: item))
                    .accessibilityIdentifier("notificationsHub.notification.\(item.id)")

                }
            }
            .padding(.horizontal, PPSpace.screenMargin)
        }
    }

    private func accessibilityLabel(for item: PPNotificationInboxItem) -> String {
        var parts: [String] = []
        if !item.title.isEmpty { parts.append(item.title) }
        if !item.subtitle.isEmpty { parts.append(item.subtitle) }
        let meta = store.metaText(for: item)
        if !meta.isEmpty { parts.append(meta) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Timeline row

private struct PPNotificationInboxRow: View {
    let item: PPNotificationInboxItem
    let featured: Bool
    let metaText: String
    let isRecentlyMarkedRead: Bool

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var dynamicType
    private let palette = PPInboxPalette.tags

    private var destinationTitle: String? {
        switch PPHubPayload.destination(for: item.payload, title: item.title, subtitle: item.subtitle) {
        case .order: return PPHubText("order_details_title")
        case .reportReceipt: return PPHubText("inbox_tags_report")
        case .chat: return PPHubText("inbox_tags_open_chat")
        case .chats: return PPHubText("pet_chats_tab")
        case .community: return PPHubText("inbox_tags_details")
        case .unavailable: return nil
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: PPSpace.xxs) {
            HStack(spacing: PPSpace.sm) {
                Text(item.title)
                    .font(featured ? .custom("Beiruti-Bold", size: 21, relativeTo: .title3)
                                   : PPHubTypography.rowTitle(isRead: item.isRead))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.isRead {
                    Circle().fill(Color.ppAccentText)
                        .frame(width: 9, height: 9)
                        .accessibilityHidden(true)
                } else if isRecentlyMarkedRead && !reduceMotion {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.ppSuccess)
                        .accessibilityHidden(true)
                }
            }
            if !featured && !item.subtitle.isEmpty { subtitle }
            if !metaText.isEmpty {
                Text(metaText)
                    .font(.custom("Beiruti-Medium", size: 14, relativeTo: .caption))
                    .foregroundStyle(palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PPSpace.xxs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: some View {
        Text(item.subtitle)
            .font(.custom("Beiruti-Medium", size: featured ? 20 : 17, relativeTo: .body))
            .foregroundStyle(featured ? palette.ink : palette.secondary)
            .lineLimit(dynamicType.isAccessibilitySize ? nil : featured ? 5 : 3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var icon: some View {
        let side: CGFloat = featured ? 66 : 46
        let shape = RoundedRectangle(cornerRadius: featured ? 22 : 16, style: .continuous)
        return PPInboxTagPortrait(featured: featured, palette: palette) {
            Image(systemName: item.symbolName)
                .font(.system(size: featured ? 28 : 20, weight: .semibold))
                .foregroundStyle(item.accentColor)
                .frame(width: side, height: side)
                .background(shape.fill(item.accentColor.opacity(0.12)))
                .background(shape.fill(palette.card))
                .overlay(shape.strokeBorder(item.accentColor.opacity(0.35), lineWidth: 1))
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: featured ? 26 : 22, style: .continuous)
        let inset: CGFloat = featured ? 20 : 14
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Group {
                if dynamicType.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PPSpace.md) {
                        icon
                        titleBlock
                    }
                } else {
                    HStack(spacing: PPSpace.md) {
                        icon
                        titleBlock
                        if !featured, destinationTitle != nil {
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .padding(.horizontal, inset)
            if featured {
                if !item.subtitle.isEmpty {
                    subtitle.padding(.horizontal, inset)
                }
                if let title = destinationTitle {
                    PPInboxTagFold(palette: palette)
                    HStack(spacing: PPSpace.sm) {
                        Text(title).fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "arrow.forward").accessibilityHidden(true)
                    }
                    .font(.custom("Beiruti-Bold", size: 17, relativeTo: .headline))
                    .foregroundStyle(palette.card)
                    .padding(.horizontal, PPSpace.base)
                    .padding(.vertical, PPSpace.xs)
                    .frame(minHeight: PPHubMetrics.touchTargetMin)
                    .background(palette.ink, in: Capsule())
                    .padding(.horizontal, inset)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.top, featured ? 20 : 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(featured ? palette.honey : palette.card))
        .overlay(shape.strokeBorder(palette.metal.opacity(contrast == .increased ? 0.65 : 0.1), lineWidth: 1))
        .clipShape(shape)
        .contentShape(shape)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: item.isRead)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: isRecentlyMarkedRead)
    }
}

/// Quiet full-width press feedback keeps the edge-to-edge timeline responsive.
private struct PPNotificationInboxRowStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.ppPrimary.opacity(configuration.isPressed ? 0.08 : 0))
                    .allowsHitTesting(false)
            }
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.14),
                value: configuration.isPressed
            )
    }
}

// MARK: - State view

private struct PPNotificationsInboxStateView: View {
    let state: PPNotificationsInboxState
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            indicator
                .frame(height: state == .empty ? 126 : 44)

            Text(titleText)
                .font(PPHubTypography.stateTitle())
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, PPSpace.base)
                .padding(.horizontal, 28)

            Text(subtitleText)
                .font(PPHubTypography.stateSubtitle())
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, PPSpace.sm)
                .padding(.horizontal, 34)

            if showsRetry {
                Button(action: onRetry) {
                    Text(PPHubText("retry"))
                        .font(PPHubTypography.stateAction())
                        .foregroundStyle(Color.ppPrimary)
                        .padding(.vertical, PPSpace.sm)
                        .padding(.horizontal, PPSpace.base)
                        .frame(minHeight: PPHubMetrics.touchTargetMin)
                        .background {
                            RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                                .strokeBorder(Color.ppBorder, lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
                .padding(.top, PPSpace.base)
            }
        }
        .padding(.vertical, PPSpace.lg)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(titleText)
    }

    @ViewBuilder
    private var indicator: some View {
        switch state {
        case .loading:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(Color.ppPrimary)
        case .error:
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(Color.ppAccentText)
        case .empty, .content:
            Image("PPAuthCompanion")
                .resizable().scaledToFit()
                .frame(maxWidth: 182)
                .accessibilityHidden(true)
        }
    }

    private var titleText: String {
        switch state {
        case .loading:
            return PPHubText("notifications_inbox_loading_title")
        case .error:
            return PPHubText("load_error_title")
        case .empty, .content:
            return PPHubText("notifications_inbox_empty_title")
        }
    }

    private var subtitleText: String {
        switch state {
        case .loading:
            return PPHubText("notifications_hub_hero_notifications_subtitle")
        case .error:
            return PPHubText("connection_timeout_message")
        case .empty, .content:
            return PPHubText("notifications_inbox_empty_subtitle")
        }
    }

    private var showsRetry: Bool {
        state == .error
    }
}

private extension View {
    @ViewBuilder
    func scrollIndicatorsHiddenCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func numericContentTransitionCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.contentTransition(.numericText(countsDown: true))
        } else {
            self
        }
    }
}
