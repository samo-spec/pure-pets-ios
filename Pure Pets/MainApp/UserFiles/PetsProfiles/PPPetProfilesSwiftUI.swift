//
//  PPPetProfilesSwiftUI.swift
//  Pure Pets
//
//  Pet profile list surface. The Objective-C controller remains the
//  navigation, persistence, and side-effect owner; this file owns only the
//  visual composition and state rendering.
//

import Foundation
import SwiftUI
import UIKit

// MARK: - Localized copy

func PPPetLang(_ key: String, fallback: String? = nil) -> String {
    let value = Language.get(key, alter: nil) ?? key
    if value == key, let fallback {
        return fallback
    }
    return value
}

func PPPetCountText(_ key: String, count: Int) -> String {
    String(format: PPPetLang(key), count)
}

// MARK: - Shared pet-profile visual language

enum PPPetProfileMetrics {
    static let contentMaxWidth: CGFloat = 760
    static let screenMargin: CGFloat = 20
    static let cardRadius: CGFloat = 16
    static let smallRadius: CGFloat = 12
    static let controlHeight: CGFloat = 48
    static let minimumHitSize: CGFloat = 44
    static let navigationControlRadius: CGFloat = 13
}

enum PPPetProfileFont {
    static func largeTitle() -> Font {
        .custom("Beiruti-Bold", size: 32, relativeTo: .largeTitle)
    }

    static func title() -> Font {
        .custom("Beiruti-Bold", size: 23, relativeTo: .title2)
    }

    static func headline() -> Font {
        .custom("Beiruti-Bold", size: 18, relativeTo: .headline)
    }

    static func body() -> Font {
        .custom("Beiruti-Regular", size: 17, relativeTo: .body)
    }

    static func medium() -> Font {
        .custom("Beiruti-Medium", size: 15, relativeTo: .subheadline)
    }

    static func footnote() -> Font {
        .custom("Beiruti-Regular", size: 13, relativeTo: .footnote)
    }

    static func caption() -> Font {
        .custom("Beiruti-Bold", size: 12, relativeTo: .caption)
    }
}

private struct PPPetProfileSurfaceModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color
    let elevation: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let border = contrast == .increased
            ? Color.ppTextPrimary.opacity(0.52)
            : Color.ppSurfaceBorder.opacity(colorScheme == .dark ? 0.92 : 0.76)
        let shadowColor = contrast == .increased || !elevation
            ? Color.clear
            : Color.black.opacity(colorScheme == .dark ? 0.20 : 0.055)

        return content
            .background(shape.fill(tint))
            .clipShape(shape)
            .overlay(shape.strokeBorder(border, lineWidth: contrast == .increased ? 1.5 : 0.8))
            .shadow(color: shadowColor, radius: elevation ? 18 : 0, x: 0, y: elevation ? 8 : 0)
    }
}

extension View {
    func ppPetSurface(
        radius: CGFloat = PPPetProfileMetrics.cardRadius,
        tint: Color = .ppSurface,
        elevation: Bool = true
    ) -> some View {
        modifier(PPPetProfileSurfaceModifier(radius: radius, tint: tint, elevation: elevation))
    }

    func ppBeirutiNavBar() -> some View {
        self.onAppear {
            let titleFont = UIFont(name: "Beiruti-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
            let appearance = UINavigationBarAppearance()
            appearance.configureWithDefaultBackground()
            appearance.titleTextAttributes = [.font: titleFont]
            appearance.largeTitleTextAttributes = [.font: UIFont(name: "Beiruti-Bold", size: 34) ?? .boldSystemFont(ofSize: 34)]

            let buttonAppearance = UIBarButtonItemAppearance(style: .plain)
            let buttonFont = UIFont(name: "Beiruti-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            buttonAppearance.normal.titleTextAttributes = [.font: buttonFont]
            buttonAppearance.highlighted.titleTextAttributes = [.font: buttonFont]
            buttonAppearance.disabled.titleTextAttributes = [.font: buttonFont]
            appearance.buttonAppearance = buttonAppearance

            let doneAppearance = UIBarButtonItemAppearance(style: .done)
            let doneFont = UIFont(name: "Beiruti-Bold", size: 15) ?? .boldSystemFont(ofSize: 15)
            doneAppearance.normal.titleTextAttributes = [.font: doneFont]
            doneAppearance.highlighted.titleTextAttributes = [.font: doneFont]
            doneAppearance.disabled.titleTextAttributes = [.font: doneFont]
            appearance.doneButtonAppearance = doneAppearance

            UINavigationBar.appearance().standardAppearance = appearance
            UINavigationBar.appearance().compactAppearance = appearance
            UINavigationBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

private struct PPPetProfileGlassModifier: ViewModifier {
    let radius: CGFloat
    let tint: Color
    let interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if swift(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(
                .regular.tint(tint).interactive(interactive),
                in: .rect(cornerRadius: radius)
            )
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(.ultraThinMaterial, in: shape)
            .background(tint.opacity(0.12), in: shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.42), lineWidth: 0.8))
    }
}

extension View {
    /// Glass is reserved for high-priority controls and selected/default
    /// states. Ordinary content stays on the semantic surface system.
    func ppPetGlass(
        radius: CGFloat = PPPetProfileMetrics.smallRadius,
        tint: Color = .clear,
        interactive: Bool = false
    ) -> some View {
        modifier(PPPetProfileGlassModifier(radius: radius, tint: tint, interactive: interactive))
    }
}

struct PPPetProfilePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.48)
            .scaleEffect(
                reduceMotion || !configuration.isPressed || !isEnabled ? 1 : 0.975
            )
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86), value: configuration.isPressed)
    }
}

