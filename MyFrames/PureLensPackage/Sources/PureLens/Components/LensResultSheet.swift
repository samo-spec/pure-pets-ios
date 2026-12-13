#if canImport(UIKit)
import PureLensCore
import SwiftUI
import UIKit

// MARK: - Spatial & Visual Design Metrics

private enum LensResultMetrics {
    static let screenInset: CGFloat = 18
    static let sectionSpacing: CGFloat = 22
    static let contentSpacing: CGFloat = 14
    static let heroCardRadius: CGFloat = 26
    static let cardRadius: CGFloat = 22
    static let itemCardRadius: CGFloat = 20
    static let controlRadius: CGFloat = 16
    static let compactRadius: CGFloat = 12
    static let pillRadius: CGFloat = 24
    static let heroIconSize: CGFloat = 58
    static let spotlightImageHeight: CGFloat = 172
    static let sculptedImageSize: CGFloat = 114
    static let categoryTabHeight: CGFloat = 46
    static let actionButtonHeight: CGFloat = 54
    static let circularActionSize: CGFloat = 36
}

// MARK: - Main Lens Result Sheet

struct LensResultSheet: View {
    @ObservedObject var store: PureLensStore

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedCategory: LensDiscoveryCategory = .accessories

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LensResultMetrics.sectionSpacing) {
                // 1. Holographic Identity Hero Capsule
                detectionHero

                // 2. Consent Recovery Banner (if declined)
                if store.didDeclineRemoteProcessingForCurrentDetection {
                    consentRecovery
                }

                // 3. Nova AI Companion Sanctuary
                if store.showsGuidanceAction {
                    novaSanctuaryCard
                }

                // 4. Discovery Results & Categories
                if store.isDiscoveryComplete && !store.hasAnyResults {
                    terminalDiscoveryState
                    if store.hasDiscoveryFailures {
                        categoryStage
                    }
                } else {
                    categoryStage
                }
            }
            .padding(.horizontal, LensResultMetrics.screenInset)
            .padding(.top, 14)
            .padding(.bottom, 16) // The safe-area dock reserves its own space.
        }
        .lensScrollIndicatorsHidden()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            scanAgainDock
        }
        .background(store.theme.surfaceElevated)
        .lensPresentationDetents()
        .lensPresentationAppearance(
            store.theme.surfaceElevated,
            reduceTransparency: reduceTransparency
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82),
            value: store.discoverySections
        )
        .alert(
            store.localized("lens.results.open_failed.title"),
            isPresented: $store.showsItemOpenError
        ) {
            Button(store.localized("lens.close"), role: .cancel) {}
        } message: {
            Text(store.localized("lens.results.open_failed.detail"))
        }
        .alert(
            store.localized("lens.privacy.consent.title"),
            isPresented: sheetConsentPresentation
        ) {
            Button(store.localized("lens.cancel"), role: .cancel) {
                store.cancelRemoteProcessing()
            }
            Button(store.localized("lens.privacy.consent.continue")) {
                store.confirmRemoteProcessing()
            }
        } message: {
            Text(store.remoteProcessingDisclosure)
        }
        .accessibilityAction(.escape, scanAgain)
    }

    // MARK: - 1. Identified Animal

    private var detectionHero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(store.theme.brandStrong)
                    .frame(width: 46, height: 46)
                    .background(store.theme.brandSoft, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(store.localized("lens.results.detected"))
                        .font(store.theme.typography.captionEmphasized)
                        .foregroundStyle(store.theme.textSecondary)

                    Text(store.localizedAnimalName)
                        .font(store.theme.typography.title2)
                        .foregroundStyle(store.theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    if let scientific = store.animalIdentification?.scientificName,
                       !scientific.isEmpty {
                        Text(scientific)
                            .font(store.theme.typography.caption)
                            .italic()
                            .foregroundStyle(store.theme.textSecondary)
                            .environment(\.layoutDirection, .leftToRight)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let confidence = store.animalContext?.confidence {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(Int((confidence * 100).rounded()))%")
                            .font(store.theme.typography.title2.monospacedDigit())
                            .foregroundStyle(store.theme.textPrimary)
                        Text(store.localized("lens.results.confidence_label"))
                            .font(store.theme.typography.caption2Medium)
                            .foregroundStyle(store.theme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Rectangle()
                .fill(store.theme.separator.opacity(separatorOpacity))
                .frame(height: contrast == .increased ? 1.5 : 1)
                .accessibilityHidden(true)

            discoveryStatusBar
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            store.theme.surfaceRaised,
            in: RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
                .strokeBorder(
                    store.theme.separator.opacity(contrast == .increased ? 0.90 : 0.58),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
        }
        .accessibilityElement(children: .contain)
    }

    private var discoveryStatusBar: some View {
        HStack(spacing: 9) {
            Circle()
                .fill(
                    store.isDiscoveryComplete
                        ? (store.hasDiscoveryFailures ? store.theme.warning : store.theme.recognition)
                        : store.theme.brandStrong
                )
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)

            Text(discoveryStatusText)
                .font(store.theme.typography.subheadlineEmphasized)
                .foregroundStyle(store.theme.textPrimary)

            Spacer(minLength: 8)

            if totalResultCount > 0 {
                Text(
                    store.localizedFormat(
                        "lens.results.available_count",
                        totalResultCount
                    )
                )
                .font(store.theme.typography.caption.monospacedDigit())
                .foregroundStyle(store.theme.textSecondary)
            }

            if !store.isDiscoveryComplete {
                ProgressView()
                    .controlSize(.small)
                    .tint(store.theme.brandStrong)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var discoveryStatusText: String {
        if !store.isDiscoveryComplete {
            return store.localized("lens.results.discovery.searching")
        }
        return store.hasDiscoveryFailures
            ? store.localized("lens.results.discovery.partial")
            : store.localized("lens.results.discovery.ready")
    }

    // MARK: - 2. Nova AI Companion Sanctuary

    private var novaSanctuaryCard: some View {
        Button(action: store.openGuidance) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(store.theme.brandStrong)
                    .frame(width: 44, height: 44)
                    .background(store.theme.brandSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(store.localized("lens.results.nova.title"))
                        .font(store.theme.typography.headline)
                        .foregroundStyle(store.theme.textPrimary)

                    Text(
                        store.localizedFormat(
                            "lens.results.nova.detail",
                            store.localizedAnimalName
                        )
                    )
                    .font(store.theme.typography.subheadline)
                    .foregroundStyle(store.theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(store.localized("lens.results.nova.privacy"))
                        .font(store.theme.typography.caption)
                        .foregroundStyle(store.theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if store.isOpeningGuidance {
                    ProgressView()
                        .controlSize(.small)
                        .tint(store.theme.brandStrong)
                } else {
                    Image(systemName: store.isRightToLeft ? "chevron.left" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(store.theme.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                store.theme.surfaceRaised,
                in: RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
                    .strokeBorder(
                        store.theme.separator.opacity(contrast == .increased ? 0.90 : 0.58),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(LensSpringCardButtonStyle(reduceMotion: reduceMotion))
        .disabled(!store.canOpenGuidance)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(store.localized("lens.results.nova.title"))
        .accessibilityValue(
            store.localizedFormat(
                "lens.results.nova.detail",
                store.localizedAnimalName
            )
        )
        .accessibilityHint(store.localized("lens.results.nova.hint"))
    }

    // MARK: - 3. Category Stage & Tactile Segmented Rail

    private var categoryStage: some View {
        VStack(alignment: .leading, spacing: 16) {
            categoryRail
            activeCategoryContent
                .id(selectedCategory)
                .transition(.opacity)
        }
    }

    private var categoryRail: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 18) {
                ForEach(store.discoverySections) { section in
                    LensCategoryTab(
                        section: section,
                        isSelected: selectedCategory == section.category,
                        title: store.localized(
                            "lens.results.category.\(section.category.rawValue)"
                        ),
                        statusText: categoryStatusText(for: section),
                        theme: store.theme,
                        contrast: contrast,
                        differentiateWithoutColor: differentiateWithoutColor,
                        action: {
                            UISelectionFeedbackGenerator().selectionChanged()
                            let animation = reduceMotion
                                ? nil
                                : Animation.spring(response: 0.32, dampingFraction: 0.8)
                            withAnimation(animation) {
                                selectedCategory = section.category
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
        }
        .lensScrollIndicatorsHidden()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var activeCategoryContent: some View {
        if let section = activeSection {
            VStack(alignment: .leading, spacing: 14) {
                // Category Heading
                activeCategoryHeading(section)

                if section.items.isEmpty {
                    if section.isLoading {
                        LensDiscoveryLoadingGrid(theme: store.theme)
                    } else if !section.didFail {
                        categoryEmptyState
                    }
                } else {
                    // Category Discovery Items
                    discoveryItemsList(section.items)
                }

                // PureCare Medicine Advisory
                if section.category == .medicine, !section.items.isEmpty {
                    LensDiscoveryNotice(
                        theme: store.theme,
                        text: store.localized("lens.results.medicine.notice")
                    )
                }

                // Failure Banner
                if section.didFail {
                    LensDiscoveryFailureRow(
                        theme: store.theme,
                        detail: store.localized("lens.results.partial_failure"),
                        retryTitle: store.localized("lens.try_again"),
                        retryHint: store.localized("lens.results.retry.hint"),
                        canRetry: store.canRetryDiscovery(section.category),
                        isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                        retry: { store.retryDiscovery(section.category) }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func activeCategoryHeading(_ section: LensDiscoverySection) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: section.category.lensSymbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(store.theme.brandStrong)
                .accessibilityHidden(true)

            Text(store.localized("lens.results.category.\(section.category.rawValue)"))
                .font(store.theme.typography.headline)
                .foregroundStyle(store.theme.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            if !section.items.isEmpty {
                Text(store.localizedFormat("lens.results.category.count", section.items.count))
                    .font(store.theme.typography.caption.monospacedDigit())
                    .foregroundStyle(store.theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 4. Discovery Items List: Spotlight Hero + Sculpted Cards

    @ViewBuilder
    private func discoveryItemsList(_ items: [LensDiscoveryItem]) -> some View {
        if items.isEmpty {
            EmptyView()
        } else {
            VStack(spacing: 12) {
                // First Item: Spotlight Hero Card (creates editorial boutique hierarchy)
                if let heroItem = items.first {
                    LensDiscoverySpotlightCard(
                        item: heroItem,
                        isOpening: store.openingItemID == heroItem.id,
                        store: store,
                        openHint: store.localized("lens.results.open.hint"),
                        openingLabel: store.localized("lens.results.opening"),
                        isRightToLeft: store.isRightToLeft,
                        reduceMotion: reduceMotion,
                        contrast: contrast,
                        action: { store.open(heroItem) }
                    )
                }

                // Subsequent Items: Modern Sculpted Discovery Cards
                if items.count > 1 {
                    ForEach(Array(items.dropFirst())) { item in
                        LensDiscoverySculptedCard(
                            item: item,
                            isOpening: store.openingItemID == item.id,
                            theme: store.theme,
                            openHint: store.localized("lens.results.open.hint"),
                            openingLabel: store.localized("lens.results.opening"),
                            isRightToLeft: store.isRightToLeft,
                            reduceMotion: reduceMotion,
                            contrast: contrast,
                            action: { store.open(item) }
                        )
                    }
                }
            }
        }
    }

    // MARK: - 5. Empty & Error States

    private var categoryEmptyState: some View {
        LensResultStateCard(
            theme: store.theme,
            symbol: "tray.fill",
            tint: store.theme.textSecondary,
            title: store.localized("lens.results.category.empty.title"),
            detail: store.localized("lens.results.category.empty.detail")
        )
    }

    private var terminalDiscoveryState: some View {
        Group {
            if store.hasDiscoveryFailures {
                LensResultStateCard(
                    theme: store.theme,
                    symbol: "wifi.exclamationmark",
                    tint: store.theme.warning,
                    title: store.localized("lens.results.failed.title"),
                    detail: store.localized("lens.results.failed.detail")
                )
            } else {
                LensResultStateCard(
                    theme: store.theme,
                    symbol: "sparkles",
                    tint: store.theme.success,
                    title: store.localized("lens.results.empty.title"),
                    detail: store.localized("lens.results.empty.detail")
                )
            }
        }
    }

    // MARK: - 6. Consent Recovery

    private var consentRecovery: some View {
        Button(action: store.requestRemoteProcessingConsentAgain) {
            HStack(spacing: 12) {
                Image(systemName: "photo.badge.arrow.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(store.theme.brandStrong)
                    .frame(width: 38, height: 38)
                    .background(store.theme.brandSoft, in: Circle())
                    .accessibilityHidden(true)

                Text(store.localized("lens.privacy.consent.resume"))
                    .font(store.theme.typography.subheadlineEmphasized)
                    .foregroundStyle(store.theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Image(systemName: store.isRightToLeft ? "chevron.backward" : "chevron.forward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(store.theme.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(
                store.theme.surfaceRaised,
                in: RoundedRectangle(
                    cornerRadius: LensResultMetrics.controlRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: LensResultMetrics.controlRadius,
                    style: .continuous
                )
                .stroke(store.theme.separator.opacity(separatorOpacity), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(store.localized("lens.privacy.consent.resume.hint"))
    }

    // MARK: - 7. Safe Area Floating Glass Action Dock

    private var scanAgainDock: some View {
        VStack(spacing: 0) {
            Button(action: scanAgain) {
                HStack(spacing: 10) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 19, weight: .bold))

                    Text(store.localized("lens.scan_again"))
                        .font(store.theme.typography.headline)
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: LensResultMetrics.actionButtonHeight)
                .background(
                    store.theme.brandStrong,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(
                LensSpringCardButtonStyle(reduceMotion: reduceMotion)
            )
            .accessibilityHint(store.localized("lens.scan_again.hint"))
            .padding(.horizontal, LensResultMetrics.screenInset)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(store.theme.surfaceElevated.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(store.theme.separator.opacity(contrast == .increased ? 0.88 : 0.58))
                .frame(height: 1)
        }
    }

    // MARK: - Derived State & Helpers

    private var activeSection: LensDiscoverySection? {
        store.discoverySections.first { $0.category == selectedCategory }
    }

    private var totalResultCount: Int {
        store.discoverySections.reduce(0) { $0 + $1.items.count }
    }

    private var separatorOpacity: Double {
        contrast == .increased ? 0.86 : 0.40
    }

    private func categoryStatusText(for section: LensDiscoverySection) -> String {
        if section.isLoading {
            return store.localized("lens.results.loading")
        }
        if section.didFail {
            return store.localized("lens.results.partial_failure")
        }
        return store.localizedFormat(
            "lens.results.category.count",
            section.items.count
        )
    }

    private var sheetConsentPresentation: Binding<Bool> {
        Binding(
            get: { store.presentation != nil && store.showsRemoteProcessingConsent },
            set: { newValue in
                guard store.presentation != nil else { return }
                store.showsRemoteProcessingConsent = newValue
            }
        )
    }

    private func scanAgain() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.scanAgain()
        dismiss()
    }
}

// MARK: - Spotlight Hero Item Card (#1 Top Match)

private struct LensDiscoverySpotlightCard: View {
    let item: LensDiscoveryItem
    let isOpening: Bool
    let store: PureLensStore
    let openHint: String
    let openingLabel: String
    let isRightToLeft: Bool
    let reduceMotion: Bool
    let contrast: ColorSchemeContrast
    let action: () -> Void

    private var theme: PureLensTheme { store.theme }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                LensDiscoveryImage(urlString: item.imageURL, theme: theme)
                    .frame(maxWidth: .infinity)
                    .frame(height: LensResultMetrics.spotlightImageHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(item.title)
                            .font(theme.typography.headline)
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if let price = item.priceText, !price.isEmpty {
                            Text(price)
                                .font(theme.typography.subheadlineEmphasized.monospacedDigit())
                                .foregroundStyle(theme.brandStrong)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 8) {
                        Text(isOpening
                            ? openingLabel
                            : (item.category == .services
                                ? store.localized("lens.results.book_service")
                                : store.localized("lens.results.details")))
                            .font(theme.typography.subheadlineEmphasized)
                            .foregroundStyle(theme.brandStrong)

                        Spacer(minLength: 8)

                        if isOpening {
                            ProgressView()
                                .controlSize(.small)
                                .tint(theme.brandStrong)
                        } else {
                            Image(systemName: isRightToLeft ? "arrow.up.left" : "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.brandStrong)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 2)
            }
            .padding(14)
            .background(
                theme.surfaceRaised,
                in: RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous)
                    .strokeBorder(
                        theme.separator.opacity(contrast == .increased ? 0.90 : 0.58),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: LensResultMetrics.cardRadius, style: .continuous))
        }
        .buttonStyle(LensSpringCardButtonStyle(reduceMotion: reduceMotion))
        .disabled(isOpening)
        .opacity(isOpening ? 0.82 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.title)
        .accessibilityValue([item.priceText, item.subtitle].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(openHint)
    }
}

// MARK: - Sculpted Discovery Card (Category-Defining Horizontal Item)

private struct LensDiscoverySculptedCard: View {
    let item: LensDiscoveryItem
    let isOpening: Bool
    let theme: PureLensTheme
    let openHint: String
    let openingLabel: String
    let isRightToLeft: Bool
    let reduceMotion: Bool
    let contrast: ColorSchemeContrast
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                LensDiscoveryImage(urlString: item.imageURL, theme: theme)
                    .frame(width: 104, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                VStack(alignment: .leading, spacing: 7) {
                    Text(item.title)
                        .font(theme.typography.subheadlineEmphasized)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 3)

                    HStack(spacing: 8) {
                        if let price = item.priceText, !price.isEmpty {
                            Text(price)
                                .font(theme.typography.captionEmphasized.monospacedDigit())
                                .foregroundStyle(theme.brandStrong)
                        }

                        Spacer(minLength: 4)

                        if isOpening {
                            Text(openingLabel)
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.textSecondary)
                            ProgressView()
                                .controlSize(.small)
                                .tint(theme.brandStrong)
                        } else {
                            Image(systemName: isRightToLeft ? "arrow.up.left" : "arrow.up.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.brandStrong)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .frame(minHeight: 104, alignment: .leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                theme.surfaceRaised,
                in: RoundedRectangle(cornerRadius: LensResultMetrics.itemCardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: LensResultMetrics.itemCardRadius, style: .continuous)
                    .strokeBorder(
                        theme.separator.opacity(contrast == .increased ? 0.90 : 0.58),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: LensResultMetrics.itemCardRadius, style: .continuous))
        }
        .buttonStyle(LensSpringCardButtonStyle(reduceMotion: reduceMotion))
        .disabled(isOpening)
        .opacity(isOpening ? 0.82 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOpening ? openingLabel : "")
        .accessibilityHint(openHint)
    }

    private var accessibilityLabel: String {
        [item.title, item.priceText, item.subtitle]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

// MARK: - Category Tab (Tactile Sliding Capsule)

private struct LensCategoryTab: View {
    let section: LensDiscoverySection
    let isSelected: Bool
    let title: String
    let statusText: String
    let theme: PureLensTheme
    let contrast: ColorSchemeContrast
    let differentiateWithoutColor: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(theme.typography.subheadlineEmphasized)
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)

                    if section.isLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(theme.brandStrong)
                            .accessibilityHidden(true)
                    } else if section.didFail {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.warning)
                            .accessibilityHidden(true)
                    } else if differentiateWithoutColor && isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(theme.textPrimary)
                            .accessibilityHidden(true)
                    } else {
                        Text("\(section.items.count)")
                            .font(theme.typography.caption.monospacedDigit())
                            .foregroundStyle(theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                }

                Rectangle()
                    .fill(isSelected ? theme.brandStrong : Color.clear)
                    .frame(height: contrast == .increased ? 3 : 2)
            }
            .padding(.horizontal, 4)
            .frame(minWidth: 78, minHeight: LensResultMetrics.categoryTabHeight + 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(statusText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - State Cards & Notices

private struct LensResultStateCard: View {
    let theme: PureLensTheme
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(theme.typography.headline)
                    .foregroundStyle(theme.textPrimary)
                Text(detail)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.surfaceRaised,
            in: RoundedRectangle(
                cornerRadius: LensResultMetrics.controlRadius,
                style: .continuous
            )
        )
        .accessibilityElement(children: .combine)
    }
}

private struct LensDiscoveryFailureRow: View {
    let theme: PureLensTheme
    let detail: String
    let retryTitle: String
    let retryHint: String
    let canRetry: Bool
    let isAccessibilitySize: Bool
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.warning)
                .accessibilityHidden(true)

            Text(detail)
                .font(theme.typography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if canRetry {
                Button(retryTitle, action: retry)
                    .font(theme.typography.captionEmphasized)
                    .foregroundStyle(theme.brandStrong)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.brandSoft, in: Capsule())
                    .accessibilityHint(retryHint)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.warning.opacity(0.08),
            in: RoundedRectangle(
                cornerRadius: LensResultMetrics.compactRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: LensResultMetrics.compactRadius,
                style: .continuous
            )
            .stroke(theme.warning.opacity(0.24), lineWidth: 1)
        }
    }
}

private struct LensDiscoveryNotice: View {
    let theme: PureLensTheme
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "cross.case.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(theme.brandStrong)
                .frame(width: 28, height: 28)
                .background(theme.brandSoft, in: Circle())
                .accessibilityHidden(true)

            Text(text)
                .font(theme.typography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            theme.surfaceRaised,
            in: RoundedRectangle(
                cornerRadius: LensResultMetrics.compactRadius,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: LensResultMetrics.compactRadius,
                style: .continuous
            )
            .stroke(theme.separator.opacity(0.35), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Skeleton Loading

private struct LensDiscoveryLoadingGrid: View {
    let theme: PureLensTheme

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(theme.separator.opacity(0.20))
                        .frame(
                            width: LensResultMetrics.sculptedImageSize,
                            height: LensResultMetrics.sculptedImageSize
                        )

                    VStack(alignment: .leading, spacing: 10) {
                        Capsule()
                            .fill(theme.separator.opacity(0.26))
                            .frame(width: 60, height: 16)

                        Capsule()
                            .fill(theme.separator.opacity(0.24))
                            .frame(maxWidth: 180, minHeight: 14, maxHeight: 14)

                        Capsule()
                            .fill(theme.separator.opacity(0.16))
                            .frame(maxWidth: 120, minHeight: 11, maxHeight: 11)

                        Spacer(minLength: 0)

                        HStack {
                            Spacer()
                            Circle()
                                .fill(theme.separator.opacity(0.22))
                                .frame(width: 32, height: 32)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 138, alignment: .leading)
                .background(
                    theme.surfaceRaised,
                    in: RoundedRectangle(
                        cornerRadius: LensResultMetrics.itemCardRadius,
                        style: .continuous
                    )
                )
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Studio Discovery Image

private struct LensDiscoveryImage: View {
    let urlString: String?
    let theme: PureLensTheme

    var body: some View {
        ZStack {
            theme.surface
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .empty:
                        ProgressView().tint(theme.brandStrong)
                    case .failure:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: "photo")
            .font(.title3)
            .foregroundStyle(theme.textSecondary.opacity(0.45))
    }
}

// MARK: - Tactile Spring Card ButtonStyle

private struct LensSpringCardButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.94 : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.76),
                value: configuration.isPressed
            )
    }
}

// MARK: - Category Lens Symbols

private extension LensDiscoveryCategory {
    var lensSymbolName: String {
        switch self {
        case .accessories: return "tag.fill"
        case .services: return "person.2.fill"
        case .medicine: return "cross.case.fill"
        case .products: return "bag.fill"
        }
    }
}

// MARK: - View Compatibility Extensions

extension View {
    @ViewBuilder
    func lensScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func lensPresentationDetents() -> some View {
        if #available(iOS 16.0, *) {
            self
                .presentationDragIndicator(.visible)
                .presentationDetents([.fraction(0.60), .large])
        } else {
            self
        }
    }

    @ViewBuilder
    func lensPresentationAppearance(
        _ color: Color,
        reduceTransparency: Bool
    ) -> some View {
        if #available(iOS 16.4, *) {
            self
                .presentationBackground(
                    color.opacity(reduceTransparency ? 1 : 0.98)
                )
                .presentationCornerRadius(38)
        } else {
            self
        }
    }
}
#endif
