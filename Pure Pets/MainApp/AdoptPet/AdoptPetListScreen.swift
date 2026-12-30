//
//  AdoptPetListScreen.swift
//  Pure Pets
//
//  Adoption discovery on compact and regular widths.
//

import SwiftUI
import UIKit

// MARK: - Adoption typography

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
    let onApplications: () -> Void
    @StateObject private var store = AdoptPetListStore()
    @State private var visible = false

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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
                    onApplications: onApplications,
                    store: store,
                    onSelectPet: onSelectPet,
                    onAddPet: onAddPet,
                    onClose: onClose
                )
            } else {
                AdoptPetList_iPhone(
                    onApplications: onApplications,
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
            visible = true
            store.startObserving()
        }
        .onDisappear {
            visible = false
            store.stopObserving()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            if visible && store.hasOrganizationListings { store.requestRefresh() }
        }
    }
}

private struct AdoptApplicationsLink: View {
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "doc.text")
                    .accessibilityHidden(true)
                Text(PPAdoptLang("adopt_inbox_title"))
                    .font(AdoptFont.bold(17, relativeTo: .headline))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppAdoptionInk)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityIdentifier("adoption.openApplications")
        .accessibilityHint(PPAdoptLang("adopt_inbox_subtitle"))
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
    func adoptionThumbnailWidth(scaled: CGFloat, large: Bool) -> some View {
        if #available(iOS 17.0, *), !large {
            // Four portraits, three gutters, and room for the selection outline.
            self.containerRelativeFrame(.horizontal) { width, _ in
                min(104, max(68, (width - 10 - 3 * PPSpace.md) / 4))
            }
        } else {
            self.frame(width: min(scaled, 162))
        }
    }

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
// MARK: - Compact adoption discovery

private struct AdoptPetList_iPhone: View {
    let onApplications: () -> Void
    @ObservedObject var store: AdoptPetListStore
    var onSelectPet: (AdoptPetModel) -> Void
    var onAddPet: () -> Void
    var onClose: (() -> Void)?