private struct PPPetProfileNavigationSurface: ViewModifier {
    let fill: Color
    func body(content: Content) -> some View {
        content.ppNavigationControlSurface(fill: fill)
    }
}

private extension View {
    func ppPetNavigationSurface(fill: Color = .ppSurfaceElevated) -> some View {
        modifier(PPPetProfileNavigationSurface(fill: fill))
    }
}

struct PPPetProfilePrimaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(PPPetProfileFont.medium())
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.ppPrimary)
            )
            .shadow(
                color: isEnabled ? Color.ppPrimary.opacity(0.20) : .clear,
                radius: isEnabled ? 10 : 0,
                x: 0,
                y: isEnabled ? 5 : 0
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.44)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.985)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86), value: configuration.isPressed)
    }
}

private struct PPPetProfileIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: PPPetProfileMetrics.minimumHitSize, height: PPPetProfileMetrics.minimumHitSize)
                .ppPetNavigationSurface()
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: PPPetProfileMetrics.navigationControlRadius,
                        style: .continuous
                    )
                )
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

struct PPPetProfileNavigationHeader: View {
    let title: String
    let onBack: () -> Void
    let trailing: AnyView

    var body: some View {
        HStack(spacing: 12) {
            PPPetProfileIconButton(
                systemName: "chevron.backward",
                accessibilityLabel: PPPetLang("Back"),
                tint: .ppTextPrimary,
                action: onBack
            )

            Text(title)
                .font(PPPetProfileFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityAddTraits(.isHeader)

            trailing
                .frame(minWidth: PPPetProfileMetrics.minimumHitSize)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Color.ppBackground.opacity(0.96))
    }
}

struct PPPetProfileCanvas<Content: View>: View {
    let content: () -> Content

    var body: some View {
        ZStack {
            Color.ppBackground.ignoresSafeArea()

            content()
        }
    }
}

// MARK: - List state

final class PPPetProfilesListStore: ObservableObject {
    @Published private(set) var pets: [PPPetProfile] = []
    @Published private(set) var isLoading = true
    @Published private(set) var hasError = false
    @Published private(set) var images: [String: UIImage] = [:]
    @Published private(set) var loadingImageKeys: Set<String> = []

    func update(
        pets: [PPPetProfile],
        isLoading: Bool,
        hasError: Bool,
        images: [String: UIImage],
        loadingImageKeys: Set<String> = []
    ) {
        self.pets = pets
        self.isLoading = isLoading
        self.hasError = hasError
        self.images = images
        self.loadingImageKeys = loadingImageKeys
    }
}

@objc(PPPetProfilesSwiftUIImageKey)
public final class PPPetProfilesSwiftUIImageKey: NSObject {
    @objc(keyForPet:)
    public static func key(for pet: PPPetProfile) -> String {
        let petID = pet.petID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !petID.isEmpty {
            return petID
        }

        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            return "name-\(name)"
        }

        return "transient-\(ObjectIdentifier(pet).hashValue)"
    }
}

private extension PPPetProfile {
    var ppStableIdentifier: String {
        PPPetProfilesSwiftUIImageKey.key(for: self)
    }

    var ppDisplayName: String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? PPPetLang("pet_name_placeholder") : value
    }
}

// MARK: - My Pets

/// The horizontal top index and full-width page share a single edge. Leading is the right in Arabic.
private struct PPPetIndexLayout {
    let width: CGFloat
    let typeSize: DynamicTypeSize

