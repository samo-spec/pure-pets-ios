//
//  PPCommunityScreens.swift
//  Pure Pets
//
//  Customer Community gateway, Adoption applications, Missing/Found reports,
//  sightings, activity, safe messaging entry points, and responsive states.
//

import CoreLocation
import PhotosUI
import Security
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import FirebaseAuth

enum CommunityFont {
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

private enum CommunityPalette {
    static let adoption = Color.ppAdoptionInk
    static let adoptionAction = Color.ppAdoptionPrimary
    static let communityAction = Color.ppCarePrimaryAction
    static let missing = Color.orange
    static let found = Color.teal
    static let safe = Color.green
}

/// Community reports can contain sensitive identity and location details.
/// Pending report state therefore lives in the device-only Keychain rather
/// than UserDefaults; exact coordinates are never copied into application
/// preferences or analytics.
private enum CommunityDraftVault {
    private static let service = "com.purepets.community.pending-drafts.v1"

    static func dictionary(for account: String) -> [String: Any]? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = try? JSONSerialization.jsonObject(with: data),
              let dictionary = value as? [String: Any] else {
            return nil
        }
        return dictionary
    }

    static func save(_ value: [String: Any], for account: String) {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            return
        }
        let identity: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let attributesToUpdate: [CFString: Any] = [kSecValueData: data]
        let updateStatus = SecItemUpdate(identity as CFDictionary, attributesToUpdate as CFDictionary)
        // Do not delete a recoverable private draft before proving that a new
        // Keychain write can succeed. This matters when storage is transiently
        // unavailable or the device has just changed lock state.
        guard updateStatus == errSecItemNotFound else { return }
        var insert = identity
        insert[kSecValueData] = data
        insert[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(insert as CFDictionary, nil)
    }

    static func remove(_ account: String) {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct CommunityPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.975 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.88 : 1) : 0.48)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private func communityDictionary(_ value: Any?) -> [String: Any] {
    value as? [String: Any] ?? [:]
}

private func communityString(_ value: Any?, fallback: String = "") -> String {
    let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return string.isEmpty ? fallback : string
}

private func communityInt(_ value: Any?, fallback: Int = 0) -> Int {
    if let number = value as? NSNumber { return number.intValue }
    if let string = value as? String, let number = Int(string) { return number }
    return fallback
}

private func communityDouble(_ value: Any?, fallback: Double = 0) -> Double {
    if let number = value as? NSNumber { return number.doubleValue }
    if let number = value as? Double { return number }
    if let string = value as? String, let number = Double(string) { return number }
    return fallback
}

private func currentAuthenticatedUID() -> String {
    if let authUID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines), !authUID.isEmpty {
        return authUID
    }
    return communityString(UserManager.shared().currentUser?.id)
}

private func isUserCurrentlyLoggedIn() -> Bool {
    if UserManager.shared().isUserLoggedIn() { return true }
    if let auth = Auth.auth().currentUser, !auth.uid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return true
    }
    return false
}

private func communityCoordinate(from payload: [String: Any]) -> CLLocationCoordinate2D? {
    let location = communityDictionary(payload["location"])
    let latitude = communityDouble(location["latitude"], fallback: .nan)
    let longitude = communityDouble(location["longitude"], fallback: .nan)
    guard latitude.isFinite, longitude.isFinite,
          (-90...90).contains(latitude), (-180...180).contains(longitude) else {
        return nil
    }
    return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
}

/// Preserves server-issued asset order while dropping malformed or duplicate
/// identifiers. Ordering is part of the submit payload: the first item can be
/// used as the cover, and changing it on a network retry would change the
/// durable command fingerprint.
private func communityOrderedUniqueStrings(_ values: [String], maximum: Int) -> [String] {
    guard maximum > 0 else { return [] }
    var seen = Set<String>()
    var result: [String] = []
    for rawValue in values {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, seen.insert(value).inserted else { continue }
        result.append(value)
        if result.count == maximum { break }
    }
    return result
}

private func communityID(_ item: [String: Any]) -> String {
    communityString(item["id"] ?? item["listingId"] ?? item["caseId"] ?? item["reportId"] ?? item["applicationId"] ?? item["matchId"])
}

func communityTitle(_ item: [String: Any]) -> String {
    let pet = communityDictionary(item["pet"])
    let profile = communityDictionary(item["profile"])
    for candidate in [pet["name"], profile["name"], item["petName"], item["title"]] {
        let value = communityString(candidate)
        if !value.isEmpty { return value }
    }
    return PPAdoptLang("community_pet_fallback")
}

private func communityArea(_ item: [String: Any]) -> String {
    let area = communityDictionary(item["publicArea"] ?? item["area"] ?? item["location"])
    let values = [communityString(area["district"]), communityString(area["city"])]
        .filter { !$0.isEmpty }
    return values.isEmpty ? PPAdoptLang("community_location_private") : values.joined(separator: PPAdoptLang("community_separator"))
}

func communityStatus(_ item: [String: Any]) -> String {
    let status = communityString(item["status"]).lowercased()
    switch status {
    case "questions": return Language.isRTL() ? "بانتظار إجاباتك" : "Awaiting your answers"
    case "meet_and_greet": return Language.isRTL() ? "تم تحديد لقاء تعارف" : "Meet & greet scheduled"
    case "home_check": return Language.isRTL() ? "فحص المنزل مطلوب" : "Home check requested"
    case "handover": return Language.isRTL() ? "جارٍ تسليم الأليف" : "Handover in progress"
    case "not_selected": return PPAdoptLang("community_org_closed")
    case "unavailable":
        if item["matchClosed"] as? Bool == false || (communityInt(item["organizationProtocol"]) == 1 && item["matchClosed"] == nil) {
            return PPAdoptLang("community_case_other_match")
        }
        return PPAdoptLang("community_org_closed")
    case "listing_closed": return Language.isRTL() ? "أُغلق إعلان التبني" : "Listing closed"
    default:
        return status.isEmpty ? PPAdoptLang("community_status_unknown") : PPAdoptLang("community_status_\(status)")
    }
}

@MainActor
private final class CommunityGatewayStore: ObservableObject {
    @Published var configuration: PPCommunityConfiguration?
    @Published var loading = true
    @Published var errorMessage: String?

    func load() async {
        loading = true
        errorMessage = nil
        do {
            configuration = try await PPCommunityService.shared.configuration()
        } catch {
            errorMessage = error.localizedDescription
        }
        loading = false
    }
}

private struct CommunityNavigationHostKey: EnvironmentKey {
    static let defaultValue: () -> UIViewController? = { nil }
}

extension EnvironmentValues {
    var communityHost: () -> UIViewController? {
        get { self[CommunityNavigationHostKey.self] }
        set { self[CommunityNavigationHostKey.self] = newValue }
    }
}

struct PPCommunityGatewayScreen: View {
    @Environment(\.communityHost) private var applicationHost
    @StateObject private var store = CommunityGatewayStore()
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onSelectAdoption: (AdoptPetModel) -> Void
    let onCreateAdoption: () -> Void
    let onClose: () -> Void
    let initialRoute: String
    let initialApplicationID: String
    let initialRecipientUID: String

    @State private var opensInitialActivity = false
    @State private var initialRouteHandled = false
    @State private var opensAdoption = false
    @State private var presentedQuickForm: CommunityCaseKind? = nil
    @State private var showsQuickReportDialog = false

