//
//  PPNotificationsInboxView.swift
//  Pure Pets
//
//  Consumer notification timeline. The store remains the sole data/routing
//  owner; this view only changes grouping, hierarchy and interaction feedback.
//

import SwiftUI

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
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: PPSpace.lg) {
                ForEach(sections) { section in
                    sectionView(section)
                }
            }
            .padding(.top, PPSpace.md)
            .padding(.bottom, max(PPHubMetrics.listBaseBottomInset, bottomClearance))
        }
        .scrollIndicatorsHiddenCompat()
        .refreshable {
            await store.refresh()
        }
        .background {
            if store.items.isEmpty, store.state != .content {
                PPNotificationsInboxStateView(state: store.state) {
                    store.reloadNotifications()
                }
            }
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

            VStack(spacing: 0) {
                ForEach(section.items) { item in
                    Button {
                        store.select(item)
                    } label: {
                        PPNotificationInboxRow(
                            item: item,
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

                    if item.id != section.items.last?.id {
                        Rectangle()
                            .fill(Color.ppBorder.opacity(0.62))
                            .frame(height: 0.75)
                            .padding(.leading, PPSpace.screenMargin + 44 + PPSpace.md)
                            .accessibilityHidden(true)
                    }
                }
            }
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
    let metaText: String
    let isRecentlyMarkedRead: Bool

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var unreadBackgroundOpacity: Double {
        if item.isRead {
            return (isRecentlyMarkedRead && !reduceMotion) ? 0.025 : 0
        }
        return contrast == .increased ? 0.10 : 0.055
    }

    var body: some View {
        HStack(alignment: .center, spacing: PPSpace.md) {
            iconContainer

            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                Text(item.title)
                    .font(PPHubTypography.rowTitle(isRead: item.isRead))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(PPHubTypography.rowSubtitle())
                        .foregroundStyle(Color.ppTextSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !metaText.isEmpty {
                    Text(metaText)
                        .font(PPHubTypography.rowMeta())
                        .foregroundStyle(item.isRead ? Color.ppTextSecondary : Color.ppAccentText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.top, PPSpace.xxs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .center, spacing: PPSpace.sm) {
                if !item.isRead {
                    Circle()
                        .fill(Color.ppPrimary)
                        .frame(width: 8, height: 8)
                        .transition(
                            reduceMotion
                                ? .identity
                                : .asymmetric(
                                    insertion: .opacity,
                                    removal: .scale(scale: 0.2).combined(with: .opacity)
                                )
                        )
                        .accessibilityHidden(true)
                } else if isRecentlyMarkedRead && !reduceMotion {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ppSuccess)
                        .transition(.scale(scale: 0.45).combined(with: .opacity))
                        .accessibilityHidden(true)
                }

                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(
                        contrast == .increased
                            ? Color.ppTextPrimary
                            : Color.ppTextSecondary.opacity(0.62)
                    )
                    .accessibilityHidden(true)
            }
            .fixedSize()
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, PPSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Rectangle()
                .fill(Color.ppPrimary.opacity(unreadBackgroundOpacity))
        }
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), value: item.isRead)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: isRecentlyMarkedRead)
        .contentShape(Rectangle())
    }

    private var iconContainer: some View {
        Image(systemName: item.symbolName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(item.accentColor)
            .frame(width: 44, height: 44)
            .background {
                RoundedRectangle(cornerRadius: PPHubMetrics.iconContainerCorner, style: .continuous)
                    .fill(item.accentColor.opacity(0.13))
            }
            .accessibilityHidden(true)
    }
}

/// Quiet full-width press feedback keeps the edge-to-edge timeline responsive.
private struct PPNotificationInboxRowStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                Rectangle()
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
        GeometryReader { proxy in
            VStack(spacing: 0) {
                indicator
                    .frame(height: 44)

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
            .frame(width: proxy.size.width)
            .position(x: proxy.size.width / 2, y: (proxy.size.height / 2) - 38)
        }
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
            Image(systemName: "bell.slash")
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(Color.ppTextSecondary)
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