    var margin: CGFloat {
        if width >= 600 { return 32 }
        return (width * (width < 364 ? 0.035 : 0.046)).rounded()
    }

    var bodyWidth: CGFloat {
        max(0, min(PPPetProfileMetrics.contentMaxWidth, width - 2 * margin))
    }

    var expandsTabs: Bool { typeSize >= .xxxLarge || width < 310 }
    var tabWidth: CGFloat {
        expandsTabs ? min(188, bodyWidth * 0.56) : min(136, (width * 0.24).rounded())
    }
    var portrait: CGFloat { expandsTabs ? 65 : min(72, (width * 0.15).rounded()) }
    var inset: CGFloat { width < 342 ? 13 : min(26, (width * 0.048).rounded()) }
    var pageContent: CGFloat { bodyWidth - inset * 2 }
    var stackDates: Bool { typeSize >= .xLarge || pageContent < 218 }
    var stackActions: Bool { typeSize.isAccessibilitySize || (pageContent < 220 && typeSize >= .xLarge) }
}

extension PPPetProfile {
    fileprivate var ppHasRecord: Bool {
        !petID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // The image cache continues to use the controller's original key. Unsaved
    // profiles, including same-name pets, still need distinct selection IDs.
    fileprivate var ppIndexID: String {
        ppHasRecord ? ppStableIdentifier : "local-\(ObjectIdentifier(self))"
    }

    fileprivate var ppIndexSpecies: String {
        switch categoryId {
        case 1: return PPPetLang("pet_index_bird")
        case 5: return PPPetLang("pet_index_cat")
        case 6: return PPPetLang("pet_index_dog")
        default:
            let value = (categoryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? PPPetLang("pet_unknown") : value
        }
    }

    fileprivate var ppIndexDetails: String {
        let species = ppIndexSpecies
        var parts = [species]
        let breedName = (breed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !breedName.isEmpty, breedName.localizedCaseInsensitiveCompare(species) != .orderedSame,
            breedName.localizedCaseInsensitiveCompare(categoryName ?? "") != .orderedSame
        {
            parts.append(breedName)
        }
        if (1...3600).contains(ageInMonths) {
            var age = DateComponents()
            if ageInMonths >= 12 { age.year = ageInMonths / 12 }
            if ageInMonths % 12 > 0 { age.month = ageInMonths % 12 }
            let formatter = Language.isRTL() ? PPPetIndexAge.arabic : PPPetIndexAge.english
            parts.append(formatter.string(from: age) ?? displayAgeText())
        }
        return parts.map { "\u{2068}\($0)\u{2069}" }.joined(separator: "  ·  ")
    }
}

private enum PPPetIndexAge {
    static let arabic = formatter("ar_QA")
    static let english = formatter("en_QA")

    private static func formatter(_ identifier: String) -> DateComponentsFormatter {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: identifier)
        formatter.calendar = calendar
        formatter.allowedUnits = [.year, .month]
        formatter.zeroFormattingBehavior = .dropAll
        formatter.unitsStyle = .full
        return formatter
    }
}

/// The menu and the portrait's long press use the same editor and confirmation routes.
private struct PPPetIndexActions: View {
    let pet: PPPetProfile
    let onEdit: () -> Void
    let onMakeDefault: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onEdit) {
            Label(PPPetLang("pet_folio_edit_profile"), systemImage: "pencil")
        }
        if !pet.isDefaultPet {
            Button(action: onMakeDefault) {
                Label(PPPetLang("pet_default_action"), systemImage: "star")
            }
            .disabled(!pet.ppHasRecord)
        }
        Button(role: .destructive, action: onDelete) {
            Label(PPPetLang("Delete"), systemImage: "trash")
        }
        .disabled(!pet.ppHasRecord)
    }
}

private struct PPPetIndexTab: View {
    let pet: PPPetProfile
    let image: UIImage?
    let isImageLoading: Bool
    let layout: PPPetIndexLayout
    let selected: Bool
    let actions: PPPetIndexActions
    let onTap: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    private var accent: Color {
        contrast == .increased ? .ppTextPrimary : .ppPrimary
    }

