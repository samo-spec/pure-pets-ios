//
//  AdoptPetListScreen.swift
//  Pure Pets
//
//  Category-defining Adoption Pet Discovery Experience.
//  First-Principles Redesign: Dedicated iPhone and iPad architectures,
//  exclusive Beiruti brand typography, 6-state resilience, and ADA-caliber craft.
//

import SwiftUI
import UIKit

// MARK: - Exclusive Typography Engine (100% Beiruti Only)

private enum AdoptFont {
    static func bold(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: style)
    }

    static func medium(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: style)
    }

    static func regular(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Regular", size: size, relativeTo: style)
    }
}

// MARK: - Tactile Haptics

private enum AdoptHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func impactLight() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func impactMedium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Press Style

private struct AdoptPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion || !configuration.isPressed || !isEnabled ? 1 : pressedScale)
            .opacity(!isEnabled ? 0.46 : (configuration.isPressed ? 0.88 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Main Root Container (Device Adaptive Routing)

struct AdoptPetListScreen: View {
    @StateObject private var store = AdoptPetListStore()

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    var onSelectPet: (AdoptPetModel) -> Void
    var onAddPet: () -> Void
    var onClose: (() -> Void)? = nil

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    private var shouldUsePadArchitecture: Bool {
        isPad && horizontalSizeClass != .compact
    }

    var body: some View {
        ZStack {
            Color.homeCanvas
                .ignoresSafeArea()

            if shouldUsePadArchitecture {
                AdoptPetList_iPad(
                    store: store,
                    onSelectPet: onSelectPet,
                    onAddPet: onAddPet,
                    onClose: onClose
                )
            } else {
                AdoptPetList_iPhone(
                    store: store,
                    onSelectPet: onSelectPet,
                    onAddPet: onAddPet,
                    onClose: onClose
                )
            }
        }
        .tint(Color.ppAdoptionInk)
        .navigationBarHidden(true)
        .onAppear {
            store.startObserving()
        }
        .onDisappear {
            store.stopObserving()
        }
    }
}

// MARK: - Shared Header Heart Badge

private struct AdoptHeartBadge: View {
    var iconSize: CGFloat = 13
    var circleSize: CGFloat = 28
    var fontSize: CGFloat = 16
    var horizontalPadding: CGFloat = PPSpace.sm

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseHeart = false

    var body: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: "heart.fill")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(Color.ppAdoptionInk)
                .scaleEffect(pulseHeart && !reduceMotion ? 1.15 : 1.0)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                    value: pulseHeart
                )
                .frame(width: circleSize, height: circleSize)
                .background(
                    Color.ppSurface,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(PPAdoptLang("adopt_list_eyebrow"))
                .font(AdoptFont.bold(fontSize, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 6)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.ppAdoptionPrimary.opacity(0.25), lineWidth: 0.8)
        }
        .onAppear {
            if !reduceMotion {
                pulseHeart = true
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func adoptScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - iPhone Dedicated Architecture
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetList_iPhone: View {
    @ObservedObject var store: AdoptPetListStore
    var onSelectPet: (AdoptPetModel) -> Void
    var onAddPet: () -> Void
    var onClose: (() -> Void)?

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @FocusState private var searchIsFocused: Bool

    private var availableCount: Int {
        store.pets.filter { $0.visibility == 0 }.count
    }

    private var adoptionAccentInk: Color { .ppAdoptionInk }

    /// A full command deck is persistent in portrait. On constrained layouts
    /// retain the navigation controls and let the filters scroll with results.
    private var pinsFullDiscoveryDeck: Bool {
        verticalSizeClass != .compact && dynamicTypeSize < .xxxLarge
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: PPSpace.md) {
                if !pinsFullDiscoveryDeck {
                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        editorialHeroDeck
                        discoveryCockpit
                    }
                }

                if store.hasActiveFilters {
                    activeFiltersBanner
                }

                if store.shouldShowCachedBanner {
                    cachedConnectionBanner
                }

                activeStateContent
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.top, PPSpace.md)
            .padding(.bottom, PPSpace.xxxxl)
        }
        .adoptScrollDismissesKeyboardInteractively()
        .refreshable {
            await store.refresh()
        }
        // The native inset reserves the actual deck height exactly once.
        // Only its surface extends under the status bar, never its controls.
        .safeAreaInset(edge: .top, spacing: 0) {
            discoveryDeck
        }
    }

    // MARK: - Source-Bound Unified Adoption Discovery Deck

    private var discoveryDeck: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            navigationHeader

            if pinsFullDiscoveryDeck {
                editorialHeroDeck
                discoveryCockpit
            }
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.top, PPSpace.xs)
        .padding(.bottom, PPSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            PPMarketplaceTopDeckBackground(
                accent: .ppAdoptionPrimary,
                isRightToLeft: layoutDirection == .rightToLeft
            )
            .ignoresSafeArea(.container, edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.ppSeparator.opacity(colorSchemeContrast == .increased ? 1 : 0.65))
                .frame(height: colorSchemeContrast == .increased ? 2 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("adoption.pinnedDiscoveryDeck")
    }

    private var navigationHeader: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    HStack(spacing: PPSpace.sm) {
                        backButton
                        brandIdentity
                        Spacer(minLength: 0)
                    }
                    addPetButton
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    backButton
                    brandIdentity
                    Spacer(minLength: PPSpace.xs)
                    addPetButton
                }
            }
        }
    }

    @ViewBuilder
    private var backButton: some View {
        if let onClose {
            Button(action: {
                AdoptHaptics.impactLight()
                onClose()
            }) {
                Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .ppNavigationControlSurface()
            }
            .buttonStyle(AdoptPressStyle())
            .accessibilityLabel(PPAdoptLang("Back"))
        }
    }

    private var brandIdentity: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: "heart.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.ppAdoptionInk)
                .frame(width: 32, height: 32)
                .background(
                    Color.ppSurface,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(PPAdoptLang("adopt_list_eyebrow"))
                .font(AdoptFont.bold(18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var addPetButton: some View {
        Button(action: {
            AdoptHaptics.impactMedium()
            onAddPet()
        }) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityHidden(true)

                Text(PPAdoptLang("adopt_list_add_action"))
                    .font(AdoptFont.bold(15, relativeTo: .headline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .padding(.horizontal, PPSpace.md)
            .frame(minHeight: 44)
            .ppNavigationControlSurface()
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityLabel(PPAdoptLang("adopt_list_add_action"))
    }

    private var editorialHeroDeck: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    discoveryTitle
                    availableCountBadge
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.sm) {
                    discoveryTitle
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    availableCountBadge
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var discoveryTitle: some View {
        Text(PPAdoptLang("adopt_list_title"))
            .font(AdoptFont.bold(23, relativeTo: .title2))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(PPAdoptLang("adopt_list_subtitle"))
    }

    private var availableCountBadge: some View {
        HStack(spacing: PPSpace.xs) {
            Circle()
                .fill(availableCount > 0 ? Color.green : Color.ppTextTertiary)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(String(format: PPAdoptLang("adopt_list_count_format"), availableCount))
                .font(AdoptFont.bold(13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, 4)
        .background(Color.ppSurface, in: Capsule())
        .overlay {
            Capsule().strokeBorder(Color.ppBorder, lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    private var discoveryCockpit: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            AdoptSearchField(
                searchText: $store.searchText,
                isFocused: $searchIsFocused,
                embeddedInDeck: true
            )

            speciesSelectorBar
            genderSelectorBar
        }
    }

    private var speciesSelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PPSpace.xs) {
                speciesChip(
                    title: PPAdoptLang("All"),
                    symbol: "square.grid.2x2.fill",
                    count: availableCount,
                    isSelected: store.selectedKindID == 0
                ) {
                    store.selectedKindID = 0
                }

                if let kinds = MainKindsArrayManager.shared().mainKindsArray as? [MainKindsModel] {
                    ForEach(kinds, id: \.id) { kind in
                        let name = kind.localizedName
                        if !name.isEmpty {
                            let count = store.pets.filter { $0.visibility == 0 && $0.kindID == kind.id }.count
                            speciesChip(
                                title: name,
                                symbol: symbolForKind(name: name),
                                count: count,
                                isSelected: store.selectedKindID == kind.id
                            ) {
                                store.selectedKindID = store.selectedKindID == kind.id ? 0 : kind.id
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 1)
        }
        .accessibilityElement(children: .contain)
    }

    private func speciesChip(
        title: String,
        symbol: String,
        count: Int,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            AdoptHaptics.selection()
            action()
        }) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(AdoptFont.bold(14, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)

                if count > 0 {
                    Text("\(count)")
                        .font(AdoptFont.bold(12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Color.ppSurface,
                            in: Capsule()
                        )
                }
            }
            .foregroundStyle(isSelected ? adoptionAccentInk : Color.ppTextSecondary)
            .padding(.horizontal, PPSpace.sm)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) {
                if isSelected {
                    Capsule()
                        .fill(Color.ppAdoptionInk)
                        .frame(height: 3)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityLabel("\(title), \(count)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var genderSelectorBar: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: PPSpace.xs) {
                    genderChips
                }
            } else {
                HStack(spacing: PPSpace.xs) {
                    genderChips
                }
            }
        }
        .padding(2)
        .background(
            Color.homeCanvas,
            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        )
    }

    @ViewBuilder
    private var genderChips: some View {
        genderChip(
            title: PPAdoptLang("All"),
            symbol: "pawprint.fill",
            isSelected: store.selectedGender.isEmpty
        ) {
            store.selectedGender = ""
        }

        genderChip(
            title: PPAdoptLang("Male"),
            symbol: "figure.stand",
            isSelected: store.selectedGender == "male"
        ) {
            store.selectedGender = store.selectedGender == "male" ? "" : "male"
        }

        genderChip(
            title: PPAdoptLang("Female"),
            symbol: "person.fill",
            isSelected: store.selectedGender == "female"
        ) {
            store.selectedGender = store.selectedGender == "female" ? "" : "female"
        }
    }

    private func genderChip(
        title: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            AdoptHaptics.selection()
            action()
        }) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(AdoptFont.bold(14, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isSelected ? Color.ppTextPrimary : Color.ppTextSecondary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .background(
                isSelected ? Color.ppSurface : Color.clear,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                if isSelected && colorSchemeContrast == .increased {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.ppAdoptionPrimary, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var activeFiltersBanner: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppAdoptionInk)
                .accessibilityHidden(true)

            Text(String(format: PPAdoptLang("adopt_list_filtered_count_format"), store.filteredPets.count))
                .font(AdoptFont.bold(13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: PPSpace.xs)

            Button(action: {
                AdoptHaptics.impactLight()
                store.clearFilters()
            }) {
                Text(PPAdoptLang("ClearFilters"))
                    .font(AdoptFont.bold(13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextPrimary)
                    .padding(.horizontal, PPSpace.sm)
                    .frame(minHeight: 44)
            }
            .buttonStyle(AdoptPressStyle())
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, 2)
        .background(
            Color.ppAdoptionPrimary.opacity(0.07),
            in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        )
    }

    // MARK: - iPhone Content States

    @ViewBuilder
    private var activeStateContent: some View {
        if store.isLoading && store.pets.isEmpty {
            AdoptPetSkeletonView(isPad: false)
        } else if store.isOffline && store.pets.isEmpty {
            AdoptPetStatePanel(
                symbol: "wifi.slash",
                tint: .ppWarning,
                title: PPAdoptLang("adopt_list_error_title"),
                message: PPAdoptLang("adopt_list_error_subtitle"),
                primaryTitle: PPAdoptLang("Retry"),
                primarySymbol: "arrow.clockwise",
                primaryAction: { store.requestRefresh() }
            )
        } else if let error = store.errorMessage, store.pets.isEmpty, !store.isOffline {
            AdoptPetStatePanel(
                symbol: "exclamationmark.triangle.fill",
                tint: .ppError,
                title: PPAdoptLang("adopt_list_error_title"),
                message: error,
                primaryTitle: PPAdoptLang("Retry"),
                primarySymbol: "arrow.clockwise",
                primaryAction: { store.requestRefresh() }
            )
        } else if store.pets.isEmpty {
            // Platform Zero State
            AdoptPetStatePanel(
                symbol: "heart.circle.fill",
                tint: .ppAdoptionPrimary,
                title: PPAdoptLang("adopt_list_empty_title"),
                message: PPAdoptLang("adopt_list_empty_subtitle"),
                primaryTitle: PPAdoptLang("adopt_list_add_action"),
                primarySymbol: "plus",
                primaryAction: onAddPet
            )
        } else if store.filteredPets.isEmpty {
            // Filtered Zero State
            AdoptPetStatePanel(
                symbol: "magnifyingglass",
                tint: .ppAdoptionPrimary,
                title: PPAdoptLang("adopt_list_no_results_title"),
                message: PPAdoptLang("adopt_list_no_results_subtitle"),
                primaryTitle: PPAdoptLang("ClearFilters"),
                primarySymbol: "arrow.counterclockwise",
                primaryAction: { store.clearFilters() }
            )
        } else {
            populatedContent
        }
    }

    private var populatedContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            // Curated Lead Hero Pet
            if let leadPet = store.filteredPets.first {
                Button(action: {
                    AdoptHaptics.impactLight()
                    onSelectPet(leadPet)
                }) {
                    AdoptPetLeadCard(
                        pet: leadPet,
                        usesSplitLayout: false
                    )
                }
                .buttonStyle(AdoptPressStyle(pressedScale: 0.985))
                .accessibilityLabel(cardAccessibilityLabel(for: leadPet))
                .onAppear { store.loadNextIfNeeded(current: leadPet) }
            }

            // Companions Feed
            if store.filteredPets.count > 1 {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.xs) {
                    Text(PPAdoptLang("adopt_list_results_title"))
                        .font(AdoptFont.bold(18, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)

                    Spacer()

                    Text(String(format: PPAdoptLang("adopt_list_count_format"), store.filteredPets.count - 1))
                        .font(AdoptFont.medium(12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .padding(.top, PPSpace.sm)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: PPSpace.sm, alignment: .top),
                                   count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                    spacing: PPSpace.sm
                ) {
                    ForEach(store.filteredPets.dropFirst(), id: \.documentID) { pet in
                        Button(action: {
                            AdoptHaptics.impactLight()
                            onSelectPet(pet)
                        }) {
                            AdoptPetCompanionCard(
                                pet: pet,
                                isCompact: true
                            )
                        }
                        .buttonStyle(AdoptPressStyle(pressedScale: 0.985))
                        .accessibilityLabel(cardAccessibilityLabel(for: pet))
                        .onAppear { store.loadNextIfNeeded(current: pet) }
                    }
                }
            }
        }
    }

    private var cachedConnectionBanner: some View {
        AdoptCachedBanner(store: store)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - iPad Dedicated Architecture (Adaptive 2-Pane Studio)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetList_iPad: View {
    @ObservedObject var store: AdoptPetListStore
    var onSelectPet: (AdoptPetModel) -> Void
    var onAddPet: () -> Void
    var onClose: (() -> Void)?

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme

    @FocusState private var searchIsFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ipadTopBar
                .zIndex(3)

            HStack(alignment: .top, spacing: 0) {
                // Leading Cockpit & Intelligence Sidebar (~360pt)
                AdoptPetCockpitSidebar(
                    store: store,
                    searchIsFocused: $searchIsFocused,
                    onAddPet: onAddPet
                )
                .frame(width: 360)
                .background(Color.homeCanvas)
                .overlay(alignment: layoutDirection == .rightToLeft ? .leading : .trailing) {
                    Rectangle()
                        .fill(Color.ppSeparator.opacity(0.6))
                        .frame(width: 0.8)
                }

                // Trailing Gallery & Companion Canvas
                AdoptPetCanvasGallery(
                    store: store,
                    onSelectPet: onSelectPet,
                    onAddPet: onAddPet
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .keyboardShortcut("f", modifiers: .command)
    }

    // MARK: - iPad Top Studio Bar

    private var ipadTopBar: some View {
        HStack(spacing: PPSpace.md) {
            if let onClose {
                Button(action: {
                    AdoptHaptics.impactLight()
                    onClose()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                        Text(PPAdoptLang("Back"))
                            .font(AdoptFont.bold(14, relativeTo: .subheadline))
                    }
                    .foregroundStyle(Color.ppTextPrimary)
                    .padding(.horizontal, PPSpace.md)
                    .frame(height: 40)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
                    }
                }
                .buttonStyle(AdoptPressStyle())
                .keyboardShortcut(.cancelAction)
            }

            // Brand Heart Badge
            AdoptHeartBadge(
                iconSize: 14,
                circleSize: 30,
                fontSize: 18,
                horizontalPadding: PPSpace.md
            )

            Spacer()

            // Header Quick Stats
            HStack(spacing: PPSpace.sm) {
                let count = store.pets.filter { $0.visibility == 0 }.count
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text(String(format: PPAdoptLang("adopt_list_count_format"), count))
                        .font(AdoptFont.bold(13, relativeTo: .caption))
                        .foregroundStyle(Color.ppAdoptionInk)
                }
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, 6)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                // Prominent iPad Add Button
                Button(action: {
                    AdoptHaptics.impactMedium()
                    onAddPet()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))

                        Text(PPAdoptLang("adopt_list_add_action"))
                            .font(AdoptFont.bold(14, relativeTo: .subheadline))

                        Text("⌘N")
                            .font(AdoptFont.regular(10, relativeTo: .caption2))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, PPSpace.lg)
                    .frame(height: 42)
                    .background(
                        LinearGradient(
                            colors: [
                                Color.ppAdoptionPrimary,
                                Color.ppAdoptionPrimary.opacity(0.88)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .shadow(
                        color: Color.ppAdoptionPrimary.opacity(0.28),
                        radius: 8,
                        y: 3
                    )
                }
                .buttonStyle(AdoptPressStyle())
                .keyboardShortcut("n", modifiers: .command)
            }
        }
        .padding(.horizontal, PPSpace.xl)
        .padding(.top, PPSpace.xs)
        .padding(.bottom, PPSpace.sm)
        .background {
            PPMarketplaceTopDeckBackground(
                accent: .ppAdoptionPrimary,
                isRightToLeft: layoutDirection == .rightToLeft
            )
            .ignoresSafeArea(.container, edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.ppSeparator)
                .frame(height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - iPad Sidebar Cockpit

private struct AdoptPetCockpitSidebar: View {
    @ObservedObject var store: AdoptPetListStore
    var searchIsFocused: FocusState<Bool>.Binding
    var onAddPet: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PPSpace.xl) {
                // Sidebar Header & Search
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPAdoptLang("search"))
                        .font(AdoptFont.bold(14, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)

                    AdoptSearchField(
                        searchText: $store.searchText,
                        isFocused: searchIsFocused,
                        shortcutHint: "⌘F"
                    )
                }

                // Species Filter Cockpit
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    HStack {
                        Text(PPAdoptLang("Kind"))
                            .font(AdoptFont.bold(14, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)

                        Spacer()

                        if store.selectedKindID != 0 {
                            Button(action: {
                                AdoptHaptics.impactLight()
                                store.selectedKindID = 0
                            }) {
                                Text(PPAdoptLang("All"))
                                    .font(AdoptFont.bold(12, relativeTo: .caption2))
                                    .foregroundStyle(Color.ppAdoptionInk)
                            }
                        }
                    }

                    speciesGrid
                }

                // Gender Filter Section
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(PPAdoptLang("Gender"))
                        .font(AdoptFont.bold(14, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)

                    HStack(spacing: PPSpace.xs) {
                        genderSidebarTile(
                            title: PPAdoptLang("All"),
                            symbol: "pawprint.fill",
                            isSelected: store.selectedGender.isEmpty
                        ) {
                            store.selectedGender = ""
                        }

                        genderSidebarTile(
                            title: PPAdoptLang("Male"),
                            symbol: "figure.stand",
                            isSelected: store.selectedGender == "male"
                        ) {
                            store.selectedGender = store.selectedGender == "male" ? "" : "male"
                        }

                        genderSidebarTile(
                            title: PPAdoptLang("Female"),
                            symbol: "person.fill",
                            isSelected: store.selectedGender == "female"
                        ) {
                            store.selectedGender = store.selectedGender == "female" ? "" : "female"
                        }
                    }
                }

                // Adoption Intelligence & Guidance Card
                AdoptTipsCard()

                Spacer(minLength: PPSpace.xl)
            }
            .padding(PPSpace.lg)
        }
    }

    private var speciesGrid: some View {
        let kinds = (MainKindsArrayManager.shared().mainKindsArray as? [MainKindsModel]) ?? []
        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: PPSpace.xs), GridItem(.flexible(), spacing: PPSpace.xs)],
            spacing: PPSpace.xs
        ) {
            // All tile
            speciesTile(
                title: PPAdoptLang("All"),
                symbol: "square.grid.2x2.fill",
                count: store.pets.filter { $0.visibility == 0 }.count,
                isSelected: store.selectedKindID == 0
            ) {
                store.selectedKindID = 0
            }

            ForEach(kinds, id: \.id) { kind in
                let name = kind.localizedName
                if !name.isEmpty {
                    let count = store.pets.filter { $0.visibility == 0 && $0.kindID == kind.id }.count
                    speciesTile(
                        title: name,
                        symbol: symbolForKind(name: name),
                        count: count,
                        isSelected: store.selectedKindID == kind.id
                    ) {
                        store.selectedKindID = store.selectedKindID == kind.id ? 0 : kind.id
                    }
                }
            }
        }
    }

    private func speciesTile(
        title: String,
        symbol: String,
        count: Int,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            AdoptHaptics.selection()
            action()
        }) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isSelected ? Color.white : Color.ppAdoptionInk)

                    Spacer()

                    Text("\(count)")
                        .font(AdoptFont.bold(11, relativeTo: .caption2))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.9) : Color.ppTextSecondary)
                }

                Text(title)
                    .font(AdoptFont.bold(13, relativeTo: .subheadline))
                    .foregroundStyle(isSelected ? Color.white : Color.ppTextPrimary)
                    .lineLimit(1)
            }
            .padding(PPSpace.sm)
            .background(
                isSelected
                    ? Color.ppAdoptionPrimary
                    : Color.ppSurface,
                in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? Color.ppAdoptionPrimary
                            : Color.ppBorder.opacity(0.6),
                        lineWidth: isSelected ? 1.2 : 0.8
                    )
            }
        }
        .buttonStyle(AdoptPressStyle(pressedScale: 0.97))
    }

    private func genderSidebarTile(
        title: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            AdoptHaptics.selection()
            action()
        }) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(AdoptFont.bold(12, relativeTo: .caption))
            }
            .foregroundStyle(isSelected ? Color.white : Color.ppTextPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                isSelected
                    ? Color.ppAdoptionPrimary
                    : Color.ppSurface,
                in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.ppAdoptionPrimary : Color.ppBorder.opacity(0.6),
                        lineWidth: isSelected ? 1.2 : 0.8
                    )
            }
        }
        .buttonStyle(AdoptPressStyle())
    }
}