    private enum Page: Equatable {
        case portrait, directory, choosing, pair(String)
    }

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.verticalSizeClass) private var verticalSize
    @FocusState private var searchFocused: Bool
    private enum ReadingTarget: Hashable { case portrait, section }
    @AccessibilityFocusState private var readingTarget: ReadingTarget?
    @Namespace private var compareNamespace
    @State private var page: Page = .portrait
    @State private var selectedID = ""
    @State private var pickingSecondID: String? = nil
    @State private var selectionChanged = false
    @State private var showingFilters = false
    @State private var draftKind = 0
    @State private var draftGender = ""
    @State private var didNavigate = false
    @ScaledMetric(relativeTo: .body) private var thumbSize: CGFloat = 72

    private var large: Bool { type >= .xxxLarge }
    private var pets: [AdoptPetModel] { store.filteredPets }
    private var selected: AdoptPetModel? {
        pets.first { $0.documentID == selectedID } ?? pets.first
    }
    private var kinds: [MainKindsModel] {
        var seen = Set<Int>()
        return (MainKindsArrayManager.shared().mainKindsArray as? [MainKindsModel] ?? [])
            .filter { !$0.localizedName.isEmpty && $0.id > 0 && seen.insert($0.id).inserted }
    }
    private var filterCount: Int {
        (store.selectedKindID == 0 ? 0 : 1) + (store.selectedGender.isEmpty ? 0 : 1)
    }
    private var motion: Animation? {
        reduceMotion ? nil : .interactiveSpring(response: 0.28, dampingFraction: 0.90)
    }
    private var compareMotion: Animation? {
        reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.84, blendDuration: 0.12)
    }
    private var settleMotion: Animation? {
        reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82)
    }
    private var pageTransition: AnyTransition {
        reduceMotion
            ? .identity
            : .asymmetric(
                insertion: .opacity.combined(with: .offset(y: 14)),
                removal: .opacity.combined(with: .scale(scale: 0.98))
            )
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PPSpace.base) {
                    Color.clear.frame(height: 0).id("adoption.top").accessibilityHidden(true)
                    if large || verticalSize == .compact { titleRow }
                    AdoptApplicationsLink {
                        searchFocused = false
                        onApplications()
                    }
                    if !store.discoveryPaused {
                        searchRow
                        if filterCount > 0 { activeFilters }
                    }
                    if store.shouldShowCachedBanner {
                        AdoptCachedBanner(store: store)
                    }
                    if selectionChanged && !store.discoveryPaused && !pets.isEmpty {
                        Text(PPAdoptLang("adopt_browse_expired"))
                            .font(AdoptFont.medium(16, relativeTo: .body))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content
                }
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(.bottom, PPSpace.xxxxl)
            }
            .adoptScrollDismissesKeyboardInteractively()
            .refreshable { await store.refresh() }
            .safeAreaInset(edge: .top, spacing: 0) {
                if !large && verticalSize != .compact {
                    titleRow
                        .padding(.horizontal, PPSpace.screenMargin)
                        .padding(.top, PPSpace.xs)
                        .background(Color.ppSurface.ignoresSafeArea(.container, edges: .top))
                }
            }
            .onChange(of: page) { destination in
                withAnimation(compareMotion) {
                    reader.scrollTo("adoption.top", anchor: .top)
                }
                readingTarget = destination == .portrait ? .portrait : .section
            }
        }
        .background(Color.ppSurface.ignoresSafeArea())
        .sheet(isPresented: $showingFilters) { filterSheet }
        .onChange(of: store.discoveryPaused) { paused in
            if paused { showingFilters = false; searchFocused = false }
        }
        .onAppear { didNavigate = false }
        .onChange(of: store.filterRevision) { _ in
            pickingSecondID = nil
            withAnimation(compareMotion) { page = .portrait }
            selectedID = ""
            selectionChanged = false
        }
        .onChange(of: pets.map(\.documentID)) { ids in
            let missing = !selectedID.isEmpty && !ids.contains(selectedID)
            let otherMissing: Bool
            if case let .pair(other) = page { otherMissing = !ids.contains(other) }
            else { otherMissing = false }
            if missing || otherMissing {
                if missing { selectedID = "" }
                pickingSecondID = nil
                withAnimation(compareMotion) { page = .portrait }
                selectionChanged = !ids.isEmpty && !store.hasUnresolvedFilters
                if selectionChanged {
                    UIAccessibility.post(notification: .announcement, argument: PPAdoptLang("adopt_browse_expired"))
                }
            } else if ids.count < 2 && !store.hasMore {
                pickingSecondID = nil
                withAnimation(compareMotion) { page = .portrait }
            }
        }
    }

    private var titleRow: some View {
        AdoptAdaptiveLine(stacked: large, spacing: PPSpace.xs) {
            HStack(spacing: PPSpace.xs) {
                if let close = onClose {
                    Button {
                        searchFocused = false
                        if page == .portrait {
                            close()
                        } else if case .pair = page {
                            transition(to: .choosing, haptic: AdoptHaptics.impactLight)
                        } else {
                            transition(to: .portrait, haptic: AdoptHaptics.impactLight)
                        }
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.ppTextPrimary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(PPAdoptLang("Back"))
                }
                Text(PPAdoptLang("adopt_list_eyebrow"))
                    .font(AdoptFont.bold(25, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            if !store.discoveryPaused {
                Button(action: addPet) {
                    Label(PPAdoptLang("adopt_list_add_action"), systemImage: "plus")
                        .font(AdoptFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppAdoptionInk)
                        .frame(minHeight: 44)
                }
                .layoutPriority(1)
            }
        }
        .buttonStyle(AdoptPressStyle())
    }

    private var searchRow: some View {
        HStack(spacing: PPSpace.sm) {
            AdoptSearchField(
                searchText: Binding(
                    get: { store.searchText },
                    set: { store.searchText = String($0.prefix(120)) }
                ),
                isFocused: $searchFocused, embeddedInDeck: true
            )
            Button {
                searchFocused = false
                draftKind = store.selectedKindID
                draftGender = store.selectedGender
                showingFilters = true
            } label: {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 18, weight: .medium))
                    if filterCount > 0 {
                        Text(filterCount, format: .number).font(AdoptFont.bold(15, relativeTo: .body))
                    }
                }
                .foregroundStyle(filterCount > 0 ? Color.ppAdoptionInk : Color.ppTextPrimary)
                .padding(.horizontal, PPSpace.sm)
                .frame(minWidth: 46, minHeight: 46)
                .background(filterCount > 0 ? Color.ppAdoptionSoftSurface : Color.ppSecondarySurface,
                            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(AdoptPressStyle())
            .accessibilityLabel(PPAdoptLang("adopt_browse_filters"))
            .accessibilityValue(Text(filterCount, format: .number))
            .accessibilityIdentifier("adoption.filters")
        }
    }

    private var activeFilters: some View {
        AdoptAdaptiveLine(stacked: large, spacing: PPSpace.sm) {
            if store.selectedKindID != 0 {
                let name = kinds.first { $0.id == store.selectedKindID }?.localizedName
                removeOption(name ?? PPAdoptLang("species")) {
                    store.setBrowseFilters(kind: 0, gender: store.selectedGender)
                }
            }
            if !store.selectedGender.isEmpty {
                removeOption(PPAdoptGenderLabel(store.selectedGender)) {
                    store.setBrowseFilters(kind: store.selectedKindID, gender: "")
                }
            }
        }
    }

    private func removeOption(_ name: String, action: @escaping () -> Void) -> some View {
        Button {
            searchFocused = false
            action()
        } label: {
            HStack(spacing: PPSpace.xs) {
                Text(name).font(AdoptFont.bold(15, relativeTo: .subheadline))
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(Color.ppAdoptionInk)
            .padding(.horizontal, PPSpace.md)
            .frame(minHeight: 44)
            .background(Color.ppAdoptionSoftSurface, in: Capsule())
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityLabel(String(format: PPAdoptLang("adopt_browse_remove"), name))
    }

    @ViewBuilder
    private var filterSheet: some View {
        if #available(iOS 16.0, *), !large, verticalSize != .compact {
            filterForm
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        } else {
            filterForm
        }
    }

    // Only label counts when the service has returned the entire unfiltered set.
    private func kindTitle(_ name: String, id: Int) -> String {
        guard store.hasReceivedInitialSnapshot, !store.hasMore, !store.isFiltering,
              !store.hasActiveFilters, !store.isRefreshing, !store.shouldShowCachedBanner,
              draftGender.isEmpty else { return name }
        let count = id == 0 ? pets.count : pets.filter { $0.kindID == id }.count
        return String(format: PPAdoptLang("adopt_browse_kind_count"), name, count)
    }

    private var filterForm: some View {
        let scrollActions = large || verticalSize == .compact
        return VStack(spacing: PPSpace.sm) {
            if !scrollActions { filterTitle }
            ScrollView {
                if scrollActions { filterTitle }
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    sectionLabel(PPAdoptLang("species"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: large ? 240 : 104), spacing: PPSpace.sm)]) {
                        choice(kindTitle(PPAdoptLang("All"), id: 0), selected: draftKind == 0) { draftKind = 0 }
                        ForEach(kinds, id: \.id) { item in
                            choice(kindTitle(item.localizedName, id: item.id), selected: item.id == draftKind) { draftKind = item.id }
                        }
                    }
                    sectionLabel(PPAdoptLang("gender")).padding(.top, PPSpace.sm)
                    AdoptAdaptiveLine(stacked: large, spacing: PPSpace.sm) {
                        choice(PPAdoptLang("All"), selected: draftGender.isEmpty) { draftGender = "" }
                        choice(PPAdoptLang("Male"), selected: draftGender == "male") { draftGender = "male" }
                        choice(PPAdoptLang("Female"), selected: draftGender == "female") { draftGender = "female" }
                    }
                }
                .padding(.vertical, PPSpace.md)
                if scrollActions { filterActions }
            }
            if !scrollActions { filterActions }
        }
        .buttonStyle(AdoptPressStyle())
        .foregroundStyle(Color.ppTextPrimary)
        .padding(PPSpace.screenMargin)
        .background(Color.ppSurface.ignoresSafeArea())
    }

    private var filterTitle: some View {
        HStack {
            PPSheetBackButton { showingFilters = false }
                .accessibilityLabel(PPAdoptLang("Cancel"))
            Text(PPAdoptLang("adopt_browse_filters"))
                .font(AdoptFont.bold(23, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: PPSpace.sm)
        }
    }

    private var filterActions: some View {
        AdoptAdaptiveLine(stacked: large, spacing: PPSpace.sm) {
            Button {
                store.setBrowseFilters(kind: draftKind, gender: draftGender)
                showingFilters = false
            } label: {
                primaryText(PPAdoptLang("adopt_browse_apply"))
            }
            Button {
                draftKind = 0
                draftGender = ""
            } label: {
                Text(PPAdoptLang("adopt_browse_reset"))
                    .font(AdoptFont.bold(16, relativeTo: .headline))
                    .foregroundStyle(Color.ppAdoptionInk)
                    .padding(.horizontal, PPSpace.md)
                    .frame(minHeight: 44)
            }
            .layoutPriority(1)
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !selected else { return }
            AdoptHaptics.selection()
            action()
        } label: {
            HStack(spacing: PPSpace.xs) {
                if selected { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                Text(title)
                    .font(AdoptFont.bold(16, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(selected ? Color.ppAdoptionInk : Color.ppTextPrimary)
            .padding(PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(selected ? Color.ppAdoptionSoftSurface : Color.ppSecondarySurface,
                        in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var content: some View {
        if store.isFiltering || (store.isLoading && store.pets.isEmpty) || (store.hasUnresolvedFilters && store.errorMessage == nil) {
            loading
        } else if (store.isOffline || store.errorMessage != nil) && (pets.isEmpty || store.hasUnresolvedFilters) {
            AdoptPetStatePanel(
                symbol: store.isOffline ? "wifi.slash" : "exclamationmark.triangle",
                tint: .ppWarning, title: PPAdoptLang("adopt_list_error_title"),
                message: PPAdoptLang(store.isOffline ? "adopt_list_error_subtitle" : "adopt_browse_retry_message"),
                primaryTitle: PPAdoptLang("Retry"), primarySymbol: "arrow.clockwise",
                primaryAction: { store.requestRefresh() }
            )
        } else if store.discoveryPaused {
            AdoptPetStatePanel(
                symbol: "clock", tint: .ppAdoptionInk,
                title: PPAdoptLang("adopt_browse_unavailable"),
                message: PPAdoptLang("community_unavailable_message"),
                primaryTitle: PPAdoptLang("Retry"), primarySymbol: "arrow.clockwise",
                primaryAction: { store.requestRefresh() }
            )
        } else if let current = selected {
            Group {
                switch page {
                case .directory:
                    directory(current, choosing: false)
                        .transition(pageTransition)
                case .choosing:
                    if current.documentID == selectedID {
                        directory(current, choosing: true)
                            .transition(pageTransition)
                    } else {
                        portrait(current)
                            .transition(pageTransition)
                    }
                case let .pair(otherID):
                    if current.documentID == selectedID, otherID != current.documentID,
                       let other = pets.first(where: { $0.documentID == otherID }) {
                        comparison(current, other)
                            .id("compare.pair.\(current.documentID).\(other.documentID)")
                            .transition(pageTransition)
                    } else {
                        portrait(current)
                            .transition(pageTransition)
                    }
                case .portrait:
                    portrait(current)
                        .transition(pageTransition)
                }
            }
        } else if store.hasMore {
            AdoptPageControl(store: store)
        } else if store.hasActiveFilters {
            AdoptPetStatePanel(
                symbol: "magnifyingglass", tint: .ppAdoptionInk,
                title: PPAdoptLang("adopt_list_no_results_title"),
                message: PPAdoptLang("adopt_list_no_results_subtitle"),
                primaryTitle: PPAdoptLang("adopt_browse_show_all"), primarySymbol: "arrow.counterclockwise",
                primaryAction: { searchFocused = false; store.clearFilters() }
            )
        } else {
            AdoptPetStatePanel(
                symbol: "pawprint", tint: .ppAdoptionInk, title: PPAdoptLang("adopt_list_empty_title"),
                message: PPAdoptLang("adopt_list_empty_subtitle"),
                primaryTitle: PPAdoptLang("adopt_list_add_action"), primarySymbol: "plus", primaryAction: addPet
            )
        }
    }

    private var loading: some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .fill(Color.ppSecondarySurface)
                .aspectRatio(1.56, contentMode: .fit)
                .overlay { ProgressView().tint(Color.ppAdoptionInk) }
            ForEach([0.47, 0.80, 0.62] as [CGFloat], id: \.self) { width in
                GeometryReader { bounds in
                    Capsule().fill(Color.ppSecondarySurface).frame(width: bounds.size.width * width)
                }
                .frame(height: 16)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPAdoptLang("adopt_list_loading"))
    }

    private func portrait(_ pet: AdoptPetModel) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            AdoptPetLeadCard(
                pet: pet, pets: pets, cached: store.shouldShowCachedBanner,
                namespace: compareNamespace,
                onSelect: select, onOpen: open
            )
            .accessibilityFocused($readingTarget, equals: .portrait)
            AdoptAdaptiveLine(stacked: large, spacing: PPSpace.sm) {
                profileButton(pet)
                if pets.count > 1 {
                    Button {
                        enter(.choosing, from: pet)
                    } label: {
                        Label(PPAdoptLang("adopt_browse_compare"), systemImage: "rectangle.split.2x1")
                            .font(AdoptFont.bold(16, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                            .padding(.horizontal, PPSpace.base)
                            .padding(.vertical, PPSpace.sm)
                            .frame(minWidth: 118, maxWidth: large ? CGFloat.infinity : nil, minHeight: 50)
                            .background(Color.ppSecondarySurface,
                                        in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                    }
                    .buttonStyle(AdoptPressStyle(pressedScale: 0.95))
                    .layoutPriority(1)
                    .accessibilityIdentifier("adoption.compare")
                }
            }
            if pets.count > 1 {
                Divider().padding(.top, PPSpace.xs)
                sectionHeader(countTitle, action: PPAdoptLang("adopt_browse_see_all"), symbol: "list.bullet") {
                    enter(.directory, from: pet)
                }
                filmstrip(pet)
            } else if store.hasMore {
                AdoptPageControl(store: store)
            }
        }
    }

    private var countTitle: String {
        if store.hasMore || store.shouldShowCachedBanner || store.isRefreshing {
            return PPAdoptLang("adopt_browse_pets")
        }
        return String(format: PPAdoptLang("adopt_browse_count"), pets.count)
    }

    private func filmstrip(_ current: AdoptPetModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: PPSpace.md) {
                    ForEach(pets, id: \.documentID) { pet in
                        let active = pet.documentID == current.documentID
                        Button { select(pet) } label: {
                            VStack(spacing: PPSpace.sm) {
                                AdoptPortrait(pet: pet, small: true)
                                    .aspectRatio(1, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: PPCorner.medium + 3, style: .continuous)
                                            .strokeBorder(active ? Color.ppAdoptionInk : Color.clear,
                                                          lineWidth: contrast == .increased ? 3 : 2)
                                            .padding(-4)
                                    }
                                    .scaleEffect(active && !reduceMotion ? 1.03 : 1.0)
                                    .animation(motion, value: active)
                                Text(adoptPetTitle(pet))
                                    .font(AdoptFont.bold(16, relativeTo: .subheadline))
                                    .foregroundStyle(active ? Color.ppAdoptionInk : Color.ppTextPrimary)
                                    .lineLimit(large ? nil : 2)
                            }
                            .adoptionThumbnailWidth(scaled: thumbSize, large: large)
                        }
                        .id(pet.documentID)
                        .buttonStyle(AdoptPressStyle())
                        .accessibilityLabel(cardAccessibilityLabel(for: pet, cached: store.shouldShowCachedBanner))
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .onAppear { store.loadNextIfNeeded(current: pet) }
                    }
                    AdoptPageControl(store: store)
                }
                .padding(5)
            }
            .onChange(of: current.documentID) { value in
                withAnimation(motion) { proxy.scrollTo(value) }
            }
            .onAppear { proxy.scrollTo(current.documentID) }
        }
    }

    private func directory(_ current: AdoptPetModel, choosing: Bool) -> some View {
        let candidates = choosing ? pets.filter { $0.documentID != current.documentID } : pets
        return LazyVStack(alignment: .leading, spacing: PPSpace.sm) {
            sectionHeader(
                choosing ? PPAdoptLang("adopt_browse_choose") : countTitle,
                action: PPAdoptLang(choosing ? "Cancel" : "adopt_browse_portraits"),
                symbol: choosing ? nil : "square.grid.2x2"
            ) {
                transition(to: .portrait, haptic: AdoptHaptics.impactLight)
            }

            if choosing {
                petRow(current, selected: true)
                    .padding(.horizontal, PPSpace.md)
                    .background(Color.ppAdoptionSoftSurface,
                                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                            .strokeBorder(Color.ppAdoptionPrimary.opacity(0.28), lineWidth: 1)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isSelected)
            }

            ForEach(Array(candidates.enumerated()), id: \.element.documentID) { index, pet in
                let isPicking = choosing && pickingSecondID == pet.documentID
                Button {
                    if choosing {
                        pickComparisonPartner(pet, from: current)
                    } else {
                        open(pet)
                    }
                } label: {
                    petRow(pet, selected: isPicking)
                        .padding(.horizontal, isPicking ? PPSpace.md : 0)
                        .background(
                            isPicking ? Color.ppAdoptionSoftSurface : Color.clear,
                            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                        )
                        .animation(settleMotion, value: isPicking)
                }
                .buttonStyle(AdoptPressStyle(pressedScale: 0.98))
                .adoptStaggeredEntrance(index: index, baseDelay: choosing ? 0.05 : 0.02, step: 0.032)
                .accessibilityLabel(cardAccessibilityLabel(for: pet, cached: store.shouldShowCachedBanner))
                .accessibilityHint(PPAdoptLang(choosing ? "adopt_browse_compare_hint" : "adopt_list_open_profile_hint"))
                .onAppear { store.loadNextIfNeeded(current: pet) }
                Divider()
                    .adoptStaggeredEntrance(index: index, baseDelay: choosing ? 0.05 : 0.02, step: 0.032)
            }
            AdoptPageControl(store: store)
        }
    }

    private func petRow(_ pet: AdoptPetModel, selected: Bool) -> some View {
        AdoptAdaptiveLine(stacked: large, spacing: PPSpace.md) {
            AdoptPortrait(pet: pet, small: true)
                .frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                .matchedGeometryEffect(id: "adopt.portrait.\(pet.documentID)", in: compareNamespace)
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(adoptPetTitle(pet))
                    .font(AdoptFont.bold(20, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                let facts = adoptBrowseFacts(pet)
                if !facts.isEmpty {
                    Text(facts)
                        .font(AdoptFont.medium(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                let location = adoptBrowseValue(pet.mCityName)
                if !location.isEmpty {
                    Text(location)
                        .font(AdoptFont.medium(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large || selected {
                ZStack {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.ppAdoptionInk)
                            .transition(reduceMotion ? .identity : .scale(scale: 0.55).combined(with: .opacity))
                    } else {
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.ppTextSecondary)
                            .transition(reduceMotion ? .identity : .opacity)
                    }
                }
                .animation(settleMotion, value: selected)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, PPSpace.xs)
        .contentShape(Rectangle())
        .multilineTextAlignment(.leading)
    }

    private func comparison(_ first: AdoptPetModel, _ second: AdoptPetModel) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            sectionHeader(PPAdoptLang("adopt_browse_pair"), action: PPAdoptLang("Done")) {
                transition(to: .portrait, haptic: AdoptHaptics.impactLight)
            }
            if large {
                comparisonHeader(first, index: 0)
                profileButton(first)
                    .adoptStaggeredEntrance(index: 1, baseDelay: 0.10, step: 0.045)
                comparisonHeader(second, index: 1)
                profileButton(second)
                    .adoptStaggeredEntrance(index: 2, baseDelay: 0.10, step: 0.045)
            } else {
                // Separate rows keep both actions aligned if only one name wraps.
                ZStack {
                    HStack(alignment: .top, spacing: PPSpace.md) {
                        comparisonHeader(first, index: 0)
                        comparisonHeader(second, index: 1)
                    }
                    comparisonSplitBadge
                        .offset(y: -18)
                }
                HStack(spacing: PPSpace.md) {
                    profileButton(first)
                    profileButton(second)
                }
                .adoptStaggeredEntrance(index: 1, baseDelay: 0.12, step: 0.045)
            }

            compareField("adopt_browse_breed", first, second, index: 2, value: adoptBrowseBreed)
            compareField("adopt_browse_age", first, second, index: 3) { PPAdoptFormattedAge(months: $0.ageMonths) }
            compareField("gender", first, second, index: 4) { PPAdoptGenderLabel($0.gender) }
            compareField("adopt_browse_place", first, second, index: 5) { $0.mCityName }

            Button {
                transition(to: .choosing, haptic: AdoptHaptics.selection)
            } label: {
                Text(PPAdoptLang("adopt_browse_change"))
                    .font(AdoptFont.bold(16, relativeTo: .headline))
                    .foregroundStyle(Color.ppAdoptionInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(AdoptPressStyle())
            .adoptStaggeredEntrance(index: 6, baseDelay: 0.14, step: 0.045)
        }
    }

    private var comparisonSplitBadge: some View {
        Image(systemName: "rectangle.split.2x1.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.ppAdoptionInk)
            .frame(width: 32, height: 32)
            .background(Color.ppSurface, in: Circle())
            .overlay {
                Circle()
                    .strokeBorder(Color.ppAdoptionPrimary.opacity(0.32), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.10), radius: 6, y: 2)
            .adoptStaggeredEntrance(index: 0, baseDelay: 0.16, step: 0.0, scaleFrom: 0.6, yOffset: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func comparisonHeader(_ pet: AdoptPetModel, index: Int) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            AdoptPortrait(pet: pet, small: false)
                .aspectRatio(large ? 1.8 : 1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                .matchedGeometryEffect(id: "adopt.portrait.\(pet.documentID)", in: compareNamespace)
            Text(adoptPetTitle(pet))
                .font(AdoptFont.bold(21, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .adoptStaggeredEntrance(index: index, baseDelay: 0.08, step: 0.04, yOffset: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compareField(_ field: String, _ first: AdoptPetModel, _ second: AdoptPetModel,
                              index: Int,
                              value: (AdoptPetModel) -> String) -> some View {
        VStack(spacing: PPSpace.sm) {
            Divider()
            Text(PPAdoptLang(field))
                .font(AdoptFont.bold(15, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityAddTraits(.isHeader)
            AdoptAdaptiveLine(stacked: large, spacing: PPSpace.md) {
                comparisonValue(first, value: value(first))
                comparisonValue(second, value: value(second))
            }
            .overlay {
                if !large {
                    Rectangle().fill(Color.ppSeparator).frame(width: 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .adoptStaggeredEntrance(index: index, baseDelay: 0.10, step: 0.05, yOffset: 12)
    }

    private func comparisonValue(_ pet: AdoptPetModel, value: String) -> some View {
        let trimmed = adoptBrowseValue(value)
        let fact = trimmed.isEmpty ? PPAdoptLang("adopt_browse_unknown") : trimmed
        let spoken = [adoptPetTitle(pet), fact].joined(separator: " · ")
        return Text(large ? spoken : fact)
            .font(AdoptFont.medium(17, relativeTo: .body))
            .foregroundStyle(Color.ppTextPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(spoken)
    }

    private func primaryText(_ title: String, forward: Bool = false) -> some View {
        HStack(spacing: PPSpace.sm) {
            Text(title)
                .font(AdoptFont.bold(17, relativeTo: .headline))
                .fixedSize(horizontal: false, vertical: true)
            if forward && !large {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Color.white)
        .padding(PPSpace.sm)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Color.ppAdoptionPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
    }

    private func profileButton(_ pet: AdoptPetModel) -> some View {
        Button { open(pet) } label: {
            primaryText(PPAdoptLang("adopt_list_view_profile"), forward: true)
        }
        .buttonStyle(AdoptPressStyle())
        .accessibilityLabel([PPAdoptLang("adopt_list_view_profile"), adoptPetTitle(pet)].joined(separator: " · "))
        .accessibilityIdentifier("adoption.profile.\(pet.documentID)")
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(AdoptFont.bold(21, relativeTo: .title3))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func sectionHeader(_ title: String, action: String, symbol: String? = nil,
                               perform: @escaping () -> Void) -> some View {
        AdoptAdaptiveLine(stacked: large, spacing: PPSpace.sm) {
            sectionLabel(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityFocused($readingTarget, equals: .section)
            Button(action: perform) {
                HStack(spacing: PPSpace.xs) {
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                    }
                    Text(action).font(AdoptFont.bold(16, relativeTo: .headline))
                }
                .foregroundStyle(Color.ppAdoptionInk)
                .frame(minWidth: 44, minHeight: 44)
            }
            .layoutPriority(1)
            .buttonStyle(AdoptPressStyle())
        }
    }

    private func transition(to destination: Page, haptic: (() -> Void)? = nil) {
        searchFocused = false
        pickingSecondID = nil
        haptic?()
        withAnimation(compareMotion) {
            page = destination
        }
    }

    private func enter(_ destination: Page, from pet: AdoptPetModel) {
        guard !store.hasUnresolvedFilters, pets.contains(where: { $0.documentID == pet.documentID }) else { return }
        selectionChanged = false
        selectedID = pet.documentID
        searchFocused = false
        pickingSecondID = nil
        AdoptHaptics.impactLight()
        withAnimation(compareMotion) {
            page = destination
        }
    }

    private func pickComparisonPartner(_ partner: AdoptPetModel, from current: AdoptPetModel) {
        guard pickingSecondID == nil,
              !store.hasUnresolvedFilters,
              partner.documentID != current.documentID,
              pets.contains(where: { $0.documentID == current.documentID }),
              pets.contains(where: { $0.documentID == partner.documentID }) else { return }
        selectionChanged = false
        selectedID = current.documentID
        searchFocused = false
        AdoptHaptics.impactMedium()
        if reduceMotion {
            page = .pair(partner.documentID)
            return
        }
        withAnimation(settleMotion) {
            pickingSecondID = partner.documentID
        }
        let targetID = partner.documentID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            guard pickingSecondID == targetID else { return }
            withAnimation(compareMotion) {
                pickingSecondID = nil
                page = .pair(targetID)
            }
        }
    }

    private func select(_ pet: AdoptPetModel) {
        guard !store.hasUnresolvedFilters, selected?.documentID != pet.documentID,
              pets.contains(where: { $0.documentID == pet.documentID }) else { return }
        selectionChanged = false
        searchFocused = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
            selectedID = pet.documentID
        }
        AdoptHaptics.selection()
        store.loadNextIfNeeded(current: pet)
    }

    private func open(_ pet: AdoptPetModel) {
        guard !didNavigate, !store.hasUnresolvedFilters,
              let model = pets.first(where: { $0.documentID == pet.documentID }) else { return }
        didNavigate = true
        searchFocused = false
        if page == .portrait { selectedID = model.documentID }
        AdoptHaptics.impactLight()
        store.preserveProfileContext(for: model)
        onSelectPet(model)
        // A host can reject navigation. Do not leave the screen locked.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { didNavigate = false }
    }

    private func addPet() {
        guard !didNavigate, !store.discoveryPaused else { return }
        didNavigate = true
        searchFocused = false
        store.revalidateAfterAdding()
        onAddPet()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { didNavigate = false }
    }
}

private struct AdoptStaggeredEntranceModifier: ViewModifier {
    let index: Int
    let baseDelay: Double
    let step: Double
    let scaleFrom: CGFloat
    let yOffset: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || visible ? 1 : 0)
            .scaleEffect(reduceMotion || visible ? 1 : scaleFrom)
            .offset(y: reduceMotion || visible ? 0 : yOffset)
            .onAppear {
                guard !reduceMotion, !visible else { return }
                let delay = baseDelay + Double(min(index, 7)) * step
                withAnimation(.spring(response: 0.38, dampingFraction: 0.84).delay(delay)) {
                    visible = true
                }
            }
    }
}

private extension View {
    func adoptStaggeredEntrance(
        index: Int,
        baseDelay: Double = 0.04,
        step: Double = 0.035,
        scaleFrom: CGFloat = 0.985,
        yOffset: CGFloat = 14
    ) -> some View {
        modifier(
            AdoptStaggeredEntranceModifier(
                index: index,
                baseDelay: baseDelay,
                step: step,
                scaleFrom: scaleFrom,
                yOffset: yOffset
            )
        )
    }
}

// Keep a single source of view order when content reflows on iOS 15.
private struct AdoptAdaptiveLine<Content: View>: View {
    let stacked: Bool
    let spacing: CGFloat
    private let content: Content

    init(stacked: Bool, spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.stacked = stacked
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: spacing) { content }
        } else {
            HStack(alignment: .center, spacing: spacing) { content }
        }
    }
}

private func adoptBrowseValue(_ raw: String) -> String {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    switch value.lowercased() {
    case "-", "—", "unknown", "unspecified", "not_specified", "null": return ""
    default: return value
    }
}

private func adoptBrowseBreed(_ pet: AdoptPetModel) -> String {
    let breed = adoptBrowseValue(pet.mBreedName)
    return breed.isEmpty ? adoptBrowseValue(pet.mKindName) : breed
}

private func adoptBrowseFacts(_ pet: AdoptPetModel) -> String {
    [adoptBrowseBreed(pet), PPAdoptFormattedAge(months: pet.ageMonths), adoptBrowseValue(PPAdoptGenderLabel(pet.gender))]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
}

private struct AdoptPageControl: View {
    @ObservedObject var store: AdoptPetListStore

    var body: some View {
        if store.isLoadingMore {
            ProgressView()
                .frame(minWidth: 52, minHeight: 52)
                .accessibilityLabel(PPAdoptLang("adopt_list_loading"))
        } else if store.hasMore {
            Button { store.requestNextPage() } label: {
                Text(PPAdoptLang(store.errorMessage == nil ? "adopt_browse_more" : "Retry"))
                    .font(AdoptFont.bold(16, relativeTo: .body))
                    .foregroundStyle(Color.ppAdoptionInk)
                    .padding(.horizontal, PPSpace.sm)
                    .frame(minHeight: 44)
            }
            .buttonStyle(AdoptPressStyle())
        }
    }
}

private struct AdoptPortrait: View {
    let pet: AdoptPetModel
    let small: Bool

    var body: some View {
        Color.ppSecondarySurface.overlay {
            if adoptPetCoverSource(pet) != nil {
                AdoptPetMediaView(pet: pet)
            } else {
                ZStack(alignment: .top) {
                    PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
                    if !small {
                        Text(PPAdoptLang("adopt_detail_media_unavailable"))
                            .font(AdoptFont.medium(13, relativeTo: .caption))
                            .foregroundStyle(Color("PPPeekabooInitial"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, PPSpace.md)
                            .padding(.vertical, 6)
                            .background(Color.ppSurface.opacity(0.84), in: Capsule())
                            .padding(.top, PPSpace.md)
                            .lineLimit(2)
                    }
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}


// MARK: - iPad Dedicated Architecture (Adaptive 2-Pane Studio)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetList_iPad: View {
    let onApplications: () -> Void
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
                    onApplications: onApplications,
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
                .disabled(store.discoveryPaused)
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
    let onApplications: () -> Void
    @ObservedObject var store: AdoptPetListStore
    var searchIsFocused: FocusState<Bool>.Binding
    var onAddPet: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PPSpace.xl) {
                AdoptApplicationsLink {
                    searchIsFocused.wrappedValue = false
                    onApplications()
                }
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
                    if store.isFiltering || (store.isLoading && store.pets.isEmpty) {
                        AdoptPetSkeletonView()
                            .padding(.horizontal, PPSpace.xl)
                    } else if store.discoveryPaused {
                        AdoptPetStatePanel(
                            symbol: "clock", tint: .ppAdoptionInk,
                            title: PPAdoptLang("adopt_browse_unavailable"),
                            message: PPAdoptLang("community_unavailable_message"),
                            primaryTitle: PPAdoptLang("Retry"), primarySymbol: "arrow.clockwise",
                            primaryAction: { store.requestRefresh() }
                        )
                    } else if (store.isOffline || store.errorMessage != nil) && (store.pets.isEmpty || store.hasUnresolvedFilters) {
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
                    } else if store.filteredPets.isEmpty && store.hasMore {
                        AdoptPageControl(store: store)
                    } else if store.pets.isEmpty && !store.hasActiveFilters {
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
                        if store.hasMore { AdoptPageControl(store: store) }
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
                    AdoptPetCompanionCard(pet: pet)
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
// MARK: - Portrait, metadata and public listing context

private struct AdoptPetLeadCard: View {
    let pet: AdoptPetModel
    let pets: [AdoptPetModel]
    let cached: Bool
    let namespace: Namespace.ID
    let onSelect: (AdoptPetModel) -> Void
    let onOpen: (AdoptPetModel) -> Void

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var vertical
    @State private var expandedID: String?

    private var selection: Binding<String> {
        Binding(get: { pet.documentID }, set: { id in
            if let newPet = pets.first(where: { $0.documentID == id }) { onSelect(newPet) }
        })
    }

    private var location: String { adoptBrowseValue(pet.mCityName) }

    private var sourceName: String {
        let organization = pet.organizationName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !organization.isEmpty { return organization }
        if pet.organizationVerified { return PPAdoptLang("community_verified_organization") }
        if !pet.organizationID.isEmpty || pet.organizationProtocol > 0 { return PPAdoptLang("community_org_identity") }
        return pet.ownerDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Color.clear
                .aspectRatio(vertical == .compact ? 2.5 : 1.56, contentMode: .fit)
                .overlay {
                    if reduceMotion || pets.count == 1 {
                        cover(pet)
                    } else {
                        TabView(selection: selection) {
                            ForEach(pets, id: \.documentID) { model in
                                cover(model).tag(model.documentID)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
                .matchedGeometryEffect(id: "adopt.portrait.\(pet.documentID)", in: namespace)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(cardAccessibilityLabel(for: pet, cached: cached))
                .accessibilityHint(PPAdoptLang("adopt_list_open_profile_hint"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { direction in
                    guard let index = pets.firstIndex(where: { $0.documentID == pet.documentID }) else { return }
                    let next = index + (direction == .increment ? 1 : -1)
                    if pets.indices.contains(next) { onSelect(pets[next]) }
                }
                .accessibilityAction { onOpen(pet) }

            VStack(alignment: .leading, spacing: PPSpace.xs) {
                AdoptAdaptiveLine(stacked: type >= .xxxLarge, spacing: PPSpace.sm) {
                    Text(adoptPetTitle(pet))
                        .font(AdoptFont.bold(31, relativeTo: .largeTitle))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    if cached {
                        Text(PPAdoptLang("adopt_browse_cached"))
                            .font(AdoptFont.bold(14, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppTextSecondary)
                    } else if pet.visibility == 0 {
                        HStack(spacing: PPSpace.xs) {
                            Circle().fill(Color.ppSuccess).frame(width: 7, height: 7).accessibilityHidden(true)
                            Text(PPAdoptLang("adopt_detail_available_now"))
                                .font(AdoptFont.bold(14, relativeTo: .subheadline))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                        .layoutPriority(1)
                    }
                }
                let facts = adoptBrowseFacts(pet)
                if !facts.isEmpty {
                    Text(facts)
                        .font(AdoptFont.medium(18, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !location.isEmpty {
                    HStack(spacing: PPSpace.xs) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 14, weight: .medium))
                            .accessibilityHidden(true)
                        Text(location).font(AdoptFont.medium(16, relativeTo: .subheadline))
                    }
                    .foregroundStyle(Color.ppTextSecondary)
                }
                if pet.organizationVerified {
                    Label(sourceName, systemImage: "checkmark.seal.fill")
                        .font(AdoptFont.medium(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityLabel(PPAdoptLang("community_verified_organization") + " · " + sourceName)
                }
                let story = pet.details.trimmingCharacters(in: .whitespacesAndNewlines)
                if !story.isEmpty || (!sourceName.isEmpty && !pet.organizationVerified) {
                    DisclosureGroup(isExpanded: Binding(
                        get: { expandedID == pet.documentID },
                        set: { expandedID = $0 ? pet.documentID : nil }
                    )) {
                        VStack(alignment: .leading, spacing: PPSpace.xs) {
                            if !story.isEmpty { Text(story).fixedSize(horizontal: false, vertical: true) }
                            if !sourceName.isEmpty && !pet.organizationVerified { Text(sourceName) }
                        }
                        .font(AdoptFont.medium(16, relativeTo: .body))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } label: {
                        Text(PPAdoptLang("adopt_browse_note"))
                            .font(AdoptFont.bold(15, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppAdoptionInk)
                            .frame(minHeight: 44)
                    }
                    .transaction { if reduceMotion { $0.disablesAnimations = true } }
                } else if pets.count > 1 && type < .xxxLarge && vertical != .compact {
                    // Keep the actions in place across short portraits with or without a note.
                    Color.clear.frame(height: 44).accessibilityHidden(true)
                }
            }
            .id(pet.documentID)
            .transition(reduceMotion ? .identity : .opacity)
        }
    }

    private func cover(_ model: AdoptPetModel) -> some View {
        Button { onOpen(model) } label: {
            AdoptPortrait(pet: model, small: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(AdoptPressStyle(pressedScale: 0.992))
    }
}


// MARK: - Components: Companion Pet Card
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetCompanionCard: View {
    let pet: AdoptPetModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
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

}

// MARK: - Shared portrait image loader
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetMediaView: View {
    let pet: AdoptPetModel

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
                        usesPetFocus: true,
                        usesPeekabooFailurePlaceholder: true
                    )
                } else {
                    PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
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

            TextField(PPAdoptLang(embeddedInDeck ? "adopt_browse_search" : "search"), text: $searchText)
                .accessibilityLabel(PPAdoptLang("search"))
                .font(embeddedInDeck ? AdoptFont.medium(17) : AdoptFont.regular(15))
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
        .frame(minHeight: 46)
        .background(
            embeddedInDeck ? Color.ppSecondarySurface : Color.ppSurface,
            in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .strokeBorder(
                    isFocused.wrappedValue
                        ? Color.ppAdoptionPrimary
                        : (embeddedInDeck && colorSchemeContrast != .increased ? Color.clear : Color.ppBorder.opacity(0.7)),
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
    var body: some View {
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
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, PPSpace.xl)
                .padding(.vertical, 10)
                .frame(minHeight: 48)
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
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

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
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(AdoptPressStyle())
                .accessibilityLabel(PPAdoptLang("Retry"))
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

private func cardAccessibilityLabel(for pet: AdoptPetModel, cached: Bool = false) -> String {
    var parts = [adoptPetTitle(pet)]
    if cached {
        parts.append(PPAdoptLang("adopt_browse_cached"))
    } else if pet.visibility == 0 {
        parts.append(PPAdoptLang("adopt_detail_available_now"))
    }
    if adoptPetCoverSource(pet) == nil {
        parts.append(PPAdoptLang("adopt_detail_media_unavailable"))
    }
    let subtitle = adoptPetSubtitle(pet)
    if subtitle != PPAdoptLang("adopt_list_profile_fallback") {
        parts.append(subtitle)
    }
    parts.append(contentsOf: adoptPetFacts(pet).map { adoptBrowseValue($0.title) }.filter { !$0.isEmpty })
    return parts.joined(separator: ", ")
}