    private var placeholder: String {
        if #available(iOS 17.0, *) {
            switch pet.categoryId {
            case 1: return "bird"
            case 5: return "cat"
            case 6: return "dog"
            default: break
            }
        }
        return "pawprint.fill"
    }

    private var portrait: some View {
        ZStack {
            Color.ppSecondarySurface
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if isImageLoading {
                PPPeekabooPet()
            } else {
                Image(systemName: placeholder)
                    .font(.system(size: layout.portrait * 0.47, weight: .regular))
                    .foregroundStyle(Color.ppTextPrimary)
            }
        }
        .frame(width: layout.portrait, height: layout.portrait)
        .clipShape(Circle())
        .overlay {
            if selected {
                Circle().stroke(accent, lineWidth: contrast == .increased ? 3 : 2)
                    .padding(-4)
            }
        }
        .accessibilityHidden(true)
    }

    private var selectedTabBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.ppSurface)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.ppSurface)
                    .frame(height: 20)
            }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                portrait
                Text(pet.ppDisplayName)
                    .font(.custom("Beiruti-Bold", size: layout.width < 364 ? 16 : 17.5, relativeTo: .body))
                    .foregroundStyle(selected ? accent : Color.ppTextPrimary)
                    .lineLimit(layout.expandsTabs ? nil : 1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 5)
            }
            .padding(.top, 12)
            .padding(.bottom, 10)
            .frame(width: layout.tabWidth)
            .background {
                if selected {
                    selectedTabBackground
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityLabel(
            String(
                format: PPPetLang(
                    selected && pet.ppHasRecord
                        ? "pet_index_open_format" : "pet_folio_select_format"), pet.ppDisplayName)
        )
        .accessibilityValue(pet.isDefaultPet ? PPPetLang("pet_profiles_default_badge") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: Text(PPPetLang("pet_folio_edit_profile")), actions.onEdit)
        .accessibilityIdentifier("myPets.portrait")
        .contextMenu { actions }
    }
}

// MARK: - Selected pet

private struct PPPetIndexRecord: View {
    let pet: PPPetProfile
    let layout: PPPetIndexLayout
    let actions: PPPetIndexActions
    let onOpenPassport: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @State private var referenceDate = Date()