    init(
        onSelectAdoption: @escaping (AdoptPetModel) -> Void,
        onCreateAdoption: @escaping () -> Void,
        onClose: @escaping () -> Void,
        initialRoute: String = "",
        initialApplicationID: String = "",
        initialRecipientUID: String = ""
    ) {
        self.onSelectAdoption = onSelectAdoption
        self.onCreateAdoption = onCreateAdoption
        self.onClose = onClose
        self.initialRoute = initialRoute
        self.initialApplicationID = initialApplicationID
        self.initialRecipientUID = initialRecipientUID
    }

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass != .compact
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                content
            }
            .background {
                // Programmatic navigation destinations
                ZStack {
                    NavigationLink(
                        destination: CommunityActivityScreen(
                            messagingEnabled: store.configuration?.messagingEnabled ?? false,
                            initialApplicationID: initialApplicationID,
                            applicationRoute: initialRoute.lowercased() == "community/adoption/application",
                            initialRecipientUID: initialRecipientUID
                        ),
                        isActive: $opensInitialActivity
                    ) { EmptyView() }
                    .hidden()

                    NavigationLink(
                        destination: CommunityAdoptionDestination(onSelect: onSelectAdoption, onCreate: onCreateAdoption),
                        isActive: $opensAdoption
                    ) { EmptyView() }
                    .hidden()
                }
            }
            .navigationBarHidden(true)
            .sheet(item: $presentedQuickForm) { kind in
                CommunityCaseFormScreen(kind: kind) {
                    presentedQuickForm = nil
                    Task { await store.load() }
                }
            }
            .confirmationDialog(
                PPAdoptLang("community_quick_report_title"),
                isPresented: $showsQuickReportDialog,
                titleVisibility: .visible
            ) {
                if store.configuration?.missingPetsEnabled == true {
                    Button(PPAdoptLang("community_report_missing")) {
                        presentedQuickForm = .missing
                    }
                }
                if store.configuration?.foundPetReportsEnabled == true {
                    Button(PPAdoptLang("community_report_found")) {
                        presentedQuickForm = .found
                    }
                }
                Button(PPAdoptLang("Cancel"), role: .cancel) { }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onChange(of: store.loading) { loading in
            guard !loading, !initialRouteHandled, initialRoute.lowercased().hasPrefix("community/") else { return }
            initialRouteHandled = true
            opensInitialActivity = true
        }
        .task { await store.load() }
    }

    @ViewBuilder
    private var content: some View {
        if store.loading {
            CommunitySanctuaryLoadingView()
        } else if let error = store.errorMessage {
            CommunityStateView(
                symbol: "wifi.exclamationmark",
                title: PPAdoptLang("community_error_title"),
                message: error,
                actionTitle: PPAdoptLang("Retry"),
                action: { Task { await store.load() } }
            )
        } else if store.configuration?.communityEnabled != true || store.configuration?.rolloutAvailable != true {
            CommunityStateView(
                symbol: "clock.badge.checkmark",
                title: PPAdoptLang("community_unavailable_title"),
                message: PPAdoptLang("community_unavailable_message"),
                actionTitle: PPAdoptLang("Close"),
                action: onClose
            )
        } else {
            gateway
        }
    }

    // SOV11 — one welcoming story, a distinct recovery lane, and a personal workspace.
    private var gateway: some View {
        VStack(spacing: 0) {
            sovereignGatewayHeader
                .padding(.horizontal, isPad ? 32 : 18)
                .padding(.vertical, 8)
                .background(Color.ppBackground)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    sovereignAdoptionHero
                    if store.configuration?.missingPetsEnabled == true || store.configuration?.foundPetReportsEnabled == true {
                        sovereignReportPanel
                    }
                    Text(PPAdoptLang("community_sov11_your_space"))
                        .font(CommunityFont.bold(23, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 1) {
                        Button {
                            guard let host = applicationHost() else { return }
                            PPAdoptionApplicationsController.open(from: host)
                        } label: {
                            sovereignGatewayRow(symbol: "doc.text", tint: CommunityPalette.adoption,
                                title: PPAdoptLang("adopt_inbox_title"), message: PPAdoptLang("adopt_inbox_subtitle"))
                        }
                        .buttonStyle(CommunityPressStyle())
                        Divider().padding(.horizontal, 16)
                        NavigationLink {
                            CommunityActivityScreen(messagingEnabled: store.configuration?.messagingEnabled ?? false)
                        } label: {
                            sovereignGatewayRow(symbol: "clock.arrow.circlepath", tint: .blue,
                                title: PPAdoptLang("community_activity_title"), message: PPAdoptLang("community_activity_message"))
                        }
                        .buttonStyle(CommunityPressStyle())
                        Divider().padding(.horizontal, 16)
                        NavigationLink {
                            CommunitySavedScreen(sightingsEnabled: store.configuration?.sightingsEnabled ?? false,
                                                 onSelectAdoption: onSelectAdoption)
                        } label: {
                            sovereignGatewayRow(symbol: "bookmark", tint: .indigo,
                                title: PPAdoptLang("community_saved_title"), message: PPAdoptLang("community_saved_message"))
                        }
                        .buttonStyle(CommunityPressStyle())
                        if store.configuration?.organizationsEnabled == true {
                            Divider().padding(.horizontal, 16)
                            NavigationLink {
                                CommunityOrganizationsScreen(onSelectAdoption: onSelectAdoption, onCreateAdoption: onCreateAdoption)
                            } label: {
                                sovereignGatewayRow(symbol: "checkmark.seal", tint: CommunityPalette.safe,
                                    title: PPAdoptLang("community_organizations_title"), message: PPAdoptLang("community_organizations_message"))
                            }
                            .buttonStyle(CommunityPressStyle())
                        }
                    }
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    pillarsOfTrust
                }
                .frame(maxWidth: 850)
                .padding(.horizontal, isPad ? 32 : 18)
                .padding(.top, 10)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var sovereignGatewayHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onClose) {
                Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(CommunityPressStyle())
            .accessibilityLabel(PPAdoptLang("Close"))
            Text(PPAdoptLang("community_title"))
                .font(CommunityFont.bold(26, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Image(systemName: "pawprint")
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(CommunityPalette.adoption)
                .accessibilityHidden(true)
        }
    }

    private var sovereignAdoptionHero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(PPAdoptLang("community_hero_title"))
                        .font(CommunityFont.bold(32, relativeTo: .largeTitle))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(PPAdoptLang("community_subtitle"))
                        .font(CommunityFont.regular(16))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "heart.text.square")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(CommunityPalette.adoption)
                    .frame(width: 58, height: 58)
                    .background(CommunityPalette.adoption.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityHidden(true)
            }
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                opensAdoption = true
            } label: {
                HStack(spacing: 12) {
                    Text(PPAdoptLang("community_sov11_explore"))
                        .font(CommunityFont.bold(18, relativeTo: .headline))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward").font(.system(size: 16, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.white)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(Color.ppAdoptionPrimary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(CommunityPressStyle())
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .topLeading) {
            Capsule().fill(CommunityPalette.adoption).frame(width: 42, height: 4)
                .padding(.leading, 20).accessibilityHidden(true)
        }
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.ppBorder, lineWidth: 0.75))
    }

    @ViewBuilder
    private var sovereignReportPanel: some View {
        if let config = store.configuration, config.missingPetsEnabled || config.foundPetReportsEnabled {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "bolt.shield")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.orange)
                        .accessibilityHidden(true)
                    Text(PPAdoptLang("community_quick_report_title"))
                        .font(CommunityFont.bold(23, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                Text(PPAdoptLang("community_quick_report_prompt"))
                    .font(CommunityFont.regular(15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if store.configuration?.missingPetsEnabled == true {
                    Button { presentedQuickForm = .missing } label: {
                        sovereignReportAction(symbol: "pawprint.fill", title: PPAdoptLang("community_report_missing"), tint: .orange)
                    }
                    .buttonStyle(CommunityPressStyle())
                }
                if store.configuration?.foundPetReportsEnabled == true {
                    Button { presentedQuickForm = .found } label: {
                        sovereignReportAction(symbol: "hand.raised.fill", title: PPAdoptLang("community_report_found"), tint: .teal)
                    }
                    .buttonStyle(CommunityPressStyle())
                }
                NavigationLink {
                    CommunityLostFoundScreen(configuration: config)
                } label: {
                    HStack {
                        Text(PPAdoptLang("community_sov11_browse_reports"))
                            .font(CommunityFont.bold(16, relativeTo: .body))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: layoutDirection == .rightToLeft ? "chevron.left" : "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CommunityPressStyle())
            }
            .padding(18)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private func sovereignReportAction(symbol: String, title: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(CommunityFont.bold(16, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: layoutDirection == .rightToLeft ? "arrow.left" : "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background(tint.opacity(0.085), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func sovereignGatewayRow(symbol: String, tint: Color, title: String, message: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(CommunityFont.bold(19, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(message)
                    .font(CommunityFont.regular(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: layoutDirection == .rightToLeft ? "chevron.left" : "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: - ORION trust ledger
    private var pillarsOfTrust: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(PPAdoptLang("community_safety_title"), systemImage: "shield.lefthalf.filled")
                .font(CommunityFont.bold(21, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(PPAdoptLang("community_safety_message"))
                .font(CommunityFont.regular(15))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            omegaTrustRow("location.slash.fill", title: "community_trust_badge_location_title", subtitle: "community_trust_badge_location_desc")
            Divider()
            omegaTrustRow("lock.shield.fill", title: "community_trust_badge_chat_title", subtitle: "community_trust_badge_chat_desc")
            Divider()
            omegaTrustRow("checkmark.seal.fill", title: "community_trust_badge_review_title", subtitle: "community_trust_badge_review_desc")
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.ppBorder, lineWidth: 0.75))
    }

    private func omegaTrustRow(_ symbol: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(CommunityPalette.safe)
                .frame(width: 36, height: 36)
                .background(CommunityPalette.safe.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(PPAdoptLang(title)).font(CommunityFont.bold(16)).foregroundStyle(Color.ppTextPrimary)
                Text(PPAdoptLang(subtitle)).font(CommunityFont.regular(14)).foregroundStyle(Color.ppTextSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

}

// MARK: - Ambient Background Canvas
private struct CommunityAmbientCanvas: View {
    var body: some View {
        ZStack {
            Color.ppBackground.ignoresSafeArea()
            GeometryReader { proxy in
                Circle()
                    .fill(Color.ppAdoptionInk.opacity(0.04))
                    .frame(width: 320, height: 320)
                    .blur(radius: 65)
                    .offset(x: proxy.size.width * 0.5 - 160, y: -80)

                Circle()
                    .fill(Color.orange.opacity(0.03))
                    .frame(width: 250, height: 250)
                    .blur(radius: 55)
                    .offset(x: -60, y: proxy.size.height * 0.3)
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Studio Header
private struct CommunityGatewayHeader: View {
    @Environment(\.layoutDirection) private var direction
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onClose()
            }) {
                Image(systemName: direction == .rightToLeft ? "chevron.right" : "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(
                        Color.ppSurface,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.ppBorder.opacity(0.75), lineWidth: 0.8)
                    }
                    .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
            }
            .buttonStyle(CommunityPressStyle())
            .accessibilityLabel(PPAdoptLang("Close"))

            VStack(alignment: .leading, spacing: 2) {
                Text(PPAdoptLang("community_title"))
                    .font(CommunityFont.bold(22, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(PPAdoptLang("community_subtitle"))
                    .font(CommunityFont.regular(12.5, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                Circle()
                    .fill(CommunityPalette.safe)
                    .frame(width: 6, height: 6)
                Text(PPAdoptLang("community_verified_network"))
                    .font(CommunityFont.medium(11.5, relativeTo: .caption2))
                    .foregroundStyle(CommunityPalette.safe)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                CommunityPalette.safe.opacity(0.10),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(CommunityPalette.safe.opacity(0.22), lineWidth: 0.7)
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Sanctuary Hero
private struct CommunitySanctuaryHero: View {
    let isPad: Bool
    let onExploreAdoption: () -> Void
    let onQuickReport: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                heroBackground

                VStack(alignment: .leading, spacing: isPad ? 18 : 14) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(PPAdoptLang("community_hero_title"))
                                .font(CommunityFont.bold(isPad ? 32 : 26, relativeTo: .title))
                                .foregroundStyle(Color.white)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(PPAdoptLang("community_hero_message"))
                                .font(CommunityFont.regular(14.5, relativeTo: .subheadline))
                                .foregroundStyle(Color.white.opacity(0.86))
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if !dynamicTypeSize.isAccessibilitySize {
                            sanctuaryEmblem
                        }
                    }

                    actionDock
                        .padding(.top, 2)
                }
                .padding(isPad ? 26 : 22)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.28),
                                Color.white.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            }
            .shadow(color: Color.ppAdoptionPrimary.opacity(0.22), radius: 20, x: 0, y: 12)
            .accessibilityElement(children: .contain)

            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CommunityPalette.safe)
                Text(PPAdoptLang("community_privacy_note"))
                    .font(CommunityFont.medium(12, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                Color.ppSurface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.7)
            }
        }
    }

    private var heroBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "201A39"),
                    Color(hex: "413469"),
                    Color.ppAdoptionPrimary
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            GeometryReader { proxy in
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.ppAdoptionInk.opacity(0.28),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: 160
                        )
                    )
                    .frame(width: 280, height: 280)
                    .offset(x: proxy.size.width - 150, y: -90)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.ppAdoptionInk.opacity(0.32),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 140
                        )
                    )
                    .frame(width: 240, height: 240)
                    .offset(x: -70, y: proxy.size.height - 130)
            }
        }
    }

    private var sanctuaryEmblem: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                .frame(width: 68, height: 68)
            Circle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 52, height: 52)
                .overlay {
                    Circle().stroke(Color.white.opacity(0.24), lineWidth: 0.8)
                }
            Image(systemName: "pawprint.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var actionDock: some View {
        let exploreButton = Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onExploreAdoption()
        }) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .bold))
                Text(PPAdoptLang("community_explore_pets"))
                    .font(CommunityFont.bold(14, relativeTo: .subheadline))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.ppAdoptionPrimary)
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 44)
            .padding(.horizontal, 18)
            .background(
                Color.white,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(CommunityPressStyle())

        let reportButton = Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onQuickReport()
        }) {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 13.5, weight: .bold))
                Text(PPAdoptLang("community_quick_report_title"))
                    .font(CommunityFont.bold(14, relativeTo: .subheadline))
                    .lineLimit(1)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 44)
            .padding(.horizontal, 16)
            .background(
                Color.white.opacity(0.16),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.30), lineWidth: 0.8)
            }
        }
        .buttonStyle(CommunityPressStyle())

        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                exploreButton
                reportButton
            }
        } else {
            HStack(spacing: 10) {
                exploreButton
                reportButton
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Showcase Adoption Card
private struct CommunityAdoptionShowcaseCard: View {
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [CommunityPalette.adoptionAction, Color(hex: "514083")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }
                .shadow(color: CommunityPalette.adoption.opacity(0.25), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(PPAdoptLang("community_adoption_title"))
                        .font(CommunityFont.bold(18, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)

                    Text(PPAdoptLang("community_adoption_message"))
                        .font(CommunityFont.regular(13, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "pawprint.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(PPAdoptLang("community_browse_listings"))
                        .font(CommunityFont.medium(12, relativeTo: .caption))
                }
                .foregroundStyle(CommunityPalette.adoption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(CommunityPalette.adoption.opacity(0.1), in: Capsule())

                Spacer()

                CommunityDirectionalArrow(color: CommunityPalette.adoption)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(CommunityPalette.adoption.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Lost & Found Beacon Card
private struct CommunityLostFoundBeaconCard: View {
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [CommunityPalette.missing, Color.teal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                    Image(systemName: "location.magnifyingglass")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }
                .shadow(color: CommunityPalette.missing.opacity(0.25), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(PPAdoptLang("community_lost_found_title"))
                        .font(CommunityFont.bold(18, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)

                    Text(PPAdoptLang("community_lost_found_message"))
                        .font(CommunityFont.regular(13, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                    Text(PPAdoptLang("community_match_radar_badge"))
                        .font(CommunityFont.medium(12, relativeTo: .caption))
                }
                .foregroundStyle(CommunityPalette.missing)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(CommunityPalette.missing.opacity(0.1), in: Capsule())

                Spacer()

                CommunityDirectionalArrow(color: CommunityPalette.missing)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(CommunityPalette.missing.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.03), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Companion Feature Tile
private struct CommunityFeatureTile: View {
    let symbol: String
    let color: Color
    let title: String
    let message: String
    let tag: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 42, height: 42)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)

                Spacer()

                CommunityDirectionalArrow(color: color)
            }

            Text(title)
                .font(CommunityFont.bold(16, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(message)
                .font(CommunityFont.regular(12, relativeTo: .footnote))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(tag)
                .font(CommunityFont.medium(10, relativeTo: .caption2))
                .foregroundStyle(color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(color.opacity(0.08), in: Capsule())
                .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 165, alignment: .topLeading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8)
        }
        .shadow(color: Color.black.opacity(0.02), radius: 8, x: 0, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Direction-Aware Arrow
private struct CommunityDirectionalArrow: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color

    private var isRTL: Bool {
        direction == .rightToLeft || Language.isRTL()
    }

    var body: some View {
        Image(systemName: isRTL ? "arrow.left.circle.fill" : "arrow.right.circle.fill")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

// MARK: - Trust Pill
private struct TrustPill: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CommunityPalette.safe)
            Text(title)
                .font(CommunityFont.bold(11, relativeTo: .caption))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
            Text(subtitle)
                .font(CommunityFont.regular(9, relativeTo: .caption2))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(Color.ppBackground.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.ppBorder.opacity(0.4), lineWidth: 0.6)
        }
    }
}

// MARK: - Sanctuary Loading State
private struct CommunitySanctuaryLoadingView: View {
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(CommunityPalette.adoption.opacity(0.12))
                    .frame(width: 88, height: 88)
                    .scaleEffect(isPulsing && !reduceMotion ? 1.15 : 0.95)
                    .opacity(isPulsing && !reduceMotion ? 0.7 : 0.3)

                Image(systemName: "pawprint.circle.fill")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(CommunityPalette.adoption)
            }
            .onAppear {
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                        isPulsing = true
                    }
                }
            }

            VStack(spacing: 6) {
                Text(PPAdoptLang("community_loading_title"))
                    .font(CommunityFont.bold(20, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(PPAdoptLang("community_loading_message"))
                    .font(CommunityFont.regular(14, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

private struct CommunityAdoptionDestination: View {
    @Environment(\.communityHost) private var host
    @Environment(\.presentationMode) private var presentationMode
    let onSelect: (AdoptPetModel) -> Void
    let onCreate: () -> Void

    var body: some View {
        AdoptPetListScreen(
            onApplications: {
                guard let source = host() else { return }
                PPAdoptionApplicationsController.open(from: source)
            },
            onSelectPet: onSelect,
            onAddPet: onCreate,
            onClose: { presentationMode.wrappedValue.dismiss() }
        )
    }
}

struct CommunityStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var showsProgress = false

    var body: some View {
        VStack(spacing: 14) {
            if showsProgress {
                ProgressView().scaleEffect(1.1)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(CommunityPalette.adoption)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(CommunityFont.bold(22, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(CommunityFont.regular(15, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 48)
                        .background(CommunityPalette.adoptionAction, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(CommunityPressStyle())
            }
        }
        .padding(28)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
private final class CommunityLostFoundStore: ObservableObject {
    @Published var query = "" { didSet { scheduleSearch() } }
    @Published var missing: [[String: Any]] = []
    @Published var found: [[String: Any]] = []
    @Published var loading = true
    @Published var refreshing = false
    @Published var featureDisabled = false
    @Published var errorMessage: String?
    @Published var loadingMoreMissing = false
    @Published var loadingMoreFound = false
    private var generation = 0
    private var missingCursor: String?
    private var foundCursor: String?
    private var hasMoreMissing = false
    private var hasMoreFound = false
    private var searchTask: Task<Void, Never>?

    func load(refresh: Bool = false) async {
        generation += 1
        let requestGeneration = generation
        missingCursor = nil
        foundCursor = nil
        hasMoreMissing = false
        hasMoreFound = false
        if refresh { refreshing = true } else { loading = missing.isEmpty && found.isEmpty }
        errorMessage = nil
        do {
            let result = try await PPCommunityService.shared.browseLostFound(query: query)
            guard requestGeneration == generation else { return }
            missing = result.missing.items
            found = result.found.items
            missingCursor = result.missing.nextCursor
            foundCursor = result.found.nextCursor
            hasMoreMissing = result.missing.hasMore && result.missing.nextCursor != nil
            hasMoreFound = result.found.hasMore && result.found.nextCursor != nil
            featureDisabled = result.featureDisabled
        } catch {
            guard requestGeneration == generation else { return }
            errorMessage = error.localizedDescription
        }
        loading = false
        refreshing = false
    }

    func loadNextIfNeeded(kind: CommunityCaseKind, current item: [String: Any]) {
        let items = kind == .missing ? missing : found
        guard items.suffix(4).contains(where: { communityID($0) == communityID(item) }) else { return }
        if kind == .missing {
            guard hasMoreMissing, !loadingMoreMissing else { return }
            loadingMoreMissing = true
        } else {
            guard hasMoreFound, !loadingMoreFound else { return }
            loadingMoreFound = true
        }
        Task { @MainActor [weak self] in await self?.loadNext(kind: kind) }
    }

    private func loadNext(kind: CommunityCaseKind) async {
        let requestGeneration = generation
        defer {
            if kind == .missing { loadingMoreMissing = false } else { loadingMoreFound = false }
        }
        do {
            let result = try await PPCommunityService.shared.browseLostFound(
                query: query,
                missingCursor: kind == .missing ? missingCursor : nil,
                foundCursor: kind == .found ? foundCursor : nil,
                includeMissing: kind == .missing,
                includeFound: kind == .found
            )
            guard requestGeneration == generation else { return }
            if kind == .missing {
                var seen = Set(missing.map(communityID))
                missing.append(contentsOf: result.missing.items.filter { seen.insert(communityID($0)).inserted })
                missingCursor = result.missing.nextCursor
                hasMoreMissing = result.missing.hasMore && result.missing.nextCursor != nil
            } else {
                var seen = Set(found.map(communityID))
                found.append(contentsOf: result.found.items.filter { seen.insert(communityID($0)).inserted })
                foundCursor = result.found.nextCursor
                hasMoreFound = result.found.hasMore && result.found.nextCursor != nil
            }
        } catch {
            guard requestGeneration == generation else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await self?.load(refresh: true)
        }
    }
}

private struct CommunityLostFoundScreen: View {
    enum Segment: String, CaseIterable, Identifiable {
        case missing
        case found
        var id: String { rawValue }
    }

    let configuration: PPCommunityConfiguration
    @StateObject private var store = CommunityLostFoundStore()
    @State private var segment: Segment = .missing
    @State private var presentedForm: CommunityCaseKind?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var items: [[String: Any]] { segment == .missing ? store.missing : store.found }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass != .compact }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.ppBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                CommunityScreenHeader(
                    title: PPAdoptLang("community_lost_found_title"),
                    subtitle: PPAdoptLang("community_lost_found_message")
                )
                controls
                content
            }
            reportMenu
                .padding(isPad ? 34 : 20)
        }
        .navigationBarHidden(true)
        .task { await store.load() }
        .sheet(item: $presentedForm) { kind in
            CommunityCaseFormScreen(kind: kind) {
                presentedForm = nil
                Task { await store.load(refresh: true) }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(Segment.allCases) { value in
                    Button {
                        segment = value
                    } label: {
                        Text(PPAdoptLang(value == .missing ? "community_missing_title" : "community_found_title"))
                            .font(CommunityFont.bold(15, relativeTo: .subheadline))
                            .foregroundStyle(segment == value ? .white : Color.ppTextSecondary)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .background(segment == value ? (value == .missing ? CommunityPalette.missing : CommunityPalette.found) : Color.ppSurface, in: Capsule())
                    }
                    .buttonStyle(CommunityPressStyle())
                    .accessibilityAddTraits(segment == value ? .isSelected : [])
                }
            }

            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.ppTextSecondary)
                TextField(PPAdoptLang("community_search_placeholder"), text: $store.query)
                    .font(CommunityFont.regular(15))
                    .submitLabel(.search)
                    .onSubmit { Task { await store.load(refresh: true) } }
                if !store.query.isEmpty {
                    Button { store.query = ""; Task { await store.load(refresh: true) } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ppTextTertiary)
                    }
                    .accessibilityLabel(PPAdoptLang("ClearFilters"))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .padding(.horizontal, isPad ? 34 : 18)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var content: some View {
        if store.loading {
            CommunityStateView(symbol: "location.magnifyingglass", title: PPAdoptLang("community_loading_title"), message: PPAdoptLang("community_loading_message"), showsProgress: true)
        } else if let error = store.errorMessage, items.isEmpty {
            CommunityStateView(symbol: "wifi.exclamationmark", title: PPAdoptLang("community_error_title"), message: error, actionTitle: PPAdoptLang("Retry"), action: { Task { await store.load() } })
        } else if store.featureDisabled {
            CommunityStateView(symbol: "clock.badge.checkmark", title: PPAdoptLang("community_unavailable_title"), message: PPAdoptLang("community_unavailable_message"))
        } else if items.isEmpty {
            CommunityStateView(
                symbol: segment == .missing ? "pawprint" : "hand.raised",
                title: PPAdoptLang(segment == .missing ? "community_missing_empty_title" : "community_found_empty_title"),
                message: PPAdoptLang(segment == .missing ? "community_missing_empty_message" : "community_found_empty_message")
            )
        } else {
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: isPad ? 310 : 280), spacing: 16)], spacing: 16) {
                    ForEach(Array(items.enumerated()), id: \.offset) { pair in
                        let item = pair.element
                        NavigationLink {
                            CommunityLostFoundDetailScreen(
                                item: item,
                                kind: segment == .missing ? .missing : .found,
                                sightingsEnabled: configuration.sightingsEnabled
                            )
                        } label: {
                            CommunityRecordCard(item: item, kind: segment == .missing ? .missing : .found)
                        }
                        .buttonStyle(CommunityPressStyle())
                        .onAppear { store.loadNextIfNeeded(kind: segment == .missing ? .missing : .found, current: item) }
                    }
                }
                .padding(.horizontal, isPad ? 34 : 18)
                .padding(.bottom, 110)
            }
            .refreshable { await store.load(refresh: true) }
        }
    }

    private var reportMenu: some View {
        Menu {
            if configuration.missingPetsEnabled {
                Button(PPAdoptLang("community_report_missing"), systemImage: "exclamationmark.magnifyingglass") {
                    guard UserManager.shared().isUserLoggedIn() else { UserManager.showPromptOnTopController(); return }
                    presentedForm = .missing
                }
            }
            if configuration.foundPetReportsEnabled {
                Button(PPAdoptLang("community_report_found"), systemImage: "hand.raised.fill") {
                    guard UserManager.shared().isUserLoggedIn() else { UserManager.showPromptOnTopController(); return }
                    presentedForm = .found
                }
            }
        } label: {
            Label(PPAdoptLang("community_report_action"), systemImage: "plus")
                .font(CommunityFont.bold(16, relativeTo: .headline))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 52)
                .background(CommunityPalette.communityAction, in: Capsule())
                .shadow(color: CommunityPalette.communityAction.opacity(0.28), radius: 12, y: 5)
        }
        .accessibilityHint(PPAdoptLang("community_report_action_hint"))
    }
}

private struct CommunityScreenHeader: View {
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.layoutDirection) private var direction
    let title: String
    let subtitle: String
    var onBack: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            Button {
                if let onBack { onBack() } else { presentationMode.wrappedValue.dismiss() }
            } label: {
                Image(systemName: direction == .rightToLeft ? "chevron.right" : "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.ppBorder.opacity(0.75), lineWidth: 0.8)
                    }
            }
            .buttonStyle(CommunityPressStyle())
            .accessibilityLabel(PPAdoptLang("Back"))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(CommunityFont.bold(21, relativeTo: .title2)).foregroundStyle(Color.ppTextPrimary)
                Text(subtitle)
                    .font(CommunityFont.regular(12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.ppElevatedSurface)
    }
}

private enum CommunityCaseKind: String, Identifiable {
    case missing
    case found
    var id: String { rawValue }
}

private struct CommunityRecordCard: View {
    let item: [String: Any]
    let kind: CommunityCaseKind
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CommunityRemoteMedia(url: PPCommunityService.shared.primaryImageURL(in: item))
                .frame(height: 190)
            VStack(alignment: .leading, spacing: 9) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        recordTitle
                        recordStatus
                    }
                } else {
                    HStack(alignment: .top) {
                        recordTitle
                        Spacer()
                        recordStatus
                    }
                }
                Label(communityArea(item), systemImage: "mappin.and.ellipse")
                    .font(CommunityFont.medium(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                Text(communityString(item["description"]))
                    .font(CommunityFont.regular(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            }
            .padding(16)
        }
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 23).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var recordTitle: some View {
        Text(communityTitle(item))
            .font(CommunityFont.bold(20, relativeTo: .headline))
            .foregroundStyle(Color.ppTextPrimary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
    }

    private var recordStatus: some View {
        Text(communityStatus(item))
            .font(CommunityFont.bold(11, relativeTo: .caption))
            .foregroundStyle(kind == .missing ? CommunityPalette.missing : CommunityPalette.found)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background((kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.12), in: Capsule())
    }
}

private struct CommunityRemoteMedia: View {
    let url: URL?
    var body: some View {
        ZStack {
            Color.ppSecondarySurface
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    case .failure: fallback
                    case .empty: PPPeekabooMedia(kind: .photo)
                    @unknown default: fallback
                    }
                }
                .id(url)
            } else { fallback }
        }
        .clipped()
    }
    private var fallback: some View {
        PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
    }
}

@MainActor
private final class CommunityLocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum State { case idle, requesting, ready, denied, failed }
    @Published var state: State = .idle
    @Published var coordinate: CLLocationCoordinate2D?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func request() {
        state = .requesting
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: state = .denied
        @unknown default: state = .failed
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestLocation()
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            state = .denied
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { state = .failed; return }
        coordinate = location.coordinate
        state = .ready
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        state = .failed
    }
}

// MARK: - Community Haptics & Media Extension

private enum CommunityHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

private extension PPCommunityMediaSource {
    var previewImage: UIImage? {
        if contentType.contains("image"), let img = UIImage(data: data) {
            return img
        }
        return nil
    }
    var isVideo: Bool {
        contentType.contains("video")
    }
}

private struct CommunitySpeciesQuickOption: Identifiable {
    let id: String
    let symbol: String
    let nameAr: String
    let nameEn: String

    var localizedName: String {
        Language.isRTL() ? nameAr : nameEn
    }
}

private struct CommunityColorOption: Identifiable {
    let id: String
    let nameAr: String
    let nameEn: String
    let color: Color
    let isLight: Bool

    var localizedName: String {
        Language.isRTL() ? nameAr : nameEn
    }
}

private struct CommunityCustodyOption: Identifiable {
    let id: String
    let symbol: String
    let tint: Color
    let titleKey: String
    let descKey: String
}

private enum CommunityFormSheetType: Identifiable {
    case media
    case city
    case district
    case species
    case breed

    var id: String {
        switch self {
        case .media: return "media"
        case .city: return "city"
        case .district: return "district"
        case .species: return "species"
        case .breed: return "breed"
        }
    }
}

@MainActor
private final class CommunityCaseFormStore: ObservableObject {
    let kind: CommunityCaseKind
    private(set) var recordID: String
    @Published var pets: [PPPetProfile] = []
    @Published var selectedPetID = ""
    @Published var species = ""
    @Published var breed = ""
    @Published var sex = ""
    @Published var size = ""
    @Published var colors = ""
    @Published var distinctiveMarks = ""
    @Published var descriptionText = ""
    @Published var wearing = ""
    @Published var microchipped = false
    @Published var microchipID = ""
    @Published var ringTag = ""
    @Published var city = ""
    @Published var district = ""
    @Published var eventDate = Date()
    @Published var rewardOffered = false
    @Published var custodyStatus = "unknown"
    @Published var media: [PPCommunityMediaSource] = []
    @Published private(set) var uploadedMediaAssetIDs: [String] = []
    @Published var loadingPets = false
    @Published var submitting = false
    @Published var errorMessage: String?
    @Published var success = false

    // Domain models & sync
    @Published var availableKinds: [MainKindsModel] = []
    @Published var availableCities: [CityModel] = []
    @Published var selectedKind: MainKindsModel? = nil
    @Published var selectedBreed: SubKindModel? = nil
    @Published var selectedCityModel: CityModel? = nil
    @Published var selectedAreaModel: StateModel? = nil
    @Published var selectedColors: Set<String> = []

    private var draftOwnerUID: String
    private var draftPersistenceEnabled: Bool
    private var pendingCoordinate: CLLocationCoordinate2D?
    private var submissionPayloadLocked = false
    // A stable record ID by itself does not make a create retry idempotent: a
    // changed field produces a different command fingerprint. Keep the exact
    // serializable request body once a create is about to leave the device.
    private var lockedSubmissionPayload: [String: Any]?

    private var draftKey: String {
        "case-form.\(kind.rawValue).\(draftOwnerUID)"
    }

    init(kind: CommunityCaseKind) {
        self.kind = kind
        let currentUID = currentAuthenticatedUID()
        self.draftOwnerUID = currentUID.isEmpty ? UUID().uuidString.lowercased() : currentUID
        self.draftPersistenceEnabled = !currentUID.isEmpty
        self.recordID = UUID().uuidString.lowercased()
        restoreDraft()
        loadDomainData()
    }

    func loadPets() {
        guard kind == .missing else { return }
        loadingPets = true
        UserManager.shared().fetchPetProfilesForCurrentUser { [weak self] pets, error in
            Task { @MainActor in
                guard let self else { return }
                self.loadingPets = false
                self.pets = pets ?? []
                if self.selectedPetID.isEmpty, let firstPet = self.pets.first {
                    self.selectPetProfile(firstPet)
                }
                if let error { self.errorMessage = error.localizedDescription }
            }
        }
    }

    func selectPetProfile(_ pet: PPPetProfile) {
        selectedPetID = pet.petID
        if let cat = pet.categoryName, !cat.isEmpty { species = cat }
        if let br = pet.breed, !br.isEmpty { breed = br }
    }

    // MARK: - Domain Data

    func loadDomainData() {
        refreshKinds()
        refreshCities()
        if availableCities.isEmpty {
            CitiesManager.shared().loadData()
        }
        syncDomainModelsFromCurrentStrings()
    }

    func refreshKinds() {
        let kinds = (MainKindsArrayManager.shared().visibleMainKindsSnapshot() as? [MainKindsModel])
            ?? (MainKindsArrayManager.shared().mainKindsArray as? [MainKindsModel])
            ?? []
        self.availableKinds = kinds
    }

    func refreshCities() {
        let cities = (CitiesManager.shared().citiesForCurrentCountry() as? [CityModel])
            ?? (CitiesManager.shared().qatarCountry()?.cities as? [CityModel])
            ?? []
        self.availableCities = cities
    }

    var availableBreeds: [SubKindModel] {
        guard let kind = selectedKind else { return [] }
        let fromKind = (kind.subKindsArray as? [SubKindModel]) ?? []
        if !fromKind.isEmpty { return fromKind }
        return (MainKindsArrayManager.shared().getSubKindArray(kind.id) as? [SubKindModel]) ?? []
    }

    var availableAreas: [StateModel] {
        guard let city = selectedCityModel else { return [] }
        return (city.states as? [StateModel]) ?? []
    }

    func selectKind(_ kindModel: MainKindsModel?) {
        self.selectedKind = kindModel
        if let km = kindModel {
            self.species = km.localizedName
        }
        self.selectedBreed = nil
        self.breed = ""
    }

    func selectBreed(_ breedModel: SubKindModel?) {
        self.selectedBreed = breedModel
        if let bm = breedModel {
            self.breed = bm.localizedName
        }
    }

    func selectCityModel(_ cityModel: CityModel?) {
        self.selectedCityModel = cityModel
        if let cm = cityModel {
            self.city = cm.localizedName
        }
        self.selectedAreaModel = nil
        self.district = ""
    }

    func selectAreaModel(_ areaModel: StateModel?) {
        self.selectedAreaModel = areaModel
        if let am = areaModel {
            self.district = am.localizedName
        }
    }

    func toggleColor(_ colorName: String) {
        if selectedColors.contains(colorName) {
            selectedColors.remove(colorName)
        } else {
            selectedColors.insert(colorName)
        }
        colors = selectedColors.sorted().joined(separator: ", ")
    }

    func removeMedia(at index: Int) {
        guard index >= 0 && index < media.count else { return }
        media.remove(at: index)
    }

    func removeUploadedMedia(at index: Int) {
        guard index >= 0 && index < uploadedMediaAssetIDs.count else { return }
        uploadedMediaAssetIDs.remove(at: index)
    }

    func readinessPercentage(_ liveCoordinate: CLLocationCoordinate2D?) -> Int {
        var score = 0
        if mediaAttachmentCount > 0 { score += 30 }
        let hasSpecies = kind == .missing ? !selectedPetID.isEmpty : !species.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasSpecies { score += 25 }
        if submissionLocationIsAvailable(liveCoordinate) { score += 15 }
        if !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { score += 15 }
        if !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { score += 15 }
        return min(100, score)
    }

    func missingFieldNotice(_ liveCoordinate: CLLocationCoordinate2D?) -> String? {
        if mediaAttachmentCount == 0 {
            return PPAdoptLang("community_readiness_needs_media")
        }
        let hasSpecies = kind == .missing ? !selectedPetID.isEmpty : !species.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !hasSpecies {
            return PPAdoptLang("community_readiness_needs_species")
        }
        if city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return PPAdoptLang("community_readiness_needs_city")
        }
        if !submissionLocationIsAvailable(liveCoordinate) {
            return PPAdoptLang("community_location_required")
        }
        if descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return PPAdoptLang("community_readiness_needs_details")
        }
        return nil
    }

    func syncDomainModelsFromCurrentStrings() {
        if !species.isEmpty && selectedKind == nil {
            selectedKind = availableKinds.first(where: {
                $0.localizedName == species || $0.kindName == species || $0.kindNameAr == species || $0.kindNameEn == species
            })
        }
        if !city.isEmpty && selectedCityModel == nil {
            selectedCityModel = availableCities.first(where: {
                $0.localizedName == city || $0.name == city
            })
        }
        if let selectedCityModel, !district.isEmpty, selectedAreaModel == nil {
            selectedAreaModel = (selectedCityModel.states as? [StateModel])?.first(where: {
                $0.localizedName == district || $0.arName == district || $0.enName == district
            })
        }
        if !colors.isEmpty && selectedColors.isEmpty {
            let splitColors = colors.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            selectedColors = Set(splitColors)
        }
    }

    var canSubmit: Bool {
        if lockedSubmissionPayload != nil { return true }
        let common = !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && mediaAttachmentCount > 0
        if kind == .missing { return common && !selectedPetID.isEmpty }
        return common && !species.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var mediaAttachmentCount: Int { min(8, uploadedMediaAssetIDs.count + media.count) }
    var restoredCoordinate: CLLocationCoordinate2D? { pendingCoordinate }
    func submissionLocationIsAvailable(_ liveCoordinate: CLLocationCoordinate2D?) -> Bool {
        coordinateForSubmission(liveCoordinate) != nil
    }

    private var activeSessionOwnsDraft: Bool {
        let activeUID = currentAuthenticatedUID()
        return !activeUID.isEmpty && (draftOwnerUID == activeUID || !draftPersistenceEnabled)
    }

    func coordinateForSubmission(_ liveCoordinate: CLLocationCoordinate2D?) -> CLLocationCoordinate2D? {
        // Preserve the exact coordinate tied to a pending command until that
        // command reaches a receipt. A fresh location would otherwise change
        // the command fingerprint after an interrupted submission.
        if let lockedSubmissionPayload,
           let lockedCoordinate = communityCoordinate(from: lockedSubmissionPayload) {
            return lockedCoordinate
        }
        return submissionPayloadLocked ? (pendingCoordinate ?? liveCoordinate) : (liveCoordinate ?? pendingCoordinate)
    }

    func persistDraft(
        coordinate: CLLocationCoordinate2D? = nil,
        lockSubmissionPayload: Bool = false,
        submissionPayload: [String: Any]? = nil
    ) {
        guard draftPersistenceEnabled else { return }
        if let coordinate { pendingCoordinate = coordinate }
        if let submissionPayload,
           JSONSerialization.isValidJSONObject(submissionPayload) {
            lockedSubmissionPayload = submissionPayload
            submissionPayloadLocked = true
        } else if lockSubmissionPayload {
            submissionPayloadLocked = true
        }
        var payload: [String: Any] = [
            "recordID": recordID,
            "selectedPetID": selectedPetID,
            "species": species,
            "breed": breed,
            "sex": sex,
            "size": size,
            "colors": colors,
            "distinctiveMarks": distinctiveMarks,
            "descriptionText": descriptionText,
            "wearing": wearing,
            "microchipped": microchipped,
            "microchipID": microchipID,
            "ringTag": ringTag,
            "city": city,
            "district": district,
            "eventDate": eventDate.timeIntervalSince1970,
            "rewardOffered": rewardOffered,
            "custodyStatus": custodyStatus,
            "uploadedMediaAssetIDs": uploadedMediaAssetIDs,
            "submissionPayloadLocked": submissionPayloadLocked
        ]
        if let lockedSubmissionPayload {
            payload["lockedSubmissionPayload"] = lockedSubmissionPayload
        }
        if let coordinate = pendingCoordinate {
            payload["latitude"] = coordinate.latitude
            payload["longitude"] = coordinate.longitude
        }
        CommunityDraftVault.save(payload, for: draftKey)
    }

    private func restoreDraft() {
        guard draftPersistenceEnabled,
              let payload = CommunityDraftVault.dictionary(for: draftKey) else { return }
        let storedID = communityString(payload["recordID"])
        if !storedID.isEmpty { recordID = storedID }
        selectedPetID = communityString(payload["selectedPetID"])
        species = communityString(payload["species"])
        breed = communityString(payload["breed"])
        sex = communityString(payload["sex"])
        size = communityString(payload["size"])
        colors = communityString(payload["colors"])
        distinctiveMarks = communityString(payload["distinctiveMarks"])
        descriptionText = communityString(payload["descriptionText"])
        wearing = communityString(payload["wearing"])
        microchipped = payload["microchipped"] as? Bool ?? false
        microchipID = communityString(payload["microchipID"])
        ringTag = communityString(payload["ringTag"])
        city = communityString(payload["city"])
        district = communityString(payload["district"])
        if let eventTime = payload["eventDate"] as? Double, eventTime > 0 {
            eventDate = Date(timeIntervalSince1970: eventTime)
        }
        rewardOffered = payload["rewardOffered"] as? Bool ?? false
        custodyStatus = communityString(payload["custodyStatus"], fallback: "unknown")
        if let locked = payload["lockedSubmissionPayload"] as? [String: Any],
           JSONSerialization.isValidJSONObject(locked) {
            lockedSubmissionPayload = locked
            submissionPayloadLocked = true
        } else {
            // Drafts written before the request-body snapshot was introduced
            // remain editable instead of being incorrectly treated as a safe
            // retry of an unknown command.
            submissionPayloadLocked = false
        }
        uploadedMediaAssetIDs = communityOrderedUniqueStrings(
            payload["uploadedMediaAssetIDs"] as? [String] ?? [],
            maximum: 8
        )
        let latitude = communityDouble(payload["latitude"], fallback: .nan)
        let longitude = communityDouble(payload["longitude"], fallback: .nan)
        if latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude) {
            pendingCoordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
        syncDomainModelsFromCurrentStrings()
    }

    func clearDraft() {
        if draftPersistenceEnabled { CommunityDraftVault.remove(draftKey) }
        pendingCoordinate = nil
        submissionPayloadLocked = false
        lockedSubmissionPayload = nil
        uploadedMediaAssetIDs = []
    }

    private func unlockDefinitivelyRejectedSubmission(after error: Error) {
        guard lockedSubmissionPayload != nil,
              !PPCommunityService.shouldRetainPendingSubmission(after: error) else {
            return
        }
        // Retain the user's fields, location, and processed media identities;
        // only the server-rejected command body is discarded.
        submissionPayloadLocked = false
        lockedSubmissionPayload = nil
        persistDraft()
    }

    private func submit(_ payload: [String: Any]) async throws {
        if kind == .missing {
            _ = try await PPCommunityService.shared.createMissingCase(payload: payload)
        } else {
            _ = try await PPCommunityService.shared.createFoundReport(payload: payload)
        }
    }

    func submit(coordinate: CLLocationCoordinate2D?) async {
        guard isUserCurrentlyLoggedIn() else {
            UserManager.showPromptOnTopController()
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            return
        }
        let activeUID = currentAuthenticatedUID()
        guard !activeUID.isEmpty else {
            UserManager.showPromptOnTopController()
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            return
        }
        if !draftPersistenceEnabled || draftOwnerUID != activeUID {
            draftOwnerUID = activeUID
            draftPersistenceEnabled = true
            persistDraft(coordinate: coordinate)
        }
        guard canSubmit, let coordinate = coordinateForSubmission(coordinate) else {
            errorMessage = PPAdoptLang("community_location_required")
            return
        }
        submitting = true
        errorMessage = nil
        do {
            if let lockedSubmissionPayload {
                try await submit(lockedSubmissionPayload)
            } else {
                let context = kind == .missing ? "missing_case" : "found_report"
                var assetIDs = uploadedMediaAssetIDs
                if !media.isEmpty {
                    let uploaded = try await PPCommunityService.shared.uploadMedia(media, contextType: context, contextID: recordID)
                    uploadedMediaAssetIDs = communityOrderedUniqueStrings(
                        uploadedMediaAssetIDs + uploaded.assetIDs,
                        maximum: 8
                    )
                    media.removeAll()
                    assetIDs = uploadedMediaAssetIDs
                    persistDraft(coordinate: coordinate)
                }
                guard !assetIDs.isEmpty else { throw PPCommunityError.missingMedia }
                let area: [String: Any] = [
                    "countryCode": CountryModel.safeCurrentCountryISOCode() ?? "",
                    "city": city.trimmingCharacters(in: .whitespacesAndNewlines),
                    "district": district.trimmingCharacters(in: .whitespacesAndNewlines)
                ]
                let location: [String: Any] = ["latitude": coordinate.latitude, "longitude": coordinate.longitude]
                let submissionPayload: [String: Any]
                if kind == .missing {
                    guard let pet = pets.first(where: { $0.petID == selectedPetID }) else { throw PPCommunityError.invalidResponse }
                    let appearance: [String: Any] = [
                        "speciesId": communityString(pet.categoryName).isEmpty ? String(pet.categoryId) : communityString(pet.categoryName),
                        "breed": communityString(pet.breed), "sex": sex, "size": size,
                        "colors": colorValues, "distinctiveMarks": distinctiveMarks
                    ]
                    submissionPayload = [
                        "caseId": recordID, "petId": pet.petID,
                        "lostAt": PPCommunityService.shared.isoString(eventDate),
                        "location": location, "area": area, "appearance": appearance,
                        "description": descriptionText, "wearing": wearing,
                        "microchipped": microchipped,
                        "identification": ["microchipId": microchipID, "ringTag": ringTag],
                        "rewardOffered": rewardOffered, "contactMode": "in_app",
                        "mediaAssetIds": assetIDs
                    ]
                } else {
                    let appearance: [String: Any] = [
                        "speciesId": species, "breed": breed, "sex": sex, "size": size,
                        "colors": colorValues, "distinctiveMarks": distinctiveMarks
                    ]
                    submissionPayload = [
                        "reportId": recordID,
                        "foundAt": PPCommunityService.shared.isoString(eventDate),
                        "location": location, "area": area, "appearance": appearance,
                        "identification": ["microchipId": microchipID, "ringTag": ringTag],
                        "description": descriptionText, "custodyStatus": custodyStatus,
                        "contactMode": "in_app", "mediaAssetIds": assetIDs
                    ]
                }
                persistDraft(
                    coordinate: coordinate,
                    lockSubmissionPayload: true,
                    submissionPayload: submissionPayload
                )
                try await submit(submissionPayload)
            }
            success = true
            clearDraft()
        } catch {
            unlockDefinitivelyRejectedSubmission(after: error)
            errorMessage = PPCommunityError.userFacingErrorMessage(for: error)
        }
        submitting = false
    }

    private var colorValues: [String] {
        let items = colors.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return Array(items.prefix(6))
    }
}

private struct CommunityCaseFormScreen: View {
    let kind: CommunityCaseKind
    let onFinished: () -> Void
    @StateObject private var store: CommunityCaseFormStore
    @StateObject private var location = CommunityLocationProvider()
    @State private var activeSheet: CommunityFormSheetType? = nil
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection

    init(kind: CommunityCaseKind, onFinished: @escaping () -> Void) {
        self.kind = kind
        self.onFinished = onFinished
        _store = StateObject(wrappedValue: CommunityCaseFormStore(kind: kind))
    }

    var body: some View {
        NavigationView {
            ZStack(alignment: .bottom) {
                Color.ppBackground.ignoresSafeArea()

                // Case-reactive ambient backdrop glow
                VStack {
                    LinearGradient(
                        colors: [
                            (kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.12),
                            Color.ppBackground.opacity(0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 240)
                    .ignoresSafeArea()
                    Spacer()
                }

                ScrollView {
                    VStack(spacing: 18) {
                        apexHeader
                        readinessRadarCard
                        evidenceStudioCard
                        if kind == .missing {
                            petSelectorCard
                        }
                        petDnaCard
                        if kind == .found {
                            custodyDossierCard
                        }
                        geospatialRadarCard
                        timelineStoryCard
                        identificationVaultCard
                        if let error = store.errorMessage {
                            errorBanner(error)
                        }
                        // Bottom inset spacing for fixed floating dock
                        Spacer()
                            .frame(height: 110)
                    }
                    .frame(maxWidth: 720)
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                }

                // Floating Studio Action Dock
                floatingActionDock

                if store.submitting {
                    Color.black.opacity(0.40).ignoresSafeArea()
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill((kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.08))
                                .frame(width: 56, height: 56)
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: (kind == .missing ? CommunityPalette.missing : CommunityPalette.found)))
                                .scaleEffect(1.2)
                        }
                        Text(PPAdoptLang("community_submitting"))
                            .font(CommunityFont.bold(16))
                            .foregroundColor(Color(UIColor.label))
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 24)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color(UIColor.secondarySystemGroupedBackground).opacity(0.96))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color(UIColor.separator).opacity(0.2), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.16), radius: 24, y: 10)
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            store.loadPets()
            if location.coordinate == nil, let restored = store.restoredCoordinate {
                location.coordinate = restored
                location.state = .ready
            }
        }
        .onChange(of: store.success) { succeeded in if succeeded { onFinished() } }
        .onDisappear {
            guard !store.success else { return }
            store.persistDraft(coordinate: store.coordinateForSubmission(location.coordinate))
        }
        .sheet(item: $activeSheet) { sheetType in
            switch sheetType {
            case .media:
                let remaining = max(0, 8 - store.mediaAttachmentCount)
                CommunityMediaPicker(
                    maximumCount: max(1, remaining),
                    completion: { sources in store.media.append(contentsOf: sources.prefix(remaining)) },
                    failure: { error in store.errorMessage = PPCommunityError.userFacingErrorMessage(for: error) }
                )
            case .city:
                CommunityCityPickerSheet(
                    cities: store.availableCities,
                    selectedCity: $store.selectedCityModel,
                    onSelect: { city in store.selectCityModel(city) }
                )
            case .district:
                CommunityDistrictPickerSheet(
                    areas: store.availableAreas,
                    selectedArea: $store.selectedAreaModel,
                    onSelect: { area in store.selectAreaModel(area) },
                    manualDistrict: $store.district
                )
            case .species:
                CommunitySpeciesPickerSheet(
                    kinds: store.availableKinds,
                    selectedKind: $store.selectedKind,
                    speciesString: $store.species,
                    onSelect: { kind in store.selectKind(kind) }
                )
            case .breed:
                CommunityBreedPickerSheet(
                    breeds: store.availableBreeds,
                    selectedBreed: $store.selectedBreed,
                    breedString: $store.breed,
                    onSelect: { breed in store.selectBreed(breed) }
                )
            }
        }
    }

    // MARK: - Subviews

    private var apexHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            PPSheetBackButton {
                CommunityHaptics.light()
                presentationMode.wrappedValue.dismiss()
            }
            .accessibilityLabel(PPAdoptLang("Cancel"))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: kind == .missing ? "exclamationmark.triangle.fill" : "shield.checkered")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(kind == .missing ? CommunityPalette.missing : CommunityPalette.found)
                    Text(PPAdoptLang(kind == .missing ? "community_missing_form_title" : "community_found_form_title"))
                        .font(CommunityFont.bold(12))
                        .foregroundStyle(kind == .missing ? CommunityPalette.missing : CommunityPalette.found)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    (kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.12),
                    in: Capsule()
                )

                Text(PPAdoptLang(kind == .missing ? "community_report_missing" : "community_report_found"))
                    .font(CommunityFont.bold(22, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
            }

            Spacer()
        }
        .padding(.bottom, 2)
    }

    private var readinessRadarCard: some View {
        let readiness = store.readinessPercentage(location.coordinate)
        let tintColor = kind == .missing ? CommunityPalette.missing : CommunityPalette.found

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(tintColor.opacity(0.16), lineWidth: 4.5)
                        .frame(width: 46, height: 46)
                    Circle()
                        .trim(from: 0, to: CGFloat(readiness) / 100.0)
                        .stroke(
                            AngularGradient(
                                colors: [tintColor, CommunityPalette.safe],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 46, height: 46)
                        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: readiness)

                    Text("\(readiness)%")
                        .font(CommunityFont.bold(12))
                        .foregroundStyle(Color.ppTextPrimary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(PPAdoptLang("community_match_radar_badge"))
                            .font(CommunityFont.bold(14))
                            .foregroundStyle(Color.ppTextPrimary)

                        if readiness >= 100 {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 10))
                                Text(PPAdoptLang("community_readiness_complete"))
                                    .font(CommunityFont.medium(11))
                            }
                            .foregroundStyle(CommunityPalette.safe)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(CommunityPalette.safe.opacity(0.12), in: Capsule())
                        }
                    }

                    if let notice = store.missingFieldNotice(location.coordinate) {
                        Text(notice)
                            .font(CommunityFont.regular(12))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(PPAdoptLang("community_readiness_complete"))
                            .font(CommunityFont.medium(12))
                            .foregroundStyle(CommunityPalette.safe)
                    }
                }

                Spacer()
            }
        }
        .padding(14)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(tintColor.opacity(readiness >= 100 ? 0.35 : 0.18), lineWidth: 1)
        )
    }

    private var evidenceStudioCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.stack.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.indigo)
                        .frame(width: 34, height: 34)
                        .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(PPAdoptLang("community_media_title"))
                            .font(CommunityFont.bold(16, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                        Text(PPAdoptLang("community_media_privacy"))
                            .font(CommunityFont.regular(11))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }

                Spacer()

                Text(String(format: PPAdoptLang("community_media_count"), store.mediaAttachmentCount, 8))
                    .font(CommunityFont.bold(12))
                    .foregroundStyle(store.mediaAttachmentCount > 0 ? CommunityPalette.safe : Color.ppTextSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        (store.mediaAttachmentCount > 0 ? CommunityPalette.safe : Color.ppTextSecondary).opacity(0.12),
                        in: Capsule()
                    )
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    // Add Media Hero Button
                    Button {
                        CommunityHaptics.light()
                        activeSheet = .media
                    } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(Color.indigo.opacity(0.12))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color.indigo)
                            }
                            Text(PPAdoptLang("community_add_media"))
                                .font(CommunityFont.bold(12))
                                .foregroundStyle(Color.indigo)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .frame(width: 104, height: 116)
                        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.indigo.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        )
                    }
                    .buttonStyle(CommunityPressStyle())
                    .disabled(store.mediaAttachmentCount >= 8)
                    .opacity(store.mediaAttachmentCount >= 8 ? 0.45 : 1)

                    // Local Media Thumbnails
                    ForEach(Array(store.media.enumerated()), id: \.offset) { index, source in
                        ZStack(alignment: .topTrailing) {
                            ZStack(alignment: .bottomLeading) {
                                if let img = source.previewImage {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 104, height: 116)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                } else {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(Color.black.opacity(0.85))
                                        .frame(width: 104, height: 116)
                                        .overlay(
                                            Image(systemName: "play.circle.fill")
                                                .font(.system(size: 32))
                                                .foregroundStyle(.white)
                                        )
                                }

                                if index == 0 {
                                    Text(PPAdoptLang("community_media_cover_badge"))
                                        .font(CommunityFont.bold(9))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.black.opacity(0.65), in: Capsule())
                                        .padding(6)
                                }

                                if source.isVideo {
                                    HStack(spacing: 3) {
                                        Image(systemName: "video.fill")
                                            .font(.system(size: 8))
                                        Text(PPAdoptLang("community_media_video_badge"))
                                            .font(CommunityFont.bold(9))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.65), in: Capsule())
                                    .padding(6)
                                }
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.ppBorder.opacity(0.8), lineWidth: 0.8)
                            )

                            // Remove Button
                            Button {
                                CommunityHaptics.medium()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                    store.removeMedia(at: index)
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 20))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color.red)
                                    .shadow(color: Color.black.opacity(0.25), radius: 2)
                            }
                            .offset(x: 5, y: -5)
                        }
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }

            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(CommunityPalette.safe)
                Text(PPAdoptLang("community_media_safe_inspection"))
                    .font(CommunityFont.regular(11))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private var petSelectorHeader: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle((kind == .missing ? CommunityPalette.missing : CommunityPalette.found))
                .frame(width: 34, height: 34)
                .background((kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 1) {
                Text(PPAdoptLang("community_select_pet"))
                    .font(CommunityFont.bold(16, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(PPAdoptLang("community_select_pet_message"))
                    .font(CommunityFont.regular(11))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
    }

    @ViewBuilder
    private func petProfileChip(for pet: PPPetProfile, isSelected: Bool) -> some View {
        let bgFill: Color = isSelected ? (kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.1) : Color.ppSecondarySurface
        let borderColor: Color = isSelected ? (kind == .missing ? CommunityPalette.missing : CommunityPalette.found) : Color.clear

        Button {
            CommunityHaptics.selection()
            store.selectPetProfile(pet)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill((kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.12))
                        .frame(width: 36, height: 36)
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 16))
                        .foregroundStyle((kind == .missing ? CommunityPalette.missing : CommunityPalette.found))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(pet.name)
                        .font(CommunityFont.bold(14))
                        .foregroundStyle(Color.ppTextPrimary)
                    if let breed = pet.breed, !breed.isEmpty {
                        Text(breed)
                            .font(CommunityFont.regular(11))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle((kind == .missing ? CommunityPalette.missing : CommunityPalette.found))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                bgFill,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(borderColor, lineWidth: 1.5)
            )
        }
        .buttonStyle(CommunityPressStyle())
    }

    private var petSelectorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            petSelectorHeader

            if store.loadingPets {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 10)
            } else if store.pets.isEmpty {
                Text(PPAdoptLang("community_no_pet_profiles"))
                    .font(CommunityFont.regular(14))
                    .foregroundStyle(Color.ppTextSecondary)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(store.pets, id: \.petID) { pet in
                            let isSelected = store.selectedPetID == pet.petID
                            petProfileChip(for: pet, isSelected: isSelected)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private var petDnaCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.purple)
                    .frame(width: 34, height: 34)
                    .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 1) {
                    Text(PPAdoptLang("community_appearance_title"))
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPAdoptLang("community_appearance_message"))
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            if kind == .found {
                // Species Quick Selector
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(PPAdoptLang("community_species"))
                            .font(CommunityFont.bold(13))
                            .foregroundStyle(Color.ppTextPrimary)
                        Spacer()
                        Button {
                            CommunityHaptics.light()
                            activeSheet = .species
                        } label: {
                            HStack(spacing: 4) {
                                Text(PPAdoptLang("community_species_other"))
                                    .font(CommunityFont.medium(12))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(CommunityPalette.found)
                        }
                    }

                    let quickSpecies: [CommunitySpeciesQuickOption] = [
                        CommunitySpeciesQuickOption(id: "cat", symbol: "cat.fill", nameAr: "قطط", nameEn: "Cats"),
                        CommunitySpeciesQuickOption(id: "dog", symbol: "dog.fill", nameAr: "كلاب", nameEn: "Dogs"),
                        CommunitySpeciesQuickOption(id: "bird", symbol: "bird.fill", nameAr: "طيور", nameEn: "Birds"),
                        CommunitySpeciesQuickOption(id: "rabbit", symbol: "hare.fill", nameAr: "أرانب", nameEn: "Rabbits"),
                        CommunitySpeciesQuickOption(id: "other", symbol: "sparkles", nameAr: "أخرى", nameEn: "Other")
                    ]

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickSpecies) { opt in
                                let isSelected = isSpeciesQuickOptionSelected(opt, all: quickSpecies)
                                Button {
                                    CommunityHaptics.selection()
                                    if opt.id == "other" {
                                        activeSheet = .species
                                    } else {
                                        store.species = Language.isRTL() ? opt.nameAr : opt.nameEn
                                        store.selectedKind = store.availableKinds.first(where: {
                                            $0.localizedName.contains(opt.nameAr) || $0.localizedName.contains(opt.nameEn)
                                        })
                                        store.selectedBreed = nil
                                        store.breed = ""
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: opt.symbol)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(opt.localizedName)
                                            .font(CommunityFont.bold(13))
                                    }
                                    .foregroundStyle(isSelected ? .white : Color.ppTextPrimary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        isSelected ? CommunityPalette.found : Color.ppSecondarySurface,
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().stroke(isSelected ? Color.clear : Color.ppBorder.opacity(0.6), lineWidth: 0.8)
                                    )
                                }
                                .buttonStyle(CommunityPressStyle())
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                // Breed Selector Card
                VStack(alignment: .leading, spacing: 6) {
                    Text(PPAdoptLang("Breed"))
                        .font(CommunityFont.bold(13))
                        .foregroundStyle(Color.ppTextPrimary)

                    Button {
                        CommunityHaptics.light()
                        activeSheet = .breed
                    } label: {
                        HStack {
                            Text(store.breed.isEmpty ? PPAdoptLang("Breed") : store.breed)
                                .font(CommunityFont.medium(14))
                                .foregroundStyle(store.breed.isEmpty ? Color.ppTextSecondary : Color.ppTextPrimary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(CommunityPressStyle())
                }
            }

            // Gender Twin Cards
            VStack(alignment: .leading, spacing: 6) {
                Text(PPAdoptLang("Gender"))
                    .font(CommunityFont.bold(13))
                    .foregroundStyle(Color.ppTextPrimary)

                HStack(spacing: 8) {
                    let genders = [
                        (id: "male", nameKey: "community_gender_male", symbol: "figure.stand", tint: Color.blue),
                        (id: "female", nameKey: "community_gender_female", symbol: "figure.stand.dress", tint: Color.pink),
                        (id: "unknown", nameKey: "community_gender_unknown", symbol: "questionmark", tint: Color.gray)
                    ]

                    ForEach(genders, id: \.id) { g in
                        let isSelected = store.sex.lowercased() == g.id || store.sex == PPAdoptLang(g.nameKey)
                        Button {
                            CommunityHaptics.selection()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                store.sex = PPAdoptLang(g.nameKey)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: g.symbol)
                                    .font(.system(size: 13, weight: .bold))
                                Text(PPAdoptLang(g.nameKey))
                                    .font(CommunityFont.bold(13))
                            }
                            .foregroundStyle(isSelected ? .white : Color.ppTextPrimary)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(
                                isSelected ? g.tint : Color.ppSecondarySurface,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.clear : Color.ppBorder.opacity(0.5), lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(CommunityPressStyle())
                    }
                }
            }

            // Size 3-Tier Pill
            VStack(alignment: .leading, spacing: 6) {
                Text(PPAdoptLang("community_size"))
                    .font(CommunityFont.bold(13))
                    .foregroundStyle(Color.ppTextPrimary)

                HStack(spacing: 8) {
                    let sizes = [
                        (id: "small", nameKey: "community_size_small"),
                        (id: "medium", nameKey: "community_size_medium"),
                        (id: "large", nameKey: "community_size_large")
                    ]

                    ForEach(sizes, id: \.id) { s in
                        let isSelected = store.size.lowercased() == s.id || store.size == PPAdoptLang(s.nameKey)
                        Button {
                            CommunityHaptics.selection()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                store.size = PPAdoptLang(s.nameKey)
                            }
                        } label: {
                            Text(PPAdoptLang(s.nameKey))
                                .font(CommunityFont.bold(13))
                                .foregroundStyle(isSelected ? .white : Color.ppTextPrimary)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(
                                    isSelected ? CommunityPalette.found : Color.ppSecondarySurface,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(isSelected ? Color.clear : Color.ppBorder.opacity(0.5), lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(CommunityPressStyle())
                    }
                }
            }

            // Visual Color Swatches
            VStack(alignment: .leading, spacing: 8) {
                Text(PPAdoptLang("community_colors"))
                    .font(CommunityFont.bold(13))
                    .foregroundStyle(Color.ppTextPrimary)

                let colorOptions: [CommunityColorOption] = [
                    CommunityColorOption(id: "white", nameAr: "أبيض", nameEn: "White", color: Color.white, isLight: true),
                    CommunityColorOption(id: "black", nameAr: "أسود", nameEn: "Black", color: Color(white: 0.15), isLight: false),
                    CommunityColorOption(id: "brown", nameAr: "بني", nameEn: "Brown", color: Color(red: 0.52, green: 0.32, blue: 0.18), isLight: false),
                    CommunityColorOption(id: "beige", nameAr: "بيج / ذهبي", nameEn: "Beige / Gold", color: Color(red: 0.91, green: 0.78, blue: 0.62), isLight: true),
                    CommunityColorOption(id: "gray", nameAr: "رمادي", nameEn: "Gray", color: Color.gray, isLight: false),
                    CommunityColorOption(id: "orange", nameAr: "مشمشي / برتقالي", nameEn: "Ginger / Orange", color: Color.orange, isLight: false),
                    CommunityColorOption(id: "pattern", nameAr: "مرقش / تايجر", nameEn: "Patterned / Tabby", color: Color.purple, isLight: false)
                ]

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(colorOptions) { opt in
                            let name = opt.localizedName
                            let isSelected = store.selectedColors.contains(name) || store.selectedColors.contains(opt.nameAr) || store.selectedColors.contains(opt.nameEn)
                            Button {
                                CommunityHaptics.selection()
                                store.toggleColor(name)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(opt.color)
                                        .frame(width: 14, height: 14)
                                        .overlay(Circle().stroke(Color.gray.opacity(0.4), lineWidth: 0.8))
                                    Text(name)
                                        .font(CommunityFont.medium(12))
                                        .foregroundStyle(isSelected ? .white : Color.ppTextPrimary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? CommunityPalette.found : Color.ppSecondarySurface,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().stroke(isSelected ? Color.clear : Color.ppBorder.opacity(0.6), lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(CommunityPressStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }

                // Custom Color Tag Field
                TextField(PPAdoptLang("community_colors"), text: $store.colors)
                    .font(CommunityFont.regular(13))
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // Distinctive Marks
            VStack(alignment: .leading, spacing: 6) {
                Text(PPAdoptLang("community_marks"))
                    .font(CommunityFont.bold(13))
                    .foregroundStyle(Color.ppTextPrimary)
                TextField(PPAdoptLang("community_marks"), text: $store.distinctiveMarks)
                    .font(CommunityFont.regular(14))
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private func isSpeciesQuickOptionSelected(_ opt: CommunitySpeciesQuickOption, all: [CommunitySpeciesQuickOption]) -> Bool {
        if store.species == opt.nameAr || store.species == opt.nameEn {
            return true
        }
        if opt.id == "other" && !store.species.isEmpty {
            let isKnownStandard = all.prefix(4).contains(where: {
                store.species == $0.nameAr || store.species == $0.nameEn
            })
            return !isKnownStandard
        }
        return false
    }

    private var custodyDossierCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "house.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(CommunityPalette.found)
                    .frame(width: 34, height: 34)
                    .background(CommunityPalette.found.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 1) {
                    Text(PPAdoptLang("community_custody"))
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPAdoptLang("community_details_message"))
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            VStack(spacing: 10) {
                let custodyOptions: [CommunityCustodyOption] = [
                    CommunityCustodyOption(
                        id: "with_reporter",
                        symbol: "house.fill",
                        tint: CommunityPalette.safe,
                        titleKey: "community_custody_with_me",
                        descKey: "community_custody_with_me_desc"
                    ),
                    CommunityCustodyOption(
                        id: "safe_location",
                        symbol: "cross.case.fill",
                        tint: Color.blue,
                        titleKey: "community_custody_safe_place",
                        descKey: "community_custody_safe_place_desc"
                    ),
                    CommunityCustodyOption(
                        id: "unknown",
                        symbol: "eye.fill",
                        tint: Color.orange,
                        titleKey: "community_custody_unknown",
                        descKey: "community_custody_unknown_desc"
                    )
                ]

                ForEach(custodyOptions) { option in
                    let isSelected = store.custodyStatus == option.id
                    Button {
                        CommunityHaptics.selection()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                            store.custodyStatus = option.id
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(option.tint.opacity(isSelected ? 0.2 : 0.1))
                                    .frame(width: 40, height: 40)
                                Image(systemName: option.symbol)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(option.tint)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(PPAdoptLang(option.titleKey))
                                    .font(CommunityFont.bold(14))
                                    .foregroundStyle(isSelected ? Color.ppTextPrimary : Color.ppTextSecondary)
                                Text(PPAdoptLang(option.descKey))
                                    .font(CommunityFont.regular(11))
                                    .foregroundStyle(Color.ppTextSecondary.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer()

                            ZStack {
                                Circle()
                                    .stroke(isSelected ? option.tint : Color.ppBorder, lineWidth: 1.5)
                                    .frame(width: 22, height: 22)
                                if isSelected {
                                    Circle()
                                        .fill(option.tint)
                                        .frame(width: 14, height: 14)
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                        }
                        .padding(14)
                        .background(
                            isSelected ? option.tint.opacity(0.06) : Color.ppSecondarySurface,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isSelected ? option.tint.opacity(0.6) : Color.clear, lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(CommunityPressStyle())
                }
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private var geospatialRadarCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "location.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(CommunityPalette.missing)
                    .frame(width: 34, height: 34)
                    .background(CommunityPalette.missing.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 1) {
                    Text(PPAdoptLang("community_location_title"))
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPAdoptLang("community_location_privacy"))
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            // Interactive City & District Chips
            HStack(spacing: 10) {
                // City Button
                Button {
                    CommunityHaptics.light()
                    activeSheet = .city
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PPAdoptLang("City"))
                            .font(CommunityFont.medium(11))
                            .foregroundStyle(Color.ppTextSecondary)
                        HStack {
                            Text(store.city.isEmpty ? PPAdoptLang("community_location_select_city") : store.city)
                                .font(CommunityFont.bold(14))
                                .foregroundStyle(store.city.isEmpty ? Color.ppTextSecondary : Color.ppTextPrimary)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(store.city.isEmpty ? Color.clear : CommunityPalette.found.opacity(0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(CommunityPressStyle())

                // District Button
                Button {
                    CommunityHaptics.light()
                    activeSheet = .district
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PPAdoptLang("community_district"))
                            .font(CommunityFont.medium(11))
                            .foregroundStyle(Color.ppTextSecondary)
                        HStack {
                            Text(store.district.isEmpty ? PPAdoptLang("community_location_select_district") : store.district)
                                .font(CommunityFont.bold(14))
                                .foregroundStyle(store.district.isEmpty ? Color.ppTextSecondary : Color.ppTextPrimary)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(store.district.isEmpty ? Color.clear : CommunityPalette.found.opacity(0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(CommunityPressStyle())
            }

            // Manual District Text Field Fallback
            VStack(alignment: .leading, spacing: 4) {
                Text(PPAdoptLang("community_location_manual_hint"))
                    .font(CommunityFont.regular(11))
                    .foregroundStyle(Color.ppTextSecondary)
                TextField(PPAdoptLang("community_district"), text: $store.district)
                    .font(CommunityFont.regular(14))
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Live GPS Beacon
            Button {
                CommunityHaptics.medium()
                location.request()
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill((location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing).opacity(0.15))
                            .frame(width: 32, height: 32)
                        Circle()
                            .fill(location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing)
                            .frame(width: 10, height: 10)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(locationTitle)
                            .font(CommunityFont.bold(14))
                            .foregroundStyle(location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing)
                        if location.coordinate != nil {
                            Text(PPAdoptLang("community_location_pulse_ready"))
                                .font(CommunityFont.regular(11))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }

                    Spacer()

                    Image(systemName: location.coordinate != nil ? "checkmark.circle.fill" : "location.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    (location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing).opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke((location.coordinate != nil ? CommunityPalette.safe : CommunityPalette.missing).opacity(0.3), lineWidth: 1)
                )
            }
            .buttonStyle(CommunityPressStyle())

            // Coarse Notice
            Label(PPAdoptLang("community_location_coarse_notice"), systemImage: "shield.lefthalf.filled")
                .font(CommunityFont.regular(11))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private var locationTitle: String {
        switch location.state {
        case .idle: return PPAdoptLang("community_use_current_location")
        case .requesting: return PPAdoptLang("community_location_requesting")
        case .ready: return PPAdoptLang("community_location_ready")
        case .denied: return PPAdoptLang("community_location_denied")
        case .failed: return PPAdoptLang("community_location_failed")
        }
    }

    private var timelineStoryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .frame(width: 34, height: 34)
                    .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 1) {
                    Text(PPAdoptLang("community_details_title"))
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPAdoptLang("community_details_message"))
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            // Date & Time Picker
            PPPetDateField(title: PPAdoptLang(kind == .missing ? "community_lost_at" : "community_found_at"), selection: $store.eventDate, maximum: Date(), includesTime: true)
            .font(CommunityFont.medium(14))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Guided Story Text Area
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    if store.descriptionText.isEmpty {
                        Text(PPAdoptLang(kind == .missing ? "community_story_placeholder_missing" : "community_story_placeholder_found"))
                            .font(CommunityFont.regular(14))
                            .foregroundStyle(Color.ppTextSecondary.opacity(0.75))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $store.descriptionText)
                        .font(CommunityFont.regular(14))
                        .frame(minHeight: 110)
                        .padding(8)
                        .background(Color.clear)
                }
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(store.descriptionText.isEmpty ? Color.clear : CommunityPalette.found.opacity(0.3), lineWidth: 1)
                )

                HStack {
                    Spacer()
                    Text("\(store.descriptionText.count) حرف")
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            if kind == .missing {
                CommunityField(title: PPAdoptLang("community_wearing"), text: $store.wearing)

                Toggle(isOn: $store.rewardOffered) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color.orange)
                        Text(PPAdoptLang("community_reward"))
                            .font(CommunityFont.medium(14))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private var identificationVaultCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(CommunityPalette.safe)
                    .frame(width: 34, height: 34)
                    .background(CommunityPalette.safe.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 1) {
                    Text(PPAdoptLang("community_ident_vault_title"))
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPAdoptLang("community_identification_privacy"))
                        .font(CommunityFont.regular(11))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }

            if kind == .missing {
                Toggle(PPAdoptLang("community_microchipped"), isOn: $store.microchipped)
                    .font(CommunityFont.medium(14))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if kind == .found || store.microchipped {
                CommunityField(title: PPAdoptLang("community_microchip_optional"), text: $store.microchipID)
            }

            CommunityField(title: PPAdoptLang("community_ring_tag_optional"), text: $store.ringTag)

            Label(PPAdoptLang("community_ident_vault_note"), systemImage: "key.fill")
                .font(CommunityFont.regular(11))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.red)
            Text(message)
                .font(CommunityFont.medium(13))
                .foregroundStyle(Color.red)
            Spacer()
        }
        .padding(14)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var floatingActionDock: some View {
        VStack(spacing: 8) {
            if let notice = store.missingFieldNotice(location.coordinate) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle")
                        .font(.system(size: 12, weight: .medium))
                    Text(notice)
                        .font(CommunityFont.medium(12))
                }
                .foregroundStyle(Color.ppTextSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.ppSurface.opacity(0.92), in: Capsule())
                .shadow(color: Color.black.opacity(0.06), radius: 4, y: 2)
            }

            Button {
                CommunityHaptics.success()
                Task { await store.submit(coordinate: location.coordinate) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text(PPAdoptLang("community_submit_instant_match"))
                        .font(CommunityFont.bold(17, relativeTo: .headline))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(
                    LinearGradient(
                        colors: kind == .missing
                            ? [Color.orange, Color.red.opacity(0.85)]
                            : [CommunityPalette.found, CommunityPalette.safe],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .shadow(
                    color: (kind == .missing ? CommunityPalette.missing : CommunityPalette.found).opacity(0.35),
                    radius: 12,
                    y: 5
                )
            }
            .buttonStyle(CommunityPressStyle())
            .disabled(!store.canSubmit || !store.submissionLocationIsAvailable(location.coordinate) || store.submitting)
            .opacity((!store.canSubmit || !store.submissionLocationIsAvailable(location.coordinate) || store.submitting) ? 0.45 : 1.0)
            .accessibilityHint(PPAdoptLang("community_submit_review_hint"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
        .overlay(
            VStack {
                Divider()
                Spacer()
            }
        )
    }
}

// MARK: - Dedicated Picker Sheets

private struct CommunityCityPickerSheet: View {
    let cities: [CityModel]
    @Binding var selectedCity: CityModel?
    let onSelect: (CityModel) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var search = ""

    var filtered: [CityModel] {
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return cities }
        return cities.filter {
            ($0.localizedName).localizedCaseInsensitiveContains(search) ||
            ($0.name ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.ppTextSecondary)
                        TextField(PPAdoptLang("community_search_placeholder"), text: $search)
                            .font(CommunityFont.regular(15))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)

                    List(filtered, id: \.cityID) { city in
                        Button {
                            CommunityHaptics.selection()
                            selectedCity = city
                            onSelect(city)
                            presentationMode.wrappedValue.dismiss()
                        } label: {
                            HStack {
                                Text(city.localizedName)
                                    .font(CommunityFont.medium(16))
                                    .foregroundStyle(Color.ppTextPrimary)
                                Spacer()
                                if selectedCity?.cityID == city.cityID {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(CommunityPalette.found)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .padding(.top, 12)
            }
            .navigationTitle(PPAdoptLang("community_location_select_city"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

private struct CommunityDistrictPickerSheet: View {
    let areas: [StateModel]
    @Binding var selectedArea: StateModel?
    let onSelect: (StateModel) -> Void
    @Binding var manualDistrict: String
    @Environment(\.presentationMode) private var presentationMode
    @State private var search = ""

    var filtered: [StateModel] {
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return areas }
        return areas.filter {
            ($0.localizedName).localizedCaseInsensitiveContains(search) ||
            ($0.arName ?? "").localizedCaseInsensitiveContains(search) ||
            ($0.enName ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.ppTextSecondary)
                        TextField(PPAdoptLang("community_search_placeholder"), text: $search)
                            .font(CommunityFont.regular(15))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)

                    List {
                        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                CommunityHaptics.selection()
                                manualDistrict = search.trimmingCharacters(in: .whitespacesAndNewlines)
                                selectedArea = nil
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(CommunityPalette.found)
                                    Text("\(PPAdoptLang("community_location_manual_hint")): \(search)")
                                        .font(CommunityFont.bold(15))
                                        .foregroundStyle(CommunityPalette.found)
                                }
                            }
                        }

                        ForEach(filtered, id: \.stateID) { area in
                            Button {
                                CommunityHaptics.selection()
                                selectedArea = area
                                manualDistrict = area.localizedName
                                onSelect(area)
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Text(area.localizedName)
                                        .font(CommunityFont.medium(16))
                                        .foregroundStyle(Color.ppTextPrimary)
                                    Spacer()
                                    if selectedArea?.stateID == area.stateID {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CommunityPalette.found)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .padding(.top, 12)
            }
            .navigationTitle(PPAdoptLang("community_location_select_district"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

private struct CommunitySpeciesPickerSheet: View {
    let kinds: [MainKindsModel]
    @Binding var selectedKind: MainKindsModel?
    @Binding var speciesString: String
    let onSelect: (MainKindsModel) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var search = ""

    var filtered: [MainKindsModel] {
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return kinds }
        return kinds.filter {
            ($0.localizedName).localizedCaseInsensitiveContains(search) ||
            ($0.kindNameAr ?? "").localizedCaseInsensitiveContains(search) ||
            ($0.kindNameEn ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.ppTextSecondary)
                        TextField(PPAdoptLang("community_search_placeholder"), text: $search)
                            .font(CommunityFont.regular(15))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)

                    List {
                        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                CommunityHaptics.selection()
                                speciesString = search.trimmingCharacters(in: .whitespacesAndNewlines)
                                selectedKind = nil
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(CommunityPalette.found)
                                    Text("\(search)")
                                        .font(CommunityFont.bold(15))
                                        .foregroundStyle(CommunityPalette.found)
                                }
                            }
                        }

                        ForEach(filtered, id: \.id) { kind in
                            Button {
                                CommunityHaptics.selection()
                                selectedKind = kind
                                speciesString = kind.localizedName
                                onSelect(kind)
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Text(kind.localizedName)
                                        .font(CommunityFont.medium(16))
                                        .foregroundStyle(Color.ppTextPrimary)
                                    Spacer()
                                    if selectedKind?.id == kind.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CommunityPalette.found)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .padding(.top, 12)
            }
            .navigationTitle(PPAdoptLang("community_species"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

private struct CommunityBreedPickerSheet: View {
    let breeds: [SubKindModel]
    @Binding var selectedBreed: SubKindModel?
    @Binding var breedString: String
    let onSelect: (SubKindModel) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var search = ""

    var filtered: [SubKindModel] {
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return breeds }
        return breeds.filter {
            ($0.localizedName).localizedCaseInsensitiveContains(search) ||
            ($0.subKindNameAr ?? "").localizedCaseInsensitiveContains(search) ||
            ($0.subKindNameEn ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.ppTextSecondary)
                        TextField(PPAdoptLang("community_search_placeholder"), text: $search)
                            .font(CommunityFont.regular(15))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)

                    List {
                        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                CommunityHaptics.selection()
                                breedString = search.trimmingCharacters(in: .whitespacesAndNewlines)
                                selectedBreed = nil
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(CommunityPalette.found)
                                    Text("\(search)")
                                        .font(CommunityFont.bold(15))
                                        .foregroundStyle(CommunityPalette.found)
                                }
                            }
                        }

                        ForEach(filtered, id: \.id) { breed in
                            Button {
                                CommunityHaptics.selection()
                                selectedBreed = breed
                                breedString = breed.localizedName
                                onSelect(breed)
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Text(breed.localizedName)
                                        .font(CommunityFont.medium(16))
                                        .foregroundStyle(Color.ppTextPrimary)
                                    Spacer()
                                    if selectedBreed?.id == breed.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(CommunityPalette.found)
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .padding(.top, 12)
            }
            .navigationTitle(PPAdoptLang("Breed"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

private struct CommunityFormCard<Content: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let message: String
    let content: Content

    init(symbol: String, tint: Color, title: String, message: String, @ViewBuilder content: () -> Content) {
        self.symbol = symbol; self.tint = tint; self.title = title; self.message = message; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).frame(width: 38, height: 38).background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(CommunityFont.bold(17, relativeTo: .headline)).foregroundStyle(Color.ppTextPrimary)
                    Text(message).font(CommunityFont.regular(12, relativeTo: .caption)).foregroundStyle(Color.ppTextSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            content
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
    }
}

private struct CommunityField: View {
    let title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(CommunityFont.medium(12, relativeTo: .caption)).foregroundStyle(Color.ppTextSecondary)
            TextField(title, text: $text)
                .font(CommunityFont.regular(15))
                .padding(.horizontal, 12)
                .frame(minHeight: 45)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
        }
        .frame(maxWidth: .infinity)
    }
}

private struct CommunityMediaPicker: UIViewControllerRepresentable {
    let maximumCount: Int
    let completion: ([PPCommunityMediaSource]) -> Void
    let failure: (PPCommunityError) -> Void

    init(
        maximumCount: Int,
        completion: @escaping ([PPCommunityMediaSource]) -> Void,
        failure: @escaping (PPCommunityError) -> Void
    ) {
        self.maximumCount = maximumCount
        self.completion = completion
        self.failure = failure
    }

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion, failure: failure) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = min(max(maximumCount, 1), 8)
        config.filter = .any(of: [.images, .videos])
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let completion: ([PPCommunityMediaSource]) -> Void
        let failure: (PPCommunityError) -> Void

        init(
            completion: @escaping ([PPCommunityMediaSource]) -> Void,
            failure: @escaping (PPCommunityError) -> Void
        ) {
            self.completion = completion
            self.failure = failure
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else { completion([]); return }
            let videoResultCount = results.filter {
                !$0.itemProvider.canLoadObject(ofClass: UIImage.self)
            }.count
            // Mirror the server and service contract before loading large file
            // representations into memory. A mixed batch permits one video.
            guard videoResultCount <= 1 else {
                failure(.mediaTooLarge)
                return
            }
            let group = DispatchGroup()
            let lock = NSLock()
            var indexed: [(Int, PPCommunityMediaSource)] = []
            var didFailToLoad = false
            for (index, result) in results.enumerated() {
                let provider = result.itemProvider
                group.enter()
                if provider.canLoadObject(ofClass: UIImage.self) {
                    provider.loadObject(ofClass: UIImage.self) { object, _ in
                        if let image = object as? UIImage, let source = try? PPCommunityMediaSource(image: image) {
                            lock.lock(); indexed.append((index, source)); lock.unlock()
                        } else {
                            lock.lock(); didFailToLoad = true; lock.unlock()
                        }
                        group.leave()
                    }
                } else {
                    let typeIdentifier = provider.hasItemConformingToTypeIdentifier(UTType.quickTimeMovie.identifier) ? UTType.quickTimeMovie.identifier : UTType.movie.identifier
                    provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                        let fileSize: Int
                        if let url,
                           let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
                           let size = values.fileSize {
                            fileSize = size
                        } else {
                            fileSize = 0
                        }
                        if let url,
                           fileSize > 0,
                           fileSize <= (60 * 1024 * 1024) - 1,
                           let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                           let source = try? PPCommunityMediaSource(data: data, contentType: typeIdentifier == UTType.quickTimeMovie.identifier ? "video/quicktime" : "video/mp4") {
                            lock.lock(); indexed.append((index, source)); lock.unlock()
                        } else {
                            lock.lock(); didFailToLoad = true; lock.unlock()
                        }
                        group.leave()
                    }
                }
            }
            group.notify(queue: .main) {
                lock.lock()
                let sources = indexed.sorted { $0.0 < $1.0 }.map(\.1)
                let failed = didFailToLoad || sources.count != results.count ||
                    sources.reduce(0) { $0 + $1.data.count } > 80 * 1024 * 1024
                lock.unlock()
                if failed {
                    self.failure(.mediaTooLarge)
                } else {
                    self.completion(sources)
                }
            }
        }
    }
}

@MainActor
private final class CommunityDetailStore: ObservableObject {
    @Published var item: [String: Any]
    @Published var loading = false
    @Published var actionInProgress = false
    @Published var errorMessage: String?
    @Published var showsSighting = false
    @Published var showsShare = false
    let kind: CommunityCaseKind

    init(item: [String: Any], kind: CommunityCaseKind) { self.item = item; self.kind = kind }

    func reload() async {
        let id = communityID(item)
        guard !id.isEmpty else { return }
        loading = true
        do { item = try await PPCommunityService.shared.detail(action: kind == .missing ? "missing_detail" : "found_detail", id: id) }
        catch { errorMessage = error.localizedDescription }
        loading = false
    }

    func confirmReunion() async {
        guard kind == .missing else { return }
        actionInProgress = true
        do {
            let result = try await PPCommunityService.shared.transition("confirmPetReunion", payload: [
                "caseId": communityID(item), "expectedVersion": communityInt(item["version"])
            ], prefix: "reunion")
            item["status"] = result["status"]
            item["version"] = result["version"]
        } catch { errorMessage = error.localizedDescription }
        actionInProgress = false
    }
}

private struct CommunityLostFoundDetailScreen: View {
    @StateObject private var store: CommunityDetailStore
    @State private var reportRequested = false
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let sightingsEnabled: Bool

    init(item: [String: Any], kind: CommunityCaseKind, sightingsEnabled: Bool) {
        _store = StateObject(wrappedValue: CommunityDetailStore(item: item, kind: kind))
        self.sightingsEnabled = sightingsEnabled
    }

    private var isOwner: Bool {
        let uid = UserManager.shared().currentUser?.id ?? ""
        return !uid.isEmpty && [communityString(store.item["ownerUid"]), communityString(store.item["reporterUid"])].contains(uid)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.ppBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    CommunityRemoteMedia(url: PPCommunityService.shared.primaryImageURL(in: store.item)).frame(height: 320).clipShape(RoundedRectangle(cornerRadius: 26))
                    detailHeader
                    Text(communityString(store.item["description"])).font(CommunityFont.regular(16, relativeTo: .body)).foregroundStyle(Color.ppTextPrimary).lineSpacing(4)
                    privacyCard
                    if let error = store.errorMessage { Text(error).font(CommunityFont.medium(14)).foregroundStyle(.red).padding(14).background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14)) }
                    if !isOwner {
                        Button {
                            guard UserManager.shared().isUserLoggedIn() else {
                                UserManager.showPromptOnTopController()
                                return
                            }
                            reportRequested = true
                        } label: {
                            Label(PPAdoptLang("community_report_content"), systemImage: "exclamationmark.bubble")
                                .font(CommunityFont.medium(14))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    Spacer().frame(height: 90)
                }
                .frame(maxWidth: 760)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            actionDock
        }
        .navigationBarHidden(true)
        .task { await store.reload() }
        .sheet(isPresented: $store.showsSighting) { CommunitySightingFormScreen(caseID: communityID(store.item)) { store.showsSighting = false; Task { await store.reload() } } }
        .sheet(isPresented: $store.showsShare) { CommunityShareSheet(items: [communityTitle(store.item), communityArea(store.item), PPAdoptLang("community_share_privacy_note")]) }
        .sheet(isPresented: $reportRequested) { CommunityContentReportScreen(targetType: store.kind == .missing ? "missing_case" : "found_report", targetID: communityID(store.item)) { reportRequested = false } }
    }

    private var privacyCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill").foregroundStyle(CommunityPalette.safe)
            Text(PPAdoptLang("community_location_coarse_notice")).font(CommunityFont.regular(13)).foregroundStyle(Color.ppTextSecondary)
            Spacer()
        }.padding(14).background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var detailHeader: some View {
        let identity = VStack(alignment: .leading, spacing: 4) {
            Text(communityTitle(store.item))
                .font(CommunityFont.bold(29, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Label(communityArea(store.item), systemImage: "mappin.and.ellipse")
                .font(CommunityFont.medium(14))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        let share = Button { store.showsShare = true } label: {
            Image(systemName: "square.and.arrow.up")
                .frame(width: 44, height: 44)
                .background(Color.ppSurface, in: Circle())
        }
        .accessibilityLabel(PPAdoptLang("Share"))
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) { identity; share }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack { identity; Spacer(); share }
        }
    }

    private var actionDock: some View {
        VStack(spacing: 0) {
            Divider()
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 10) { actionButtons }
                } else {
                    HStack(spacing: 12) { actionButtons }
                }
            }
            .padding(14)
            .background(Color.ppElevatedSurface)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button { presentationMode.wrappedValue.dismiss() } label: {
            Text(PPAdoptLang("Back"))
                .font(CommunityFont.bold(15))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16))
        }
        if store.kind == .missing && (isOwner || sightingsEnabled) {
            Button {
                guard UserManager.shared().isUserLoggedIn() else {
                    UserManager.showPromptOnTopController()
                    return
                }
                if isOwner { Task { await store.confirmReunion() } } else { store.showsSighting = true }
            } label: {
                Label(
                    PPAdoptLang(isOwner ? "community_confirm_reunion" : "community_submit_sighting"),
                    systemImage: isOwner ? "house.and.flag.fill" : "eye.fill"
                )
                .font(CommunityFont.bold(15))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(isOwner ? CommunityPalette.safe : CommunityPalette.missing, in: RoundedRectangle(cornerRadius: 16))
            }
            .disabled(store.actionInProgress)
        }
    }
}

@MainActor
private final class CommunitySightingStore: ObservableObject {
    let caseID: String
    private(set) var sightingID: String
    @Published var descriptionText = ""
    @Published var seenAt = Date()
    @Published var confidence = 0.7
    @Published var media: [PPCommunityMediaSource] = []
    @Published private(set) var uploadedMediaAssetIDs: [String] = []
    @Published var submitting = false
    @Published var errorMessage: String?
    @Published var success = false
    private var draftOwnerUID: String
    private var draftPersistenceEnabled: Bool
    private var pendingCoordinate: CLLocationCoordinate2D?
    private var submissionPayloadLocked = false
    private var lockedSubmissionPayload: [String: Any]?

    private var draftKey: String {
        "sighting-form.\(caseID).\(draftOwnerUID)"
    }

    init(caseID: String) {
        self.caseID = caseID
        let currentUID = currentAuthenticatedUID()
        self.draftOwnerUID = currentUID.isEmpty ? UUID().uuidString.lowercased() : currentUID
        self.draftPersistenceEnabled = !currentUID.isEmpty
        self.sightingID = UUID().uuidString.lowercased()
        restoreDraft()
    }

    var mediaAttachmentCount: Int { min(6, uploadedMediaAssetIDs.count + media.count) }
    var restoredCoordinate: CLLocationCoordinate2D? { pendingCoordinate }
    var canSubmit: Bool {
        lockedSubmissionPayload != nil || !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func submissionLocationIsAvailable(_ liveCoordinate: CLLocationCoordinate2D?) -> Bool {
        coordinateForSubmission(liveCoordinate) != nil
    }

    private var activeSessionOwnsDraft: Bool {
        let activeUID = currentAuthenticatedUID()
        return !activeUID.isEmpty && (draftOwnerUID == activeUID || !draftPersistenceEnabled)
    }

    func coordinateForSubmission(_ liveCoordinate: CLLocationCoordinate2D?) -> CLLocationCoordinate2D? {
        // A retry must preserve the coordinate that was part of the original
        // durable command payload rather than silently sampling a new one.
        if let lockedSubmissionPayload,
           let lockedCoordinate = communityCoordinate(from: lockedSubmissionPayload) {
            return lockedCoordinate
        }
        return submissionPayloadLocked ? (pendingCoordinate ?? liveCoordinate) : (liveCoordinate ?? pendingCoordinate)
    }

    func persistDraft(
        coordinate: CLLocationCoordinate2D? = nil,
        lockSubmissionPayload: Bool = false,
        submissionPayload: [String: Any]? = nil
    ) {
        guard draftPersistenceEnabled else { return }
        if let coordinate { pendingCoordinate = coordinate }
        if let submissionPayload,
           JSONSerialization.isValidJSONObject(submissionPayload) {
            lockedSubmissionPayload = submissionPayload
            submissionPayloadLocked = true
        } else if lockSubmissionPayload {
            submissionPayloadLocked = true
        }
        var payload: [String: Any] = [
            "sightingID": sightingID,
            "descriptionText": descriptionText,
            "seenAt": seenAt.timeIntervalSince1970,
            "confidence": confidence,
            "uploadedMediaAssetIDs": uploadedMediaAssetIDs,
            "submissionPayloadLocked": submissionPayloadLocked
        ]
        if let lockedSubmissionPayload {
            payload["lockedSubmissionPayload"] = lockedSubmissionPayload
        }
        if let coordinate = pendingCoordinate {
            payload["latitude"] = coordinate.latitude
            payload["longitude"] = coordinate.longitude
        }
        CommunityDraftVault.save(payload, for: draftKey)
    }

    private func restoreDraft() {
        guard draftPersistenceEnabled,
              let payload = CommunityDraftVault.dictionary(for: draftKey) else { return }
        let storedID = communityString(payload["sightingID"])
        if !storedID.isEmpty { sightingID = storedID }
        descriptionText = communityString(payload["descriptionText"])
        if let seenTime = payload["seenAt"] as? Double, seenTime > 0 {
            seenAt = min(Date(), Date(timeIntervalSince1970: seenTime))
        }
        confidence = min(1, max(0, communityDouble(payload["confidence"], fallback: confidence)))
        if let locked = payload["lockedSubmissionPayload"] as? [String: Any],
           JSONSerialization.isValidJSONObject(locked) {
            lockedSubmissionPayload = locked
            submissionPayloadLocked = true
        } else {
            submissionPayloadLocked = false
        }
        uploadedMediaAssetIDs = communityOrderedUniqueStrings(
            payload["uploadedMediaAssetIDs"] as? [String] ?? [],
            maximum: 6
        )
        let latitude = communityDouble(payload["latitude"], fallback: .nan)
        let longitude = communityDouble(payload["longitude"], fallback: .nan)
        if latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude) {
            pendingCoordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
    }

    private func clearDraft() {
        if draftPersistenceEnabled { CommunityDraftVault.remove(draftKey) }
        pendingCoordinate = nil
        submissionPayloadLocked = false
        lockedSubmissionPayload = nil
        uploadedMediaAssetIDs = []
    }

    private func unlockDefinitivelyRejectedSubmission(after error: Error) {
        guard lockedSubmissionPayload != nil,
              !PPCommunityService.shouldRetainPendingSubmission(after: error) else {
            return
        }
        submissionPayloadLocked = false
        lockedSubmissionPayload = nil
        persistDraft()
    }

    func submit(coordinate: CLLocationCoordinate2D?) async {
        guard isUserCurrentlyLoggedIn() else {
            UserManager.showPromptOnTopController()
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            return
        }
        let activeUID = currentAuthenticatedUID()
        guard !activeUID.isEmpty else {
            UserManager.showPromptOnTopController()
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            return
        }
        if !draftPersistenceEnabled || draftOwnerUID != activeUID {
            draftOwnerUID = activeUID
            draftPersistenceEnabled = true
            persistDraft(coordinate: coordinate)
        }
        guard canSubmit,
              let coordinate = coordinateForSubmission(coordinate) else {
            errorMessage = PPAdoptLang("community_location_required")
            return
        }
        submitting = true
        errorMessage = nil
        do {
            if let lockedSubmissionPayload {
                _ = try await PPCommunityService.shared.submitSighting(payload: lockedSubmissionPayload)
            } else {
                var assetIDs = uploadedMediaAssetIDs
                if !media.isEmpty {
                    let uploaded = try await PPCommunityService.shared.uploadMedia(
                        media,
                        contextType: "sighting",
                        contextID: "\(caseID)~\(sightingID)"
                    )
                    uploadedMediaAssetIDs = communityOrderedUniqueStrings(
                        uploadedMediaAssetIDs + uploaded.assetIDs,
                        maximum: 6
                    )
                    media.removeAll()
                    assetIDs = uploadedMediaAssetIDs
                    persistDraft(coordinate: coordinate)
                }
                let submissionPayload: [String: Any] = [
                    "caseId": caseID, "sightingId": sightingID,
                    "seenAt": PPCommunityService.shared.isoString(seenAt),
                    "location": ["latitude": coordinate.latitude, "longitude": coordinate.longitude],
                    "description": descriptionText, "confidence": confidence,
                    "mediaAssetIds": assetIDs
                ]
                persistDraft(
                    coordinate: coordinate,
                    lockSubmissionPayload: true,
                    submissionPayload: submissionPayload
                )
                _ = try await PPCommunityService.shared.submitSighting(payload: submissionPayload)
            }
            success = true
            clearDraft()
        } catch {
            unlockDefinitivelyRejectedSubmission(after: error)
            errorMessage = PPCommunityError.userFacingErrorMessage(for: error)
        }
        submitting = false
    }
}

private struct CommunitySightingFormScreen: View {
    let onFinished: () -> Void
    @StateObject private var store: CommunitySightingStore
    @StateObject private var location = CommunityLocationProvider()
    @State private var picker = false
    @Environment(\.presentationMode) private var presentationMode
    init(caseID: String, onFinished: @escaping () -> Void) { self.onFinished = onFinished; _store = StateObject(wrappedValue: CommunitySightingStore(caseID: caseID)) }
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(PPAdoptLang("community_sighting_details"))) {
                    PPPetDateField(title: PPAdoptLang("community_seen_at"), selection: $store.seenAt, maximum: Date(), includesTime: true)
                    TextEditor(text: $store.descriptionText).frame(minHeight: 120).accessibilityLabel(PPAdoptLang("community_sighting_details"))
                    VStack(alignment: .leading) { Text(PPAdoptLang("community_confidence")); Slider(value: $store.confidence, in: 0...1, step: 0.1); Text(String(format: PPAdoptLang("community_confidence_value"), Int(store.confidence * 100))).font(CommunityFont.regular(12)).foregroundStyle(Color.ppTextSecondary) }
                }
                Section(header: Text(PPAdoptLang("community_location_title"))) {
                    Button { location.request() } label: { Label(location.coordinate == nil ? PPAdoptLang("community_use_current_location") : PPAdoptLang("community_location_ready"), systemImage: location.coordinate == nil ? "location" : "checkmark.circle.fill") }
                    Text(PPAdoptLang("community_location_privacy")).font(CommunityFont.regular(12)).foregroundStyle(Color.ppTextSecondary)
                }
                Section(header: Text(PPAdoptLang("community_media_title"))) {
                    Button(PPAdoptLang("community_add_optional_media")) { picker = true }
                        .disabled(store.mediaAttachmentCount >= 6)
                    if store.mediaAttachmentCount > 0 {
                        Text(String(format: PPAdoptLang("community_media_count"), store.mediaAttachmentCount, 6))
                    }
                }
                if let error = store.errorMessage { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button(PPAdoptLang("community_submit_sighting")) {
                        Task { await store.submit(coordinate: location.coordinate) }
                    }
                    .disabled(
                        store.submitting ||
                        !store.submissionLocationIsAvailable(location.coordinate) ||
                        !store.canSubmit
                    )
                }
            }
            .navigationTitle(PPAdoptLang("community_submit_sighting"))
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) { presentationMode.wrappedValue.dismiss() }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            if location.coordinate == nil, let restored = store.restoredCoordinate {
                location.coordinate = restored
                location.state = .ready
            }
        }
        .onChange(of: store.success) { if $0 { onFinished() } }
        .onDisappear {
            guard !store.success else { return }
            store.persistDraft(coordinate: store.coordinateForSubmission(location.coordinate))
        }
        .sheet(isPresented: $picker) {
            let remaining = max(0, 6 - store.mediaAttachmentCount)
            CommunityMediaPicker(
                maximumCount: max(1, remaining),
                completion: { sources in store.media.append(contentsOf: sources.prefix(remaining)) },
                failure: { error in store.errorMessage = PPCommunityError.userFacingErrorMessage(for: error) }
            )
        }
    }
}

@MainActor
private final class CommunityCollectionStore: ObservableObject {
    @Published var groups: [String: [[String: Any]]] = [:]
    @Published var items: [[String: Any]] = []
    @Published var loading = true
    @Published var errorMessage: String?
    private var generation = UUID()
    func clear() {
        generation = UUID()
        groups = [:]
        items = []
        loading = false
        errorMessage = PPAdoptLang("community_error_sign_in_required")
    }
    func loadActivity() async { await load(activity: true) }
    func loadSaved() async { await load(activity: false) }

    private func load(activity: Bool) async {
        let request = UUID()
        generation = request
        loading = true
        errorMessage = nil
        defer { if generation == request { loading = false } }
        guard let owner = PPCommunityService.customerUID else { clear(); return }
        do {
            if activity {
                let rows = try await PPCommunityService.shared.activity()
                guard generation == request, owner == PPCommunityService.customerUID else { return }
                groups = rows
            } else {
                let rows = try await PPCommunityService.shared.savedItems()
                guard generation == request, owner == PPCommunityService.customerUID else { return }
                items = rows
            }
        } catch {
            guard generation == request else { return }
            clear()
            errorMessage = PPCommunityService.adoptionError(error)
        }
    }
}

private struct CommunityActivityScreen: View {
    @StateObject private var store = CommunityCollectionStore()
    let messagingEnabled: Bool
    let initialApplicationID: String
    let applicationRoute: Bool
    @State private var didOpenInitialApplication = false
    let initialRecipientUID: String
    @State private var opensInitialApplicationDetail = false
    @State private var selectedApplicationID = ""
    @State private var intendedRecipient = ""
    private let order = ["adoptionApplications", "adoptionListings", "missingCases", "foundReports", "sightings", "matches"]

    init(messagingEnabled: Bool, initialApplicationID: String = "", applicationRoute: Bool = false,
         initialRecipientUID: String = "") {
        self.initialRecipientUID = initialRecipientUID
        self.messagingEnabled = messagingEnabled
        self.applicationRoute = applicationRoute
        self.initialApplicationID = initialApplicationID
    }

    var body: some View {
        ZStack { Color.ppBackground.ignoresSafeArea(); VStack(spacing: 0) { CommunityScreenHeader(title: PPAdoptLang("community_activity_title"), subtitle: PPAdoptLang("community_activity_message")); content } }
            .background {
                NavigationLink(
                    destination: CommunityAdoptionApplicationDetailScreen(
                        item: ["applicationId": selectedApplicationID, "routeRecipient": intendedRecipient],
                        messagingEnabled: messagingEnabled,
                        onChanged: { Task { await store.loadActivity() } }
                    ).id(selectedApplicationID),
                    isActive: $opensInitialApplicationDetail
                ) { EmptyView() }
                .hidden()
            }
            .navigationBarHidden(true)
            .task {
                openInitialApplicationIfAvailable()
                if !opensInitialApplicationDetail { await store.loadActivity() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                if !opensInitialApplicationDetail { Task { await store.loadActivity() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
                store.clear()
            }
    }

    private func openInitialApplicationIfAvailable() {
        guard !didOpenInitialApplication, applicationRoute || !initialApplicationID.isEmpty else { return }
        didOpenInitialApplication = true
        // The detail screen resolves the ID through the server-authorized callable.
        // Do not depend on the activity list's pagination or cached row contents.
        selectedApplicationID = initialApplicationID
        intendedRecipient = initialRecipientUID
        opensInitialApplicationDetail = true
    }
    @ViewBuilder private var content: some View {
        if store.loading { CommunityStateView(symbol: "clock", title: PPAdoptLang("community_loading_title"), message: PPAdoptLang("community_loading_message"), showsProgress: true) }
        else if let error = store.errorMessage { CommunityStateView(symbol: "exclamationmark.triangle", title: PPAdoptLang("community_error_title"), message: error, actionTitle: PPAdoptLang("Retry"), action: { Task { await store.loadActivity() } }) }
        else if store.groups.values.allSatisfy(\.isEmpty) { CommunityStateView(symbol: "tray", title: PPAdoptLang("community_activity_empty_title"), message: PPAdoptLang("community_activity_empty_message")) }
        else { ScrollView { LazyVStack(spacing: 18) { ForEach(order, id: \.self) { key in if let items = store.groups[key], !items.isEmpty { activitySection(key: key, items: items) } } }.frame(maxWidth: 820).padding(18).frame(maxWidth: .infinity) }.refreshable { await store.loadActivity() } }
    }
    private func activitySection(key: String, items: [[String: Any]]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PPAdoptLang("community_activity_\(key)")) .font(CommunityFont.bold(19, relativeTo: .headline)).foregroundStyle(Color.ppTextPrimary)
            ForEach(items.compactMap { item -> CommunityDirectoryItem? in
                let id = key == "adoptionApplications" ? communityString(item["applicationId"] ?? item["id"]) : communityID(item)
                return id.isEmpty ? nil : CommunityDirectoryItem(id: id, value: item)
            }) { entry in
                CommunityActivityRow(
                    item: entry.value,
                    group: key,
                    messagingEnabled: messagingEnabled,
                    openApplication: {
                        selectedApplicationID = entry.id
                        intendedRecipient = PPCommunityService.customerUID ?? ""
                        opensInitialApplicationDetail = true
                    }
                )
            }
        }
    }
}

private struct CommunityMatchSignal: Identifiable {
    let id: String
    let title: String
    let value: Double
}

@MainActor
private final class CommunityMatchDetailStore: ObservableObject {
    @Published var item: [String: Any]
    @Published var loading = true
    @Published var actionInProgress = false
    @Published var errorMessage: String?
    private var generation = UUID()

    init(item: [String: Any]) {
        self.item = item
    }

    func load() async {
        let matchID = communityID(item)
        guard !matchID.isEmpty else {
            loading = false
            errorMessage = PPAdoptLang("community_match_unavailable_message")
            return
        }
        let requestGeneration = UUID()
        generation = requestGeneration
        loading = true
        errorMessage = nil
        do {
            let latest = try await PPCommunityService.shared.matchDetail(id: matchID)
            guard generation == requestGeneration else { return }
            item = latest
        } catch {
            guard generation == requestGeneration else { return }
            errorMessage = error.localizedDescription
        }
        if generation == requestGeneration { loading = false }
    }

    func confirmReunion() async {
        let reunion = communityDictionary(item["reunion"])
        let caseID = communityString(reunion["caseId"])
        let expectedVersion = communityInt(reunion["expectedVersion"])
        let matchID = communityID(item)
        guard !caseID.isEmpty, !matchID.isEmpty, expectedVersion > 0 else {
            errorMessage = PPAdoptLang("community_match_reunion_refresh")
            return
        }
        actionInProgress = true
        errorMessage = nil
        do {
            _ = try await PPCommunityService.shared.transition("confirmPetReunion", payload: [
                "caseId": caseID,
                "matchId": matchID,
                "expectedVersion": expectedVersion
            ], prefix: "match-reunion")
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
        actionInProgress = false
    }
}

private struct CommunityMatchDetailScreen: View {
    @StateObject private var store: CommunityMatchDetailStore
    @State private var showsReunionConfirmation = false
    let messagingEnabled: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(item: [String: Any], messagingEnabled: Bool) {
        _store = StateObject(wrappedValue: CommunityMatchDetailStore(item: item))
        self.messagingEnabled = messagingEnabled
    }

    var body: some View {
        ZStack {
            Color.ppBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                CommunityScreenHeader(
                    title: PPAdoptLang("community_match_detail_title"),
                    subtitle: PPAdoptLang("community_match_detail_subtitle")
                )
                content
            }
        }
        .navigationBarHidden(true)
        .task { await store.load() }
        .confirmationDialog(
            PPAdoptLang("community_match_reunion_confirm_title"),
            isPresented: $showsReunionConfirmation,
            titleVisibility: .visible
        ) {
            Button(PPAdoptLang("community_match_reunion_confirm_action")) {
                Task { await store.confirmReunion() }
            }
            Button(PPAdoptLang("Cancel"), role: .cancel) {}
        } message: {
            Text(PPAdoptLang("community_match_reunion_confirm_message"))
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.loading {
            CommunityStateView(
                symbol: "sparkles",
                title: PPAdoptLang("community_match_loading_title"),
                message: PPAdoptLang("community_match_loading_message"),
                showsProgress: true
            )
        } else if let error = store.errorMessage, store.item.isEmpty {
            CommunityStateView(
                symbol: "exclamationmark.shield",
                title: PPAdoptLang("community_match_unavailable_title"),
                message: error,
                actionTitle: PPAdoptLang("Retry"),
                action: { Task { await store.load() } }
            )
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    identityCard
                    confidenceCard
                    if !signals.isEmpty { signalCard }
                    privacyCard
                    if let error = store.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(CommunityFont.medium(14))
                            .foregroundStyle(.red)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
                    }
                    actionCard
                }
                .frame(maxWidth: 760)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.load() }
        }
    }

    private var identityCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "pawprint.circle.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.purple)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(communityTitle(store.item))
                    .font(CommunityFont.bold(26, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(communityStatus(store.item))
                    .font(CommunityFont.bold(13, relativeTo: .subheadline))
                    .foregroundStyle(.purple)
                Text(statusMessage)
                    .font(CommunityFont.regular(14, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
        .accessibilityElement(children: .combine)
    }

    private var confidenceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            confidenceHeader
            if hasSafeEvaluation {
                ProgressView(value: score, total: 1)
                    .tint(.purple)
                    .accessibilityLabel(PPAdoptLang("community_match_confidence_title"))
                    .accessibilityValue(score.formatted(.percent.precision(.fractionLength(0))))
            }
            Text(PPAdoptLang(hasSafeEvaluation ? "community_match_confidence_\(confidenceBand)" : "community_match_confidence_protected"))
                .font(CommunityFont.medium(13))
                .foregroundStyle(Color.ppTextSecondary)
            matchFacts
            .font(CommunityFont.regular(13))
            .foregroundStyle(Color.ppTextSecondary)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
    }

    private var signalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(PPAdoptLang("community_match_signals_title"))
                .font(CommunityFont.bold(17, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
            Text(PPAdoptLang("community_match_signals_message"))
                .font(CommunityFont.regular(13))
                .foregroundStyle(Color.ppTextSecondary)
            ForEach(signals) { signal in
                signalRow(signal)
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
    }

    @ViewBuilder
    private var confidenceHeader: some View {
        let title = Label(
            PPAdoptLang("community_match_confidence_title"),
            systemImage: "gauge.with.dots.needle.67percent"
        )
        .font(CommunityFont.bold(17, relativeTo: .headline))
        .foregroundStyle(Color.ppTextPrimary)
        if hasSafeEvaluation {
            let percentage = Text(score.formatted(.percent.precision(.fractionLength(0))))
                .font(CommunityFont.bold(18, relativeTo: .headline).monospacedDigit())
                .foregroundStyle(.purple)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) { title; percentage }
            } else {
                HStack { title; Spacer(); percentage }
            }
        } else {
            title
        }
    }

    @ViewBuilder
    private var matchFacts: some View {
        let distance = optionalDouble("distanceKm").map {
            Label(
                String(format: PPAdoptLang("community_match_distance_format"), $0),
                systemImage: "point.topleft.down.to.point.bottomright.curvepath"
            )
        }
        let time = optionalDouble("timeDeltaHours").map {
            Label(
                String(format: PPAdoptLang("community_match_time_format"), $0),
                systemImage: "clock.arrow.circlepath"
            )
        }
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                if let distance { distance }
                if let time { time }
            }
        } else {
            HStack(spacing: 16) {
                if let distance { distance }
                if let time { time }
            }
        }
    }

    @ViewBuilder
    private func signalRow(_ signal: CommunityMatchSignal) -> some View {
        let isStrong = signal.value >= 0.75
        let isWeak = signal.value <= 0.25
        let isNeutral = abs(signal.value - 0.5) < 0.001
        let symbol = Image(systemName: isStrong ? "checkmark.seal.fill" : isWeak ? "xmark.circle.fill" : "circle.lefthalf.filled")
            .foregroundStyle(isStrong ? CommunityPalette.safe : isWeak ? Color.red : Color.orange)
            .accessibilityHidden(true)
        let title = Text(signal.title)
            .font(CommunityFont.medium(14))
            .foregroundStyle(Color.ppTextPrimary)
        let value = Text(isNeutral ? PPAdoptLang("community_match_signal_neutral") : signal.value.formatted(.percent.precision(.fractionLength(0))))
            .font(CommunityFont.medium(13).monospacedDigit())
            .foregroundStyle(Color.ppTextSecondary)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) { symbol; title }
                value
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 10) { symbol; title; Spacer(); value }
                .accessibilityElement(children: .combine)
        }
    }

    private var privacyCard: some View {
        Label(PPAdoptLang("community_match_privacy_message"), systemImage: "lock.shield.fill")
            .font(CommunityFont.regular(13))
            .foregroundStyle(Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CommunityPalette.safe.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private var actionCard: some View {
        if canMessage || canConfirmReunion {
            VStack(spacing: 10) {
                if canMessage {
                    Button(action: openChat) {
                        Label(PPAdoptLang("community_safe_message"), systemImage: "bubble.left.and.bubble.right.fill")
                            .font(CommunityFont.bold(16))
                            .foregroundStyle(.purple)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(CommunityPressStyle())
                }
                if canConfirmReunion {
                    Button { showsReunionConfirmation = true } label: {
                        Label(PPAdoptLang("community_match_reunion_confirm_action"), systemImage: "house.and.flag.fill")
                            .font(CommunityFont.bold(16))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(CommunityPalette.safe, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(CommunityPressStyle())
                    .disabled(store.actionInProgress)
                }
            }
            .padding(16)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            Text(PPAdoptLang("community_match_no_action_message"))
                .font(CommunityFont.regular(13))
                .foregroundStyle(Color.ppTextSecondary)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    private var score: Double {
        max(0, min(1, communityDouble(store.item["score"])))
    }

    private var hasSafeEvaluation: Bool {
        optionalDouble("score") != nil
    }

    private var confidenceBand: String {
        let value = communityString(store.item["confidenceBand"])
        return ["high", "medium", "review"].contains(value) ? value : "review"
    }

    private var status: String { communityString(store.item["status"]) }

    private var statusMessage: String {
        let supported = ["pending_review", "needs_information", "likely_match", "escalated", "confirmed", "rejected", "dismissed"]
        return PPAdoptLang("community_match_state_\(supported.contains(status) ? status : "unavailable")")
    }

    private var signals: [CommunityMatchSignal] {
        let values = communityDictionary(store.item["signals"])
        return values.compactMap { key, value in
            let score = communityDouble(value, fallback: -1)
            guard score >= 0 else { return nil }
            return CommunityMatchSignal(
                id: key,
                title: PPAdoptLang("community_match_signal_\(key)"),
                value: max(0, min(1, score))
            )
        }
        .sorted { left, right in
            if left.value == right.value { return left.id < right.id }
            return left.value > right.value
        }
    }

    private var canMessage: Bool {
        messagingEnabled && ["needs_information", "likely_match", "confirmed"].contains(status) && !peerUID.isEmpty
    }

    private var canConfirmReunion: Bool {
        status == "likely_match" && !communityDictionary(store.item["reunion"]).isEmpty
    }

    private var peerUID: String {
        let uid = UserManager.shared().currentUser?.id ?? ""
        let key = communityString(store.item["missingOwnerUid"]) == uid ? "foundReporterUid" : "missingOwnerUid"
        return communityString(store.item[key])
    }

    private func optionalDouble(_ key: String) -> Double? {
        guard store.item[key] != nil else { return nil }
        let value = communityDouble(store.item[key], fallback: -1)
        return value >= 0 ? value : nil
    }

    private func openChat() {
        PPCommunityChatCoordinator.open(
            contextType: "found_match",
            contextID: communityID(store.item),
            peerUID: peerUID
        )
    }
}

private enum CommunityAdoptionApplicationAction: String, Identifiable {
    case startReview = "start_review"
    case requestQuestions = "request_questions"
    case scheduleMeetAndGreet = "schedule_meet_and_greet"
    case requestHomeCheck = "request_home_check"
    case respondToQuestions = "respond_to_questions"
    case approve = "approve"
    case startHandover = "start_handover"
    case reject = "reject"
    case cancelHandover = "cancel_handover"
    case withdraw = "withdraw"
    case acceptPickup = "accept_pickup"
    case reschedule = "request_reschedule"
    case confirmReceipt = "confirm_receipt"
    case reportIssue = "report_handover_issue"
    case importPet = "import_adopted_pet"

    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .startReview: return "community_application_action_start_review"
        case .requestQuestions: return "community_application_action_request_questions"
        case .scheduleMeetAndGreet: return "community_application_action_schedule_meet"
        case .requestHomeCheck: return "community_application_action_request_home_check"
        case .respondToQuestions: return "community_application_action_respond_questions"
        case .approve: return "community_application_action_approve"
        case .startHandover: return "community_application_action_start_handover"
        case .reject: return "community_application_action_reject"
        case .cancelHandover: return "community_application_action_cancel_handover"
        case .withdraw: return "community_application_action_withdraw"
        case .acceptPickup: return "community_org_accept"
        case .reschedule: return "community_org_reschedule"
        case .confirmReceipt: return "community_org_confirm"
        case .reportIssue: return "community_org_issue"
        case .importPet: return "community_org_import"
        }
    }
    var symbol: String {
        switch self {
        case .startReview: return "doc.text.magnifyingglass"
        case .requestQuestions: return "questionmark.bubble"
        case .scheduleMeetAndGreet: return "person.2.badge.gearshape"
        case .requestHomeCheck: return "house"
        case .respondToQuestions: return "text.bubble.fill"
        case .approve: return "checkmark.seal.fill"
        case .startHandover: return "heart.circle.fill"
        case .reject, .cancelHandover: return "xmark.octagon.fill"
        case .withdraw: return "arrow.uturn.backward.circle"
        case .acceptPickup: return "calendar.badge.checkmark"
        case .reschedule: return "calendar.badge.clock"
        case .confirmReceipt: return "checkmark.circle"
        case .reportIssue: return "exclamationmark.bubble"
        case .importPet: return "pawprint"
        }
    }
    var requiresReason: Bool { self == .reject || self == .cancelHandover }
    var isDestructive: Bool { self == .reject || self == .cancelHandover || self == .withdraw }
}

private func communityCaseDate(_ raw: Any?) -> String {
    let value = communityString(raw)
    guard !value.isEmpty else { return "" }
    let iso = Foundation.ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = iso.date(from: value) ?? Foundation.ISO8601DateFormatter().date(from: value) else { return "" }
    let local = DateFormatter()
    local.locale = Locale(identifier: Language.isRTL() ? "ar" : "en")
    local.timeZone = .autoupdatingCurrent
    local.dateStyle = .medium
    local.timeStyle = .long
    return local.string(from: date)
}

func adoptionCaseReference(_ item: [String: Any]) -> String? {
    let value = communityString(item["caseReference"])
    guard value.range(of: #"^PP-[A-F0-9]{12}$"#, options: .regularExpression) != nil else { return nil }
    return "\u{2068}\(value)\u{2069}"
}

private struct CommunityHandover {
    let stage: String
    let revision: Int
    let when: String
    let zone: String
    let place: String
    let instructions: String
    let held: Bool
    let escalated: Bool
    let release: String
    let receipt: String
    let completed: String
    let profile: String

    init(_ value: [String: Any]) {
        stage = communityString(value["state"])
        revision = communityInt(value["revision"])
        when = communityCaseDate(value["startsAt"])
        zone = communityString(value["timeZone"])
        place = communityString(value["place"])
        instructions = communityString(value["instructions"])
        escalated = value["escalated"] as? Bool == true
        held = value["held"] as? Bool == true || escalated
        release = communityString(value["releaseId"])
        receipt = communityString(value["receiptId"])
        completed = communityCaseDate(value["completedAt"])
        profile = communityString(value["petProfileId"])
    }
}

@MainActor
private final class CommunityAdoptionApplicationDetailStore: ObservableObject {
    let applicationID: String
    @Published private(set) var item: [String: Any] = [:]
    @Published private(set) var listing: [String: Any] = [:]
    @Published private(set) var events: [[String: Any]] = []
    @Published private(set) var accessRole = ""
    @Published private(set) var handover = CommunityHandover([:])
    @Published private(set) var loading = true
    @Published private(set) var actionInProgress = false
    @Published var errorMessage: String?
    private var generation = UUID()
    private var viewer: String?
    private var fetching = false
    @Published private(set) var stale = false

    private let expectedOrganizationID: String?

    init(item: [String: Any], expectedOrganizationID: String? = nil) {
        self.expectedOrganizationID = expectedOrganizationID
        let intended = communityString(item["routeRecipient"])
        viewer = intended.isEmpty ? nil : intended
        applicationID = communityString(item["applicationId"] ?? item["id"])
    }

    var linked: Bool { communityInt(item["organizationProtocol"]) == 1 }
    var organizationName: String {
        let organization = communityDictionary(item["organization"] ?? listing["organization"])
        return communityString(organization["name"], fallback: PPAdoptLang("community_org_identity"))
    }
    var actions: Set<String> { Set(item["permittedActions"] as? [String] ?? []) }
    var isCurrentViewer: Bool { viewer != nil && viewer == PPCommunityService.customerUID }
    var hasReceipt: Bool {
        linked && communityString(item["status"]) == "completed" && !handover.receipt.isEmpty
    }

    func clear() {
        generation = UUID()
        fetching = false
        stale = false
        item = [:]
        events = []
        listing = [:]
        handover = CommunityHandover([:])
        accessRole = ""
        actionInProgress = false
        loading = false
        errorMessage = PPAdoptLang("community_application_unavailable")
    }

    func load(silent: Bool = false) async {
        guard !actionInProgress, !fetching else { return }
        guard !applicationID.isEmpty, !applicationID.contains("/"), applicationID.count <= 400 else { clear(); return }
        guard let uid = PPCommunityService.customerUID else {
            clear()
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            return
        }
        guard viewer == nil || viewer == uid else { clear(); return }
        viewer = uid
        let request = UUID()
        generation = request
        fetching = true
        defer { if generation == request { fetching = false } }
        loading = item.isEmpty
        if !silent { errorMessage = nil }
        let priorVersion = communityInt(item["version"])
        let priorReceipt = handover.receipt
        do {
            let detail = try await PPCommunityService.shared.adoptionApplicationDetail(id: applicationID)
            guard generation == request else { return }
            guard isCurrentViewer else { clear(); return }
            if let expectedOrganizationID {
                guard detail.accessRole == "applicant", communityInt(detail.item["organizationProtocol"]) == 1,
                      communityString(detail.item["organizationId"]) == expectedOrganizationID else { clear(); return }
            }
            item = detail.item
            listing = detail.listing
            events = detail.events
            accessRole = detail.accessRole
            handover = CommunityHandover(communityDictionary(item["handover"]))
            loading = false
            if stale { errorMessage = nil }
            stale = false
            guard priorVersion != communityInt(item["version"]) else { return }
            if hasReceipt && handover.receipt != priorReceipt {
                UIAccessibility.post(notification: .announcement, argument: PPAdoptLang("community_org_completed"))
            } else {
                let summary = handover.held
                    ? PPAdoptLang(handover.escalated ? "community_case_escalated" : "community_org_held")
                    : communityStatus(item)
                UIAccessibility.post(notification: .announcement, argument: summary)
            }
        } catch {
            guard generation == request else { return }
            if isCurrentViewer, !item.isEmpty, PPCommunityService.isAdoptionTransportError(error) {
                stale = true
                loading = false
                errorMessage = PPAdoptLang("community_case_stale")
                return
            }
            clear()
            errorMessage = PPCommunityService.adoptionError(error)
        }
    }

    func transition(
        _ action: CommunityAdoptionApplicationAction,
        reason: String = "",
        additionalPayload: [String: Any] = [:]
    ) async -> Bool {
        guard isCurrentViewer, !loading, !actionInProgress else { return false }
        guard !fetching, !stale else {
            errorMessage = PPAdoptLang("community_application_refresh_required")
            return false
        }
        let expectedVersion = communityInt(item["version"])
        guard !applicationID.isEmpty, expectedVersion > 0 else {
            errorMessage = PPAdoptLang("community_application_refresh_required")
            return false
        }
        var payload = additionalPayload
        if linked {
            let listingVersion = communityInt(item["listingVersion"])
            guard listingVersion > 0, accessRole == "applicant", actions.contains(action.rawValue),
                  !handover.held else {
                errorMessage = PPAdoptLang("community_application_refresh_required")
                return false
            }
            payload["protocolVersion"] = 1
            payload["expectedListingVersion"] = listingVersion
            switch action {
            case .acceptPickup, .reschedule:
                guard handover.stage == "proposed" || (action == .reschedule && handover.stage == "accepted"),
                      handover.revision > 0 else { return false }
                payload["appointmentRevision"] = handover.revision
            case .confirmReceipt:
                guard handover.stage == "released", !handover.release.isEmpty else { return false }
                payload["releaseId"] = handover.release
                payload["received"] = true
            case .importPet:
                guard hasReceipt, handover.profile.isEmpty else { return false }
                payload["receiptId"] = handover.receipt
                payload["consent"] = true
            case .reportIssue:
                guard !communityString(reason).isEmpty else { return false }
            case .respondToQuestions:
                guard !communityString(payload["questionRequestId"]).isEmpty,
                      communityString(payload["questionRequestId"]) == communityString(item["activeQuestionRequestId"]) else {
                    errorMessage = PPAdoptLang("community_application_refresh_required")
                    return false
                }
            case .withdraw: break
            default: return false
            }
        }
        let request = generation
        actionInProgress = true
        errorMessage = nil
        do {
            _ = try await PPCommunityService.shared.transitionAdoptionApplication(
                applicationID: applicationID, expectedVersion: expectedVersion,
                action: action.rawValue, reason: communityString(reason), additionalPayload: payload
            )
            guard generation == request, isCurrentViewer else { return false }
            actionInProgress = false
            await load()
            if action == .importPet, !handover.profile.isEmpty {
                NotificationCenter.default.post(name: Notification.Name("PPPetProfileManagerDidChangeNotification"), object: nil)
            }
            return true
        } catch {
            guard generation == request, isCurrentViewer else { return false }
            let description = PPCommunityService.adoptionError(error)
            actionInProgress = false
            // A timeout is not a rejection. Read the exact case, never optimistically finalize it.
            await load()
            guard !item.isEmpty, isCurrentViewer else { return false }
            if action == .confirmReceipt && hasReceipt { return true }
            if action == .importPet && !handover.profile.isEmpty {
                NotificationCenter.default.post(name: Notification.Name("PPPetProfileManagerDidChangeNotification"), object: nil)
                return true
            }
            if action == .reportIssue && handover.held { return true }
            if action == .respondToQuestions,
               let response = item["latestQuestionResponse"] as? [String: Any],
               let requestID = payload["questionRequestId"] as? String, !requestID.isEmpty,
               response["questionRequestId"] as? String == requestID { return true }
            errorMessage = description
            return false
        }
    }

    func openDraft(from host: UIViewController?) {
        guard !actionInProgress, isCurrentViewer, communityString(item["status"]) == "draft",
              accessRole == "applicant" else { return }
        let id = communityString(item["listingId"])
        let organization = communityString(item["organizationId"])
        actionInProgress = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.actionInProgress = false }
            do {
                let pet = try await PPCommunityService.shared.publicAdoptionListing(id: id, organizationID: organization)
                guard self.isCurrentViewer, pet.status == "published" else { throw PPCommunityError.featureUnavailable }
                guard let host, let navigation = host.navigationController, !navigation.isBeingDismissed,
                      navigation.topViewController === host, host.presentedViewController == nil else {
                    throw PPCommunityError.featureUnavailable
                }
                navigation.pushViewController(PPAdoptionApplicationHostingController(listing: pet),
                                              animated: !UIAccessibility.isReduceMotionEnabled)
            } catch { self.errorMessage = PPCommunityService.adoptionError(error) }
        }
    }

    func openPet(from host: UIViewController?) {
        guard hasReceipt, let viewer, isCurrentViewer, !actionInProgress,
              viewer == PPPetProfileManager.shared().resolvedUID else { return }
        let petID = handover.profile
        guard let presenter = host, !petID.isEmpty, let navigation = presenter.navigationController else { return }
        actionInProgress = true
        UserManager.shared().fetchPetProfilesForCurrentUser { [weak self, weak navigation, weak presenter] pets, _ in
            Task { @MainActor in
                guard let self else { return }
                self.actionInProgress = false
                guard let navigation, let presenter, presenter.viewIfLoaded?.window != nil, self.isCurrentViewer,
                      viewer == PPPetProfileManager.shared().resolvedUID, self.handover.profile == petID else { return }
                guard let pet = pets?.first(where: { $0.petID == petID }) else {
                    self.errorMessage = PPAdoptLang("community_org_profile_missing")
                    return
                }
                let folio = PPPetPassportFolioHostingController(pet: pet, image: nil, ownerUID: viewer,
                    onBack: { [weak navigation] in
                        if navigation?.topViewController is PPPetPassportFolioHostingController {
                            navigation?.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
                        }
                    }, onEdit: { [weak navigation] in
                        guard viewer == PPCommunityService.customerUID,
                              viewer == PPPetProfileManager.shared().resolvedUID else { return }
                        navigation?.pushViewController(PPPetProfileEditorViewController(pet: pet),
                                                       animated: !UIAccessibility.isReduceMotionEnabled)
                    })
                navigation.pushViewController(folio, animated: !UIAccessibility.isReduceMotionEnabled)
            }
        }
    }
}

// A managed conversation is a server projection of one application. It has no user-pair
// identifier, attachments or direct Firestore listener and cannot be opened through a peer UID.
private struct CommunityCaseMessage: Identifiable {
    let id: String
    let mine: Bool
    let text: String
    let date: String

    init?(_ item: [String: Any]) {
        id = communityString(item["id"])
        text = communityString(item["text"])
        guard let mine = item["mine"] as? Bool, !id.isEmpty, !text.isEmpty else { return nil }
        self.mine = mine
        date = communityCaseDate(item["createdAt"])
    }
}

@MainActor
private final class CommunityCaseMessagesStore: ObservableObject {
    let applicationID: String
    let owner: String?
    @Published private(set) var messages: [CommunityCaseMessage] = []
    @Published private(set) var readOnly = true
    @Published private(set) var busy = false
    @Published private(set) var next: String?
    @Published private(set) var error: String?
    @Published private(set) var blocked = false
    @Published private(set) var unread = 0
    @Published private(set) var canAcknowledge = false
    @Published private(set) var pendingPage = false
    private var lastRead: String?
    @Published private(set) var threadID: String?
    @Published var draft = ""
    @Published var reason = ""
    @Published var feedback: String?
    private var generation = UUID()
    private var needsReload = false

    private let expectedThreadID: String?
    @Published private(set) var expired = false

    init(applicationID: String, link: CommunityCaseMessageLink?) {
        self.applicationID = applicationID
        owner = link?.recipientUID ?? PPCommunityService.customerUID
        expectedThreadID = link?.threadID
    }

    func clear() {
        generation = UUID()
        messages = []
        readOnly = true
        unread = 0
        canAcknowledge = false
        pendingPage = false
        lastRead = nil
        threadID = nil
        next = nil
        busy = false
        draft = ""
        reason = ""
        feedback = nil
        needsReload = false
    }

    func acknowledge(through id: String) async {
        guard canAcknowledge, !busy, !blocked, unread > 0, lastRead != id,
              owner != nil, owner == PPCommunityService.customerUID,
              messages.contains(where: { $0.id == id && !$0.mine }) else { return }
        let token = generation
        do {
            let result = try await PPCommunityService.shared.adoptionMessages(
                applicationID: applicationID, operation: "read", readThrough: id, expectedThreadID: threadID)
            guard token == generation, owner == PPCommunityService.customerUID,
                  !Task.isCancelled, let count = result["unreadCount"] as? NSNumber else { return }
            lastRead = id
            unread = max(0, count.intValue)
            if feedback == PPAdoptLang("community_case_read_retry") { feedback = nil }
        } catch {
            guard token == generation, !Task.isCancelled else { return }
            if owner != PPCommunityService.customerUID || PPCommunityService.adoptionAccessLost(error) {
                clear()
                self.error = PPCommunityService.adoptionError(error)
                return
            }
            // Receipt transport errors must not discard a loaded conversation or the draft.
            feedback = PPAdoptLang("community_case_read_retry")
        }
    }

    func load(older: Bool = false, jumpToLatest: Bool = false) async {
        guard !blocked else { return }
        if busy { needsReload = !older; return }
        await perform("list", cursor: older ? next : nil, jumpToLatest: jumpToLatest)
    }

    func perform(_ operation: String, cursor: String? = nil, jumpToLatest: Bool = false) async {
        guard !busy, !blocked, !expired else { return }
        guard owner != nil, owner == PPCommunityService.customerUID else {
            clear()
            error = PPAdoptLang("community_error_sign_in_required")
            return
        }
        let body = communityString(draft)
        let report = communityString(reason)
        guard operation != "send" || (!body.isEmpty && !readOnly),
              operation != "report" || !report.isEmpty else { return }
        let request = UUID()
        generation = request
        busy = true
        error = nil
        let service = PPCommunityService.shared
        do {
            if operation != "list" {
                _ = try await service.adoptionMessages(applicationID: applicationID, operation: operation,
                                                       text: body, reason: report, expectedThreadID: threadID)
                guard generation == request else { return }
                guard owner == PPCommunityService.customerUID else { clear(); return }
                switch operation {
                case "block":
                    clear()
                    blocked = true
                    return
                case "send":
                    if communityString(draft) == body { draft = "" }
                case "report":
                    reason = ""
                    feedback = PPAdoptLang("community_org_report_sent")
                default: break
                }
            }
            let result = try await service.adoptionMessages(applicationID: applicationID, operation: "list", cursor: cursor)
            guard generation == request else { return }
            guard owner == PPCommunityService.customerUID else { clear(); return }
            guard let rows = result["items"] as? [[String: Any]], let frozen = result["readOnly"] as? Bool else {
                throw PPCommunityError.invalidResponse
            }
            let currentThread = communityString(result["threadId"])
            if let expectedThreadID, currentThread != expectedThreadID {
                // An old notification cannot expose or acknowledge the new reviewer's thread.
                clear()
                expired = true
                return
            }
            if let previous = threadID, previous != currentThread {
                // A change of reviewer starts a new, private history.
                messages = []
                next = nil
                lastRead = nil
                feedback = nil
                draft = ""
                reason = ""
                pendingPage = false
                if cursor != nil {
                    busy = false
                    threadID = nil
                    await load()
                    return
                }
            }
            threadID = currentThread.isEmpty ? nil : currentThread
            let page = rows.compactMap(CommunityCaseMessage.init)
            let overlaps = !currentThread.isEmpty &&
                (page.first.map { first in messages.contains { $0.id == first.id } } ?? false)
            let followsHistory = cursor == nil && !jumpToLatest && !messages.isEmpty && !page.isEmpty &&
                !currentThread.isEmpty
            let following = communityString(result["nextCursor"])
            // Older services cannot verify the recipient after a reviewer change.
            readOnly = frozen || threadID == nil
            if readOnly { draft = "" }
            canAcknowledge = threadID != nil && result["readBoundarySupported"] as? Bool == true
            unread = max(0, communityInt(result["unreadCount"]))
            if followsHistory && !overlaps {
                // Pages no longer overlap. Keep the reading position until the user jumps.
                pendingPage = true
            } else {
                var ids = Set<String>()
                let combined = cursor != nil ? page + messages : (followsHistory ? messages + page : page)
                messages = combined.filter { ids.insert($0.id).inserted }
                if !followsHistory { next = threadID == nil || following.isEmpty || following == cursor ? nil : following }
                if cursor == nil { pendingPage = false }
            }
        } catch {
            guard generation == request else { return }
            if owner == PPCommunityService.customerUID, PPCommunityService.isAdoptionTransportError(error) {
                busy = false
                if messages.isEmpty { self.error = PPCommunityService.adoptionError(error) }
                else { feedback = PPCommunityService.adoptionError(error) }
            } else {
                clear()
                self.error = PPCommunityService.adoptionError(error)
            }
            return
        }
        guard generation == request else { return }
        busy = false
        if needsReload {
            needsReload = false
            await load()
        }
    }
}

// Lazy stacks prepare offscreen rows. Only acknowledge an incoming message when its
// actual content intersects the viewport, never when a page is decoded or prefetched.
private struct CommunityMessageFrames: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct CommunityCaseMessagesScreen: View {
    @StateObject private var store: CommunityCaseMessagesStore
    let name: String
    @State private var reporting = false
    @State private var blocking = false
    @State private var visibleIncoming: String?
    @State private var atBottom = true
    @State private var initialScroll = true
    @Environment(\.scenePhase) private var scene

    @Environment(\.communityHost) private var communityHost
    @Environment(\.presentationMode) private var presentationMode
    private let link: CommunityCaseMessageLink?

    init(applicationID: String, name: String, link: CommunityCaseMessageLink? = nil) {
        self.name = name
        self.link = link
        _store = StateObject(wrappedValue: CommunityCaseMessagesStore(applicationID: applicationID, link: link))
    }

    var body: some View {
        VStack(spacing: 0) {
            CommunityScreenHeader(title: name, subtitle: PPAdoptLang("community_org_chat_title"))
            if store.expired {
                CommunityStateView(symbol: "lock", title: PPAdoptLang("community_org_chat_error"),
                                   message: PPAdoptLang("community_case_link_expired"),
                                   actionTitle: PPAdoptLang("Back"), action: { presentationMode.wrappedValue.dismiss() })
            } else if store.blocked {
                Text(PPAdoptLang("community_org_chat_blocked")).padding(18)
                Spacer()
            } else if let error = store.error {
                CommunityStateView(symbol: "exclamationmark.bubble", title: PPAdoptLang("community_org_chat_error"),
                                   message: error, actionTitle: PPAdoptLang("Retry"), action: { Task { await store.load() } })
            } else {
                conversation
                if !store.readOnly { composer }
            }
        }
        .font(CommunityFont.regular(16))
        .foregroundStyle(Color.ppTextPrimary)
        .background(Color.ppBackground.ignoresSafeArea())
        .navigationBarHidden(true)
        .task {
            await store.load()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 25_000_000_000) } catch { return }
                guard scene == .active, !reporting, !blocking, !store.busy,
                      !store.blocked, !store.expired, store.error == nil else { continue }
                await store.load()
            }
        }
        .onChange(of: store.threadID) { _ in
            reporting = false
            blocking = false
        }
        .task(id: scene == .active ? store.threadID : nil) {
            // Inbox acknowledgement and message read-through are separate.
            // Wait for the intended conversation to be visible before consuming its alert.
            guard let link, scene == .active, store.threadID == link.threadID,
                  store.applicationID == link.applicationID, store.owner == link.recipientUID,
                  store.owner == PPCommunityService.customerUID, !Task.isCancelled else { return }
            (communityHost() as? PPCommunityViewController)?.didPresentAdoptionCase(store.applicationID)
        }
        .task(id: acknowledgementID) {
            guard let id = acknowledgementID else { return }
            do { try await Task.sleep(nanoseconds: 600_000_000) } catch { return }
            guard !Task.isCancelled, acknowledgementID == id else { return }
            await store.acknowledge(through: id)
        }
        .onChange(of: scene) { phase in
            if phase == .active { Task { await store.load() } }
            if phase == .background {
                reporting = false
                blocking = false
                visibleIncoming = nil
                initialScroll = true
                store.clear()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSyncCurrentUserNotification"))) { _ in
            if store.owner != PPCommunityService.customerUID {
                store.clear()
                reporting = false
                blocking = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            store.clear()
            reporting = false
            blocking = false
        }
        .confirmationDialog(PPAdoptLang("community_org_block_confirm"), isPresented: $blocking, titleVisibility: .visible) {
            Button(PPAdoptLang("community_org_block"), role: .destructive) { Task { await store.perform("block") } }
            Button(PPAdoptLang("Cancel"), role: .cancel) {}
        }
        .sheet(isPresented: $reporting) {
            CommunityPrivateReason(title: PPAdoptLang("community_report_content"), value: $store.reason) {
                reporting = false
                Task { await store.perform("report") }
            }
        }
    }

    private var acknowledgementID: String? {
        guard scene == .active, !reporting, !blocking, !initialScroll, !store.busy,
              !store.blocked, store.canAcknowledge, store.unread > 0 else { return nil }
        return visibleIncoming
    }

    private var conversation: some View {
        ScrollViewReader { scroll in
            GeometryReader { viewport in
                thread
                    .coordinateSpace(name: "adoption-messages")
                    .onPreferenceChange(CommunityMessageFrames.self) { frames in
                        let bounds = CGRect(origin: .zero, size: viewport.size)
                        visibleIncoming = store.messages.reversed().first { message in
                            guard !message.mine, let frame = frames[message.id] else { return false }
                            // Long messages require the final line to be in view.
                            return frame.maxY <= bounds.maxY + 1 && bounds.intersection(frame).height >= min(44, frame.height)
                        }?.id
                        if let last = store.messages.last {
                            atBottom = frames[last.id].map { $0.maxY <= bounds.maxY + 1 && $0.maxY > 0 } ?? false
                        }
                    }
                    .onChange(of: store.messages.last?.id) { id in
                        guard let id, initialScroll || atBottom else { return }
                        initialScroll = false
                        scroll.scrollTo(id, anchor: .bottom)
                    }
            }
            .safeAreaInset(edge: .bottom) {
                if store.pendingPage || (!atBottom && store.unread > 0) {
                    Button(PPAdoptLang("community_case_new_messages")) {
                        Task { @MainActor in
                            if store.pendingPage { await store.load(jumpToLatest: true) }
                            if let id = store.messages.last?.id { scroll.scrollTo(id, anchor: .bottom) }
                        }
                    }
                    .frame(minHeight: 44)
                    .frame(maxWidth: .infinity)
                    .background(Color.ppSurface)
                    .disabled(store.busy)
                }
            }
        }
    }

    private var thread: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Button(PPAdoptLang("community_org_refresh")) { Task { await store.load() } }
                            .frame(minWidth: 44, minHeight: 44)
                        Spacer()
                        if store.threadID != nil {
                            Menu {
                                Button(PPAdoptLang("community_report_content")) { reporting = true }
                                Button(PPAdoptLang("community_org_block"), role: .destructive) { blocking = true }
                            } label: {
                                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                                    .accessibilityLabel(PPAdoptLang("community_org_chat_options"))
                            }
                        }
                    }
                    .foregroundStyle(CommunityPalette.adoption)
                    .disabled(store.busy)
                    if let feedback = store.feedback { Text(feedback) }
                    if store.next != nil {
                        Button(PPAdoptLang("community_org_chat_older")) { Task { await store.load(older: true) } }
                            .frame(minHeight: 44).disabled(store.busy)
                    }
                    if store.messages.isEmpty && !store.busy { Text(PPAdoptLang("community_org_chat_empty")) }
                    ForEach(store.messages) { message in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(message.mine ? PPAdoptLang("community_org_chat_you") : name)
                                .font(CommunityFont.bold(14, relativeTo: .subheadline))
                            Text(verbatim: message.text).fixedSize(horizontal: false, vertical: true)
                            if !message.date.isEmpty {
                                Text(message.date).font(CommunityFont.medium(13, relativeTo: .caption))
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                        }
                        .padding(12)
                        .background(message.mine ? Color.ppSecondarySurface : Color.ppSurface,
                                    in: RoundedRectangle(cornerRadius: 16))
                        .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
                        .accessibilityElement(children: .combine)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(key: CommunityMessageFrames.self,
                                    value: [message.id: proxy.frame(in: .named("adoption-messages"))])
                            }
                        }
                        .id(message.id)
                    }
                    if store.busy { ProgressView().frame(maxWidth: .infinity) }
                    else if store.readOnly { Text(PPAdoptLang("community_org_chat_read_only")) }
                }
                .padding(16).frame(maxWidth: 760)
            }
            .refreshable { await store.load() }
    }

    @ViewBuilder private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(PPAdoptLang("community_org_chat_write"), text: $store.draft)
                .padding(12)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16))
            Button { Task { await store.perform("send") } } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title).frame(width: 44, height: 44)
                    .foregroundStyle(CommunityPalette.adoptionAction)
            }
            .buttonStyle(CommunityPressStyle())
            .disabled(store.busy || communityString(store.draft).isEmpty || communityString(store.draft).utf16.count > 2000)
            .accessibilityLabel(PPAdoptLang("community_org_chat_send"))
        }
        .padding(12).frame(maxWidth: 760)
        if communityString(store.draft).utf16.count > 2000 {
            CommunityInputCount(text: communityString(store.draft), maximum: 2000)
        }
    }
}

private struct CommunityInputCount: View {
    let text: String
    let maximum: Int

    var body: some View {
        let used = text.utf16.count
        let key = used > maximum ? "community_case_over_limit" : "community_case_count"
        Text(String(format: PPAdoptLang(key), used, maximum))
            .font(CommunityFont.medium(14, relativeTo: .caption))
            .foregroundStyle(used > maximum ? Color.red : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CommunityActionFailure: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(CommunityFont.medium(15))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { UIAccessibility.post(notification: .announcement, argument: message) }
    }
}

private struct CommunityPrivateReason: View {
    let title: String
    @Binding var value: String
    var busy: Bool = false
    var failure: String? = nil
    let submit: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(PPAdoptLang("community_report_details")),
                        footer: Text(PPAdoptLang("community_org_issue_note"))) {
                    TextEditor(text: $value).font(CommunityFont.regular(17))
                        .frame(minHeight: 144)
                        .accessibilityLabel(PPAdoptLang("community_report_details"))
                    CommunityInputCount(text: communityString(value), maximum: 600)
                }
                if let failure { CommunityActionFailure(message: failure) }
                if busy { ProgressView() }
                Button(PPAdoptLang("community_report_submit"), action: submit)
                    .disabled(communityString(value).count < 10 || communityString(value).utf16.count > 600)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) { dismiss() }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .disabled(busy)
    }
}

private func communityApplicationAnswerText(_ value: [String: Any]) -> String {
    let selectedOptions = value["selectedOptions"] as? [[String: Any]] ?? []
    let selectedLabels = selectedOptions.compactMap { option -> String? in
        let preferred = Language.isRTL() ? communityString(option["labelAr"]) : communityString(option["labelEn"])
        let fallback = Language.isRTL() ? communityString(option["labelEn"]) : communityString(option["labelAr"])
        return preferred.isEmpty ? (fallback.isEmpty ? nil : fallback) : preferred
    }
    if !selectedLabels.isEmpty { return selectedLabels.joined(separator: PPAdoptLang("community_separator")) }
    if let array = value["answer"] as? [Any] {
        let values = array.map { communityString($0) }.filter { !$0.isEmpty }
        if !values.isEmpty { return values.joined(separator: PPAdoptLang("community_separator")) }
    }
    return communityString(value["answer"])
}

struct CommunityAdoptionApplicationDetailScreen: View {
    @StateObject private var store: CommunityAdoptionApplicationDetailStore
    @State private var confirmationAction: CommunityAdoptionApplicationAction?
    @State private var reasonAction: CommunityAdoptionApplicationAction?
    @State private var reason = ""
    @State private var showsReasonEditor = false
    @Environment(\.communityHost) private var communityHost
    @State private var skipImport = false
    @State private var showIssue = false
    @State private var submittingSheet = false
    @State private var confirmingVersion = 0
    @State private var submittingQuestionID = ""
    @State private var requestedQuestions: [[String: Any]] = []
    @Environment(\.scenePhase) private var phase
    let messagingEnabled: Bool
    let onChanged: () -> Void
    let messageLink: CommunityCaseMessageLink?
    let onClose: (() -> Void)?
    @State private var openingMessage = false
    @State private var handledMessage = false
    @State private var messageExpired = false

    init(item: [String: Any], messagingEnabled: Bool, messageLink: CommunityCaseMessageLink? = nil,
         onClose: (() -> Void)? = nil, onChanged: @escaping () -> Void) {
        self.messageLink = messageLink
        self.onClose = onClose
        _store = StateObject(wrappedValue: CommunityAdoptionApplicationDetailStore(
            item: item, expectedOrganizationID: messageLink?.organizationID
        ))
        self.messagingEnabled = messagingEnabled
        self.onChanged = onChanged
    }

    var body: some View {
        ZStack {
            Color.ppBackground.ignoresSafeArea()
            VStack(spacing: 0) {
                CommunityScreenHeader(
                    title: PPAdoptLang(canReview ? "community_application_review_title" : "community_application_title"),
                    subtitle: PPAdoptLang(canReview ? "community_application_review_message" : "community_org_progress"),
                    onBack: onClose
                )
                content
            }
        }
        .background {
            if let link = messageLink {
                NavigationLink(
                    destination: CommunityCaseMessagesScreen(applicationID: link.applicationID, name: store.organizationName, link: link),
                    isActive: $openingMessage
                ) { EmptyView() }
                .hidden()
            }
        }
        .tint(CommunityPalette.adoption)
        .navigationBarHidden(true)
        .task {
            await store.load()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 45_000_000_000) } catch { return }
                guard phase == .active, store.linked, !store.hasReceipt,
                      !["withdrawn", "rejected", "completed", "not_selected", "listing_closed"].contains(status),
                      store.item["matchClosed"] as? Bool != true,
                      !showIssue, !showsReasonEditor, confirmationAction == nil,
                      !store.actionInProgress else { continue }
                await store.load(silent: true)
            }
        }
        .onChange(of: phase) { state in
            if state == .background { clearSensitiveState() }
            if state == .active { Task { await store.load() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            clearSensitiveState()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSyncCurrentUserNotification"))) { _ in
            if !store.isCurrentViewer { clearSensitiveState(); Task { await store.load() } }
            else if messageLink != nil, !store.loading, store.item.isEmpty { Task { await store.load() } }
        }
        .sheet(isPresented: $showIssue) {
            CommunityPrivateReason(title: PPAdoptLang("community_org_issue"), value: $reason,
                                   busy: submittingSheet, failure: store.errorMessage) {
                submitEditor(.reportIssue, payload: [:])
            }
            .interactiveDismissDisabled(submittingSheet)
        }
        .confirmationDialog(
            PPAdoptLang(confirmationAction == .confirmReceipt ? "community_org_confirm_title" : "community_application_action_confirm_title"),
            isPresented: Binding(
                get: { confirmationAction != nil },
                set: { if !$0 { confirmationAction = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let action = confirmationAction {
                Button(PPAdoptLang(action.titleKey), role: action.isDestructive ? .destructive : nil) {
                    confirmationAction = nil
                    perform(action)
                }
            }
            Button(PPAdoptLang("Cancel"), role: .cancel) { confirmationAction = nil }
        } message: {
            Text(PPAdoptLang(confirmationAction == .confirmReceipt ? "community_org_confirm_note" :
                              (confirmationAction == .importPet ? "community_org_import_note" : "community_application_action_confirm_message")))
        }
        .sheet(isPresented: $showsReasonEditor) {
            if let action = reasonAction {
                CommunityAdoptionApplicationReasonSheet(
                    action: action,
                    questions: requestedQuestions,
                    questionRequestID: submittingQuestionID,
                    reason: $reason,
                    busy: submittingSheet,
                    failure: store.errorMessage,
                    onCancel: {
                        reasonAction = nil
                        showsReasonEditor = false
                    },
                    onSubmit: { payload in submitEditor(action, payload: payload) }
                )
                .interactiveDismissDisabled(submittingSheet)
            }
        }
    }

    private func submitEditor(_ action: CommunityAdoptionApplicationAction, payload: [String: Any]) {
        guard !submittingSheet, store.isCurrentViewer else { return }
        submittingSheet = true
        let body = communityString(reason)
        Task { @MainActor in
            defer { submittingSheet = false }
            if store.stale { await store.load() }
            guard store.isCurrentViewer, !store.item.isEmpty else { clearSensitiveState(); return }
            guard !store.stale else { return }
            guard confirmingVersion == communityInt(store.item["version"]) else {
                store.errorMessage = PPAdoptLang("community_case_changed")
                return
            }
            let success = await store.transition(action, reason: body, additionalPayload: payload)
            guard store.isCurrentViewer, !store.item.isEmpty else { clearSensitiveState(); return }
            guard success else { return }
            showIssue = false
            showsReasonEditor = false
            reasonAction = nil
            reason = ""
            onChanged()
        }
    }

    private func clearSensitiveState() {
        submittingSheet = false
        reasonAction = nil
        confirmationAction = nil
        showsReasonEditor = false
        showIssue = false
        reason = ""
        requestedQuestions = []
        submittingQuestionID = ""
        store.clear()
    }

    private func signIn() {
        guard let presenter = communityHost(), presenter.presentedViewController == nil else { return }
        PPUserSigningManager.presentSignIn(from: presenter, success: { _ in
            Task { await store.load() }
        }, failure: nil, cancelled: nil)
    }

    @ViewBuilder
    private var content: some View {
        if store.loading {
            CommunityStateView(
                symbol: "doc.text.magnifyingglass",
                title: PPAdoptLang("community_application_loading_title"),
                message: PPAdoptLang("community_application_loading_message"),
                showsProgress: true
            )
        } else if let error = store.errorMessage, store.item.isEmpty {
            CommunityStateView(
                symbol: "exclamationmark.shield",
                title: PPAdoptLang("community_application_unavailable"),
                message: error,
                actionTitle: PPAdoptLang(PPCommunityService.customerUID == nil ? "community_org_sign_in" : "Retry"),
                action: {
                    if PPCommunityService.customerUID == nil { signIn() }
                    else { Task { await store.load() } }
                }
            )
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if !store.linked { overviewCard }
                    if messageExpired {
                        CommunityActionFailure(message: PPAdoptLang("community_case_link_expired"))
                    }
                    if store.stale {
                        Button(PPAdoptLang("community_org_refresh")) { Task { await store.load() } }
                            .frame(minHeight: 44)
                    }
                    if store.linked { managedActions.disabled(store.stale) }
                    else if status == "draft" && store.accessRole == "applicant" { draftButton }
                    statusReasonCard
                    if !store.linked && status != "draft" { actionCard }
                    if let error = store.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(CommunityFont.medium(14, relativeTo: .body))
                            .foregroundStyle(.red)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .onAppear { UIAccessibility.post(notification: .announcement, argument: error) }
                    }
                    eventTimelineCard
                    responseCard
                }
                .frame(maxWidth: 760)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.load() }
            .task(id: phase) {
                // Only an authorized, visible case consumes its originating alert.
                guard phase == .active, store.isCurrentViewer, !store.stale,
                      !store.item.isEmpty else { return }
                await Task.yield()
                guard !Task.isCancelled, store.isCurrentViewer, !store.stale, !store.item.isEmpty else { return }
                if let link = messageLink {
                    guard !handledMessage, store.applicationID == link.applicationID,
                          PPCommunityService.customerUID == link.recipientUID else { return }
                    handledMessage = true
                    // An available new conversation does not authorize an old link.
                    guard store.linked, store.item["chatHistoryAvailable"] as? Bool == true else {
                        messageExpired = true
                        return
                    }
                    openingMessage = true
                    return
                }
                (communityHost() as? PPCommunityViewController)?.didPresentAdoptionCase(store.applicationID)
            }
        }
    }

    private var overviewCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: canReview ? "person.text.rectangle.fill" : "doc.text.fill")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(CommunityPalette.adoption)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(overviewTitle)
                    .font(CommunityFont.bold(23, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(communityStatus(store.item))
                    .font(CommunityFont.bold(13, relativeTo: .subheadline))
                    .foregroundStyle(CommunityPalette.adoption)
                Text(PPAdoptLang("community_application_protected_review_note"))
                    .font(CommunityFont.regular(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
        .accessibilityElement(children: .combine)
    }

    private var responseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(PPAdoptLang("community_application_response_title"))
                .font(CommunityFont.bold(18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
            if store.linked {
                Text(PPAdoptLang("community_application_protected_review_note"))
                    .font(CommunityFont.regular(14, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let reply = communityDictionary(store.item["latestQuestionResponse"])
            let answers = reply["answers"] as? [[String: Any]] ?? []
            if store.linked, !answers.isEmpty {
                Text(PPAdoptLang("community_org_reply_sent"))
                    .font(CommunityFont.medium(15))
                ForEach(answers.indices, id: \.self) { index in
                    let answer = answers[index]
                    CommunityApplicationResponseRow(title: communityString(answer["prompt"], fallback: PPAdoptLang("community_case_your_answer")),
                                                    value: communityString(answer["answer"]))
                }
            }
            if !message.isEmpty {
                CommunityApplicationResponseRow(title: PPAdoptLang("community_application_message"), value: message)
            }
            ForEach(Array(coreAnswers.enumerated()), id: \.offset) { entry in
                CommunityApplicationResponseRow(title: PPAdoptLang(entry.element.key), value: entry.element.value)
            }
            ForEach(configuredAnswers.indices, id: \.self) { index in
                let answer = configuredAnswers[index]
                CommunityApplicationResponseRow(title: configuredAnswerTitle(answer), value: communityApplicationAnswerText(answer))
            }
            if message.isEmpty && coreAnswers.isEmpty && configuredAnswers.isEmpty && answers.isEmpty {
                Text(PPAdoptLang("community_application_response_empty"))
                    .font(CommunityFont.regular(14, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
    }

    @ViewBuilder
    private var statusReasonCard: some View {
        if !statusReason.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text(PPAdoptLang("community_application_status_note_title"))
                    .font(CommunityFont.bold(15, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(statusReason)
                    .font(CommunityFont.regular(14, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @ViewBuilder
    private var eventTimelineCard: some View {
        if !store.events.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                Text(PPAdoptLang("community_case_timeline"))
                    .font(CommunityFont.bold(18, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                let history = store.events.reversed().enumerated().map { index, event in
                    CommunityDirectoryItem(id: communityString(event["id"], fallback: "event-\(index)"), value: event)
                }
                ForEach(history) { row in
                    let event = row.value
                    VStack(alignment: .leading, spacing: 5) {
                        Text(eventTitle(event))
                            .font(CommunityFont.bold(16, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(communityCaseDate(event["createdAt"]))
                            .font(CommunityFont.medium(14, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        let detail = eventDetail(event)
                        if !detail.isEmpty {
                            Text(detail)
                                .font(CommunityFont.regular(13, relativeTo: .footnote))
                                .foregroundStyle(Color.ppTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    if row.id != history.last?.id { Divider() }
                }
            }
            .padding(16)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
        }
    }

    private func eventTitle(_ event: [String: Any]) -> String {
        switch communityString(event["type"]) {
        case "request_questions": return PPAdoptLang("community_status_questions")
        case "respond_to_questions": return PPAdoptLang("community_org_reply_sent")
        case "propose_pickup": return PPAdoptLang("community_org_proposal_history")
        case "accept_pickup": return PPAdoptLang("community_org_accept_history")
        case "request_reschedule": return PPAdoptLang("community_org_reschedule_history")
        case "record_release": return PPAdoptLang("community_org_release_history")
        case "report_handover_issue": return PPAdoptLang("community_org_issue_history")
        case "escalate_hold": return PPAdoptLang("community_case_escalation_event")
        case "resolve_hold": return PPAdoptLang("community_case_resume_event")
        case "cancel_handover": return PPAdoptLang("community_org_cancelled")
        case "questions_requested": return Language.isRTL() ? "طلب صاحب الإعلان إجابات إضافية" : "Owner requested more information"
        case "questions_responded": return Language.isRTL() ? "تم إرسال إجاباتك" : "Your answers were submitted"
        case "meeting_scheduled": return Language.isRTL() ? "تم تحديد لقاء تعارف" : "Meet & greet scheduled"
        case "home_check_requested": return Language.isRTL() ? "تم طلب فحص المنزل" : "Home check requested"
        case "adoption_completed": return Language.isRTL() ? "اكتمل التبني" : "Adoption completed"
        default:
            let state = communityString(event["afterStatus"])
            return state.isEmpty ? PPAdoptLang("community_org_event") : communityStatus(["status": state])
        }
    }

    private func eventDetail(_ event: [String: Any]) -> String {
        let parts: [String] = [
            communityString(event["message"]),
            communityString(communityDictionary(event["meetingDetails"])["location"]),
            communityString(communityDictionary(event["meetingDetails"])["meetingLink"]),
            communityString(communityDictionary(event["homeCheckDetails"])["instructions"]),
            communityString(communityDictionary(event["homeCheckDetails"])["location"])
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            if canMessage {
                Button(action: openChat) {
                    Label(PPAdoptLang("community_safe_message"), systemImage: "bubble.left.and.bubble.right.fill")
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(CommunityPalette.adoption)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(CommunityPalette.adoption.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(CommunityPressStyle())
            }
            if !progressActions.isEmpty {
                Menu {
                    ForEach(progressActions) { action in
                        Button {
                            select(action)
                        } label: {
                            Label(PPAdoptLang(action.titleKey), systemImage: action.symbol)
                        }
                    }
                } label: {
                    Label(PPAdoptLang("community_application_review_actions"), systemImage: "slider.horizontal.3")
                        .font(CommunityFont.bold(16, relativeTo: .headline))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(CommunityPalette.adoptionAction, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(store.actionInProgress)
            }
            if let destructiveAction {
                Button {
                    select(destructiveAction)
                } label: {
                    Label(PPAdoptLang(destructiveAction.titleKey), systemImage: destructiveAction.symbol)
                        .font(CommunityFont.bold(15, relativeTo: .headline))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(CommunityPressStyle())
                .disabled(store.actionInProgress)
            }
            if !canMessage && availableActions.isEmpty {
                Text(PPAdoptLang("community_application_no_action_message"))
                    .font(CommunityFont.regular(13, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .padding(16)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.ppBorder.opacity(0.65), lineWidth: 0.8) }
    }

    private var caseHeading: String {
        if store.handover.held { return PPAdoptLang("community_case_support_review") }
        if store.hasReceipt { return PPAdoptLang("community_org_completed") }
        if ["draft", "questions"].contains(status) ||
            !store.actions.isDisjoint(with: ["accept_pickup", "confirm_receipt"]) {
            return PPAdoptLang("community_case_your_turn")
        }
        if ["submitted", "under_review", "approved"].contains(status),
           !["accepted", "released"].contains(store.handover.stage) {
            return PPAdoptLang("community_case_their_turn")
        }
        return communityStatus(store.item)
    }

    private var managedHeading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(overviewTitle)
                .font(CommunityFont.bold(28, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Text(store.organizationName)
                .font(CommunityFont.medium(17, relativeTo: .headline))
            let currentStatus = communityStatus(store.item)
            if currentStatus != caseHeading && !store.hasReceipt {
                Text(currentStatus)
                    .font(CommunityFont.bold(17, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityIdentifier("adoption.case.status")
            }
            if let reference = adoptionCaseReference(store.item) {
                Text(String(format: PPAdoptLang("community_case_reference"), reference))
                    .font(CommunityFont.regular(14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .textSelection(.enabled)
            }
            Divider().padding(.vertical, 6)
            Text(caseHeading)
                .font(CommunityFont.bold(18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            let guidance = PPAdoptLang(nextStep)
            if guidance != caseHeading {
                Text(guidance)
                    .font(CommunityFont.regular(17))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var managedActions: some View {
        let pickup = store.handover
        VStack(alignment: .leading, spacing: 12) {
            managedHeading
            if !pickup.held, store.hasReceipt {
                if !pickup.completed.isEmpty { Text(pickup.completed) }
                Text(String(format: PPAdoptLang("community_org_receipt_ref"), "\u{2068}\(pickup.receipt)\u{2069}"))
                    .font(CommunityFont.regular(15))
                    .textSelection(.enabled)
                if !pickup.profile.isEmpty {
                    Button { store.openPet(from: communityHost()) } label: {
                        actionLabel("community_org_open_pet", symbol: "pawprint", primary: true)
                    }
                } else if store.actions.contains("import_adopted_pet"), !skipImport {
                    Text(PPAdoptLang("community_org_import_note")).font(CommunityFont.regular(15))
                    managedButton(.importPet)
                    Button { skipImport = true } label: {
                        actionLabel("community_org_skip", symbol: "clock", primary: false)
                    }
                } else if skipImport {
                    Text(PPAdoptLang("community_org_skipped")).font(CommunityFont.regular(15))
                    Button(PPAdoptLang("community_org_import")) { skipImport = false }.frame(minHeight: 44)
                }
            } else if !pickup.held {
                if status == "draft" { draftButton }
                if status == "meet_and_greet" || status == "home_check" {
                    let meeting = communityDictionary(store.item[status == "home_check" ? "homeCheckDetails" : "meetingDetails"])
                    let scheduled = communityCaseDate(meeting["startsAt"] ?? meeting["proposedAt"])
                    if !scheduled.isEmpty { Text(scheduled).font(CommunityFont.bold(17)) }
                    let instructions = communityString(meeting["instructions"] ?? meeting["message"])
                    if !instructions.isEmpty { Text(verbatim: instructions) }
                    if status == "meet_and_greet" {
                        let location = communityString(meeting["location"])
                        if !location.isEmpty { Text(verbatim: location) }
                        if let website = communityOrganizationURL(meeting["meetingLink"]) {
                            Link(PPAdoptLang("community_org_meeting_link"), destination: website)
                                .frame(minHeight: 44).foregroundStyle(CommunityPalette.adoption)
                        }
                    }
                }
                if !pickup.when.isEmpty && ["proposed", "accepted", "handover", "released"].contains(pickup.stage) {
                    Text(pickup.when).font(CommunityFont.bold(18, relativeTo: .headline))
                    if !pickup.zone.isEmpty {
                        Text(String(format: PPAdoptLang("community_org_zone"), "\u{2068}\(pickup.zone)\u{2069}"))
                            .font(CommunityFont.regular(14)).foregroundStyle(Color.ppTextSecondary)
                    }
                    if !pickup.place.isEmpty { Label(pickup.place, systemImage: "mappin.and.ellipse") }
                    if !pickup.instructions.isEmpty { Text(verbatim: pickup.instructions) }
                }
                if ["proposed", "accepted"].contains(pickup.stage), !pickup.when.isEmpty, pickup.revision > 0 {
                    if pickup.stage == "proposed" { managedButton(.acceptPickup) }
                    managedButton(.reschedule, primary: false)
                }
                if pickup.stage == "released", !pickup.release.isEmpty { managedButton(.confirmReceipt) }
                if status == "questions", let request = activeQuestionRequest {
                    if let first = (request["questions"] as? [[String: Any]])?.first,
                       let prompt = first["prompt"] as? String, !prompt.isEmpty {
                        Text(verbatim: prompt)
                            .font(CommunityFont.medium(17))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(PPAdoptLang("adopt_inbox_questions_note"))
                        .font(CommunityFont.regular(15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    managedButton(.respondToQuestions)
                }
                if status == "questions", activeQuestionRequest == nil {
                    Text(PPAdoptLang("community_application_refresh_required"))
                }
                managedButton(.reportIssue, primary: false)
            }
            if store.actionInProgress { ProgressView().frame(maxWidth: .infinity) }
            if status != "unavailable" && ((!pickup.held && store.item["chatAvailable"] as? Bool == true) || store.item["chatHistoryAvailable"] as? Bool == true) {
                NavigationLink {
                    CommunityCaseMessagesScreen(applicationID: store.applicationID, name: store.organizationName)
                } label: {
                    actionLabel(store.item["chatAvailable"] as? Bool == true ? "community_org_message" :
                                "community_org_history", symbol: "bubble.left.and.bubble.right", primary: false)
                }
            } else if !store.hasReceipt && !["draft", "unavailable", "rejected", "withdrawn", "listing_closed", "not_selected"].contains(status) {
                Text(PPAdoptLang("community_org_chat_unavailable")).font(CommunityFont.regular(15))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            if store.hasReceipt || pickup.held || store.item["chatAvailable"] as? Bool != true {
                Button {
                    guard store.isCurrentViewer, let host = communityHost() else { return }
                    let draft = adoptionCaseReference(store.item).map {
                        String(format: PPAdoptLang("community_case_help_draft"), $0)
                    }
                    ChManager.shared().openSupportChat(from: host, initialInquiryDraft: draft)
                } label: {
                    actionLabel("community_org_help", symbol: "questionmark.circle", primary: pickup.held)
                }
            }
            if !pickup.held, store.actions.contains("withdraw") {
                Button(role: .destructive) { select(.withdraw) } label: {
                    Text(PPAdoptLang(CommunityAdoptionApplicationAction.withdraw.titleKey))
                        .font(CommunityFont.medium(16))
                        .foregroundStyle(Color.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .font(CommunityFont.regular(16))
        .foregroundStyle(Color.ppTextPrimary)
        .buttonStyle(CommunityPressStyle())
        .disabled(store.actionInProgress)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20))
    }

    private var draftButton: some View {
        Button { store.openDraft(from: communityHost()) } label: {
            actionLabel("community_org_resume", symbol: "square.and.pencil", primary: true)
        }.buttonStyle(CommunityPressStyle()).disabled(store.actionInProgress)
    }

    private var nextStep: String {
        if store.handover.escalated { return "community_case_escalated" }
        if store.handover.held { return "community_org_held" }
        if store.hasReceipt { return "community_org_completed" }
        switch store.handover.stage {
        case "proposed": return "community_org_proposed"
        case "accepted": return "community_org_accepted"
        case "reschedule_requested": return "community_org_rescheduled"
        case "handover": return "community_org_handover"
        case "released": return "community_org_released"
        case "cancelled": return "community_org_cancelled"
        default: break
        }
        switch status {
        case "approved": return "community_org_approved"
        case "draft": return "community_org_draft"
        case "questions": return "community_status_questions"
        case "submitted", "under_review": return "community_org_review"
        case "home_check": return "community_org_home_check"
        case "meet_and_greet": return "community_org_meeting"
        case "unavailable": return store.item["matchClosed"] as? Bool == true
            ? "community_org_closed" : "community_case_unavailable_match"
        case "withdrawn": return "community_case_withdrawn"
        case "rejected", "listing_closed", "not_selected": return "community_org_closed"
        default: return "community_application_refresh_required"
        }
    }

    @ViewBuilder
    private func managedButton(_ action: CommunityAdoptionApplicationAction, primary: Bool = true) -> some View {
        if store.actions.contains(action.rawValue) {
            Button { select(action) } label: {
                actionLabel(action == .reportIssue && store.handover.stage == "released" ?
                            "community_org_not_received" : action.titleKey, symbol: action.symbol, primary: primary)
            }
        }
    }

    private func actionLabel(_ key: String, symbol: String, primary: Bool) -> some View {
        Label(PPAdoptLang(key), systemImage: symbol)
            .font(CommunityFont.bold(16, relativeTo: .headline))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(primary ? Color.white : CommunityPalette.adoption)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(primary ? CommunityPalette.adoptionAction : Color.ppSecondarySurface,
                        in: RoundedRectangle(cornerRadius: 16))
    }

    private var overviewTitle: String {
        if store.linked { return communityTitle(store.listing.isEmpty ? store.item : store.listing) }
        if !canReview && !communityString(communityDictionary(store.item["pet"])["name"]).isEmpty {
            return communityTitle(store.item)
        }
        let displayName = communityString(communityDictionary(store.item["applicant"])["displayName"])
        if canReview, !displayName.isEmpty {
            return String(format: PPAdoptLang("community_application_reviewing_applicant"), displayName)
        }
        return PPAdoptLang("community_application_your_submission")
    }

    private var message: String { communityString(store.item["message"]) }
    private var status: String { communityString(store.item["status"]) }
    private var statusReason: String { communityString(store.item["statusReason"]) }
    private var canReview: Bool { ["listing_owner", "organization_operator"].contains(store.accessRole) }
    private var canMessage: Bool {
        messagingEnabled && !["draft", "unavailable", "withdrawn", "rejected", "completed", "not_selected", "listing_closed"].contains(status) && !peerUID.isEmpty
    }
    private var peerUID: String {
        let applicantUID = communityString(store.item["applicantUid"])
        let listingOwnerUID = communityString(store.item["listingOwnerUid"])
        let currentUID = UserManager.shared().currentUser?.id ?? ""
        return currentUID == applicantUID ? listingOwnerUID : applicantUID
    }
    private var coreAnswers: [(key: String, value: String)] {
        let values = communityDictionary(store.item["answers"])
        let fields = [
            ("community_household_type", "householdType"),
            ("community_household_members", "householdMembers"),
            ("community_children", "children"),
            ("community_existing_pets", "existingPets"),
            ("community_pet_experience", "petExperience"),
            ("community_housing_permission", "housingPermission"),
            ("community_daily_routine", "dailyRoutine"),
            ("community_care_plan", "carePlan")
        ]
        return fields.compactMap { key, field in
            let value = communityString(values[field])
            return value.isEmpty ? nil : (key, value)
        }
    }
    private var configuredAnswers: [[String: Any]] {
        store.item["questionAnswers"] as? [[String: Any]] ?? []
    }
    private var availableActions: [CommunityAdoptionApplicationAction] {
        if canReview {
            switch status {
            case "submitted": return [.startReview, .requestQuestions, .scheduleMeetAndGreet, .requestHomeCheck, .approve, .reject]
            case "under_review": return [.requestQuestions, .scheduleMeetAndGreet, .requestHomeCheck, .approve, .reject]
            case "questions", "meet_and_greet", "home_check": return [.startReview, .requestQuestions, .scheduleMeetAndGreet, .requestHomeCheck, .approve, .reject]
            case "approved": return [.startHandover, .reject]
            case "handover": return [.cancelHandover]
            default: return []
            }
        }
        if store.accessRole == "applicant", status == "questions" {
            return [.respondToQuestions, .withdraw]
        }
        if store.accessRole == "applicant", ["submitted", "under_review", "meet_and_greet", "home_check", "approved"].contains(status) {
            return [.withdraw]
        }
        return []
    }
    private var progressActions: [CommunityAdoptionApplicationAction] {
        availableActions.filter { !$0.isDestructive }
    }
    private var destructiveAction: CommunityAdoptionApplicationAction? {
        availableActions.first(where: { $0.isDestructive })
    }

    private func configuredAnswerTitle(_ answer: [String: Any]) -> String {
        let preferred = Language.isRTL() ? communityString(answer["labelAr"]) : communityString(answer["labelEn"])
        let fallback = Language.isRTL() ? communityString(answer["labelEn"]) : communityString(answer["labelAr"])
        return preferred.isEmpty ? (fallback.isEmpty ? PPAdoptLang("community_application_response_title") : fallback) : preferred
    }

    private var activeQuestionRequest: [String: Any]? {
        let requestID = communityString(store.item["activeQuestionRequestId"])
        guard !requestID.isEmpty else { return nil }
        if let current = store.item["activeQuestionRequest"] as? [String: Any],
           communityString(current["questionRequestId"]) == requestID { return current }
        return store.events.last(where: {
            communityString($0["type"]) == "questions_requested" &&
            communityString($0["questionRequestId"] ?? $0["id"]) == requestID
        })
    }

    private func select(_ action: CommunityAdoptionApplicationAction) {
        guard !store.actionInProgress, !store.stale else { return }
        store.errorMessage = nil
        confirmingVersion = communityInt(store.item["version"])
        submittingQuestionID = communityString(activeQuestionRequest?["questionRequestId"] ?? activeQuestionRequest?["id"])
        requestedQuestions = activeQuestionRequest?["questions"] as? [[String: Any]] ?? []
        switch action {
        case .reportIssue:
            reason = ""
            showIssue = true
        case .reject, .cancelHandover, .requestQuestions, .scheduleMeetAndGreet, .requestHomeCheck, .respondToQuestions:
            reason = ""
            reasonAction = action
            showsReasonEditor = true
        default:
            confirmationAction = action
        }
    }

    private func perform(
        _ action: CommunityAdoptionApplicationAction,
        reason: String = "",
        additionalPayload: [String: Any] = [:]
    ) {
        Task {
            guard confirmingVersion == communityInt(store.item["version"]) else {
                store.errorMessage = PPAdoptLang("community_application_refresh_required")
                return
            }
            if await store.transition(action, reason: reason, additionalPayload: additionalPayload) {
                onChanged()
            }
        }
    }

    private func openChat() {
        PPCommunityChatCoordinator.open(
            contextType: "adoption_application",
            contextID: communityID(store.item),
            peerUID: peerUID
        )
    }
}

private struct CommunityApplicationResponseRow: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(CommunityFont.medium(13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextSecondary)
            Text(value)
                .font(CommunityFont.regular(15, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct CommunityAdoptionApplicationReasonSheet: View {
    let action: CommunityAdoptionApplicationAction
    let questions: [[String: Any]]
    let questionRequestID: String
    @Binding var reason: String
    let busy: Bool
    let failure: String?
    let onCancel: () -> Void
    let onSubmit: ([String: Any]) -> Void
    @FocusState private var isFocused: Bool
    @State private var meetingMode = "in_person"
    @State private var meetingDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86_400)
    @State private var meetingLocation = ""
    @State private var meetingLink = ""
    @State private var homeCheckMode = "in_person"
    @State private var homeCheckDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86_400)
    @State private var homeCheckLocation = ""
    @State private var homeCheckInstructions = ""
    @State private var answers: [String: String] = [:]

    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var minimumReason: Int { action.requiresReason ? 10 : 3 }

    private var canSubmit: Bool {
        let reasonValid: Bool
        if action == .respondToQuestions {
            let requiredAnswered = questions.filter { $0["required"] as? Bool != false }.allSatisfy {
                !communityString(answers[communityString($0["id"])]).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            let hasAnyAnswer = answers.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            reasonValid = !questionRequestID.isEmpty && requiredAnswered && hasAnyAnswer &&
                trimmedReason.utf16.count <= 500 && answers.values.allSatisfy { $0.utf16.count <= 1200 }
        } else {
            reasonValid = trimmedReason.count >= minimumReason
        }
        let meetingValid = action != .scheduleMeetAndGreet ||
            (meetingDate > Date() &&
             (meetingMode != "in_person" || !meetingLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) &&
             (meetingMode != "video" || !meetingLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        let homeValid = action != .requestHomeCheck ||
            (homeCheckDate > Date() &&
             homeCheckInstructions.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10 &&
             (homeCheckMode != "in_person" || !homeCheckLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        return reasonValid && meetingValid && homeValid
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.ppBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(actionIntro)
                            .font(CommunityFont.regular(14, relativeTo: .body))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if action == .respondToQuestions {
                            ForEach(Array(questions.enumerated()), id: \.offset) { _, question in
                                let questionID = communityString(question["id"])
                                let kind = question["required"] as? Bool == false
                                    ? "community_case_optional" : "community_case_required"
                                let title = String(format: PPAdoptLang(kind), communityString(question["prompt"]))
                                VStack(alignment: .leading, spacing: 7) {
                                    Text(title)
                                        .font(CommunityFont.bold(15, relativeTo: .subheadline))
                                        .foregroundStyle(Color.ppTextPrimary)
                                    TextEditor(text: Binding(
                                        get: { answers[questionID, default: ""] },
                                        set: { answers[questionID] = $0 }
                                    ))
                                    .font(CommunityFont.regular(16))
                                    .frame(minHeight: 86)
                                    .padding(8)
                                    .accessibilityLabel(Text(title))
                                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                    CommunityInputCount(text: answers[questionID, default: ""], maximum: 1200)
                                }
                            }
                            Text(PPAdoptLang("community_case_optional_message"))
                                .font(CommunityFont.medium(15))
                            TextEditor(text: $reason)
                                .font(CommunityFont.regular(15, relativeTo: .body))
                                .frame(minHeight: 90)
                                .padding(10)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .accessibilityLabel(PPAdoptLang("community_case_optional_message"))
                            CommunityInputCount(text: trimmedReason, maximum: 500)
                        } else if action == .scheduleMeetAndGreet {
                            Picker(Language.isRTL() ? "طريقة اللقاء" : "Meeting type", selection: $meetingMode) {
                                Text(Language.isRTL() ? "حضوري" : "In person").tag("in_person")
                                Text(Language.isRTL() ? "مرئي" : "Video").tag("video")
                                Text(Language.isRTL() ? "هاتف" : "Phone").tag("phone")
                            }
                            .pickerStyle(.segmented)
                            DatePicker(Language.isRTL() ? "الموعد" : "Date and time", selection: $meetingDate, in: Date().addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                            if meetingMode == "in_person" {
                                TextField(Language.isRTL() ? "مكان اللقاء" : "Meeting location", text: $meetingLocation)
                                    .textFieldStyle(.roundedBorder)
                            } else if meetingMode == "video" {
                                TextField(Language.isRTL() ? "رابط اللقاء" : "Meeting link", text: $meetingLink)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.URL)
                                    .textFieldStyle(.roundedBorder)
                            }
                            TextEditor(text: $reason)
                                .font(CommunityFont.regular(15, relativeTo: .body))
                                .frame(minHeight: 80)
                                .padding(10)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else if action == .requestHomeCheck {
                            Picker(Language.isRTL() ? "طريقة الفحص" : "Home check type", selection: $homeCheckMode) {
                                Text(Language.isRTL() ? "حضوري" : "In person").tag("in_person")
                                Text(Language.isRTL() ? "عن بُعد" : "Virtual").tag("virtual")
                            }
                            .pickerStyle(.segmented)
                            DatePicker(Language.isRTL() ? "الموعد المقترح" : "Proposed time", selection: $homeCheckDate, in: Date().addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                            if homeCheckMode == "in_person" {
                                TextField(Language.isRTL() ? "عنوان الزيارة" : "Visit location", text: $homeCheckLocation)
                                    .textFieldStyle(.roundedBorder)
                            }
                            TextEditor(text: $homeCheckInstructions)
                                .font(CommunityFont.regular(15, relativeTo: .body))
                                .frame(minHeight: 100)
                                .padding(10)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            Text(Language.isRTL() ? "اكتب تعليمات واضحة لا تقل عن 10 أحرف." : "Add clear instructions of at least 10 characters.")
                                .font(CommunityFont.regular(12, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextSecondary)
                        } else {
                            TextEditor(text: $reason)
                                .font(CommunityFont.regular(16, relativeTo: .body))
                                .frame(minHeight: 150)
                                .padding(10)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .focused($isFocused)
                                .accessibilityLabel(PPAdoptLang("community_application_reason_title"))
                        }
                    }
                    .padding(18)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if busy { ProgressView().padding() }
                else if let failure {
                    CommunityActionFailure(message: failure)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ppSurface)
                }
            }
            .navigationTitle(PPAdoptLang(action.titleKey))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel"), action: onCancel)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(PPAdoptLang(action == .respondToQuestions ? "adopt_inbox_send" : "community_application_reason_submit")) {
                        onSubmit(makePayload())
                    }
                    .disabled(!canSubmit)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .disabled(busy)
        .tint(CommunityPalette.adoption)
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .onAppear { isFocused = action == .reject || action == .cancelHandover || action == .requestQuestions }
    }

    private var actionIntro: String {
        switch action {
        case .requestQuestions: return Language.isRTL() ? "اكتب رسالة واضحة أو سؤالاً للمتقدم." : "Write a clear message or follow-up question for the applicant."
        case .respondToQuestions: return PPAdoptLang("community_org_question_help")
        case .scheduleMeetAndGreet: return Language.isRTL() ? "حدد موعداً وطريقة مناسبة للقاء التعارف." : "Choose a suitable time and format for the meet-and-greet."
        case .requestHomeCheck: return Language.isRTL() ? "حدد موعد الفحص وتعليماته للأسرة." : "Set the home-check time and clear instructions for the family."
        case .reject, .cancelHandover: return Language.isRTL() ? "اكتب سبباً واضحاً لا يقل عن 10 أحرف." : "Provide a meaningful reason of at least 10 characters."
        default: return PPAdoptLang("community_application_reason_message")
        }
    }

    private func makePayload() -> [String: Any] {
        let formatter = Foundation.ISO8601DateFormatter()
        switch action {
        case .requestQuestions:
            return ["message": trimmedReason]
        case .scheduleMeetAndGreet:
            var details: [String: Any] = [
                "mode": meetingMode,
                "startsAt": formatter.string(from: meetingDate),
                "message": trimmedReason
            ]
            if !meetingLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                details["location"] = meetingLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if !meetingLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                details["meetingLink"] = meetingLink.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return ["meetingDetails": details]
        case .requestHomeCheck:
            var details: [String: Any] = [
                "mode": homeCheckMode,
                "proposedAt": formatter.string(from: homeCheckDate),
                "instructions": homeCheckInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
            if !homeCheckLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                details["location"] = homeCheckLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return ["homeCheckDetails": details]
        case .respondToQuestions:
            let responseAnswers = questions.compactMap { question -> [String: String]? in
                let id = communityString(question["id"])
                let answer = answers[id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
                return answer.isEmpty ? nil : ["questionId": id, "answer": answer]
            }
            var payload: [String: Any] = [
                "questionRequestId": questionRequestID,
                "answers": responseAnswers
            ]
            if !trimmedReason.isEmpty { payload["message"] = trimmedReason }
            return payload
        default:
            return [:]
        }
    }

}

private struct CommunityActivityRow: View {
    let item: [String: Any]
    let group: String
    let messagingEnabled: Bool
    let openApplication: () -> Void
    @Environment(\.communityHost) private var communityHost
    private var opensCorrection: Bool {
        group == "adoptionListings" && communityInt(item["organizationProtocol"]) == 0 &&
            ["needs_changes", "rejected"].contains(communityString(item["status"])) &&
            !communityID(item).isEmpty
    }

    var body: some View {
        HStack(spacing: 12) {
            if opensMatchDetail {
                NavigationLink(destination: CommunityMatchDetailScreen(item: item, messagingEnabled: messagingEnabled)) {
                    rowSummary
                }
                .buttonStyle(.plain)
                .accessibilityHint(PPAdoptLang("community_match_open_details"))
            } else if opensApplicationDetail {
                Button(action: openApplication) { rowSummary }
                .buttonStyle(.plain)
                .accessibilityHint(PPAdoptLang("community_application_open_details"))
            } else if opensCorrection {
                Button {
                    guard let host = communityHost() else { return }
                    AddAdoptPetHostingController.presentCorrection(listingID: communityID(item), from: host)
                } label: { rowSummary }
                .buttonStyle(.plain)
                .accessibilityHint(PPAdoptLang("community_case_edit_listing"))
            } else {
                rowSummary
            }
            if canMessage {
                Button { openChat() } label: { Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(tint).frame(width: 40, height: 40).background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) }.accessibilityLabel(PPAdoptLang("community_safe_message"))
            }
        }
        .padding(14).background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18)).overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.ppBorder.opacity(0.6), lineWidth: 0.8) }
        .accessibilityElement(children: canMessage || opensMatchDetail || opensApplicationDetail || opensCorrection ? .contain : .combine)
    }
    private var rowSummary: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).frame(width: 42, height: 42).background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 13)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(communityTitle(item)).font(CommunityFont.bold(16)).foregroundStyle(Color.ppTextPrimary)
                let organization = communityString(communityDictionary(item["organization"])["name"])
                if !organization.isEmpty {
                    Text(organization).font(CommunityFont.medium(14)).foregroundStyle(Color.ppTextSecondary)
                }
                if opensApplicationDetail, let reference = adoptionCaseReference(item) {
                    Text(String(format: PPAdoptLang("community_case_reference"), reference))
                        .font(CommunityFont.medium(14, relativeTo: .caption)).foregroundStyle(Color.ppTextSecondary)
                }
                let pickup = communityDictionary(item["handover"])
                if opensApplicationDetail, pickup["held"] as? Bool == true {
                    Text(PPAdoptLang(pickup["escalated"] as? Bool == true ? "community_case_escalation_event" : "community_org_issue_history"))
                        .font(CommunityFont.medium(15)).foregroundStyle(Color.ppTextPrimary)
                } else {
                    Text(communityStatus(item)).font(CommunityFont.regular(14)).foregroundStyle(Color.ppTextSecondary)
                }
                if opensCorrection {
                    Text(PPAdoptLang("community_case_edit_listing"))
                        .font(CommunityFont.medium(15)).foregroundStyle(CommunityPalette.adoption)
                }
            }.multilineTextAlignment(.leading).frame(minHeight: 44)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var opensMatchDetail: Bool { group == "matches" && !communityID(item).isEmpty }
    private var opensApplicationDetail: Bool { group == "adoptionApplications" && !communityID(item).isEmpty }
    private var symbol: String { group == "adoptionApplications" ? "doc.text.fill" : group == "matches" ? "sparkles" : group == "sightings" ? "eye.fill" : "pawprint.fill" }
    private var tint: Color { group == "matches" ? .purple : group == "sightings" ? CommunityPalette.missing : CommunityPalette.adoption }
    private var canMessage: Bool {
        guard messagingEnabled else { return false }
        let status = communityString(item["status"] ?? item["verificationStatus"])
        if group == "adoptionApplications" {
            guard communityInt(item["organizationProtocol"]) == 0, communityString(item["organizationId"]).isEmpty else { return false }
            let uid = UserManager.shared().currentUser?.id ?? ""
            let peerKey = communityString(item["applicantUid"]) == uid ? "listingOwnerUid" : "applicantUid"
            return !["draft", "unavailable", "withdrawn", "rejected", "completed", "not_selected", "listing_closed"].contains(status) && !communityString(item[peerKey]).isEmpty
        }
        if group == "sightings" { return status != "rejected" }
        if group == "matches" {
            let uid = UserManager.shared().currentUser?.id ?? ""
            let peerKey = communityString(item["missingOwnerUid"]) == uid ? "foundReporterUid" : "missingOwnerUid"
            return ["needs_information", "likely_match", "confirmed"].contains(status) && !communityString(item[peerKey]).isEmpty
        }
        return false
    }
    private func openChat() {
        let uid = UserManager.shared().currentUser?.id ?? ""
        let contextType: String
        let contextID: String
        let peer: String
        if group == "adoptionApplications" { contextType = "adoption_application"; contextID = communityString(item["id"] ?? item["applicationId"]); peer = communityString(item[communityString(item["applicantUid"]) == uid ? "listingOwnerUid" : "applicantUid"]) }
        else if group == "sightings" { contextType = "missing_sighting"; contextID = "\(communityString(item["caseId"]))~\(communityString(item["id"] ?? item["sightingId"]))"; peer = communityString(item[communityString(item["reporterUid"]) == uid ? "caseOwnerUid" : "reporterUid"]) }
        else { contextType = "found_match"; contextID = communityString(item["id"] ?? item["matchId"]); peer = communityString(item[communityString(item["missingOwnerUid"]) == uid ? "foundReporterUid" : "missingOwnerUid"]) }
        PPCommunityChatCoordinator.open(contextType: contextType, contextID: contextID, peerUID: peer)
    }
}

private struct CommunitySavedScreen: View {
    @StateObject private var store = CommunityCollectionStore()
    let sightingsEnabled: Bool
    let onSelectAdoption: (AdoptPetModel) -> Void
    var body: some View { ZStack { Color.ppBackground.ignoresSafeArea(); VStack(spacing: 0) { CommunityScreenHeader(title: PPAdoptLang("community_saved_title"), subtitle: PPAdoptLang("community_saved_message")); collectionContent } }.navigationBarHidden(true).task { await store.loadSaved() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await store.loadSaved() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            store.clear()
        }
    }
    @ViewBuilder private var collectionContent: some View {
        if store.loading { CommunityStateView(symbol: "bookmark", title: PPAdoptLang("community_loading_title"), message: PPAdoptLang("community_loading_message"), showsProgress: true) }
        else if let error = store.errorMessage { CommunityStateView(symbol: "exclamationmark.triangle", title: PPAdoptLang("community_error_title"), message: error, actionTitle: PPAdoptLang("Retry"), action: { Task { await store.loadSaved() } }) }
        else if store.items.isEmpty { CommunityStateView(symbol: "bookmark", title: PPAdoptLang("community_saved_empty_title"), message: PPAdoptLang("community_saved_empty_message")) }
        else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(Array(store.items.enumerated()), id: \.offset) { pair in
                        let wrapper = pair.element
                        CommunitySavedRow(wrapper: wrapper, sightingsEnabled: sightingsEnabled,
                                          onSelectAdoption: onSelectAdoption)
                    }
                }
                .frame(maxWidth: 760)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.loadSaved() }
        }
    }
}

private struct CommunitySavedRow: View {
    let wrapper: [String: Any]
    let sightingsEnabled: Bool
    let onSelectAdoption: (AdoptPetModel) -> Void

    private var item: [String: Any] { communityDictionary(wrapper["item"]) }
    private var targetType: String { communityString(wrapper["targetType"]) }

    var body: some View {
        savedLink {
            HStack(spacing: 13) {
                CommunityRemoteMedia(url: PPCommunityService.shared.primaryImageURL(in: item))
                    .frame(width: 82, height: 82)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(communityTitle(item))
                        .font(CommunityFont.bold(17, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                    Text(PPAdoptLang("community_saved_type_\(targetType)"))
                        .font(CommunityFont.medium(12, relativeTo: .caption))
                        .foregroundStyle(tint)
                    Label(communityArea(item), systemImage: "mappin.and.ellipse")
                        .font(CommunityFont.regular(12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ppTextTertiary)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .padding(12)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20).stroke(Color.ppBorder.opacity(0.6), lineWidth: 0.8) }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(CommunityPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func savedLink<Content: View>(@ViewBuilder label: () -> Content) -> some View {
        if targetType == "adoption_listing" {
            Button {
                onSelectAdoption(AdoptPetModel(dictionary: item, documentID: communityID(item)))
            } label: { label() }
        } else {
            NavigationLink {
                CommunityLostFoundDetailScreen(
                    item: item,
                    kind: targetType == "found_report" ? .found : .missing,
                    sightingsEnabled: sightingsEnabled
                )
            } label: { label() }
        }
    }

    private var tint: Color {
        switch targetType {
        case "missing_case": return CommunityPalette.missing
        case "found_report": return CommunityPalette.found
        default: return CommunityPalette.adoption
        }
    }
}

private struct CommunityDirectoryItem: Identifiable {
    let id: String
    let value: [String: Any]
}

private func communityOrganizationURL(_ value: Any?) -> URL? {
    guard let url = URL(string: communityString(value)), url.scheme?.lowercased() == "https",
          url.user == nil, url.password == nil, url.host?.isEmpty == false else { return nil }
    return url
}

@MainActor
private final class CommunityOrganizationStore: ObservableObject {
    @Published private(set) var profile: [String: Any]?
    @Published private(set) var entries: [CommunityDirectoryItem] = []
    @Published private(set) var loading = true
    @Published private(set) var loadingMore = false
    @Published private(set) var error: String?
    @Published private(set) var next: String?
    @Published private(set) var adoptionAvailable = false
    private var generation = UUID()
    private var pageCount = 0
    private var seenCursors = Set<String>()

    func load(organizationID: String?, more: Bool = false, restore: Bool = false) async {
        if more { guard !loading, !loadingMore, next != nil else { return } }
        let request = UUID()
        generation = request
        loadingMore = more
        loading = !more && entries.isEmpty
        error = nil
        defer {
            if generation == request { loading = false; loadingMore = false }
        }
        do {
            let service = PPCommunityService.shared
            let configuration = try await service.configuration()
            guard configuration.communityEnabled, configuration.rolloutAvailable,
                  configuration.organizationsEnabled else { throw PPCommunityError.featureUnavailable }
            let available = configuration.isAdoptionActive
            var identity: [String: Any]?
            if let organizationID {
                let item = try await service.detail(action: "organization_detail", id: organizationID)
                guard communityID(item) == organizationID, communityString(item["verificationStatus"]) == "verified" else {
                    throw PPCommunityError.featureUnavailable
                }
                identity = item
            }
            guard generation == request, !Task.isCancelled else { return }
            var cursor = more ? next : nil
            var rows = more ? entries : []
            var seen = Set(rows.map(\.id))
            var consumed: Set<String> = more ? seenCursors : []
            var pages = more ? pageCount : 0
            let targetPages = more ? pages + 1 : (restore ? max(1, pageCount) : 1)
            if organizationID == nil || available {
                repeat {
                    let page: PPCommunityPage
                    if let organizationID {
                        page = try await service.browseAdoption(filters: ["organizationId": organizationID], cursor: cursor)
                    } else {
                        page = try await service.organizations(cursor: cursor)
                    }
                    guard generation == request, !Task.isCancelled else { return }
                    guard !page.featureDisabled else { throw PPCommunityError.featureUnavailable }
                    for item in page.items {
                        let id = communityID(item)
                        if let organizationID {
                            let version = communityInt(item["organizationProtocol"])
                            guard version == 0 || (version == 1 && configuration.managedOrganizationAdoptionEnabled),
                                  communityString(item["organizationId"]) == organizationID,
                                  communityString(item["status"]) == "published" else { continue }
                        } else if communityString(item["verificationStatus"]) != "verified" { continue }
                        guard !id.isEmpty, seen.insert(id).inserted else { continue }
                        rows.append(CommunityDirectoryItem(id: id, value: item))
                    }
                    pages += 1
                    if page.hasMore {
                        guard let following = page.nextCursor, !following.isEmpty,
                              consumed.insert(following).inserted else { throw PPCommunityError.invalidResponse }
                        cursor = following
                    } else { cursor = nil }
                } while cursor != nil && pages < targetPages
            }
            guard generation == request else { return }
            adoptionAvailable = available
            profile = identity
            seenCursors = consumed
            entries = rows
            pageCount = pages
            next = cursor
        } catch {
            guard generation == request, !Task.isCancelled else { return }
            // Dropped cursor or revoked verification must not leave a stale, actionable card.
            profile = nil
            entries = []
            next = nil
            pageCount = 0
            self.error = PPCommunityService.adoptionError(error)
        }
    }
}

private struct CommunityOrganizationsScreen: View {
    let onSelectAdoption: (AdoptPetModel) -> Void
    let onCreateAdoption: () -> Void
    var organizationID: String? = nil
    @StateObject private var store = CommunityOrganizationStore()
    @State private var reportTarget: CommunityReportTarget?
    @State private var browse = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            CommunityScreenHeader(
                title: PPAdoptLang(organizationID == nil ? "community_organizations_title" : "community_org_profile"),
                subtitle: PPAdoptLang(organizationID == nil ? "community_organizations_message" : "community_org_profile_hint")
            )
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if store.loading {
                        CommunityStateView(symbol: "checkmark.seal", title: PPAdoptLang("community_loading_title"),
                                           message: PPAdoptLang("community_loading_message"), showsProgress: true)
                    } else if let error = store.error {
                        CommunityStateView(symbol: "exclamationmark.triangle", title: PPAdoptLang("community_error_title"),
                                           message: error, actionTitle: PPAdoptLang("Retry"),
                                           action: { Task { await store.load(organizationID: organizationID) } })
                    } else {
                        if let profile = store.profile {
                            identity(profile, detailed: true)
                            reportButton(profile)
                            Divider()
                            Text(PPAdoptLang("community_org_pet_list"))
                                .font(CommunityFont.bold(22, relativeTo: .title2))
                                .accessibilityAddTraits(.isHeader)
                        }
                        if store.entries.isEmpty && store.next == nil {
                            empty
                        } else {
                            LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem(.flexible())] :
                                        [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
                                ForEach(store.entries) { entry in
                                    if organizationID == nil { directoryCard(entry) }
                                    else { petLink(entry) }
                                }
                            }
                            if store.next != nil {
                                Button { Task { await store.load(organizationID: organizationID, more: true) } } label: {
                                    HStack {
                                        if store.loadingMore { ProgressView() }
                                        Text(PPAdoptLang("community_org_more")).font(CommunityFont.bold(16))
                                    }.frame(maxWidth: .infinity, minHeight: 48)
                                }
                                .buttonStyle(CommunityPressStyle())
                                .disabled(store.loadingMore)
                            }
                        }
                    }
                }
                .frame(maxWidth: 820)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.load(organizationID: organizationID) }
        }
        .foregroundStyle(Color.ppTextPrimary)
        .background(Color.ppBackground.ignoresSafeArea())
        .navigationBarHidden(true)
        .background {
            NavigationLink(destination: CommunityAdoptionDestination(onSelect: onSelectAdoption, onCreate: onCreateAdoption),
                           isActive: $browse) { EmptyView() }.hidden()
        }
        .task { await store.load(organizationID: organizationID, restore: true) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await store.load(organizationID: organizationID, restore: true) }
        }
        .sheet(item: $reportTarget) { target in
            CommunityContentReportScreen(targetType: target.type, targetID: target.id) { reportTarget = nil }
        }
    }

    private var empty: some View {
        let directory = organizationID == nil
        return CommunityStateView(
            symbol: directory ? "building.2" : "pawprint",
            title: PPAdoptLang(directory ? "community_organizations_empty_title" : "community_org_no_pets"),
            message: PPAdoptLang(directory ? "community_organizations_empty_message" :
                (store.adoptionAvailable ? "community_org_no_pets_detail" : "community_unavailable_message")),
            actionTitle: store.adoptionAvailable ? PPAdoptLang("community_org_browse_pets") : nil,
            action: { browse = true }
        )
    }

    private func directoryCard(_ entry: CommunityDirectoryItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NavigationLink {
                CommunityOrganizationsScreen(onSelectAdoption: onSelectAdoption, onCreateAdoption: onCreateAdoption,
                                             organizationID: entry.id)
            } label: {
                HStack(spacing: 12) {
                    identity(entry.value, detailed: false)
                    Image(systemName: "chevron.forward").foregroundStyle(Color.ppTextSecondary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(CommunityPressStyle())
            .accessibilityHint(PPAdoptLang("community_org_profile_hint"))
            reportButton(entry.value)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func identity(_ item: [String: Any], detailed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let logo = communityOrganizationURL(item["logoURL"]) {
                CommunityRemoteMedia(url: logo)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "building.2").font(.title2).foregroundStyle(Color.ppTextSecondary)
                    .frame(width: 44, height: 44).accessibilityHidden(true)
            }
            Text(communityString(item["name"], fallback: PPAdoptLang("community_org_identity")))
                .font(CommunityFont.bold(detailed ? 26 : 20, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Label(PPAdoptLang("community_verified_organization"), systemImage: "checkmark.seal.fill")
                .font(CommunityFont.medium(15)).foregroundStyle(CommunityPalette.adoption)
            let subtype = communityString(item["type"])
            if ["animal_rescue", "shelter", "charity", "veterinary_partner", "foster_group"].contains(subtype) {
                Text(PPAdoptLang("community_org_type_" + subtype)).font(CommunityFont.medium(15))
            }
            let area = communityDictionary(item["publicArea"])
            if !communityString(area["city"]).isEmpty || !communityString(area["district"]).isEmpty {
                Text(communityArea(item)).font(CommunityFont.regular(15)).foregroundStyle(Color.ppTextSecondary)
            }
            if detailed {
                let description = communityString(item["description"])
                if !description.isEmpty { Text(description).font(CommunityFont.regular(17)) }
                if let website = communityOrganizationURL(item["websiteURL"]) {
                    Link(destination: website) {
                        Label(PPAdoptLang("community_org_website"), systemImage: "arrow.up.forward.square")
                            .frame(minHeight: 44)
                    }.foregroundStyle(CommunityPalette.adoption)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func petLink(_ entry: CommunityDirectoryItem) -> some View {
        Button {
            onSelectAdoption(AdoptPetModel(dictionary: entry.value, documentID: entry.id))
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                CommunityRemoteMedia(url: PPCommunityService.shared.primaryImageURL(in: entry.value))
                    .frame(height: 176).clipShape(RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
                Text(communityTitle(entry.value)).font(CommunityFont.bold(20, relativeTo: .headline))
                Label(PPAdoptLang("community_org_view_pet"), systemImage: "arrow.forward")
                    .font(CommunityFont.medium(15)).foregroundStyle(CommunityPalette.adoption)
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityElement(children: .combine)
        }.buttonStyle(CommunityPressStyle())
    }

    private func reportButton(_ item: [String: Any]) -> some View {
        Button {
            guard UserManager.shared().isUserLoggedIn() else { UserManager.showPromptOnTopController(); return }
            reportTarget = CommunityReportTarget(id: communityID(item), type: "organization")
        } label: {
            Label(PPAdoptLang("community_report_content"), systemImage: "exclamationmark.bubble")
                .font(CommunityFont.medium(14, relativeTo: .footnote)).foregroundStyle(Color.ppTextSecondary)
                .frame(minHeight: 44)
        }.buttonStyle(CommunityPressStyle())
    }
}

private struct CommunityReportTarget: Identifiable {
    let id: String
    let type: String
}

private struct CommunityContentReportScreen: View {
    let targetType: String
    let targetID: String
    let onFinished: () -> Void
    @State private var reason = "incorrect_information"
    @State private var details = ""
    @State private var submitting = false
    @State private var errorMessage: String?
    @Environment(\.presentationMode) private var presentationMode
    private var reasons: [String] {
        if targetType == "organization" {
            return ["impersonation", "fraud", "incorrect_information", "spam"]
        }
        var values = ["incorrect_information", "animal_welfare_concern", "stolen_pet", "fraud", "spam", "inappropriate_media", "dangerous_interaction", "impersonation"]
        if targetType == "adoption_listing" { values.insert("fake_adoption_listing", at: 0) }
        return values
    }
    var body: some View { NavigationView { Form { Picker(PPAdoptLang("community_report_reason"), selection: $reason) { ForEach(reasons, id: \.self) { Text(PPAdoptLang("community_report_reason_\($0)")).tag($0) } }; Section(header: Text(PPAdoptLang("community_report_details"))) { TextEditor(text: $details).frame(minHeight: 120) }; if let errorMessage { Text(errorMessage).foregroundStyle(.red) }; Button(PPAdoptLang("community_report_submit")) { Task { await submit() } }.disabled(details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || submitting) }.navigationTitle(PPAdoptLang("community_report_content")).ppSheetBackToolbar(label: PPAdoptLang("Cancel")) { presentationMode.wrappedValue.dismiss() } }.navigationViewStyle(StackNavigationViewStyle()) }
    private func submit() async { submitting = true; do { try await PPCommunityService.shared.report(targetType: targetType, targetID: targetID, reason: reason, details: details); onFinished() } catch { errorMessage = error.localizedDescription }; submitting = false }
}

private struct CommunityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

@MainActor
final class PPCommunityChatCoordinator {
    static func open(contextType: String, contextID: String, peerUID: String) {
        guard !contextType.isEmpty, !contextID.isEmpty, !peerUID.isEmpty else { return }
        let presenter = AppManager.sharedInstance().topViewController()
        ChManager.shared().openChat(
            from: presenter, user: nil, peerUID: peerUID,
            contextType: contextType, contextID: contextID,
            petAd: nil, accessory: nil, inquiryDraft: nil,
            canPresent: nil, completion: nil
        )
    }
}

@MainActor
final class PPAdoptionApplicationStore: ObservableObject {
    static let multipleAnswerSeparator = "\u{001F}"
    let listing: AdoptPetModel
    @Published var message = ""
    @Published var householdType = ""
    @Published var householdMembers = ""
    @Published var children = ""
    @Published var existingPets = ""
    @Published var petExperience = ""
    @Published var housingPermission = ""
    @Published var dailyRoutine = ""
    @Published var carePlan = ""
    @Published var questions: [PPCommunityQuestion] = []
    @Published var questionAnswers: [String: String] = [:]
    @Published var loadingQuestions = true
    @Published var configurationError: String?
    @Published var version = 0
    @Published var submitting = false
    @Published var errorMessage: String?
    @Published private(set) var errorTitle = PPAdoptLang("community_application_submit_failed_title")
    @Published private(set) var resolvedApplicationID: String?
    init(listing: AdoptPetModel) { self.listing = listing }
    var answers: [String: String] { ["householdType": householdType, "householdMembers": householdMembers, "children": children, "existingPets": existingPets, "petExperience": petExperience, "housingPermission": housingPermission, "dailyRoutine": dailyRoutine, "carePlan": carePlan, "preferredContact": "in_app"] }
    var configuredAnswersPayload: [String: Any] {
        var pairs: [(String, Any)] = []
        for question in questions {
            let value = questionAnswers[question.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            if question.type == "multiple_choice" {
                pairs.append((question.id, value.components(separatedBy: Self.multipleAnswerSeparator).filter { !$0.isEmpty }))
            } else {
                pairs.append((question.id, value))
            }
        }
        return Dictionary(uniqueKeysWithValues: pairs)
    }
    var complete: Bool {
        guard !loadingQuestions, configurationError == nil,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              [householdType, petExperience, housingPermission, carePlan].allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return false }
        return questions.filter(\.required).allSatisfy {
            !questionAnswers[$0.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
    private var savedContent = [String: String]()
    @Published private(set) var draftSaved = false
    var showsDraftSaved: Bool { draftSaved && savedContent == editableContent }
    var hasUnsavedAnswers: Bool {
        guard resolvedApplicationID == nil, let applicant, applicant == PPCommunityService.customerUID else { return false }
        let changed = editableContent.filter { $0.key != "preferredContact" && !communityString($0.value).isEmpty }
        let saved = savedContent.filter { $0.key != "preferredContact" && !communityString($0.value).isEmpty }
        return changed != saved
    }
    private var editableContent: [String: String] {
        var content = answers
        content["message"] = message
        for (id, value) in questionAnswers { content["q:" + id] = value }
        return content
    }
    private let applicant = PPCommunityService.customerUID
    private var policyVersion = -1
    private var request = UUID()
    private var restored = false
    private var listingVersion = 0
    private var linked: Bool { listing.organizationProtocol == 1 }
    private var linkedVersions: [String: Int] {
        linked ? ["expectedListingVersion": listingVersion, "questionPolicyVersion": policyVersion] : [:]
    }
    var submittedID: String? {
        guard let applicant, applicant == PPCommunityService.customerUID else { return nil }
        return resolvedApplicationID
    }

    func forgetApplication() {
        resolvedApplicationID = nil
        request = UUID()
        message = ""; householdType = ""; householdMembers = ""; children = ""; existingPets = ""
        petExperience = ""; housingPermission = ""; dailyRoutine = ""; carePlan = ""
        questions = []; questionAnswers = [:]; version = 0
        loadingQuestions = false; draftSaved = false; savedContent.removeAll()
        configurationError = PPAdoptLang("community_error_sign_in_required")
    }

    func loadQuestions() async {
        guard !submitting, resolvedApplicationID == nil else { return }
        guard let applicant, applicant == PPCommunityService.customerUID else { forgetApplication(); return }
        let generation = UUID()
        request = generation
        loadingQuestions = true
        configurationError = nil
        defer { if request == generation { loadingQuestions = false } }
        do {
            let service = PPCommunityService.shared
            // A selected listing can be private. Resolve an existing case before discovery checks.
            let previous = try await service.myApplication(listingID: listing.documentID, uid: applicant)
            guard request == generation, !Task.isCancelled, applicant == PPCommunityService.customerUID else { return }
            if let previous, communityString(previous.item["status"]) != "draft" {
                resolvedApplicationID = "\(listing.documentID)_\(applicant)"
                return
            }
            let configuration = try await service.configuration()
            guard configuration.isAdoptionActive, configuration.adoptionApplicationsEnabled,
                  configuration.rolloutAvailable else { throw PPCommunityError.featureUnavailable }
            if linked {
                let current = try await service.publicAdoptionListing(id: listing.documentID, organizationID: listing.organizationID)
                guard configuration.organizationsEnabled, configuration.managedOrganizationAdoptionEnabled,
                      configuration.version >= 0, current.organizationProtocol == 1,
                      current.status == "published", current.version > 0 else { throw PPCommunityError.featureUnavailable }
                guard current.version == listing.version else {
                    configurationError = PPAdoptLang("community_org_pet_changed")
                    return
                }
                listingVersion = current.version
            }
            guard request == generation, !Task.isCancelled else { return }
            guard applicant == PPCommunityService.customerUID else { forgetApplication(); return }
            if let previous {
                let freshVersion = communityInt(previous.item["version"])
                guard freshVersion > 0 else { throw PPCommunityError.invalidResponse }
                if !restored || version != freshVersion {
                    restoreDraft(previous.item, configuration: configuration)
                }
                version = freshVersion
            } else if version != 0 {
                configurationError = PPAdoptLang("community_application_refresh_required")
                return
            }
            if restored, policyVersion != configuration.version {
                // Do not carry a previously selected answer across a changed prompt.
                questionAnswers = questionAnswers.filter { pair in
                    guard let old = questions.first(where: { $0.id == pair.key }) else { return false }
                    return configuration.adoptionQuestions.contains(old)
                }
            }
            var unique = Set<String>()
            questions = configuration.adoptionQuestions.filter { unique.insert($0.id).inserted }
            policyVersion = configuration.version
            restored = true
        } catch {
            guard request == generation else { return }
            configurationError = PPCommunityService.adoptionError(error)
        }
    }

    private func restoreDraft(_ item: [String: Any], configuration: PPCommunityConfiguration) {
        let values = communityDictionary(item["answers"])
        message = communityString(item["message"])
        householdType = communityString(values["householdType"])
        householdMembers = communityString(values["householdMembers"])
        children = communityString(values["children"])
        existingPets = communityString(values["existingPets"])
        petExperience = communityString(values["petExperience"])
        housingPermission = communityString(values["housingPermission"])
        dailyRoutine = communityString(values["dailyRoutine"])
        carePlan = communityString(values["carePlan"])
        questionAnswers = [:]
        for answer in item["questionAnswers"] as? [[String: Any]] ?? [] {
            let id = communityString(answer["questionId"])
            guard let question = configuration.adoptionQuestions.first(where: { $0.id == id }),
                  question.type == communityString(answer["type"]),
                  question.labelAr == communityString(answer["labelAr"]),
                  question.labelEn == communityString(answer["labelEn"]) else { continue }
            let raw = answer["answer"] as? [String] ?? [communityString(answer["answer"])]
            if ["multiple_choice", "single_choice"].contains(question.type) {
                let old = answer["selectedOptions"] as? [[String: Any]] ?? []
                guard raw.allSatisfy({ value in
                    guard let selected = old.first(where: { communityString($0["id"]) == value }) else { return false }
                    return question.options.contains { $0.id == value && $0.labelAr == communityString(selected["labelAr"])
                        && $0.labelEn == communityString(selected["labelEn"]) }
                }) else { continue }
            }
            questionAnswers[id] = raw.joined(separator: Self.multipleAnswerSeparator)
        }
        savedContent = editableContent
    }

    func saveDraft() async {
        guard !submitting, resolvedApplicationID == nil, !loadingQuestions, configurationError == nil else { return }
        await perform(draft: true)
    }

    func submit() async {
        guard !submitting, resolvedApplicationID == nil else { return }
        guard complete else { errorMessage = PPAdoptLang("community_application_required"); return }
        await perform(draft: false)
    }

    private func perform(draft: Bool) async {
        guard let applicant, applicant == PPCommunityService.customerUID else { forgetApplication(); return }
        let generation = request
        submitting = true
        draftSaved = false
        errorMessage = nil
        errorTitle = PPAdoptLang("community_application_submit_failed_title")
        defer { submitting = false }
        do {
            let service = PPCommunityService.shared
            let result: [String: Any]
            if draft {
                result = try await service.saveAdoptionApplicationDraft(listingID: listing.documentID,
                    expectedVersion: version, message: message, answers: answers, questionAnswers: configuredAnswersPayload,
                    linkedVersions: linkedVersions)
            } else {
                result = try await service.submitAdoptionApplication(listingID: listing.documentID,
                    expectedVersion: version, message: message, answers: answers, questionAnswers: configuredAnswersPayload,
                    linkedVersions: linkedVersions)
            }
            guard request == generation, applicant == PPCommunityService.customerUID else { return }
            let updated = communityInt(result["version"])
            guard updated > version else { throw PPCommunityError.invalidResponse }
            version = updated
            draftSaved = draft
            if draft {
                savedContent = editableContent
                UIAccessibility.post(notification: .announcement, argument: PPAdoptLang("community_org_draft_saved"))
            } else {
                let id = "\(listing.documentID)_\(applicant)"
                guard result["applicationId"] as? String == id else { throw PPCommunityError.invalidResponse }
                resolvedApplicationID = id
            }
        } catch {
            guard request == generation, applicant == PPCommunityService.customerUID else { return }
            let failure = PPCommunityService.adoptionError(error)
            if let current = try? await PPCommunityService.shared.myApplication(listingID: listing.documentID, uid: applicant),
               request == generation, applicant == PPCommunityService.customerUID {
                if communityString(current.item["status"]) != "draft" {
                    // A second submission or a lost response can resolve to an existing case.
                    // Show its actual server state without replaying the command.
                    resolvedApplicationID = "\(listing.documentID)_\(applicant)"
                    return
                }
            }
            // Never silently resubmit with a different version. Reload is a separate user action.
            configurationError = failure
            errorMessage = failure
        }
    }
}

struct PPAdoptionApplicationScreen: View {
    @ObservedObject var store: PPAdoptionApplicationStore
    @State private var confirmingExit = false
    let onFinished: () -> Void
    let onError: (String) -> Void
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var requiredProgress: (completed: Int, total: Int) {
        let core = [store.householdType, store.housingPermission, store.petExperience, store.carePlan, store.message]
        let extra = store.questions.filter(\.required).map { store.questionAnswers[$0.id, default: ""] }
        let fields = core + extra
        return (fields.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count, fields.count)
    }
    var body: some View {
        VStack(spacing: 0) {
            navigationHeader
            ScrollView {
                VStack(spacing: 16) {
                    applicationIntro
                    if !store.loadingQuestions && store.configurationError == nil { applicationFields }
                    configuredQuestions
                }
                .disabled(store.submitting)
                .frame(maxWidth: 760)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actions
                    .frame(maxWidth: 760)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(Color.ppElevatedSurface.ignoresSafeArea(edges: .bottom))
                    .overlay(alignment: .top) { Divider() }
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .tint(CommunityPalette.adoption)
        .task { await store.loadQuestions() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await store.loadQuestions() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            store.forgetApplication()
        }
        .onChange(of: store.errorMessage) { message in
            guard let message, !message.isEmpty else { return }
            onError(message)
        }
        .onChange(of: store.resolvedApplicationID) { if $0 != nil { onFinished() } }
    }

    private var navigationHeader: some View {
        HStack(spacing: 10) {
            Button {
                if store.hasUnsavedAnswers { confirmingExit = true }
                else { onFinished() }
            } label: {
                Image(systemName: direction == .rightToLeft ? "chevron.right" : "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .ppNavigationControlSurface()
            }
            .buttonStyle(CommunityPressStyle())
            .accessibilityLabel(PPAdoptLang("Back"))
            .accessibilityIdentifier("adoption.application.back")
            .keyboardShortcut(.cancelAction)
            .disabled(store.submitting)
            .confirmationDialog(PPAdoptLang("community_case_leave"), isPresented: $confirmingExit,
                                titleVisibility: .visible) {
                if !store.loadingQuestions, store.configurationError == nil {
                    Button(PPAdoptLang("community_save_draft")) {
                        Task { @MainActor in
                            await store.saveDraft()
                            if store.showsDraftSaved { onFinished() }
                        }
                    }
                }
                Button(PPAdoptLang("community_case_discard"), role: .destructive, action: onFinished)
                Button(PPAdoptLang("community_case_continue"), role: .cancel) {}
            }

            Text(PPAdoptLang("community_application_title"))
                .font(CommunityFont.bold(21, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: 760, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    private var applicationIntro: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(CommunityPalette.adoption)
                    .frame(width: 48, height: 48)
                    .background(CommunityPalette.adoption.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
                    .accessibilityHidden(true)
                Text(String(format: PPAdoptLang("community_application_for"), store.listing.name))
                    .font(CommunityFont.medium(17))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if store.showsDraftSaved {
                Label(PPAdoptLang("community_org_draft_saved"), systemImage: "checkmark.circle")
                    .foregroundStyle(CommunityPalette.adoption)
            }
            if !store.loadingQuestions && store.configurationError == nil {
                HStack(spacing: 12) {
                    ProgressView(value: Double(requiredProgress.completed), total: Double(requiredProgress.total))
                        .tint(CommunityPalette.adoption)
                    Text("\(requiredProgress.completed)/\(requiredProgress.total)")
                        .font(CommunityFont.bold(14, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(PPAdoptLang("community_required_marker"))
                .accessibilityValue("\(requiredProgress.completed)/\(requiredProgress.total)")
            }
        }
        .padding(16)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.ppBorder, lineWidth: 0.75))
    }
    private var applicationFields: some View {
        VStack(spacing: 12) {
            Text(PPAdoptLang("community_adopt_choice_intro"))
                .font(CommunityFont.regular(14))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            applicationSection("community_adopt_choice_home_group", symbol: "house") {
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_household_type"), answer: $store.householdType, optionKeys: ["community_adopt_choice_apt", "community_adopt_choice_house", "community_adopt_choice_shared"], required: true)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_household_members"), answer: $store.householdMembers, optionKeys: ["community_adopt_choice_alone", "community_adopt_choice_two", "community_adopt_choice_three_four", "community_adopt_choice_five_plus"], required: false)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_children"), answer: $store.children, optionKeys: ["community_adopt_choice_no_children", "community_adopt_choice_young_children", "community_adopt_choice_older_children", "community_adopt_choice_mixed_children"], required: false)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_existing_pets"), answer: $store.existingPets, optionKeys: ["community_adopt_choice_no_pets", "community_adopt_choice_cats", "community_adopt_choice_dogs", "community_adopt_choice_other_pets", "community_adopt_choice_mixed_pets"], required: false)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_housing_permission"), answer: $store.housingPermission, optionKeys: ["community_adopt_choice_owner", "community_adopt_choice_permission_yes", "community_adopt_choice_permission_pending", "community_adopt_choice_permission_no"], required: true)
            }
            applicationSection("community_adopt_choice_care_group", symbol: "heart.text.square") {
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_pet_experience"), answer: $store.petExperience, optionKeys: ["community_adopt_choice_first_time", "community_adopt_choice_some_exp", "community_adopt_choice_experienced"], required: true)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_daily_routine"), answer: $store.dailyRoutine, optionKeys: ["community_adopt_choice_home_most", "community_adopt_choice_part_day", "community_adopt_choice_full_day", "community_adopt_choice_variable"], required: false)
                CommunityAdoptionChoiceField(title: PPAdoptLang("community_care_plan"), answer: $store.carePlan, optionKeys: ["community_adopt_choice_self_care", "community_adopt_choice_shared_care", "community_adopt_choice_support_care", "community_adopt_choice_planning"], required: true)
            }
            applicationSection("community_adopt_choice_reason_group", symbol: "text.bubble") {
                CommunityField(title: PPAdoptLang("community_application_message"), text: $store.message)
            }
        }
    }

    private func applicationSection<Content: View>(_ key: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(PPAdoptLang(key)).font(CommunityFont.bold(21, relativeTo: .title2))
            } icon: {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(CommunityPalette.adoption)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityAddTraits(.isHeader)
            Divider()
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20))
    }
    @ViewBuilder private var configuredQuestions: some View {
        if store.loadingQuestions {
            HStack(spacing: 10) {
                ProgressView()
                Text(PPAdoptLang("community_application_questions_loading")).font(CommunityFont.medium(14)).foregroundStyle(Color.ppTextSecondary)
                Spacer()
            }
            .padding(18)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22))
        } else if let error = store.configurationError {
            CommunityStateView(symbol: "arrow.clockwise.circle", title: PPAdoptLang("community_application_questions_error_title"), message: error, actionTitle: PPAdoptLang("Retry"), action: { Task { await store.loadQuestions() } })
        } else if !store.questions.isEmpty {
            CommunityFormCard(symbol: "checklist", tint: CommunityPalette.adoption, title: PPAdoptLang("community_application_questions_title"), message: PPAdoptLang("community_application_questions_message")) {
                VStack(spacing: 16) {
                    ForEach(store.questions) { question in
                        CommunityConfiguredQuestionField(
                            question: question,
                            answer: Binding(
                                get: { store.questionAnswers[question.id, default: ""] },
                                set: { store.questionAnswers[question.id] = $0 }
                            )
                        )
                    }
                }
            }
        }
    }
    private var actions: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) { actionButtons }
            } else {
                HStack(spacing: 10) { actionButtons }
            }
        }
        .buttonStyle(CommunityPressStyle())
        .disabled(store.submitting || store.loadingQuestions || store.configurationError != nil)
    }

    @ViewBuilder private var actionButtons: some View {
        Button { Task { await store.saveDraft() } } label: {
            Text(PPAdoptLang("community_save_draft"))
                .font(CommunityFont.bold(16)).foregroundStyle(Color.ppTextPrimary)
                .padding(10).frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 15))
        }
        Button { Task { await store.submit() } } label: {
            HStack(spacing: 6) {
                if store.submitting { ProgressView().tint(Color.white) }
                Text(PPAdoptLang("community_submit_application")).font(CommunityFont.bold(16))
            }
            .foregroundStyle(store.complete ? Color.white : Color.ppTextSecondary)
            .padding(10).frame(maxWidth: .infinity, minHeight: 50)
            .background(store.complete ? CommunityPalette.adoptionAction : Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 15))
        }
        .disabled(!store.complete)
    }

}

private struct CommunityAdoptionChoiceField: View {
    let title: String
    @Binding var answer: String
    let optionKeys: [String]
    let required: Bool
    @State private var custom = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var hasAnswer: Bool { !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var isCustom: Bool { custom || (hasAnswer && !optionKeys.contains { PPAdoptLang($0) == answer }) }
    private var displayTitle: String { required ? "\(title) \(PPAdoptLang("community_required_marker"))" : title }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize || title.count > 30 {
                VStack(alignment: .leading, spacing: 5) {
                    fieldLabel
                    choiceMenu
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    fieldLabel.frame(maxWidth: .infinity, alignment: .leading)
                    choiceMenu.frame(maxWidth: .infinity)
                }
            }
            if isCustom {
                TextField(PPAdoptLang("community_adopt_choice_custom"), text: $answer)
                    .font(CommunityFont.regular(15))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityLabel(displayTitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fieldLabel: some View {
        Text(displayTitle)
            .font(CommunityFont.medium(15))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
    }

    private var choiceMenu: some View {
        let otherKey = "community_adopt_choice_other"
        let label = isCustom ? PPAdoptLang(otherKey) : (hasAnswer ? answer : PPAdoptLang("community_adopt_choice_choose"))
        return PPMenuHelper(
            title: title,
            items: {
                optionKeys.map { key in
                    let option = PPAdoptLang(key)
                    return PPMenuHelperItem(id: key, title: option, isSelected: !isCustom && answer == option)
                } + [
                    PPMenuHelperItem(id: otherKey, title: PPAdoptLang(otherKey), systemImage: "pencil", isSelected: isCustom)
                ]
            },
            accessibilityLabel: displayTitle,
            accessibilityValue: hasAnswer ? answer : label,
            onSelect: { item in
                let key = item.id
                if key == otherKey {
                    if !isCustom { answer = "" }
                    custom = true
                } else if optionKeys.contains(key) {
                    custom = false
                    answer = PPAdoptLang(key)
                }
            }
        ) {
            HStack(spacing: 10) {
                Text(label)
                    .font(CommunityFont.medium(15))
                    .foregroundStyle(hasAnswer || isCustom ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: hasAnswer && !isCustom ? "checkmark.circle.fill" : "chevron.up.chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(hasAnswer && !isCustom ? CommunityPalette.adoption : Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 46)
            .background(hasAnswer && !isCustom ? CommunityPalette.adoption.opacity(0.09) : Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
    }
}

private struct CommunityConfiguredQuestionField: View {
    let question: PPCommunityQuestion
    @Binding var answer: String

    private var title: String {
        question.required ? "\(question.localizedLabel) \(PPAdoptLang("community_required_marker"))" : question.localizedLabel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(CommunityFont.medium(13, relativeTo: .caption)).foregroundStyle(Color.ppTextSecondary)
            if question.type == "long_text" {
                TextEditor(text: $answer)
                    .font(CommunityFont.regular(15))
                    .frame(minHeight: 108)
                    .padding(8)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityLabel(title)
            } else if question.type == "yes_no" {
                choiceButton(id: "yes", label: PPAdoptLang("community_answer_yes"))
                choiceButton(id: "no", label: PPAdoptLang("community_answer_no"))
            } else if question.type == "single_choice" {
                ForEach(question.options) { option in choiceButton(id: option.id, label: option.localizedLabel) }
            } else if question.type == "multiple_choice" {
                ForEach(question.options) { option in multipleChoiceButton(option) }
            } else {
                TextField(question.localizedLabel, text: $answer)
                    .font(CommunityFont.regular(15))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 45)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityLabel(title)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choiceButton(id: String, label: String) -> some View {
        Button { answer = id } label: {
            HStack(spacing: 10) {
                Image(systemName: answer == id ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(answer == id ? CommunityPalette.adoption : Color.ppTextSecondary)
                    .accessibilityHidden(true)
                Text(label).font(CommunityFont.regular(15)).foregroundStyle(Color.ppTextPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(answer == id ? CommunityPalette.adoption.opacity(0.1) : Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(CommunityPressStyle())
        .accessibilityAddTraits(answer == id ? .isSelected : [])
    }

    private func multipleChoiceButton(_ option: PPCommunityQuestionOption) -> some View {
        let selected = Set(answer.components(separatedBy: PPAdoptionApplicationStore.multipleAnswerSeparator).filter { !$0.isEmpty })
        let isSelected = selected.contains(option.id)
        return Button {
            var next = selected
            if isSelected { next.remove(option.id) } else { next.insert(option.id) }
            answer = question.options.map(\.id).filter(next.contains).joined(separator: PPAdoptionApplicationStore.multipleAnswerSeparator)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? CommunityPalette.adoption : Color.ppTextSecondary)
                    .accessibilityHidden(true)
                Text(option.localizedLabel).font(CommunityFont.regular(15)).foregroundStyle(Color.ppTextPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(isSelected ? CommunityPalette.adoption.opacity(0.1) : Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(CommunityPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// The notification identifies an intended conversation. Only the live case
// and message callables may supply the organization and the messages we show.
struct CommunityCaseMessageLink {
    let applicationID: String
    let recipientUID: String
    let organizationID: String
    let threadID: String

    init?(payload: [String: Any], applicationID: String, recipientUID: String) {
        let sources = [payload, payload["meta"] as? [String: Any] ?? [:], payload["data"] as? [String: Any] ?? [:]]
        // A push is flat. An inbox row carries the same fields inside meta.
        // Reject conflicting aliases rather than picking a different layer per field.
        func field(_ keys: String...) -> String {
            var values = Set<String>()
            for source in sources {
                for key in keys where source[key] != nil {
                    let value = communityString(source[key])
                    guard !value.isEmpty else { return "" }
                    values.insert(value)
                }
            }
            return values.count == 1 ? values.first ?? "" : ""
        }
        let organization = field("organizationId")
        let listing = field("listingId")
        let thread = field("conversationId", "conversationID", "threadId", "threadID", "chatId", "chatID")
        guard !recipientUID.isEmpty, field("targetUid", "targetUserID") == recipientUID,
              field("targetApp") == "user_ios", field("targetActorKey") == "user:" + recipientUID,
              field("scope") == "customer.chat", field("eventType") == "customer.chat.message",
              field("route") == "community/adoption/application", field("contextType") == "adoption_application",
              field("caseChat") == "1", field("organizationProtocol") == "1",
              !organization.isEmpty, !organization.contains("/"), !listing.isEmpty, !listing.contains("/"),
              applicationID == listing + "_" + recipientUID, applicationID.count <= 400,
              field("applicationId", "applicationID", "contextId") == applicationID,
              thread.count == 64, thread.allSatisfy({ $0.isHexDigit }) else { return nil }
        self.applicationID = applicationID
        self.recipientUID = recipientUID
        organizationID = organization
        threadID = thread
    }
}

// Own the direct route for the lifetime of one recipient session. Revocation
// removes the entire navigation subtree, including any open composer or report.
private struct CommunityCaseMessageDestination: View {
    let link: CommunityCaseMessageLink
    let onClose: () -> Void
    @State private var revoked = false

    var body: some View {
        Group {
            if revoked {
                CommunityStateView(symbol: "lock", title: PPAdoptLang("community_application_unavailable"),
                                   message: PPAdoptLang("community_case_link_expired"),
                                   actionTitle: PPAdoptLang("Back"), action: onClose)
            } else {
                NavigationView {
                    CommunityAdoptionApplicationDetailScreen(
                        item: ["applicationId": link.applicationID, "routeRecipient": link.recipientUID],
                        messagingEnabled: false, messageLink: link, onClose: onClose, onChanged: {}
                    )
                }
                .navigationViewStyle(StackNavigationViewStyle())
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            revoked = true
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSyncCurrentUserNotification"))) { _ in
            if let uid = PPCommunityService.customerUID, uid != link.recipientUID { revoked = true }
        }
    }
}

@objc(PPCommunityViewController)
final class PPCommunityViewController: UIViewController {
    private var hosting: UIHostingController<AnyView>?
    private var previousNavigationBarHidden = false
    @objc var initialRoute: String = ""
    @objc var initialApplicationID: String = ""
    @objc var initialRecipientUID: String = ""
    @objc var onAdoptionCasePresented: (() -> Void)?
    @objc var initialCorrectionID: String = ""
    private var caseMessageLink: CommunityCaseMessageLink?

    @objc(prepareAdoptionCaseMessage:)
    func prepareAdoptionCaseMessage(_ payload: [String: Any]) -> Bool {
        guard !isViewLoaded, initialRoute == "community/adoption/application",
              let link = CommunityCaseMessageLink(payload: payload, applicationID: initialApplicationID,
                                                  recipientUID: initialRecipientUID) else { return false }
        caseMessageLink = link
        return true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !initialCorrectionID.isEmpty, initialRoute.lowercased() == "community/activity",
              initialRecipientUID == PPCommunityService.customerUID else { return }
        let listingID = initialCorrectionID
        initialCorrectionID = ""
        let onPresented = onAdoptionCasePresented
        onAdoptionCasePresented = nil
        AddAdoptPetHostingController.presentCorrection(listingID: listingID, from: self, onPresented: onPresented)
    }

    fileprivate func didPresentAdoptionCase(_ id: String) {
        guard initialRoute.lowercased() == "community/adoption/application",
              !id.isEmpty, id == initialApplicationID,
              !initialRecipientUID.isEmpty, initialRecipientUID == PPCommunityService.customerUID,
              viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive,
              navigationController == nil || navigationController?.topViewController === self,
              presentedViewController == nil, let acknowledge = onAdoptionCasePresented else { return }
        onAdoptionCasePresented = nil
        acknowledge()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr

        weak var weakSelf = self
        // Case-message taps go straight to an authorized case. They do not
        // depend on gateway configuration, the activity list or its pagination.
        let screen = Group {
            if let link = caseMessageLink {
                CommunityCaseMessageDestination(link: link, onClose: { weakSelf?.close() })
            } else {
                PPCommunityGatewayScreen(
                    onSelectAdoption: { weakSelf?.openDetails($0) },
                    onCreateAdoption: { weakSelf?.openCreateAdoption() },
                    onClose: { weakSelf?.close() },
                    initialRoute: initialRoute,
                    initialApplicationID: initialApplicationID,
                    initialRecipientUID: initialRecipientUID
                )
            }
        }.environment(\.communityHost, { [weak self] in self })
        let isRTL = Language.isRTL()
        let directionalRoot = AnyView(
            screen
                .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))
        )
        let host = UIHostingController(rootView: directionalRoot)
        host.view.semanticContentAttribute = attr
        hosting = host; addChild(host); host.view.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(host.view)
        NSLayoutConstraint.activate([host.view.topAnchor.constraint(equalTo: view.topAnchor), host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor), host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor), host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)])
        host.didMove(toParent: self)
        hidesBottomBarWhenPushed = true
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr
        hosting?.view.semanticContentAttribute = attr
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }
    private func openDetails(_ pet: AdoptPetModel) {
        AdoptPetDetailsViewController(model: pet).openDetails(from: self)
    }
    private func openCreateAdoption() { guard UserManager.shared().isUserLoggedIn() else { UserManager.showPromptOnTopController(); return }; let controller = AddAdoptPetHostingController(pet: nil, onDismiss: nil, onSuccess: nil); controller.modalPresentationStyle = .fullScreen; present(controller, animated: true) }
    private func close() { if let nav = navigationController, nav.viewControllers.first != self { nav.popViewController(animated: true) } else { dismiss(animated: true) } }
}

@objc(PPAdoptionApplicationHostingController)
final class PPAdoptionApplicationHostingController: UIViewController {
    private let store: PPAdoptionApplicationStore
    private var previousNavigationBarHidden = false

    @objc(initWithListing:)
    init(listing: AdoptPetModel) {
        store = PPAdoptionApplicationStore(listing: listing)
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.backgroundColor = .ppBackground
        view.semanticContentAttribute = attr
        let isRTL = Language.isRTL()
        let screen = PPAdoptionApplicationScreen(
            store: store,
            onFinished: { [weak self] in self?.returnToListing() },
            onError: { [weak self] message in self?.showApplicationError(message) }
        )
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))

        let host = UIHostingController(rootView: screen)
        addChild(host)
        host.view.semanticContentAttribute = attr
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    @objc(pp_disableInteractivePopGesture)
    func pp_disableInteractivePopGesture() -> Bool {
        store.submitting || store.hasUnsavedAnswers
    }

    private func returnToListing() {
        guard !store.submitting, let navigation = navigationController,
              navigation.topViewController === self, !isMovingToParent, !isMovingFromParent,
              !navigation.isBeingDismissed else { return }
        if let id = store.submittedID, let viewer = PPCommunityService.customerUID {
            var stack = Array(navigation.viewControllers.dropLast())
            // Finishing a draft reached from the tracker replaces its old case, not the whole stack.
            if stack.last is PPAdoptionApplicationsController { stack.removeLast() }
            stack.append(PPAdoptionApplicationsController(viewer: viewer, applicationID: id))
            navigation.setViewControllers(stack, animated: !UIAccessibility.isReduceMotionEnabled)
        } else {
            navigation.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private func showApplicationError(_ message: String) {
        // Wait for SwiftUI to commit the failed submission before presenting its alert.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.navigationController?.topViewController === self,
                  self.viewIfLoaded?.window != nil, self.store.errorMessage == message else { return }
            PPAlertHelper.showError(in: self, title: self.store.errorTitle, subtitle: message)
        }
    }
}

@objc(PPCommunityCaseFormHostingController)
final class PPCommunityCaseFormHostingController: UIViewController {
    private let isMissing: Bool
    private var onFinishedCallback: (() -> Void)?
    private var hosting: UIHostingController<AnyView>?

    @objc(initWithMissing:onFinished:)
    init(isMissing: Bool, onFinished: (() -> Void)? = nil) {
        self.isMissing = isMissing
        self.onFinishedCallback = onFinished
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .pageSheet
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        let kind: CommunityCaseKind = isMissing ? .missing : .found
        weak var weakSelf = self
        let form = CommunityCaseFormScreen(kind: kind) {
            weakSelf?.onFinishedCallback?()
            weakSelf?.dismiss(animated: true)
        }
        let isRTL = Language.isRTL()
        let directionalRoot = AnyView(
            form
                .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))
        )
        let host = UIHostingController(rootView: directionalRoot)
        host.view.semanticContentAttribute = attr
        hosting = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }
}