// MARK: - iPad Canvas Gallery

private struct AdoptPetCanvasGallery: View {
    @ObservedObject var store: AdoptPetListStore
    var onSelectPet: (AdoptPetModel) -> Void
    var onAddPet: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PPSpace.xl) {
                // Canvas Header
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PPAdoptLang("adopt_list_title"))
                            .font(AdoptFont.bold(26, relativeTo: .title))
                            .foregroundStyle(Color.ppTextPrimary)

                        Text(PPAdoptLang("adopt_list_results_subtitle"))
                            .font(AdoptFont.regular(14, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppTextSecondary)
                    }

                    Spacer()

                    if store.hasActiveFilters {
                        Button(action: {
                            AdoptHaptics.impactLight()
                            store.clearFilters()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text(PPAdoptLang("ClearFilters"))
                                    .font(AdoptFont.bold(13, relativeTo: .subheadline))
                            }
                            .foregroundStyle(Color.ppAdoptionInk)
                            .padding(.horizontal, PPSpace.md)
                            .padding(.vertical, 6)
                            .background(Color.ppSurface, in: Capsule())
                        }
                        .buttonStyle(AdoptPressStyle())
                    }
                }
                .padding(.horizontal, PPSpace.xl)
                .padding(.top, PPSpace.xl)

                if store.shouldShowCachedBanner {
                    AdoptCachedBanner(store: store)
                        .padding(.horizontal, PPSpace.xl)
                }

                // Grid Content States
                Group {
                    if store.isLoading && store.pets.isEmpty {
                        AdoptPetSkeletonView(isPad: true)
                            .padding(.horizontal, PPSpace.xl)
                    } else if store.isOffline && store.pets.isEmpty {
                        AdoptPetStatePanel(
                            symbol: "wifi.slash",
                            tint: .ppWarning,
                            title: PPAdoptLang("adopt_list_error_title"),
                            message: PPAdoptLang("adopt_list_error_subtitle"),
                            primaryTitle: PPAdoptLang("Retry"),
                            primarySymbol: "arrow.clockwise",
                            primaryAction: { store.requestRefresh() }
                        )
                        .padding(.horizontal, PPSpace.xl)
                    } else if store.pets.isEmpty {
                        AdoptPetStatePanel(
                            symbol: "heart.circle.fill",
                            tint: .ppAdoptionPrimary,
                            title: PPAdoptLang("adopt_list_empty_title"),
                            message: PPAdoptLang("adopt_list_empty_subtitle"),
                            primaryTitle: PPAdoptLang("adopt_list_add_action"),
                            primarySymbol: "plus",
                            primaryAction: onAddPet
                        )
                        .padding(.horizontal, PPSpace.xl)
                    } else if store.filteredPets.isEmpty {
                        AdoptPetStatePanel(
                            symbol: "magnifyingglass",
                            tint: .ppAdoptionPrimary,
                            title: PPAdoptLang("adopt_list_no_results_title"),
                            message: PPAdoptLang("adopt_list_no_results_subtitle"),
                            primaryTitle: PPAdoptLang("ClearFilters"),
                            primarySymbol: "arrow.counterclockwise",
                            primaryAction: { store.clearFilters() }
                        )
                        .padding(.horizontal, PPSpace.xl)
                    } else {
                        ipadCardsGrid
                            .padding(.horizontal, PPSpace.xl)
                    }
                }

                Spacer(minLength: PPSpace.xxxxl)
            }
        }
        .refreshable {
            await store.refresh()
        }
    }

    private var ipadCardsGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.adaptive(minimum: 280, maximum: 400), spacing: PPSpace.lg, alignment: .top)
            ],
            spacing: PPSpace.lg
        ) {
            ForEach(store.filteredPets, id: \.documentID) { pet in
                Button(action: {
                    AdoptHaptics.impactLight()
                    onSelectPet(pet)
                }) {
                    AdoptPetCompanionCard(
                        pet: pet,
                        isCompact: false
                    )
                }
                .buttonStyle(AdoptPressStyle(pressedScale: 0.985))
                .hoverEffect(.lift)
                .accessibilityLabel(cardAccessibilityLabel(for: pet))
                .onAppear { store.loadNextIfNeeded(current: pet) }
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Lead Pet Card ("First Hello")
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetLeadCard: View {
    let pet: AdoptPetModel
    let usesSplitLayout: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var trimmedDetails: String {
        pet.details.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var verifiedOrganizationTitle: String? {
        guard pet.organizationVerified else { return nil }
        let name = pet.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? PPAdoptLang("community_verified_organization") : name
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Full-bleed editorial portrait with real-data status overlays only
            ZStack(alignment: .top) {
                AdoptPetMediaView(pet: pet)
                    .frame(height: dynamicTypeSize.isAccessibilitySize ? 256 : 236)
                    .frame(maxWidth: .infinity)

                HStack(alignment: .center, spacing: PPSpace.xs) {
                    if pet.visibility == 0 {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                            Text(PPAdoptLang("adopt_detail_available_now"))
                                .font(AdoptFont.bold(12, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.ppSurface.opacity(0.95), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.ppBorder.opacity(0.85), lineWidth: 0.75)
                                .allowsHitTesting(false)
                        }
                    }

                    Spacer(minLength: PPSpace.xs)

                    if let orgTitle = verifiedOrganizationTitle {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.green)
                                .accessibilityHidden(true)
                            Text(orgTitle)
                                .font(AdoptFont.bold(11, relativeTo: .caption2))
                                .foregroundStyle(Color.ppTextPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.ppSurface.opacity(0.95), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.ppBorder.opacity(0.85), lineWidth: 0.75)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .padding(PPSpace.md)
            }

            // Structured editorial sheet
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(adoptPetTitle(pet))
                        .font(AdoptFont.bold(24, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)

                    HStack(spacing: 5) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.ppAdoptionInk)
                            .accessibilityHidden(true)

                        Text(adoptPetSubtitle(pet))
                            .font(AdoptFont.medium(14, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppTextSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    }
                }

                let facts = adoptPetFacts(pet)
                if !facts.isEmpty {
                    HStack(spacing: PPSpace.xs) {
                        ForEach(facts) { fact in
                            HStack(spacing: 4) {
                                Image(systemName: fact.symbol)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color.ppAdoptionInk)
                                    .accessibilityHidden(true)
                                Text(fact.title)
                                    .font(AdoptFont.medium(12, relativeTo: .caption))
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.ppAdoptionSoftSurface, in: Capsule())
                            .overlay {
                                if colorSchemeContrast == .increased {
                                    Capsule()
                                        .strokeBorder(Color.ppBorder, lineWidth: 1)
                                        .allowsHitTesting(false)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }

                if !trimmedDetails.isEmpty {
                    Text(trimmedDetails)
                        .font(AdoptFont.regular(13.5, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(2)
                        .lineSpacing(2)
                }

                Rectangle()
                    .fill(Color.ppSeparator.opacity(0.65))
                    .frame(height: 0.75)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                leadFooterBar
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.md)
        }
        .background(Color.ppSurface)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
                .strokeBorder(
                    colorSchemeContrast == .increased
                        ? Color.ppTextPrimary.opacity(0.6)
                        : Color.ppBorder.opacity(0.75),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.8
                )
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.05),
            radius: 10,
            y: 3
        )
    }

    @ViewBuilder
    private var leadFooterBar: some View {
        let ownerLabel: String = {
            let org = pet.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !org.isEmpty { return org }
            let owner = pet.ownerDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !owner.isEmpty { return owner }
            return PPAdoptLang("adopt_detail_eyebrow")
        }()

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(ownerLabel)
                    .font(AdoptFont.medium(13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
                leadProfilePill
                    .frame(maxWidth: .infinity)
            }
        } else {
            HStack(spacing: PPSpace.sm) {
                Text(ownerLabel)
                    .font(AdoptFont.medium(13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)

                Spacer(minLength: PPSpace.xs)

                leadProfilePill
            }
        }
    }

    private var leadProfilePill: some View {
        HStack(spacing: 5) {
            Text(PPAdoptLang("adopt_list_view_profile"))
                .font(AdoptFont.bold(13.5, relativeTo: .subheadline))
                .foregroundStyle(Color.white)

            Image(systemName: "chevron.forward")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, PPSpace.md)
        .frame(minHeight: 38)
        .background(Color.ppAdoptionPrimary, in: Capsule())
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Companion Pet Card
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetCompanionCard: View {
    let pet: AdoptPetModel
    let isCompact: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        Group {
            if isCompact {
                VStack(alignment: .leading, spacing: 0) {
                    // Full-bleed square portrait maximizes pet face clarity in 2-up grid
                    ZStack(alignment: .topLeading) {
                        AdoptPetMediaView(pet: pet)
                            .aspectRatio(1, contentMode: .fill)
                            .frame(maxWidth: .infinity)
                            .clipped()

                        if pet.visibility == 0 {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 6, height: 6)
                                Text(PPAdoptLang("adopt_detail_available_now"))
                                    .font(AdoptFont.bold(10.5, relativeTo: .caption2))
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.ppSurface.opacity(0.94), in: Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.ppBorder.opacity(0.75), lineWidth: 0.75)
                                    .allowsHitTesting(false)
                            }
                            .padding(PPSpace.xs)
                            .accessibilityHidden(true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 4) {
                            Text(adoptPetTitle(pet))
                                .font(AdoptFont.bold(17, relativeTo: .headline))
                                .foregroundStyle(Color.ppTextPrimary)
                                .lineLimit(1)

                            Spacer(minLength: 2)

                            Image(systemName: "chevron.forward")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.ppAdoptionInk)
                                .accessibilityHidden(true)
                        }

                        Text(adoptPetSubtitle(pet))
                            .font(AdoptFont.medium(12.5, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.leading)

                        compactFactsRow
                    }
                    .padding(.horizontal, PPSpace.sm)
                    .padding(.vertical, PPSpace.sm)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Adaptive Vertical Card on iPad
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        AdoptPetMediaView(pet: pet)
                            .frame(height: 196)
                            .frame(maxWidth: .infinity)

                        if pet.visibility == 0 {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 7, height: 7)
                                    .accessibilityHidden(true)
                                Text(PPAdoptLang("adopt_detail_available_now"))
                                    .font(AdoptFont.bold(11.5, relativeTo: .caption2))
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.ppSurface.opacity(0.95), in: Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.ppBorder.opacity(0.8), lineWidth: 0.75)
                                    .allowsHitTesting(false)
                            }
                            .padding(PPSpace.sm)
                        }
                    }

                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(adoptPetTitle(pet))
                                .font(AdoptFont.bold(19, relativeTo: .headline))
                                .foregroundStyle(Color.ppTextPrimary)
                                .lineLimit(1)

                            HStack(spacing: 4) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color.ppAdoptionInk)
                                    .accessibilityHidden(true)
                                Text(adoptPetSubtitle(pet))
                                    .font(AdoptFont.medium(13, relativeTo: .subheadline))
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .lineLimit(1)
                            }
                        }

                        let facts = adoptPetFacts(pet)
                        if !facts.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(facts) { fact in
                                    HStack(spacing: 4) {
                                        Image(systemName: fact.symbol)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(Color.ppAdoptionInk)
                                            .accessibilityHidden(true)
                                        Text(fact.title)
                                            .font(AdoptFont.medium(11.5, relativeTo: .caption2))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.ppAdoptionSoftSurface, in: Capsule())
                                }
                                Spacer(minLength: 0)
                            }
                        }

                        if !pet.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(pet.details.trimmingCharacters(in: .whitespacesAndNewlines))
                                .font(AdoptFont.regular(12.5, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextSecondary)
                                .lineLimit(2)
                        }

                        Rectangle()
                            .fill(Color.ppSeparator.opacity(0.6))
                            .frame(height: 0.75)
                            .accessibilityHidden(true)

                        HStack(spacing: 4) {
                            Spacer(minLength: 0)
                            Text(PPAdoptLang("adopt_list_view_profile"))
                                .font(AdoptFont.bold(13, relativeTo: .subheadline))
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 10, weight: .bold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(Color.ppAdoptionInk)
                    }
                    .padding(PPSpace.base)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(
                    colorSchemeContrast == .increased
                        ? Color.ppTextPrimary.opacity(0.6)
                        : Color.ppBorder.opacity(0.74),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.8
                )
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04),
            radius: 8,
            y: 3
        )
    }

    @ViewBuilder
    private var compactFactsRow: some View {
        let facts = adoptPetFacts(pet)
        Group {
            if facts.isEmpty {
                Text(" ")
                    .font(AdoptFont.medium(11.5, relativeTo: .caption2))
                    .padding(.vertical, 4)
                    .accessibilityHidden(true)
            } else if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(facts) { fact in
                        compactFactPill(fact)
                    }
                }
            } else {
                HStack(spacing: 4) {
                    ForEach(facts) { fact in
                        compactFactPill(fact)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(minHeight: 24, alignment: .leading)
    }

    private func compactFactPill(_ fact: AdoptListFact) -> some View {
        HStack(spacing: 3) {
            Image(systemName: fact.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.ppAdoptionInk)
                .accessibilityHidden(true)
            Text(fact.title)
                .font(AdoptFont.medium(11.5, relativeTo: .caption2))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.ppAdoptionSoftSurface, in: Capsule())
        .overlay {
            if colorSchemeContrast == .increased {
                Capsule()
                    .strokeBorder(Color.ppBorder, lineWidth: 0.8)
                    .allowsHitTesting(false)
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Media View with Studio Illustrated Fallback
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetMediaView: View {
    let pet: AdoptPetModel

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let source = adoptPetCoverSource(pet) {
                    PPPetAdRemoteImageView(
                        urlString: source.urlString,
                        blurHash: source.blurHash,
                        contentMode: .fill,
                        accessibilityLabel: adoptPetTitle(pet),
                        showsRetryOnFailure: false,
                        cacheKey: source.cacheKey,
                        displaySize: proxy.size,
                        usesPetFocus: true
                    )
                } else {
                    // Studio Illustrated Warm Fallback Art
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.22 : 0.12),
                                Color.ppSecondarySurface
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        Circle()
                            .fill(Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.16 : 0.08))
                            .frame(width: 130, height: 130)
                            .blur(radius: 16)

                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(Color.ppSurface.opacity(0.85))
                                    .frame(width: 56, height: 56)
                                    .overlay {
                                        Circle()
                                            .strokeBorder(Color.ppAdoptionPrimary.opacity(0.24), lineWidth: 1)
                                    }

                                Image(systemName: "pawprint.fill")
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundStyle(Color.ppAdoptionInk)
                            }

                            HStack(spacing: 4) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.ppAdoptionInk)
                                Text(PPAdoptLang("adopt_detail_available_now"))
                                    .font(AdoptFont.medium(11, relativeTo: .caption2))
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.ppSurface, in: Capsule())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Search Field
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptSearchField: View {
    @Binding var searchText: String
    var isFocused: FocusState<Bool>.Binding
    var shortcutHint: String? = nil
    var embeddedInDeck: Bool = false

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppTextSecondary)

            TextField(PPAdoptLang("search"), text: $searchText)
                .font(AdoptFont.regular(15, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .submitLabel(.search)
                .focused(isFocused)
                .onSubmit {
                    isFocused.wrappedValue = false
                }

            if !searchText.isEmpty {
                Button(action: {
                    AdoptHaptics.impactLight()
                    searchText = ""
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ppTextTertiary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPAdoptLang("adopt_list_clear_search"))
            } else if let shortcutHint {
                Text(shortcutHint)
                    .font(AdoptFont.bold(10, relativeTo: .caption2))
                    .foregroundStyle(Color.ppTextTertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.horizontal, PPSpace.md)
        .frame(minHeight: embeddedInDeck ? 52 : 46)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(
                    isFocused.wrappedValue
                        ? Color.ppAdoptionPrimary
                        : Color.ppBorder.opacity(0.7),
                    lineWidth: isFocused.wrappedValue || colorSchemeContrast == .increased ? 1.4 : 0.8
                )
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Adoption Guidance Tips (iPad Sidebar)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptTipsCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.ppAdoptionInk)

                Text(PPAdoptLang("adopt_detail_section_facts"))
                    .font(AdoptFont.bold(14, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            VStack(alignment: .leading, spacing: PPSpace.sm) {
                tipRow(
                    symbol: "house.fill",
                    title: "البيئة المناسبة",
                    desc: "جهّز مساحة هادئة وآمنة تساعد رفيقك الجديد على الاستقرار."
                )

                tipRow(
                    symbol: "cross.case.fill",
                    title: "السجل الطبي",
                    desc: "تحقق من جدول التطعيمات والفحوصات البيطرية السابقة."
                )

                tipRow(
                    symbol: "heart.text.square.fill",
                    title: "بناء الثقة",
                    desc: "امنح الحيوان وقتاً كافياً للتأقلم وتكوين الألفة مع عائلتك."
                )
            }
        }
        .padding(PPSpace.base)
        .background(
            Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.14 : 0.08),
            in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(Color.ppAdoptionPrimary.opacity(0.2), lineWidth: 0.8)
        }
    }

    private func tipRow(symbol: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.ppAdoptionInk)
                .frame(width: 22, height: 22)
                .background(Color.ppSurface, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AdoptFont.bold(12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextPrimary)

                Text(desc)
                    .font(AdoptFont.regular(11, relativeTo: .caption2))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineSpacing(2)
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Shimmer Skeleton View (Loading State)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetSkeletonView: View {
    let isPad: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if !isPad {
                // Lead Card Skeleton (matches full-bleed editorial sheet)
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle()
                        .fill(Color.ppAdoptionSoftSurface.opacity(0.92))
                        .frame(height: 236)
                    VStack(alignment: .leading, spacing: PPSpace.sm) {
                        skeletonBox(width: 140, height: 22)
                        skeletonBox(width: 110, height: 14)
                        HStack(spacing: 8) {
                            skeletonBox(width: 64, height: 24)
                            skeletonBox(width: 72, height: 24)
                        }
                        skeletonBox(height: 14)
                    }
                    .padding(.horizontal, PPSpace.base)
                    .padding(.vertical, PPSpace.md)
                }
                .skeletonCard(cornerRadius: PPCorner.hero)

                // Companion grid skeletons (matches edge-to-edge 2-up cards)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: PPSpace.sm),
                                         count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                          spacing: PPSpace.sm) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 0) {
                            Rectangle()
                                .fill(Color.ppAdoptionSoftSurface.opacity(0.92))
                                .aspectRatio(1, contentMode: .fit)
                            VStack(alignment: .leading, spacing: 6) {
                                skeletonBox(width: 90, height: 18)
                                skeletonBox(height: 28)
                                HStack(spacing: 6) {
                                    skeletonBox(width: 48, height: 22)
                                    skeletonBox(width: 56, height: 22)
                                }
                            }
                            .padding(PPSpace.sm)
                        }
                        .skeletonCard(cornerRadius: PPCorner.card)
                    }
                }
            } else {
                // iPad Multi-Column Skeletons
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 280, maximum: 400), spacing: PPSpace.lg)],
                    spacing: PPSpace.lg
                ) {
                    ForEach(0..<6, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 0) {
                            Rectangle()
                                .fill(Color.ppAdoptionSoftSurface.opacity(0.92))
                                .frame(height: 196)
                            VStack(alignment: .leading, spacing: PPSpace.sm) {
                                skeletonBox(width: 130, height: 18)
                                skeletonBox(width: 90, height: 13)
                                HStack(spacing: 6) {
                                    skeletonBox(width: 54, height: 22)
                                    skeletonBox(width: 60, height: 22)
                                }
                            }
                            .padding(PPSpace.base)
                        }
                        .skeletonCard(cornerRadius: PPCorner.card)
                    }
                }
            }
        }
    }

    private func skeletonBox(width: CGFloat? = nil, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(height / 2, 8), style: .continuous)
            .fill(Color.ppAdoptionSoftSurface.opacity(0.92))
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