    private var accent: Color {
        contrast == .increased ? .ppTextPrimary : .ppPrimary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            actionRow
            Text(pet.ppDisplayName)
                .font(.custom("Beiruti-Bold", size: 39, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, 3)

            Text(pet.ppIndexDetails)
                .font(.custom("Beiruti-Medium", size: 17.5, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onOpenPassport) {
                Label(PPPetLang("pet_index_open"), systemImage: "book")
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(PPPetFolioActionStyle())
            .disabled(!pet.ppHasRecord)
            .accessibilityHint(PPPetLang("passport_folio_open_hint"))
            .accessibilityIdentifier("myPets.openRecord")
            .padding(.vertical, 20)

            Divider()
            vaccinations
                .padding(.top, 9)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, layout.inset)
        .padding(.top, 9)
        .padding(.bottom, 18)
        .accessibilityElement(children: .contain)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            referenceDate = Date()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            referenceDate = Date()
        }
    }

    private var actionRow: some View {
        HStack(spacing: 6) {
            if pet.isDefaultPet {
                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                    Text(PPPetLang("pet_profiles_default_badge"))
                        .font(.custom("Beiruti-Bold", size: 15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: PPPetProfileMetrics.minimumHitSize, height: PPPetProfileMetrics.minimumHitSize)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(String(format: PPPetLang("pet_folio_actions_format"), pet.ppDisplayName))
            .padding(.trailing, -8)
        }
    }

    private func isPast(_ date: Date) -> Bool {
        Calendar.current.compare(date, to: referenceDate, toGranularity: .day) == .orderedAscending
    }

    /// Put the closest upcoming date, or the most recent past date, on its own
    /// vaccination row. Preserve source order for the rest of the preview.
    private var preview: [PPPetVaccinationRecord] {
        let records = pet.vaccinations
        var upcoming: (index: Int, date: Date)?
        var previous: (index: Int, date: Date)?
        for (index, record) in records.enumerated() {
            guard let date = record.nextDueDate else { continue }
            if isPast(date) {
                if date > (previous?.date ?? .distantPast) { previous = (index, date) }
            } else if date < (upcoming?.date ?? .distantFuture) {
                upcoming = (index, date)
            }
        }
        guard let index = upcoming?.index ?? previous?.index, index != 0 else {
            return Array(records.prefix(2))
        }
        return [records[index], records[0]]
    }

    private var vaccinations: some View {
        let records = preview
        return VStack(alignment: .leading, spacing: 0) {
            if layout.stackActions {
                vaccineTitle
                editVaccinations.frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                HStack(spacing: 5) {
                    vaccineTitle
                    Spacer(minLength: 0)
                    editVaccinations
                }
            }
            if records.isEmpty {
                Text(PPPetLang("pet_folio_vaccines_empty"))
                    .font(PPPetProfileFont.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
            } else {
                ForEach(records.indices, id: \.self) { index in
                    if index > 0 { Divider() }
                    vaccinationRow(records[index])
                }
            }
            if pet.vaccinations.count > records.count {
                Button(action: actions.onEdit) {
                    Text(PPPetCountText("pet_folio_more_records_format", count: pet.vaccinations.count - records.count))
                        .font(PPPetProfileFont.medium())
                        .foregroundStyle(accent)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: PPPetProfileMetrics.minimumHitSize, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPPetProfilePressStyle())
                .accessibilityHint(PPPetLang("pet_folio_edit_hint"))
            }
        }
    }

    private var vaccineTitle: some View {
        HStack(spacing: 6) {
            Text(PPPetLang("pet_section_vaccinations"))
                .font(.custom("Beiruti-Bold", size: layout.width < 364 ? 19 : 21, relativeTo: .headline))
                .fixedSize(horizontal: false, vertical: true)
            Text(pet.vaccinations.count, format: .number)
                .font(.custom("Beiruti-Bold", size: 16, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .frame(minWidth: 24)
                .background(Color.ppBackground, in: Capsule())
        }
        .foregroundStyle(Color.ppTextPrimary)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var editVaccinations: some View {
        Button(action: actions.onEdit) {
            Text(PPPetLang("Edit"))
                .font(PPPetProfileFont.headline())
                .foregroundStyle(accent)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    minWidth: PPPetProfileMetrics.minimumHitSize,
                    minHeight: PPPetProfileMetrics.minimumHitSize, alignment: .trailing
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityLabel(PPPetLang("pet_index_edit_vaccines"))
        .accessibilityHint(PPPetLang("pet_folio_edit_hint"))
        .accessibilityIdentifier("myPets.editVaccinations")
    }

    private func vaccinationRow(_ record: PPPetVaccinationRecord) -> some View {
        let due = record.nextDueDate
        let name = record.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = Text(verbatim: name.isEmpty ? PPPetLang("pet_vaccine_name") : name)
            .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
        return Group {
            if layout.stackDates {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    vaccineTiming(due)
                    if let due { dateValue(due) }
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        title
                        if due != nil { vaccineTiming(due) }
                    }
                    Spacer(minLength: 0)
                    if let due {
                        dateValue(due)
                    } else {
                        vaccineTiming(nil)
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 59, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func vaccineTiming(_ date: Date?) -> some View {
        let key = date.map { isPast($0) ? "pet_index_past" : "pet_index_next" } ?? "pet_index_undated"
        return Text(PPPetLang(key))
            .font(.custom("Beiruti-Medium", size: 16, relativeTo: .subheadline))
            .foregroundStyle(Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func dateValue(_ date: Date) -> some View {
        Text(date, style: .date)
            .font(.custom("Beiruti-Medium", size: 17, relativeTo: .body))
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppCarePrimaryAction)
            .multilineTextAlignment(layout.stackDates ? .leading : .trailing)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
    }
}

/// Opaque action treatment keeps the list legible with Reduce Transparency.
/// Dark appearance uses the dark canvas as ink on the lighter action token.
private struct PPPetFolioActionStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
            .foregroundStyle(colorScheme == .dark ? Color.ppBackground : Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                configuration.isPressed ? Color.ppPressedAction : Color.ppPrimary,
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(reduceMotion || !configuration.isPressed || !isEnabled ? 1 : 0.985)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86),
                value: configuration.isPressed)
    }
}

// MARK: - First visit and recovery

private struct PPPetIndexStatus: View {
    let loading: Bool
    let failed: Bool
    let onAdd: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            if loading {
                ProgressView().tint(.ppPrimary).accessibilityHidden(true)
                Text(PPPetLang("pet_index_loading"))
                    .font(PPPetProfileFont.title())
                    .accessibilityAddTraits(.isHeader)
            } else {
                if failed {
                    Image(systemName: "exclamationmark.circle")
                        .font(.system(size: 44, weight: .regular))
                        .foregroundStyle(Color.ppCarePrimaryAction)
                        .accessibilityHidden(true)
                } else {
                    PPPetIndexWelcomeArt()
                        .frame(width: 174, height: 146)
                        .accessibilityHidden(true)
                }

                VStack(spacing: 8) {
                    Text(PPPetLang(failed ? "pet_profiles_error_title" : "pet_index_first_title"))
                        .font(.custom("Beiruti-Bold", size: 27, relativeTo: .title))
                        .accessibilityAddTraits(.isHeader)
                    Text(PPPetLang(failed ? "pet_profiles_error_subtitle" : "pet_index_first_detail"))
                        .font(PPPetProfileFont.body())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Button(action: failed ? onRetry : onAdd) {
                    Label(
                        PPPetLang(failed ? "Retry" : "pet_add_title"),
                        systemImage: failed ? "arrow.clockwise" : "plus"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(PPPetFolioActionStyle())
                .frame(maxWidth: 310)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }
}

/// An empty basket with two companions, drawn once in the first-visit state.
private struct PPPetIndexWelcomeArt: View {
    var body: some View {
        Canvas { context, _ in
            let ink = GraphicsContext.Shading.color(Color.ppTextPrimary)
            let pen = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            let basket = Path(ellipseIn: CGRect(x: 21, y: 71, width: 132, height: 61))
            context.fill(basket, with: .color(.ppWarmPorcelain))
            context.stroke(basket, with: ink, style: pen)

            var cat = Path()
            cat.move(to: CGPoint(x: 34, y: 104))
            cat.addQuadCurve(to: CGPoint(x: 23, y: 39), control: CGPoint(x: 10, y: 84))
            cat.addLine(to: CGPoint(x: 43, y: 53))
            cat.addQuadCurve(to: CGPoint(x: 74, y: 52), control: CGPoint(x: 58, y: 47))
            cat.addLine(to: CGPoint(x: 94, y: 34))
            cat.addLine(to: CGPoint(x: 95, y: 76))
            cat.addQuadCurve(to: CGPoint(x: 56, y: 110), control: CGPoint(x: 98, y: 107))
            cat.closeSubpath()
            context.fill(cat, with: .color(.ppSurface))
            context.stroke(cat, with: ink, style: pen)

            let dog = Path(ellipseIn: CGRect(x: 87, y: 34, width: 70, height: 77))
            context.fill(dog, with: .color(.ppSurface))
            context.stroke(dog, with: ink, style: pen)
            for x in [81, 140] {
                let ear = Path(ellipseIn: CGRect(x: CGFloat(x), y: 40, width: 23, height: 36))
                context.fill(ear, with: .color(.ppSoftRose))
                context.stroke(ear, with: ink, style: pen)
            }
            for point in [
                CGPoint(x: 48, y: 73), CGPoint(x: 70, y: 73),
                CGPoint(x: 115, y: 66), CGPoint(x: 132, y: 66),
            ] {
                var eye = Path()
                eye.move(to: CGPoint(x: point.x - 3, y: point.y))
                eye.addQuadCurve(
                    to: CGPoint(x: point.x + 3, y: point.y),
                    control: CGPoint(x: point.x, y: point.y + 4))
                context.stroke(eye, with: ink, style: pen)
            }
            for point in [CGPoint(x: 59, y: 82), CGPoint(x: 124, y: 77)] {
                context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y, width: 8, height: 5)), with: ink)
            }
            var detail = Path()
            detail.move(to: CGPoint(x: 36, y: 82))
            detail.addLine(to: CGPoint(x: 17, y: 79))
            detail.move(to: CGPoint(x: 37, y: 90))
            detail.addLine(to: CGPoint(x: 19, y: 94))
            detail.move(to: CGPoint(x: 34, y: 111))
            detail.addQuadCurve(to: CGPoint(x: 141, y: 111), control: CGPoint(x: 85, y: 92))
            context.stroke(detail, with: ink, style: pen)
            for x in [40, 108] {
                let paw = Path(ellipseIn: CGRect(x: CGFloat(x), y: 97, width: 20, height: 14))
                context.fill(paw, with: .color(.ppSurface))
                context.stroke(paw, with: ink, style: pen)
            }
            var heart = context.resolve(Image(systemName: "heart.fill"))
            heart.shading = .color(.ppPrimary)
            context.draw(heart, in: CGRect(x: 59, y: 9, width: 21, height: 18))
        }
    }
}

// MARK: - Profile browser

struct PPPetProfilesListScreen: View {
    @ObservedObject var store: PPPetProfilesListStore

    let onBack: () -> Void
    let onAdd: () -> Void
    let onReminders: () -> Void
    let onRefresh: () async -> Void
    let onSelect: (PPPetProfile) -> Void
    let onOpenPassport: (PPPetProfile) -> Void
    let onMakeDefault: (PPPetProfile) -> Void
    let onDelete: (PPPetProfile) -> Void

    @State private var selectedID: String?
    @State private var refreshRequestID = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var selectedPet: PPPetProfile? {
        if let selectedID, let pet = store.pets.first(where: { $0.ppIndexID == selectedID }) {
            return pet
        }
        return store.pets.first(where: \.isDefaultPet) ?? store.pets.first
    }

    private var showsWelcome: Bool {
        store.pets.isEmpty && !store.isLoading && !store.hasError
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = PPPetIndexLayout(width: proxy.size.width, typeSize: dynamicTypeSize)
            VStack(spacing: 0) {
                navigation
                    .frame(maxWidth: layout.bodyWidth + 16)
                    .padding(.horizontal, max(0, layout.margin - 8))
                ScrollView {
                    VStack(alignment: .leading, spacing: 17) {
                        if let pet = selectedPet {
                            Text(PPPetLang("pet_folio_title"))
                                .font(.custom("Beiruti-Bold", size: 37, relativeTo: .largeTitle))
                                .foregroundStyle(Color.ppTextPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.horizontal, 4)
                            if store.hasError { retainedError }
                            browser(pet: pet, layout: layout)
                            reminders
                        } else {
                            PPPetIndexStatus(
                                loading: store.isLoading,
                                failed: store.hasError,
                                onAdd: onAdd,
                                onRetry: requestRefresh
                            )
                            .frame(minHeight: max(0, proxy.size.height - 135))
                        }
                    }
                    .frame(width: layout.bodyWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .refreshable { await onRefresh() }
            }
        }
        .background {
            ZStack {
                Color.ppBackground
                if colorScheme == .light { Color.ppWarmPorcelain.opacity(0.48) }
            }
            .ignoresSafeArea()
        }
        .multilineTextAlignment(.leading)
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        .onAppear { retainSelection() }
        .onChange(of: store.pets.map(\.ppIndexID)) { _ in retainSelection() }
        .task(id: refreshRequestID) {
            guard refreshRequestID > 0 else { return }
            await onRefresh()
        }
        .onDisappear { refreshRequestID = 0 }
    }

    private var navigation: some View {
        HStack(spacing: 2) {
            Button(action: onBack) {
                navigationIcon("chevron.backward")
            }
            .accessibilityLabel(PPPetLang("Back"))

            Spacer(minLength: 4)
            Menu {
                if store.pets.isEmpty {
                    manageActions
                } else {
                    Section {
                        manageActions
                    } header: {
                        Text(verbatim: collectionSummary)
                    }
                }
            } label: {
                navigationIcon("ellipsis")
            }
            .accessibilityLabel(PPPetLang("pet_profiles_manage"))

            if !showsWelcome {
                Button(action: onAdd) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .semibold))
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(PPPetLang("pet_index_add"))
                                .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppPrimary)
                    .padding(.horizontal, 8)
                    .frame(minWidth: PPPetProfileMetrics.minimumHitSize, minHeight: PPPetProfileMetrics.minimumHitSize)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(PPPetLang("pet_add_title"))
                .accessibilityIdentifier("myPets.add")
            }
        }
        .buttonStyle(PPPetProfilePressStyle())
        .padding(.vertical, 3)
    }

    private func navigationIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(Color.ppTextPrimary)
            .frame(width: PPPetProfileMetrics.minimumHitSize, height: PPPetProfileMetrics.minimumHitSize)
            .contentShape(Rectangle())
    }

    private var collectionSummary: String {
        let count = store.pets.reduce(0) { $0 + $1.vaccinations.count }
        let pets = PPPetCountText("pet_profiles_profile_count_accessibility_format", count: store.pets.count)
        return pets + " · " + PPPetCountText("pet_profiles_vaccine_count_format", count: count)
    }

    @ViewBuilder private var manageActions: some View {
        Button(action: requestRefresh) {
            Label(PPPetLang("pet_profiles_refresh_accessibility"), systemImage: "arrow.clockwise")
        }
        .disabled(store.isLoading)
        Button(action: onReminders) {
            Label(PPPetLang("pet_reminders_tab"), systemImage: "bell")
        }
    }

    private static let indexTabSpacing: CGFloat = 5

    private func scrollsIndexHorizontally(_ layout: PPPetIndexLayout) -> Bool {
        let count = store.pets.count
        guard count > 1 else { return false }
        let tabsWidth = CGFloat(count) * layout.tabWidth + CGFloat(count - 1) * Self.indexTabSpacing
        return tabsWidth > layout.bodyWidth
    }

    private func browser(pet: PPPetProfile, layout: PPPetIndexLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            index(pet: pet, layout: layout)
            page(pet: pet, layout: layout)
        }
        .frame(width: layout.bodyWidth, alignment: .leading)
    }

    private func page(pet: PPPetProfile, layout: PPPetIndexLayout) -> some View {
        let joinsLeading = store.pets.first?.ppIndexID == pet.ppIndexID
        let joinsTrailing = scrollsIndexHorizontally(layout) && store.pets.last?.ppIndexID == pet.ppIndexID
        let offset: CGFloat = Language.isRTL() ? -12 : 12
        return PPPetIndexRecord(
            pet: pet, layout: layout, actions: actions(for: pet),
            onOpenPassport: { onOpenPassport(pet) }
        )
        .id(pet.ppIndexID)
        .transition(
            reduceMotion
                ? .identity
                : .asymmetric(
                    insertion: .opacity.combined(with: .offset(x: offset, y: 0)),
                    removal: .identity
                )
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            pageSurface(joinsLeading: joinsLeading, joinsTrailing: joinsTrailing)
        }
    }

    private func pageSurface(joinsLeading: Bool, joinsTrailing: Bool) -> some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color.ppSurface)
            .overlay(alignment: .topLeading) {
                if joinsLeading {
                    Rectangle()
                        .fill(Color.ppSurface)
                        .frame(width: 26, height: 26)
                }
            }
            .overlay(alignment: .topTrailing) {
                if joinsTrailing {
                    Rectangle()
                        .fill(Color.ppSurface)
                        .frame(width: 26, height: 26)
                }
            }
    }

    @ViewBuilder private func index(pet: PPPetProfile, layout: PPPetIndexLayout) -> some View {
        let id = pet.ppIndexID
        if !scrollsIndexHorizontally(layout) {
            HStack(alignment: .bottom, spacing: Self.indexTabSpacing) {
                tabs(selection: id, layout: layout)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilitySortPriority(2)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .bottom, spacing: Self.indexTabSpacing) {
                        tabs(selection: id, layout: layout)
                    }
                    .frame(minWidth: layout.bodyWidth, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { proxy.scrollTo(id) }
                .onChange(of: id) { newID in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
                        proxy.scrollTo(newID)
                    }
                }
                .onChange(of: store.pets.map(\.ppIndexID)) { _ in
                    proxy.scrollTo(id)
                }
                .accessibilitySortPriority(2)
            }
        }
    }

    private func tabs(selection: String, layout: PPPetIndexLayout) -> some View {
        ForEach(store.pets, id: \.ppIndexID) { pet in
            PPPetIndexTab(
                pet: pet,
                image: store.images[pet.ppStableIdentifier],
                isImageLoading: store.loadingImageKeys.contains(pet.ppStableIdentifier),
                layout: layout,
                selected: pet.ppIndexID == selection,
                actions: actions(for: pet),
                onTap: {
                    if pet.ppIndexID == selection {
                        if pet.ppHasRecord { onOpenPassport(pet) } else { onSelect(pet) }
                    } else {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
                            selectedID = pet.ppIndexID
                        }
                    }
                }
            )
        }
    }

    private func actions(for pet: PPPetProfile) -> PPPetIndexActions {
        PPPetIndexActions(
            pet: pet, onEdit: { onSelect(pet) },
            onMakeDefault: { onMakeDefault(pet) }, onDelete: { onDelete(pet) }
        )
    }

    private var reminders: some View {
        Button(action: onReminders) {
            HStack(spacing: 14) {
                Image(systemName: "bell")
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(PPPetLang("pet_reminders_tab"))
                        .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
                    Text(PPPetLang("pet_index_reminder_scope"))
                        .font(.custom("Beiruti-Medium", size: 16, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .padding(.horizontal, 5)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityIdentifier("myPets.reminders")
    }

    private func retainSelection() {
        guard let pet = selectedPet else {
            if !store.isLoading { selectedID = nil }
            return
        }
        selectedID = pet.ppIndexID
    }

    private func requestRefresh() {
        guard !store.isLoading else { return }
        refreshRequestID &+= 1
    }

    private var retainedError: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(PPPetLang("pet_folio_retained_error"))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
            }
            .font(PPPetProfileFont.body())

            Button(action: requestRefresh) {
                Label(PPPetLang("Retry"), systemImage: "arrow.clockwise")
                    .font(PPPetProfileFont.headline())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPPetProfilePressStyle())
            .disabled(store.isLoading)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
