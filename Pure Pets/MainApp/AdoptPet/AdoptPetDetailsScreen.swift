//
//  AdoptPetDetailsScreen.swift
//  Pure Pets
//
//  Category-defining Adoption Pet Details Experience.
//  First-Principles Redesign: Dedicated iPhone and iPad architectures,
//  exclusive Beiruti brand typography, 6-state resilience, and ADA-caliber craft.
//

import SwiftUI
import UIKit
import Kingfisher
 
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

private struct AdoptDetailsPressStyle: ButtonStyle {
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

struct AdoptPetDetailsScreen: View {
    @StateObject private var store: AdoptPetDetailsStore

    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var hostViewControllerProvider: () -> UIViewController?

    @State private var currentImageIndex = 0
    @State private var hasAppeared = false

    init(
        pet: AdoptPetModel,
        isOwner: Bool = false,
        hostViewControllerProvider: @escaping () -> UIViewController?
    ) {
        _store = StateObject(
            wrappedValue: AdoptPetDetailsStore(pet: pet, isOwner: isOwner)
        )
        self.hostViewControllerProvider = hostViewControllerProvider
    }

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    private var shouldUsePadArchitecture: Bool {
        isPad && horizontalSizeClass != .compact
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.ppBackground
                .ignoresSafeArea()

            if store.checkingListing || store.listingFailure != nil {
                VStack(spacing: 16) {
                    Button(PPAdoptLang("Back"), action: handleClose)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    if store.checkingListing {
                        ProgressView(PPAdoptLang("community_loading_title"))
                    } else if let failure = store.listingFailure {
                        Text(PPAdoptLang("community_org_pet_unavailable"))
                            .font(AdoptFont.bold(21, relativeTo: .title2))
                            .accessibilityAddTraits(.isHeader)
                        Text(failure).foregroundStyle(Color.ppTextSecondary)
                        Button(PPAdoptLang(store.currentApplicationID == nil ? "adopt_inbox_title" : "adopt_inbox_open")) {
                            guard let source = hostViewControllerProvider() else { return }
                            if let id = store.currentApplicationID, let viewer = PPCommunityService.customerUID {
                                PPAdoptionApplicationsController.push(from: source, viewer: viewer, id: id)
                            } else { PPAdoptionApplicationsController.open(from: source) }
                        }
                        .frame(minHeight: 44)
                        Button(PPAdoptLang("Retry")) { Task { await store.refreshOrganization() } }
                            .frame(minHeight: 44)
                    }
                }
                .padding(PPSpace.screenMargin)
            } else if shouldUsePadArchitecture {
                AdoptPetDetails_iPad(
                    store: store,
                    currentImageIndex: $currentImageIndex,
                    hostViewControllerProvider: hostViewControllerProvider,
                    onClose: handleClose,
                    onReport: beginReport
                )
            } else {
                AdoptPetDetails_iPhone(
                    store: store,
                    currentImageIndex: $currentImageIndex,
                    hostViewControllerProvider: hostViewControllerProvider,
                    onClose: handleClose,
                    onReport: beginReport
                )
            }
        }
        .tint(Color.ppAdoptionInk)
        .navigationBarHidden(true)
        .onAppear(perform: beginEntrance)
        .task { await store.refreshOrganization() }
        .task { await store.checkApplicationReference() }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            store.forgetApplicationReference()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            guard !store.openingApplication, hostViewControllerProvider()?.viewIfLoaded?.window != nil else { return }
            Task { await store.refreshOrganization() }
            Task { await store.checkApplicationReference() }
        }
        .onChange(of: store.pet.version) { _ in currentImageIndex = 0 }
        .alert(PPAdoptLang("community_error_title"), isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button(PPAdoptLang("Close"), role: .cancel) {}
        } message: { Text(store.errorMessage ?? "") }
    }

    private func beginEntrance() {
        guard !hasAppeared else { return }
        guard !reduceMotion else {
            hasAppeared = true
            return
        }
        withAnimation(.easeOut(duration: 0.30)) {
            hasAppeared = true
        }
    }

    private func handleClose() {
        if let viewController = hostViewControllerProvider() {
            if let navigationController = viewController.navigationController,
               navigationController.viewControllers.first != viewController {
                navigationController.popViewController(animated: true)
            } else {
                viewController.dismiss(animated: true)
            }
        } else {
            presentationMode.wrappedValue.dismiss()
        }
    }

    private func beginReport() {
        guard UserManager.shared().isUserLoggedIn() else {
            UserManager.showPromptOnTopController()
            return
        }
        let host = hostViewControllerProvider() ?? AppManager.sharedInstance().topViewController()
        PPAlertHelper.showTextField(
            in: host,
            title: PPAdoptLang("adopt_detail_report_title"),
            subtitle: PPAdoptLang("adopt_detail_report_explanation"),
            placeholder: PPAdoptLang("adopt_detail_report_prompt"),
            initialText: nil,
            confirmText: PPAdoptLang("adopt_detail_report_submit"),
            cancelText: PPAdoptLang("Cancel")
        ) { text, didConfirm in
            guard didConfirm, let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
            self.store.reportPet(reason: text) { result in
                switch result {
                case .success:
                    AdoptHaptics.success()
                    PPAlertHelper.showSuccess(
                        in: host,
                        title: PPAdoptLang("adopt_detail_report_success_title"),
                        subtitle: PPAdoptLang("adopt_detail_report_success_message")
                    )
                case .failure:
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    PPAlertHelper.showError(
                        in: host,
                        title: PPAdoptLang("adopt_detail_report_failed_title"),
                        subtitle: PPAdoptLang("adopt_detail_report_failed_message")
                    )
                }
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - iPhone Dedicated Architecture
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetDetails_iPhone: View {
    @ObservedObject var store: AdoptPetDetailsStore
    @Binding var currentImageIndex: Int
    var hostViewControllerProvider: () -> UIViewController?
    var onClose: () -> Void
    var onReport: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        VStack(spacing: 0) {
            topFloatingBar
                .background(Color.ppBackground)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    omegaGallery
                    VStack(alignment: .leading, spacing: 20) {
                        profileIdentityCard
                        factsSection
                        storySection
                        ownerSection
                        trustStandardsCard
                        if !store.isOwner {
                            reportButton
                        }
                    }
                    .padding(.horizontal, PPSpace.screenMargin)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomContactDock
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
    }

    private var heroHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 280 : 320
    }

    private var omegaGallery: some View {
        heroGallerySection
            .frame(maxWidth: .infinity)
            .frame(height: heroHeight)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.top, 8)
    }

    private var galleryImages: [AdoptionGalleryImage] {
        store.pet.imageURLs
            .compactMap { URL(string: $0) }
            .enumerated()
            .map { offset, url in
                AdoptionGalleryImage(id: "\(offset)-\(url.absoluteString)", ordinal: offset, url: url)
            }
    }

    // MARK: - Hero Gallery Section

    private var heroGallerySection: some View {
        ZStack(alignment: .bottom) {
            if !galleryImages.isEmpty {
                TabView(selection: $currentImageIndex) {
                    ForEach(galleryImages) { image in
                        AdoptPetRemoteImageView(url: image.url, allowsRetry: true)
                            .tag(image.ordinal)
                    }
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            } else {
                AdoptPetStudioArtworkFallback()
            }

            // Scrim Gradient
            LinearGradient(
                colors: [.clear, .black.opacity(colorScheme == .dark ? 0.65 : 0.42)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            // Only show observable gallery position, never unconditional availability.
            if galleryImages.count > 1 {
                HStack {
                    Spacer()
                    Label("\(min(currentImageIndex + 1, galleryImages.count)) / \(galleryImages.count)", systemImage: "photo.stack")
                        .font(AdoptFont.medium(13, relativeTo: .caption))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .padding(16)
            }
        }
    }

    // MARK: - Top Floating Glass Bar

    private var topFloatingBar: some View {
        HStack(spacing: 9) {
            sovereignDetailAction(symbol: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left",
                                  label: PPAdoptLang("Close")) {
                AdoptHaptics.impactLight()
                onClose()
            }
            Text(PPAdoptLang("adopt_detail_eyebrow"))
                .font(AdoptFont.bold(21, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            sovereignDetailAction(symbol: "square.and.arrow.up", label: PPAdoptLang("community_sov11_share")) {
                AdoptHaptics.impactLight()
                store.sharePet(from: hostViewControllerProvider())
            }
            sovereignDetailAction(symbol: store.isFavorited ? "heart.fill" : "heart",
                                  label: PPAdoptLang(store.isFavorited ? "community_sov11_remove_saved" : "community_sov11_save"),
                                  selected: store.isFavorited) {
                AdoptHaptics.impactMedium()
                store.toggleFavorite()
            }
            .disabled(store.favoritePending)
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, 8)
    }

    private func sovereignDetailAction(symbol: String, label: String, selected: Bool = false,
                                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(selected ? Color.ppAdoptionInk : Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.45), lineWidth: 0.75))
        }
        .buttonStyle(AdoptDetailsPressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Profile Identity Card

    private var profileIdentityCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(store.pet.name.isEmpty ? PPAdoptLang("AdoptPet") : store.pet.name)
                .font(AdoptFont.bold(38, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            let metadata = [store.pet.mBreedName, store.pet.mKindName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0 != "-" }
                .joined(separator: " • ")
            if !metadata.isEmpty {
                Text(metadata)
                    .font(AdoptFont.medium(19, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Label(store.pet.mCityName.isEmpty ? PPAdoptLang("Location") : store.pet.mCityName,
                  systemImage: "mappin.and.ellipse")
                .font(AdoptFont.medium(15, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
            Divider().padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Compact information dossier
    private var factsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(title: PPAdoptLang("adopt_detail_section_facts"),
                          subtitle: PPAdoptLang("adopt_detail_facts_caption"), symbol: "list.bullet.rectangle")
            let facts = resolvedFacts(for: store.pet)
            let columns = dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible(), alignment: .leading)]
                : [GridItem(.adaptive(minimum: 142), spacing: 12, alignment: .leading)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(facts) { fact in
                    omegaFactTile(fact)
                }
            }
        }
    }

    private func omegaFactTile(_ fact: AdoptionDetailFact) -> some View {
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: fact.symbol)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Color.ppAdoptionInk)
                            .frame(width: 34, height: 34)
                            .background(Color.ppAdoptionPrimary.opacity(0.10),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(fact.title)
                                .font(AdoptFont.regular(13, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextSecondary)
                            Text(fact.value)
                                .font(AdoptFont.bold(17, relativeTo: .body))
                                .foregroundStyle(Color.ppTextPrimary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .padding(12)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.ppBorder, lineWidth: 0.75))
    }

    // MARK: - Story Section

    private var storySection: some View {
        let details = store.pet.details.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: PPSpace.md) {
            sectionHeader(
                title: PPAdoptLang("adopt_detail_story_title"),
                subtitle: "",
                symbol: "quote.bubble.fill"
            )

            HStack(alignment: .top, spacing: PPSpace.md) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.ppAdoptionPrimary)
                    .frame(width: 3.5)

                Text(details.isEmpty ? PPAdoptLang("adopt_detail_no_details") : details)
                    .font(AdoptFont.regular(18, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(PPSpace.lg)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
            }
        }
    }

    // MARK: - Listing Owner Section

    private var ownerSection: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            sectionHeader(
                title: PPAdoptLang("adopt_detail_owner_title"),
                subtitle: PPAdoptLang("community_adoption_owner_privacy"),
                symbol: "person.crop.circle.fill"
            )

            HStack(spacing: PPSpace.md) {
                // Owner Avatar
                if store.pet.organizationVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.green)
                        .frame(width: 52, height: 52)
                        .background(Color.green.opacity(0.12), in: Circle())
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.ppTextTertiary)
                        .frame(width: 52, height: 52)
                        .background(Color.ppSecondarySurface, in: Circle())
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(publicOwnerName)
                        .font(AdoptFont.bold(17, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)

                    HStack(spacing: 4) {
                        Circle().fill(store.pet.organizationVerified ? Color.green : Color.ppTextTertiary).frame(width: 6, height: 6)
                        Text(PPAdoptLang(store.pet.organizationVerified ? "community_verified_organization" : "community_private_contact_notice"))
                            .font(AdoptFont.medium(12, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }

                Spacer()
            }
            .padding(PPSpace.base)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
            }
        }
    }

    // MARK: - Trust & Safety Standards Card

    private var trustStandardsCard: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.ppAdoptionInk)
                Text(PPAdoptLang("community_adoption_safety_title"))
                    .font(AdoptFont.bold(19, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            VStack(alignment: .leading, spacing: 6) {
                trustItem(text: PPAdoptLang("community_adoption_safety_free"))
                trustItem(text: PPAdoptLang("community_adoption_safety_health"))
                trustItem(text: PPAdoptLang("community_adoption_safety_meeting"))
            }
        }
        .padding(PPSpace.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(Color.ppAdoptionPrimary.opacity(0.2), lineWidth: 0.8)
        }
    }

    private func trustItem(text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.ppAdoptionInk)
                .padding(.top, 2)
            Text(text)
                .font(AdoptFont.regular(15, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .lineSpacing(2)
        }
    }

    // MARK: - Report Button

    private var reportButton: some View {
        Button(action: {
            AdoptHaptics.impactLight()
            onReport()
        }) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.system(size: 13, weight: .semibold))
                Text(PPAdoptLang("adopt_detail_report_action"))
                    .font(AdoptFont.medium(13, relativeTo: .caption))
                Spacer()
                Image(systemName: layoutDirection == .rightToLeft ? "chevron.left" : "chevron.right")
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(Color.ppTextSecondary)
            .frame(minHeight: 44)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, 12)
        }
        .buttonStyle(AdoptDetailsPressStyle())
    }

    // MARK: - Bottom Contact Decision Dock

    private var bottomContactDock: some View {
        VStack(spacing: 8) {
            Button(action: {
                AdoptHaptics.impactMedium()
                store.presentApplication(from: hostViewControllerProvider())
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 16, weight: .semibold))
                    Text(PPAdoptLang(store.applicationButtonTitle))
                        .font(AdoptFont.bold(19, relativeTo: .headline))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.white)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.ppAdoptionPrimary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(AdoptDetailsPressStyle())
            .disabled(!store.isApplicationAvailable)
            Label(PPAdoptLang("community_private_contact_notice"), systemImage: "lock.shield")
                .font(AdoptFont.medium(13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, 10)
        .background(Color.ppElevatedSurface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }

    private var publicOwnerName: String {
        if !store.pet.organizationName.isEmpty { return store.pet.organizationName }
        if store.isOrganizationListing { return PPAdoptLang("community_org_identity") }
        if !store.pet.ownerDisplayName.isEmpty { return store.pet.ownerDisplayName }
        return PPAdoptLang("adopt_detail_owner_fallback")
    }

    private func sectionHeader(title: String, subtitle: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.ppAdoptionInk)
                Text(title)
                    .font(AdoptFont.bold(17, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
            }
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(AdoptFont.regular(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - iPad Dedicated Architecture (2-Column Studio Stage)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetDetails_iPad: View {
    @ObservedObject var store: AdoptPetDetailsStore
    @Binding var currentImageIndex: Int
    var hostViewControllerProvider: () -> UIViewController?
    var onClose: () -> Void
    var onReport: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var publicOwnerName: String {
        if !store.pet.organizationName.isEmpty { return store.pet.organizationName }
        if store.isOrganizationListing { return PPAdoptLang("community_org_identity") }
        if !store.pet.ownerDisplayName.isEmpty { return store.pet.ownerDisplayName }
        return PPAdoptLang("adopt_detail_owner_fallback")
    }

    var body: some View {
        VStack(spacing: 0) {
            // iPad Navigation Top Bar
            ipadTopBar

            HStack(alignment: .top, spacing: 0) {
                // Left Column: Photography Studio Stage (48% width)
                ipadPhotographyStage
                    .frame(maxWidth: .infinity)
                    .background(Color.ppSecondarySurface)
                    .overlay(alignment: layoutDirection == .rightToLeft ? .leading : .trailing) {
                        Rectangle().fill(Color.ppSeparator.opacity(0.6)).frame(width: 0.8)
                    }

                // Right Column: Profile Narrative & Actions (52% width)
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PPSpace.xl) {
                        ipadProfileHeader

                        ipadFactsGrid

                        ipadStoryCard

                        ipadOwnerCard

                        ipadTrustChecklist

                        if !store.isOwner {
                            Button(action: onReport) {
                                Label(PPAdoptLang("adopt_detail_report_action"), systemImage: "exclamationmark.bubble")
                                    .font(AdoptFont.medium(13, relativeTo: .caption))
                                    .foregroundStyle(Color.ppTextTertiary)
                            }
                            .buttonStyle(AdoptDetailsPressStyle())
                        }

                        Spacer(minLength: 40)
                    }
                    .padding(PPSpace.xl)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var ipadTopBar: some View {
        HStack(spacing: PPSpace.md) {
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
                .background(Color.ppSurface, in: Capsule())
                .overlay { Capsule().strokeBorder(Color.ppBorder.opacity(0.8), lineWidth: 0.8) }
            }
            .buttonStyle(AdoptDetailsPressStyle())
            .keyboardShortcut(.cancelAction)

            Spacer()

            HStack(spacing: PPSpace.sm) {
                Button(action: {
                    AdoptHaptics.impactLight()
                    store.sharePet(from: hostViewControllerProvider())
                }) {
                    Label(PPAdoptLang("Share"), systemImage: "square.and.arrow.up")
                        .font(AdoptFont.bold(14, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .padding(.horizontal, PPSpace.md)
                        .frame(height: 40)
                        .background(Color.ppSurface, in: Capsule())
                        .overlay { Capsule().strokeBorder(Color.ppBorder.opacity(0.8), lineWidth: 0.8) }
                }
                .buttonStyle(AdoptDetailsPressStyle())

                Button(action: {
                    AdoptHaptics.impactMedium()
                    store.toggleFavorite()
                }) {
                    Image(systemName: store.isFavorited ? "heart.fill" : "heart")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(store.isFavorited ? Color.ppAdoptionInk : Color.ppTextPrimary)
                        .frame(width: 40, height: 40)
                        .background(Color.ppSurface, in: Circle())
                        .overlay {
                            Circle().strokeBorder(
                                store.isFavorited ? Color.ppAdoptionPrimary.opacity(0.6) : Color.ppBorder.opacity(0.8),
                                lineWidth: 0.8
                            )
                        }
                }
                .buttonStyle(AdoptDetailsPressStyle())
                .disabled(store.favoritePending)
            }
        }
        .padding(.horizontal, PPSpace.xl)
        .padding(.top, PPSpace.md)
        .padding(.bottom, PPSpace.sm)
        .background(Color.ppElevatedSurface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.ppSeparator.opacity(0.6)).frame(height: 0.8)
        }
    }

    private var galleryImages: [AdoptionGalleryImage] {
        store.pet.imageURLs
            .compactMap { URL(string: $0) }
            .enumerated()
            .map { offset, url in
                AdoptionGalleryImage(id: "\(offset)-\(url.absoluteString)", ordinal: offset, url: url)
            }
    }

    private var ipadPhotographyStage: some View {
        VStack(spacing: PPSpace.md) {
            // Main Theater
            ZStack(alignment: .bottom) {
                if !galleryImages.isEmpty {
                    TabView(selection: $currentImageIndex) {
                        ForEach(galleryImages) { image in
                            AdoptPetRemoteImageView(url: image.url, allowsRetry: true)
                                .tag(image.ordinal)
                        }
                    }
                    .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                } else {
                    AdoptPetStudioArtworkFallback()
                }

                // Floating Availability Pill
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(Color.green).frame(width: 8, height: 8)
                        Text(PPAdoptLang("adopt_detail_available_now"))
                            .font(AdoptFont.bold(13, relativeTo: .caption))
                            .foregroundStyle(Color.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.45), in: Capsule())

                    Spacer()
                }
                .padding(PPSpace.lg)
            }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.hero, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
            }
            .padding(.horizontal, PPSpace.xl)
            .padding(.top, PPSpace.lg)

            // Filmstrip Carousel (if multiple)
            if galleryImages.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PPSpace.sm) {
                        ForEach(galleryImages) { image in
                            Button(action: {
                                AdoptHaptics.selection()
                                currentImageIndex = image.ordinal
                            }) {
                                AdoptPetRemoteImageView(url: image.url)
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: PPCorner.small))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: PPCorner.small)
                                            .strokeBorder(
                                                image.ordinal == currentImageIndex ? Color.ppAdoptionPrimary : Color.clear,
                                                lineWidth: 2
                                            )
                                    }
                            }
                            .buttonStyle(AdoptDetailsPressStyle())
                        }
                    }
                    .padding(.horizontal, PPSpace.xl)
                }
            }

            Spacer(minLength: PPSpace.xl)
        }
    }

    private var ipadProfileHeader: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack {
                Text(PPAdoptLang("adopt_detail_eyebrow"))
                    .font(AdoptFont.bold(12, relativeTo: .caption))
                    .foregroundStyle(Color.ppAdoptionInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.ppAdoptionPrimary.opacity(0.12), in: Capsule())

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ppAdoptionInk)
                    Text(store.pet.mCityName.isEmpty ? PPAdoptLang("Location") : store.pet.mCityName)
                        .font(AdoptFont.medium(14, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            Text(store.pet.name.isEmpty ? PPAdoptLang("AdoptPet") : store.pet.name)
                .font(AdoptFont.bold(34, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)

            let metadata = [store.pet.mBreedName, store.pet.mKindName]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0 != "-" }
                .joined(separator: " • ")

            if !metadata.isEmpty {
                Text(metadata)
                    .font(AdoptFont.medium(16, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
    }

    private var ipadFactsGrid: some View {
        let facts = resolvedFacts(for: store.pet)
        return LazyVGrid(
            columns: [GridItem(.flexible(), spacing: PPSpace.md), GridItem(.flexible(), spacing: PPSpace.md)],
            spacing: PPSpace.md
        ) {
            ForEach(facts) { fact in
                HStack(spacing: PPSpace.md) {
                    Image(systemName: fact.symbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.ppAdoptionInk)
                        .frame(width: 42, height: 42)
                        .background(Color.ppAdoptionPrimary.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(fact.title)
                            .font(AdoptFont.regular(12, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)

                        Text(fact.value)
                            .font(AdoptFont.bold(16, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                    }
                    Spacer()
                }
                .padding(PPSpace.md)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                        .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
                }
            }
        }
    }

    private var ipadStoryCard: some View {
        let details = store.pet.details.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(spacing: 6) {
                Image(systemName: "quote.bubble.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.ppAdoptionInk)
                Text(PPAdoptLang("adopt_detail_story_title"))
                    .font(AdoptFont.bold(18, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            Text(details.isEmpty ? PPAdoptLang("adopt_detail_no_details") : details)
                .font(AdoptFont.regular(16, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(PPSpace.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                        .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
                }
        }
    }

    private var ipadOwnerCard: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(spacing: PPSpace.md) {
                if store.pet.organizationVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(Color.green)
                        .frame(width: 58, height: 58)
                        .background(Color.green.opacity(0.12), in: Circle())
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.ppTextTertiary)
                        .frame(width: 58, height: 58)
                        .background(Color.ppSecondarySurface, in: Circle())
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(publicOwnerName)
                        .font(AdoptFont.bold(19, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)

                    Text(PPAdoptLang(store.pet.organizationVerified ? "community_verified_organization" : "community_private_contact_notice"))
                        .font(AdoptFont.regular(13, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                }

                Spacer()

                HStack(spacing: PPSpace.sm) {
                    Button(action: {
                        AdoptHaptics.impactMedium()
                        store.presentApplication(from: hostViewControllerProvider())
                    }) {
                        Label(PPAdoptLang(store.applicationButtonTitle), systemImage: "doc.text.fill")
                            .font(AdoptFont.bold(14, relativeTo: .subheadline))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, PPSpace.lg)
                            .frame(height: 42)
                            .background(Color.ppAdoptionPrimary, in: RoundedRectangle(cornerRadius: PPCorner.small))
                    }
                    .buttonStyle(AdoptDetailsPressStyle())
                    .disabled(!store.isApplicationAvailable)
                }
            }
            .padding(PPSpace.lg)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                    .strokeBorder(Color.ppBorder.opacity(0.7), lineWidth: 0.8)
            }
        }
    }

    private var ipadTrustChecklist: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.ppAdoptionInk)
                Text(PPAdoptLang("community_adoption_safety_title"))
                    .font(AdoptFont.bold(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            HStack(spacing: PPSpace.lg) {
                trustItem(text: PPAdoptLang("community_adoption_safety_free"))
                trustItem(text: PPAdoptLang("community_adoption_safety_health"))
                trustItem(text: PPAdoptLang("community_adoption_safety_meeting"))
            }
        }
        .padding(PPSpace.base)
        .background(Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: PPCorner.card))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card).strokeBorder(Color.ppAdoptionPrimary.opacity(0.2), lineWidth: 0.8)
        }
    }

    private func trustItem(text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.ppAdoptionInk)
            Text(text)
                .font(AdoptFont.regular(12, relativeTo: .caption))
                .foregroundStyle(Color.ppTextSecondary)
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Illustrated Fallback Studio Artwork
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptPetStudioArtworkFallback: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.25 : 0.14),
                    Color.ppSecondarySurface
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.ppAdoptionPrimary.opacity(colorScheme == .dark ? 0.18 : 0.09))
                .frame(width: 180, height: 180)
                .blur(radius: 20)

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.ppSurface.opacity(0.9))
                        .frame(width: 76, height: 76)
                        .overlay {
                            Circle().strokeBorder(Color.ppAdoptionPrimary.opacity(0.28), lineWidth: 1)
                        }

                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(Color.ppAdoptionInk)
                }

                HStack(spacing: 5) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.ppAdoptionInk)
                    Text(PPAdoptLang("adopt_detail_available_now"))
                        .font(AdoptFont.medium(12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.ppSurface.opacity(0.8), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Remote Image View
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct AdoptPetRemoteImageView: View {
    let url: URL?
    let allowsRetry: Bool

    init(url: URL, allowsRetry: Bool = false) {
        self.url = url
        self.allowsRetry = allowsRetry
    }

    init(urlString: String?, allowsRetry: Bool = false) {
        if let urlString, let parsedURL = URL(string: urlString) {
            url = parsedURL
        } else {
            url = nil
        }
        self.allowsRetry = allowsRetry
    }

    @State private var loadedImage: UIImage?
    @State private var isLoading = false
    @State private var didFailToLoad = false
    @State private var activeRequestID = UUID()

    var body: some View {
        Group {
            if let loadedImage {
                PPPetAdTopAnchoredFillImage(
                    image: loadedImage,
                    verticalAnchor: 0.5,
                    ignoresTopSafeArea: false
                )
                .accessibilityHidden(true)
            } else if didFailToLoad || url == nil {
                if didFailToLoad && allowsRetry {
                    retryView
                } else {
                    placeholderView
                }
            } else {
                PPPeekabooMedia(kind: .photo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear(perform: loadImageIfNeeded)
        .onChange(of: url) { _ in
            loadedImage = nil
            isLoading = false
            didFailToLoad = false
            loadImageIfNeeded()
        }
    }

    private var placeholderView: some View {
        PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    private var retryView: some View {
        Button(action: retry) {
            ZStack(alignment: .top) {
                PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                    Text(PPAdoptLang("adopt_detail_media_retry"))
                        .font(AdoptFont.bold(13, relativeTo: .footnote))
                }
                .foregroundStyle(Color.ppTextPrimary)
                .padding(.horizontal, PPSpace.md)
                .padding(.vertical, 8)
                .background(Color.ppSurface.opacity(0.88), in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(Color.ppBorder.opacity(0.55), lineWidth: 0.75)
                }
                .padding(.top, PPSpace.md)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(AdoptDetailsPressStyle(pressedScale: 0.98))
        .accessibilityLabel(PPAdoptLang("adopt_detail_media_retry"))
    }

    private func loadImageIfNeeded() {
        guard let validURL = url else {
            didFailToLoad = true
            return
        }
        guard loadedImage == nil, !isLoading, !didFailToLoad else { return }

        let requestID = UUID()
        activeRequestID = requestID
        isLoading = true

        KingfisherManager.shared.retrieveImage(
            with: validURL,
            options: [
                .scaleFactor(UIScreen.main.scale),
                .cacheOriginalImage
            ]
        ) { result in
            DispatchQueue.main.async {
                guard activeRequestID == requestID else { return }
                isLoading = false
                switch result {
                case .success(let value):
                    loadedImage = value.image
                    didFailToLoad = false
                case .failure:
                    didFailToLoad = true
                }
            }
        }
    }

    private func retry() {
        loadedImage = nil
        isLoading = false
        didFailToLoad = false
        loadImageIfNeeded()
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Fact Helpers & Data Resolution
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct AdoptionDetailFact: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let value: String
}

private struct AdoptionGalleryImage: Identifiable {
    let id: String
    let ordinal: Int
    let url: URL
}

private func resolvedFacts(for pet: AdoptPetModel) -> [AdoptionDetailFact] {
    var facts: [AdoptionDetailFact] = []

    let gender = PPAdoptGenderLabel(pet.gender)
    if !gender.isEmpty {
        facts.append(
            AdoptionDetailFact(id: "gender", symbol: "figure.stand", title: PPAdoptLang("Gender"), value: gender)
        )
    }

    if pet.ageMonths > 0 {
        let ageString = PPAdoptFormattedAge(months: pet.ageMonths)
        facts.append(
            AdoptionDetailFact(id: "age", symbol: "calendar", title: PPAdoptLang("Age"), value: ageString)
        )
    }

    if !pet.mCityName.isEmpty && pet.mCityName != "-" {
        facts.append(
            AdoptionDetailFact(id: "city", symbol: "mappin.and.ellipse", title: PPAdoptLang("City"), value: pet.mCityName)
        )
    }

    let breed = pet.mBreedName
    if !breed.isEmpty && breed != "-" {
        facts.append(
            AdoptionDetailFact(id: "breed", symbol: "pawprint.fill", title: PPAdoptLang("Breed"), value: breed)
        )
    }

    return facts
}