private extension View {
    func skeletonCard(cornerRadius: CGFloat) -> some View {
        background(Color.ppSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
            }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: State Panel (Empty & Error)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetStatePanel: View {
    let symbol: String
    let tint: Color
    let title: String
    let message: String
    let primaryTitle: String
    let primarySymbol: String
    let primaryAction: () -> Void

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(spacing: PPSpace.base) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.12))
                    .frame(width: 84, height: 84)

                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            VStack(spacing: 6) {
                Text(title)
                    .font(AdoptFont.bold(19, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(AdoptFont.regular(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: {
                AdoptHaptics.impactMedium()
                primaryAction()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: primarySymbol)
                        .font(.system(size: 14, weight: .bold))

                    Text(primaryTitle)
                        .font(AdoptFont.bold(15, relativeTo: .headline))
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, PPSpace.xl)
                .frame(height: 48)
                .background(
                    Color.ppAdoptionPrimary,
                    in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                )
                .overlay {
                    if colorSchemeContrast == .increased {
                        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 1.5)
                    }
                }
            }
            .buttonStyle(AdoptPressStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PPSpace.xl)
        .padding(.vertical, PPSpace.xxxl)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
                .strokeBorder(
                    colorSchemeContrast == .increased
                        ? Color.ppTextPrimary.opacity(0.6)
                        : Color.ppBorder.opacity(0.76),
                    lineWidth: colorSchemeContrast == .increased ? 1.5 : 0.8
                )
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Components: Cached Connection Banner
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptCachedBanner: View {
    @ObservedObject var store: AdoptPetListStore

    var body: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: store.isOffline ? "wifi.slash" : "arrow.triangle.2.circlepath")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 32, height: 32)
                .background(
                    (store.isOffline ? Color.ppWarning : Color.ppAdoptionPrimary).opacity(0.16),
                    in: Circle()
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(PPAdoptLang("adopt_list_cached_title"))
                    .font(AdoptFont.bold(13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextPrimary)

                Text(store.isRefreshing ? PPAdoptLang("adopt_list_refreshing") : PPAdoptLang("adopt_list_cached_subtitle"))
                    .font(AdoptFont.regular(11, relativeTo: .caption2))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
            }

            Spacer()

            if store.isRefreshing {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(action: {
                    AdoptHaptics.impactLight()
                    store.requestRefresh()
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(AdoptPressStyle())
            }
        }
        .padding(PPSpace.md)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Helpers & Data Mapping
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private extension AdoptPetListStore {
    var hasActiveFilters: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedKindID != 0
            || !selectedGender.isEmpty
            || selectedCityID != 0
    }
}

private struct AdoptListFact: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
}

private func adoptPetTitle(_ pet: AdoptPetModel) -> String {
    let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? PPAdoptLang("AdoptPet") : name
}

private func adoptPetSubtitle(_ pet: AdoptPetModel) -> String {
    var parts: [String] = []
    let breed = pet.mBreedName.trimmingCharacters(in: .whitespacesAndNewlines)
    let kind = pet.mKindName.trimmingCharacters(in: .whitespacesAndNewlines)
    let city = pet.mCityName.trimmingCharacters(in: .whitespacesAndNewlines)

    if !breed.isEmpty && breed != "-" {
        parts.append(breed)
    } else if !kind.isEmpty && kind != "-" {
        parts.append(kind)
    }

    if !city.isEmpty && city != "-" {
        parts.append(city)
    }

    return parts.isEmpty
        ? PPAdoptLang("adopt_list_profile_fallback")
        : parts.joined(separator: " • ")
}

private func adoptPetFacts(_ pet: AdoptPetModel) -> [AdoptListFact] {
    var facts: [AdoptListFact] = []
    let gender = PPAdoptGenderLabel(pet.gender)
    if !gender.isEmpty {
        facts.append(AdoptListFact(id: "gender", title: gender, symbol: "pawprint.fill"))
    }

    if pet.ageMonths > 0 {
        let ageString = PPAdoptFormattedAge(months: pet.ageMonths)
        facts.append(AdoptListFact(id: "age", title: ageString, symbol: "calendar"))
    }

    return facts
}

private func symbolForKind(name: String) -> String {
    let lower = name.lowercased()
    if lower.contains("قط") || lower.contains("قطط") || lower.contains("cat") {
        return "cat.fill"
    } else if lower.contains("كلب") || lower.contains("كلاب") || lower.contains("dog") {
        return "dog.fill"
    } else if lower.contains("طير") || lower.contains("طيور") || lower.contains("bird") || lower.contains("صقر") || lower.contains("صقور") {
        return "bird.fill"
    } else if lower.contains("سمك") || lower.contains("اسماك") || lower.contains("أسماك") || lower.contains("fish") {
        return "fish.fill"
    } else if lower.contains("أرنب") || lower.contains("ارانب") || lower.contains("rabbit") {
        return "hare.fill"
    } else if lower.contains("سلحفاة") || lower.contains("سلاحف") || lower.contains("turtle") {
        return "tortoise.fill"
    }
    return "pawprint.fill"
}

private struct AdoptPetCoverSource {
    let urlString: String
    let blurHash: String?
    let cacheKey: String
}

private func adoptPetCoverSource(_ pet: AdoptPetModel) -> AdoptPetCoverSource? {
    guard let rawURL = pet.imageURLs.first?.trimmingCharacters(in: .whitespacesAndNewlines),
          !rawURL.isEmpty,
          let parsedURL = URL(string: rawURL),
          let scheme = parsedURL.scheme?.lowercased(),
          scheme == "https" || scheme == "http" else {
        return nil
    }

    let metadata = (pet.imageMeta ?? []).map { $0 as NSDictionary }
    let exactMetadata = metadata.first { item in
        adoptPetMetadataString(item, keys: ["url", "imageURL", "image_url"]) == rawURL
    }
    let alignedMetadata = metadata.count == pet.imageURLs.count ? metadata.first : nil
    let blurHash = adoptPetMetadataString(
        exactMetadata ?? alignedMetadata,
        keys: ["blurHash", "blur_hash"]
    )
    let documentID = pet.documentID.trimmingCharacters(in: .whitespacesAndNewlines)

    return AdoptPetCoverSource(
        urlString: rawURL,
        blurHash: blurHash,
        cacheKey: "adoption|\(documentID)|\(rawURL)"
    )
}

private func adoptPetMetadataString(_ metadata: NSDictionary?, keys: [String]) -> String? {
    guard let metadata else { return nil }
    for key in keys {
        guard let value = metadata[key] as? String else { continue }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
    }
    return nil
}

private func cardAccessibilityLabel(for pet: AdoptPetModel) -> String {
    var parts = [adoptPetTitle(pet)]
    if adoptPetCoverSource(pet) == nil {
        parts.append(PPAdoptLang("adopt_detail_media_unavailable"))
    }
    let subtitle = adoptPetSubtitle(pet)
    if subtitle != PPAdoptLang("adopt_list_profile_fallback") {
        parts.append(subtitle)
    }
    parts.append(contentsOf: adoptPetFacts(pet).map(\.title))
    return parts.joined(separator: ", ")
}
