//
//  PPPetProfileEditorSwiftUI.swift
//  Pure Pets
//
//  SwiftUI visual surfaces for add/edit pet and vaccination records. The
//  Objective-C coordinators still own model mutation, PHPicker, persistence,
//  and navigation dismissal.
//

import Foundation
import SwiftUI
import UIKit
import CoreImage
import FirebaseAuth
import FirebaseFirestore

// MARK: - Value snapshots

struct PPPetVaccinationRow: Identifiable, Equatable {
    let id: String
    let name: String
    let appliedAt: Date?
    let nextDueDate: Date?
    let notes: String

    init(record: PPPetVaccinationRecord) {
        let recordID = record.recordID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = recordID.isEmpty ? "record-\(ObjectIdentifier(record).hashValue)" : recordID
        self.name = record.name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appliedAt = record.appliedAt
        self.nextDueDate = record.nextDueDate
        self.notes = (record.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var dateSummary: String {
        var parts: [String] = []
        if let appliedAt {
            parts.append("\(PPPetLang("pet_vaccine_applied")): \(PPPetDateText(appliedAt))")
        }
        if let nextDueDate {
            parts.append("\(PPPetLang("pet_vaccine_next_due")): \(PPPetDateText(nextDueDate))")
        }
        return parts.isEmpty ? PPPetLang("pet_vaccine_no_date") : parts.joined(separator: "  ·  ")
    }
}

func PPPetDateText(_ date: Date) -> String {
    date.formatted(.dateTime.day().month(.abbreviated).year()
        .locale(Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA")))
}

final class PPPetProfileEditorStore: ObservableObject {
    @Published var name: String
    @Published var breed: String
    @Published var actualBreed = ""
    @Published private(set) var passportFields: [String: String] = [:]
    @Published private(set) var passportReady = false
    @Published private(set) var passportLoadError = false
    @Published var passportOwnerUID = ""
    @Published var passportPetID = ""
    private var passportBaseline: [String: String] = [:]
    private var passportAuthHandle: AuthStateDidChangeListenerHandle?
    func configurePassportSession(ownerUID: String, petID: String) {
        if let passportAuthHandle { Auth.auth().removeStateDidChangeListener(passportAuthHandle) }
        passportOwnerUID = ownerUID
        passportPetID = petID
        passportAuthHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                guard let self, user?.uid != ownerUID else { return }
                self.passportOwnerUID = ""
                self.passportPetID = ""
                self.passportReady = false
                self.passportFields = [:]
                self.passportBaseline = [:]
                self.passportLoadError = true
            }
        }
    }
    deinit {
        if let passportAuthHandle { Auth.auth().removeStateDidChangeListener(passportAuthHandle) }
    }

    var hasUnsavedPassportChanges: Bool {
        passportReady && passportFields != passportBaseline
    }
    var onActualBreedChanged: (String) -> Void = { _ in }
    var onActualBreedPicker: () -> Void = {}
    var onPassportFieldsChanged: ([String: String]) -> Void = { _ in }
    var onPassportRetry: () -> Void = {}
    var onPassportDestination: (String) -> Void = { _ in }
    var onPassportAgeChanged: (String) -> Void = { _ in }

    func beginPassportLoad() {
        passportLoadError = false
        passportReady = false
    }

    func receivePassport(_ fields: [String: String], error: Bool) {
        passportLoadError = error
        passportReady = !error
        guard !error else { return }
        passportFields = fields
        passportBaseline = fields
        if let value = PPCompanionPassportDate.age(fields["birthDate"]) {
            age = value
            onPassportAgeChanged(value)
        }
    }

    func applyPassportFields(_ fields: [String: String]) {
        guard passportReady, !isSaving, !saveSucceeded else { return }
        passportFields = fields
        if fields != passportBaseline { onPassportFieldsChanged(fields) } else { onPassportFieldsChanged(passportBaseline) }
        if let value = PPCompanionPassportDate.age(fields["birthDate"]) {
            age = value
            onPassportAgeChanged(value)
        }
    }
    @Published var age: String
    @Published var isDefault: Bool
    @Published private(set) var vaccinations: [PPPetVaccinationRow]
    @Published var selectedImage: UIImage?
    @Published var remoteImage: UIImage?
    @Published var isRemoteImageLoading = false
    @Published var cancelPhotoLoad: (() -> Void)? = nil
    @Published private(set) var isSaving: Bool
    @Published private(set) var saveSucceeded: Bool

    init(
        name: String,
        breed: String,
        age: String,
        isDefault: Bool,
        vaccinations: [PPPetVaccinationRow],
        selectedImage: UIImage?,
        remoteImage: UIImage?,
        isSaving: Bool,
        saveSucceeded: Bool
    ) {
        self.name = name
        self.breed = breed
        self.age = age
        self.isDefault = isDefault
        self.vaccinations = vaccinations
        self.selectedImage = selectedImage
        self.remoteImage = remoteImage
        self.isSaving = isSaving
        self.saveSucceeded = saveSucceeded
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving && !saveSucceeded
    }

    func update(
        name: String,
        breed: String,
        age: String,
        isDefault: Bool,
        vaccinations: [PPPetVaccinationRow],
        selectedImage: UIImage?,
        remoteImage: UIImage?,
        isSaving: Bool,
        saveSucceeded: Bool
    ) {
        self.name = name
        self.breed = breed
        self.age = age
        self.isDefault = isDefault
        self.vaccinations = vaccinations
        self.selectedImage = selectedImage
        self.remoteImage = remoteImage
        self.isSaving = isSaving
        self.saveSucceeded = saveSucceeded
    }
}

// MARK: - Shared editor components

private enum PPPetEditorField: Hashable {
    case name
    case actualBreed
    case age
    case vaccineName
    case notes
}

private struct PPPetEditorSectionHeading: View {
    let title: String
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(PPPetProfileFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
            Text(hint)
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct PPPetEditorFieldLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(PPPetProfileFont.caption())
            .foregroundStyle(Color.ppTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PPPetEditorTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let field: PPPetEditorField
    @FocusState.Binding var focusedField: PPPetEditorField?
    let keyboardType: UIKeyboardType
    let onChanged: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            PPPetEditorFieldLabel(title: title)

            TextField(placeholder, text: $text)
                .font(PPPetProfileFont.body())
                .foregroundStyle(Color.ppTextPrimary)
                .textInputAutocapitalization(.words)
                .disableAutocorrection(true)
                .keyboardType(keyboardType)
                .focused($focusedField, equals: field)
                .submitLabel(field == .name ? .next : .done)
                .onChange(of: text) { value in
                    onChanged(value)
                }
                .onSubmit {
                    if field == .name {
                        focusedField = .age
                    } else {
                        focusedField = nil
                    }
                }
                .padding(.horizontal, 15)
                .frame(minHeight: 52)
                .ppPetSurface(
                    radius: 16,
                    tint: focusedField == field ? Color.ppSoftRose.opacity(0.50) : Color.ppSurface,
                    elevation: false
                )
        }
    }
}

private struct PPPetIdentityHeader: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let isEditing: Bool
    let onPhoto: () -> Void

    private var identityTitle: String {
        let value = store.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? PPPetLang("pet_profiles_add_first") : value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .center, spacing: 16) {
                Button(action: onPhoto) {
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(Color.ppSoftRose.opacity(0.58))
                            .frame(width: 112, height: 112)

                        if let image = store.selectedImage ?? store.remoteImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 106, height: 106)
                                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                        } else if store.isRemoteImageLoading {
                            PPPeekabooPet()
                                .frame(width: 106, height: 106)
                                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                        } else {
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 38, weight: .medium))
                                .foregroundStyle(Color.ppPrimary.opacity(0.72))
                                .frame(width: 106, height: 106)
                                .background(Color.ppSurface.opacity(0.40), in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                        }

                        Image(systemName: "camera.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 38, height: 38)
                            .background(Color.ppPrimary, in: Circle())
                            .overlay(Circle().stroke(Color.ppBackground, lineWidth: 3))
                    }
                }
                .buttonStyle(PPPetProfilePressStyle())
                .accessibilityLabel(
                    PPPetLang(
                        store.selectedImage == nil && store.remoteImage == nil
                            ? "pet_photo_pick"
                            : "pet_photo_change"
                    )
                )
                .accessibilityHint(PPPetLang("pet_photo_tap"))

                VStack(alignment: .leading, spacing: 8) {
                    Text(isEditing ? PPPetLang("pet_edit_title") : PPPetLang("pet_add_title"))
                        .font(PPPetProfileFont.caption())
                        .foregroundStyle(Color.ppPrimary)
                        .textCase(.uppercase)

                    Text(identityTitle)
                        .font(PPPetProfileFont.largeTitle())
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    if !store.breed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(store.breed)
                            .font(PPPetProfileFont.medium())
                            .foregroundStyle(Color.ppTextSecondary)
                            .lineLimit(2)
                    } else {
                        Text(PPPetLang("pet_photo_tap"))
                            .font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary.opacity(0.76))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Label(
                    store.vaccinations.isEmpty
                        ? PPPetCountText("pet_profiles_vaccine_count_format", count: 0)
                        : PPPetCountText("pet_profiles_vaccine_count_format", count: store.vaccinations.count),
                    systemImage: "cross.case.fill"
                )
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppCareAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.ppCareAccent.opacity(0.11), in: Capsule())

                if store.isDefault {
                    Label(PPPetLang("pet_profiles_default_badge"), systemImage: "star.fill")
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppPremiumAccent)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.ppPremiumAccent.opacity(0.15), in: Capsule())
                }

                Spacer(minLength: 0)
            }
        }
        .padding(20)
        .ppPetSurface(radius: 30, tint: Color.ppSurfaceRaised, elevation: true)
    }
}

private struct PPPetCategoryField: View {
    let title: String
    let value: String
    let placeholder: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            PPPetEditorFieldLabel(title: title)
            Button(action: action) {
                HStack(spacing: 12) {
                    Text(value.isEmpty ? placeholder : value)
                        .font(PPPetProfileFont.body())
                        .foregroundStyle(value.isEmpty ? Color.ppTextSecondary : Color.ppTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: PPPetProfileMetrics.minimumHitSize, height: PPPetProfileMetrics.minimumHitSize)
                        .accessibilityHidden(true)
                }
                .padding(.leading, 15)
                .padding(.trailing, 4)
                .frame(minHeight: 52)
                .ppPetSurface(radius: 16, tint: Color.ppSurface, elevation: false)
            }
            .buttonStyle(PPPetProfilePressStyle())
            .accessibilityLabel(title)
            .accessibilityValue(value.isEmpty ? placeholder : value)
            .accessibilityHint(PPPetLang("Select"))
        }
    }
}

private struct PPPetDefaultSetting: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let onChanged: (Bool) -> Void

    var body: some View {
        Toggle(
            isOn: Binding(
                get: { store.isDefault },
                set: { newValue in
                    store.isDefault = newValue
                    onChanged(newValue)
                }
            )
        ) {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(PPPetLang("pet_default_toggle"))
                        .font(PPPetProfileFont.body())
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPPetLang("pet_profiles_default_badge"))
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                }
            } icon: {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.ppPremiumAccent)
            }
        }
        .toggleStyle(SwitchToggleStyle(tint: .ppPrimary))
        .padding(.horizontal, 15)
        .frame(minHeight: 70)
        .ppPetSurface(
            radius: 18,
            tint: store.isDefault ? Color.ppPremiumAccent.opacity(0.10) : Color.ppSurface,
            elevation: false
        )
        .accessibilityValue(store.isDefault ? PPPetLang("Enabled") : PPPetLang("Disabled"))
    }
}

private struct PPPetVaccinationSummary: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let onAdd: () -> Void
    let onEdit: (Int) -> Void
    let onDelete: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(PPPetCountText("pet_profiles_vaccine_count_format", count: store.vaccinations.count))
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppCareAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.ppCareAccent.opacity(0.10), in: Capsule())

            if store.vaccinations.isEmpty {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: "cross.case")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ppCareAccent)
                        .frame(width: 34, height: 34)
                        .background(Color.ppCareAccent.opacity(0.10), in: Circle())
                        .accessibilityHidden(true)
                    Text(PPPetLang("pet_vaccine_no_date"))
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(store.vaccinations) { vaccination in
                    if let index = store.vaccinations.firstIndex(where: { $0.id == vaccination.id }) {
                        HStack(alignment: .top, spacing: 11) {
                            Button(action: { onEdit(index) }) {
                            HStack(alignment: .top, spacing: 11) {
                                Image(systemName: "cross.case.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.ppCareAccent)
                                    .frame(width: 30, height: 30)
                                    .background(Color.ppCareAccent.opacity(0.11), in: Circle())
                                    .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(vaccination.name.isEmpty ? PPPetLang("pet_vaccine_name") : vaccination.name)
                                        .font(PPPetProfileFont.medium())
                                        .foregroundStyle(Color.ppTextPrimary)
                                        .lineLimit(2)
                                    Text(vaccination.dateSummary)
                                        .font(PPPetProfileFont.footnote())
                                        .foregroundStyle(Color.ppTextSecondary)
                                        .lineLimit(3)
                                    if !vaccination.notes.isEmpty {
                                        Text(vaccination.notes)
                                            .font(PPPetProfileFont.footnote())
                                            .foregroundStyle(Color.ppTextSecondary.opacity(0.86))
                                            .lineLimit(2)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityLabel(vaccination.name.isEmpty ? PPPetLang("pet_vaccine_name") : vaccination.name)
                            .accessibilityValue(vaccination.dateSummary)
                            .accessibilityHint(PPPetLang("Edit"))

                            Button(role: .destructive, action: { onDelete(index) }) {
                                Image(systemName: "trash")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(width: PPPetProfileMetrics.minimumHitSize, height: PPPetProfileMetrics.minimumHitSize)
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityLabel(PPPetLang("Delete"))
                        }
                        .padding(.vertical, 8)
                    }
                }
            }

            Button(action: onAdd) {
                Label(PPPetLang("pet_vaccine_add"), systemImage: "plus.circle.fill")
                    .font(PPPetProfileFont.medium())
                    .foregroundStyle(Color.ppCareAccent)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.ppCareAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PPPetProfilePressStyle())
            .accessibilityLabel(PPPetLang("pet_vaccine_add"))
        }
        .padding(17)
        .ppPetSurface(radius: 22, tint: Color.ppSurface, elevation: false)
    }
}

private struct PPPetEditorSaveBar: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let onSave: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onSave) {
                HStack(spacing: 9) {
                    if store.isSaving {
                        ProgressView()
                            .tint(.white)
                    } else if store.saveSucceeded {
                        Image(systemName: "checkmark")
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text(
                        store.isSaving
                            ? PPPetLang("please_wait")
                            : store.saveSucceeded
                                ? PPPetLang("Done")
                                : PPPetLang("Save")
                    )
                }
            }
            .buttonStyle(PPPetProfilePrimaryButtonStyle())
            .disabled(!store.canSave && !store.saveSucceeded)
            .accessibilityLabel(
                store.isSaving
                    ? PPPetLang("please_wait")
                    : store.saveSucceeded ? PPPetLang("Done") : PPPetLang("Save")
            )
        }
        .padding(.horizontal, PPPetProfileMetrics.screenMargin)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Add/Edit screen

private struct PPPetEditorNavigationBar: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let isEditing: Bool
    let onBack: () -> Void
    let onSave: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var saveButtonTitle: String {
        if store.cancelPhotoLoad != nil { return PPPetLang("pet_editor_loading_photo") }
        if store.isSaving { return PPPetLang("please_wait") }
        return PPPetLang(store.saveSucceeded ? "Done" : "Save")
    }

    private var saveButtonHint: String {
        guard store.cancelPhotoLoad == nil else { return "" }
        return PPPetLang(store.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "pet_editor_name_hint" : "pet_editor_save_hint")
    }

    private var title: some View {
        Text(PPPetLang("passportTitle"))
            .font(PPPetProfileFont.headline())
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button(action: store.cancelPhotoLoad ?? onBack) {
                    Image(systemName: store.cancelPhotoLoad == nil ? "chevron.backward" : "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(width: 44, height: 44)
                        .ppNavigationControlSurface()
                }
                .buttonStyle(PPPetProfilePressStyle())
                .disabled((store.isSaving && store.cancelPhotoLoad == nil) || store.saveSucceeded)
                .accessibilityLabel(PPPetLang(store.cancelPhotoLoad == nil ? "Back" : "pet_editor_cancel_photo_load"))

                if !dynamicTypeSize.isAccessibilitySize {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 0)
                }

                Button(action: onSave) {
                    HStack(spacing: 8) {
                        if store.isSaving {
                            ProgressView().tint(.ppTextPrimary)
                        } else if store.saveSucceeded {
                            Image(systemName: "checkmark")
                                .accessibilityHidden(true)
                        }
                        Text(saveButtonTitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(PPPetProfileFont.medium())
                    .foregroundStyle(Color.ppTextPrimary)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .frame(minWidth: 64, minHeight: 44)
                    .ppNavigationControlSurface()
                }
                .buttonStyle(PPPetProfilePressStyle())
                .disabled(!store.canSave)
                .accessibilityIdentifier("petEditor.save")
                .accessibilityHint(saveButtonHint)
            }
            if dynamicTypeSize.isAccessibilitySize { title }
        }
        .padding(.horizontal, PPPetProfileMetrics.screenMargin)
        .padding(.vertical, 8)
        .background(Color.ppBackground)
    }
}

// MARK: - PPFormEngine bridge & styling

private func ppPetFormScaledFont(
    name: String,
    size: CGFloat,
    textStyle: UIFont.TextStyle,
    fallbackWeight: UIFont.Weight
) -> UIFont {
    let base = UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size, weight: fallbackWeight)
    return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
}

private func ppPetEditorIsValidAgeInput(_ rawValue: String) -> Bool {
    let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return true }
    var result = 0
    for scalar in trimmed.unicodeScalars {
        let digit: Int
        switch scalar.value {
        case 0x30...0x39:
            digit = Int(scalar.value - 0x30)
        case 0x0660...0x0669:
            digit = Int(scalar.value - 0x0660)
        case 0x06F0...0x06F9:
            digit = Int(scalar.value - 0x06F0)
        default:
            return false
        }
        if result > (Int.max - digit) / 10 {
            return false
        }
        result = result * 10 + digit
    }
    return result <= 3600
}

private enum PPPetEditorFormStyleFactory {
    private static func dynamicFieldBackgroundColor() -> UIColor {
        UIColor { trait in
            if trait.userInterfaceStyle == .dark {
                return UIColor.ppElevatedSurface
            }
            return UIColor.ppSecondarySurface.withAlphaComponent(0.62)
        }
    }

    private static func dynamicFieldBorderColor(highContrast: Bool) -> UIColor {
        UIColor { trait in
            if highContrast || trait.accessibilityContrast == .high {
                return UIColor.ppTextPrimary.withAlphaComponent(0.48)
            }
            return UIColor.ppSurfaceBorder.withAlphaComponent(trait.userInterfaceStyle == .dark ? 0.95 : 0.90)
        }
    }

    private static func dynamicCardBorderColor(highContrast: Bool) -> UIColor {
        UIColor { trait in
            if highContrast || trait.accessibilityContrast == .high {
                return UIColor.ppTextPrimary.withAlphaComponent(0.52)
            }
            return UIColor.ppSurfaceBorder.withAlphaComponent(trait.userInterfaceStyle == .dark ? 0.92 : 0.76)
        }
    }

    static func portraitNameStyle(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> PPFormStyle {
        let highContrast = contrast == .increased
        let style = PPFormStyle.default()
        style.groupedMode = false
        style.hideAccentStrip = true
        style.cardBackgroundColor = .clear
        style.cardBorderColor = .clear
        style.cardBorderWidth = 0
        style.cardCornerRadius = 0
        style.shadowColor = .clear
        style.shadowOpacity = 0

        style.accentColor = .ppPrimary
        style.accentLeading = 0
        style.accentTop = 2
        style.accentWidth = 3
        style.accentHeight = 16
        style.titleLeadingFromAccent = 8
        style.titleTrailing = 0
        style.titleToFieldSpacing = 7

        style.fieldBackgroundColor = .ppSurface
        style.fieldBorderColor = dynamicFieldBorderColor(highContrast: highContrast)
        style.fieldBorderWidth = highContrast ? 1.25 : 0.9
        style.fieldCornerRadius = 12
        style.fieldLeading = 0
        style.fieldTrailing = 0
        style.fieldTopInset = 10
        style.fieldBottomInset = 10
        style.fieldHorizontalInset = 14
        style.minimumSingleLineFieldHeight = 48

        style.primaryTextColor = .ppTextPrimary
        style.secondaryTextColor = .ppTextSecondary
        style.errorColor = .ppError

        style.titleFont = ppPetFormScaledFont(
            name: "Beiruti-Bold",
            size: 13,
            textStyle: .caption1,
            fallbackWeight: .bold
        )
        style.inputFont = ppPetFormScaledFont(
            name: "Beiruti-Bold",
            size: 19,
            textStyle: .title3,
            fallbackWeight: .bold
        )
        style.placeholderFont = ppPetFormScaledFont(
            name: "Beiruti-Medium",
            size: 16,
            textStyle: .callout,
            fallbackWeight: .medium
        )
        style.errorFont = ppPetFormScaledFont(
            name: "Beiruti-Regular",
            size: 12.5,
            textStyle: .footnote,
            fallbackWeight: .regular
        )

        style.stackSpacing = 0
        style.rowBottomInset = 2
        style.errorTopSpacing = 5
        _ = colorScheme
        return style
    }

    static func detailsStyle(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> PPFormStyle {
        let highContrast = contrast == .increased
        let style = PPFormStyle.default()
        style.groupedMode = false
        style.hideAccentStrip = true
        style.cardBackgroundColor = .clear
        style.cardBorderColor = .clear
        style.cardBorderWidth = 0
        style.cardCornerRadius = 0
        style.shadowColor = .black
        style.shadowOpacity = 0
        style.shadowRadius = 14
        style.shadowOffset = CGSize(width: 0, height: 6)

        style.accentColor = .ppPrimary
        style.accentLeading = 0
        style.accentTop = 2
        style.accentWidth = 3
        style.accentHeight = 20
        style.titleLeadingFromAccent = 0
        style.titleTrailing = 0
        style.titleToFieldSpacing = 5

        style.fieldBackgroundColor = .ppSurface
        style.fieldBorderColor = dynamicFieldBorderColor(highContrast: highContrast)
        style.fieldBorderWidth = highContrast ? 1.25 : 0.65
        style.fieldCornerRadius = 13
        style.fieldLeading = 0
        style.fieldTrailing = 0
        style.fieldTopInset = 9
        style.fieldBottomInset = 9
        style.fieldHorizontalInset = 14
        style.minimumSingleLineFieldHeight = 48

        style.primaryTextColor = .ppTextPrimary
        style.secondaryTextColor = .ppTextSecondary
        style.errorColor = .ppError

        style.titleFont = ppPetFormScaledFont(
            name: "Beiruti-Bold",
            size: 14.5,
            textStyle: .subheadline,
            fallbackWeight: .bold
        )
        style.inputFont = ppPetFormScaledFont(
            name: "Beiruti-Medium",
            size: 17,
            textStyle: .body,
            fallbackWeight: .medium
        )
        style.placeholderFont = ppPetFormScaledFont(
            name: "Beiruti-Regular",
            size: 16,
            textStyle: .callout,
            fallbackWeight: .regular
        )
        style.errorFont = ppPetFormScaledFont(
            name: "Beiruti-Regular",
            size: 13,
            textStyle: .footnote,
            fallbackWeight: .regular
        )

        style.stackSpacing = 9
        style.rowBottomInset = 4
        style.errorTopSpacing = 6
        return style
    }
}

private final class PPPetEditorFormFocusCoordinator: ObservableObject {
    @Published var activeField: PPPetEditorField?
    weak var nameTextField: UITextField?
    weak var actualBreedTextField: UITextField?
    weak var ageTextField: UITextField?

    func register(textField: UITextField?, for field: PPPetEditorField) {
        switch field {
        case .name:
            nameTextField = textField
        case .actualBreed:
            actualBreedTextField = textField
        case .age:
            ageTextField = textField
        case .vaccineName, .notes:
            break
        }
    }

    @discardableResult
    func focusActualBreed() -> Bool {
        guard let actualBreedTextField, actualBreedTextField.window != nil, actualBreedTextField.isEnabled else {
            return focusAge()
        }
        return actualBreedTextField.becomeFirstResponder()
    }

    @discardableResult
    func focusAge() -> Bool {
        guard let ageTextField, ageTextField.window != nil, ageTextField.isEnabled else {
            return false
        }
        return ageTextField.becomeFirstResponder()
    }

    func resignAll() {
        nameTextField?.resignFirstResponder()
        actualBreedTextField?.resignFirstResponder()
        ageTextField?.resignFirstResponder()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        activeField = nil
    }
}

private final class PPFormEngineHostContainerView: UIView {
    let formView: PPFormEngineView
    var onHeightChange: ((CGFloat) -> Void)?

    private var lastMeasuredWidth: CGFloat = 0
    private var lastMeasuredHeight: CGFloat = 0

    init(formView: PPFormEngineView) {
        self.formView = formView
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = false
        semanticContentAttribute = Language.isRTL() ? .forceRightToLeft : .forceLeftToRight

        formView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(formView)
        NSLayoutConstraint.activate([
            formView.topAnchor.constraint(equalTo: topAnchor),
            formView.leadingAnchor.constraint(equalTo: leadingAnchor),
            formView.trailingAnchor.constraint(equalTo: trailingAnchor),
            formView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func fittingHeight(forWidth width: CGFloat) -> CGFloat {
        guard width > 0 else { return max(lastMeasuredHeight, 48) }
        let fitting = formView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return ceil(max(fitting.height, 44))
    }

    override var intrinsicContentSize: CGSize {
        let width = bounds.width > 0 ? bounds.width : lastMeasuredWidth
        let height = width > 0 ? fittingHeight(forWidth: width) : max(lastMeasuredHeight, 48)
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 0 else { return }
        let height = fittingHeight(forWidth: width)
        if abs(width - lastMeasuredWidth) > 0.5 || abs(height - lastMeasuredHeight) > 0.5 {
            lastMeasuredWidth = width
            lastMeasuredHeight = height
            invalidateIntrinsicContentSize()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onHeightChange?(height)
            }
        }
    }

    func refreshHeight() {
        setNeedsLayout()
        layoutIfNeeded()
        invalidateIntrinsicContentSize()
    }
}

private struct PPPetEditorPPFormView: UIViewRepresentable {
    enum Mode {
        case portraitName
        case details
    }

    let mode: Mode
    @ObservedObject var store: PPPetProfileEditorStore
    let focusCoordinator: PPPetEditorFormFocusCoordinator
    let isEnabled: Bool
    let isAgeEnabled: Bool
    let onBreedTap: () -> Void
    let onNameChanged: (String) -> Void
    let onAgeChanged: (String) -> Void
    @Binding var measuredHeight: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection

    final class Coordinator: NSObject, UITextFieldDelegate {
        weak var container: PPFormEngineHostContainerView?
        weak var focusCoordinator: PPPetEditorFormFocusCoordinator?
        var mode: Mode = .portraitName
        var lastStructureKey: String = ""
        var lastEnabled: Bool = true
        var lastAgeEnabled: Bool = true
        var hasEditedName: Bool = false
        var onBreedTap: (() -> Void)?
        var onNameChanged: ((String) -> Void)?
        var onAgeChanged: ((String) -> Void)?

        func textFieldDidBeginEditing(_ textField: UITextField) {
            guard let formView = container?.formView else { return }
            let target: PPPetEditorField?
            if textField === formView.row(forIdentifier: "name")?.textField {
                target = .name
            } else if textField === formView.row(forIdentifier: "actualBreed")?.textField {
                target = .actualBreed
            } else if textField === formView.row(forIdentifier: "age")?.textField {
                target = .age
            } else {
                target = nil
            }
            if let target {
                DispatchQueue.main.async { [weak focusCoordinator] in
                    focusCoordinator?.activeField = target
                }
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            guard let formView = container?.formView else { return }
            let endedField: PPPetEditorField?
            if textField === formView.row(forIdentifier: "name")?.textField {
                hasEditedName = true
                _ = formView.validate()
                container?.refreshHeight()
                endedField = .name
            } else if textField === formView.row(forIdentifier: "actualBreed")?.textField {
                endedField = .actualBreed
            } else if textField === formView.row(forIdentifier: "age")?.textField {
                _ = formView.validate()
                container?.refreshHeight()
                endedField = .age
            } else {
                endedField = nil
            }
            if let endedField {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    if self.focusCoordinator?.activeField == endedField {
                        self.focusCoordinator?.activeField = nil
                    }
                }
            }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            guard let formView = container?.formView else {
                textField.resignFirstResponder()
                return true
            }
            if textField === formView.row(forIdentifier: "name")?.textField {
                if !(focusCoordinator?.focusAge() ?? false) {
                    textField.resignFirstResponder()
                }
                return false
            }
            if textField === formView.row(forIdentifier: "actualBreed")?.textField {
                if !(focusCoordinator?.focusAge() ?? false) {
                    textField.resignFirstResponder()
                }
                return false
            }
            textField.resignFirstResponder()
            return true
        }
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        coordinator.mode = mode
        coordinator.focusCoordinator = focusCoordinator
        coordinator.onBreedTap = onBreedTap
        coordinator.onNameChanged = onNameChanged
        coordinator.onAgeChanged = onAgeChanged
        return coordinator
    }

    private var structureKey: String {
        let dir = layoutDirection == .rightToLeft ? "rtl" : "ltr"
        let contrastKey = contrast == .increased ? "hc" : "std"
        let schemeKey = colorScheme == .dark ? "dark" : "light"
        return "\(dir)-\(contrastKey)-\(schemeKey)-\(dynamicTypeSize)"
    }

    func makeUIView(context: Context) -> PPFormEngineHostContainerView {
        let style = makeStyle()
        let formView = PPFormEngineView(style: style)
        let container = PPFormEngineHostContainerView(formView: formView)
        container.onHeightChange = { height in
            if abs(measuredHeight - height) > 0.5 {
                measuredHeight = height
            }
        }
        context.coordinator.container = container
        context.coordinator.lastStructureKey = structureKey
        context.coordinator.lastEnabled = isEnabled
        context.coordinator.lastAgeEnabled = isAgeEnabled
        rebuildFields(in: formView, coordinator: context.coordinator)
        return container
    }

    func updateUIView(_ container: PPFormEngineHostContainerView, context: Context) {
        let coordinator = context.coordinator
        coordinator.mode = mode
        coordinator.focusCoordinator = focusCoordinator
        coordinator.onBreedTap = onBreedTap
        coordinator.onNameChanged = onNameChanged
        coordinator.onAgeChanged = onAgeChanged
        container.onHeightChange = { height in
            if abs(measuredHeight - height) > 0.5 {
                measuredHeight = height
            }
        }

        let formView = container.formView
        if coordinator.lastStructureKey != structureKey {
            coordinator.lastStructureKey = structureKey
            formView.style = makeStyle()
            rebuildFields(in: formView, coordinator: coordinator)
            container.refreshHeight()
        } else {
            syncFieldValues(in: formView, container: container)
            syncAccessibility(in: formView)
        }

        if coordinator.lastEnabled != isEnabled || coordinator.lastAgeEnabled != isAgeEnabled {
            coordinator.lastEnabled = isEnabled
            coordinator.lastAgeEnabled = isAgeEnabled
            for field in formView.fields {
                let enabled = (field.identifier == "age") ? (isEnabled && isAgeEnabled) : isEnabled
                formView.setFieldEnabled(enabled, identifier: field.identifier)
            }
        }
    }

    @available(iOS 16.0, *)
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView container: PPFormEngineHostContainerView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width ?? (container.bounds.width > 0 ? container.bounds.width : nil),
              width > 0 else {
            return nil
        }
        return CGSize(width: width, height: container.fittingHeight(forWidth: width))
    }

    private func makeStyle() -> PPFormStyle {
        switch mode {
        case .portraitName:
            return PPPetEditorFormStyleFactory.portraitNameStyle(colorScheme: colorScheme, contrast: contrast)
        case .details:
            return PPPetEditorFormStyleFactory.detailsStyle(colorScheme: colorScheme, contrast: contrast)
        }
    }

    private func rebuildFields(in formView: PPFormEngineView, coordinator: Coordinator) {
        let configs: [PPFormFieldConfig]
        switch mode {
        case .portraitName:
            let nameField = PPFormFieldConfig.field(
                withIdentifier: "name",
                title: PPPetLang("pet_editor_name_label"),
                placeholder: PPPetLang("pet_editor_name_prompt"),
                inputType: .text
            )
            nameField.value = store.name
            nameField.required = false
            nameField.validationBlock = { [weak coordinator] value, _ in
                guard let coordinator, coordinator.hasEditedName else { return nil }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? PPPetLang("pet_name_required_msg") : nil
            }
            nameField.textChangeBlock = { [weak coordinator, weak formView, weak store] _, value in
                guard let coordinator else { return }
                coordinator.hasEditedName = true
                let sanitized = value.replacingOccurrences(of: "\n", with: " ")
                if sanitized != value, let tf = formView?.row(forIdentifier: "name")?.textField {
                    tf.text = sanitized
                }
                if store?.name != sanitized {
                    store?.name = sanitized
                }
                coordinator.onNameChanged?(sanitized)
                _ = formView?.validate()
                coordinator.container?.refreshHeight()
            }
            configs = [nameField]

        case .details:
            let speciesField = PPFormFieldConfig.field(
                withIdentifier: "species",
                title: PPPetLang("passport_species"),
                placeholder: PPPetLang("passport_species_prompt"),
                inputType: .picker
            )
            speciesField.value = store.breed
            speciesField.pickerTapBlock = { [weak coordinator] _, _ in
                coordinator?.focusCoordinator?.resignAll()
                coordinator?.onBreedTap?()
            }

            let actualBreedField = PPFormFieldConfig.field(
                withIdentifier: "actualBreed",
                title: PPPetLang("pet_field_breed"),
                placeholder: PPPetLang("adopt_form_select_breed"),
                inputType: .picker
            )
            actualBreedField.value = store.actualBreed
            actualBreedField.pickerTapBlock = { [weak coordinator, weak store] _, _ in
                coordinator?.focusCoordinator?.resignAll()
                store?.onActualBreedPicker()
            }

            let ageTitle = "\(PPPetLang("pet_field_age_short")) · \(PPPetLang("pet_editor_age_unit"))"
            let ageField = PPFormFieldConfig.field(
                withIdentifier: "age",
                title: ageTitle,
                placeholder: PPPetLang("pet_editor_age_prompt"),
                inputType: .number
            )
            ageField.keyboardType = .numberPad
            ageField.value = store.age
            ageField.validationBlock = { value, _ in
                ppPetEditorIsValidAgeInput(value) ? nil : PPPetLang("pet_editor_age_error_message")
            }
            ageField.textChangeBlock = { [weak coordinator, weak formView, weak store] _, value in
                if store?.age != value {
                    store?.age = value
                }
                coordinator?.onAgeChanged?(value)
                _ = formView?.validate()
                coordinator?.container?.refreshHeight()
            }
            configs = [speciesField, actualBreedField, ageField]
        }

        formView.setFields(configs)

        for config in formView.fields {
            guard let row = formView.row(forIdentifier: config.identifier) else { continue }
            row.titleLabel.adjustsFontForContentSizeCategory = true
            row.titleLabel.numberOfLines = dynamicTypeSize.isAccessibilitySize ? 0 : 2
            row.titleLabel.lineBreakMode = .byWordWrapping
            row.titleLabel.adjustsFontSizeToFitWidth = !dynamicTypeSize.isAccessibilitySize
            row.titleLabel.minimumScaleFactor = 0.85
            row.titleLabel.isAccessibilityElement = false

            if let textField = row.textField {
                textField.adjustsFontForContentSizeCategory = true
                textField.autocorrectionType = .no
                row.externalTextFieldDelegate = coordinator
                if config.identifier == "name" {
                    textField.autocapitalizationType = .words
                    textField.returnKeyType = .next
                    focusCoordinator.register(textField: textField, for: .name)
                } else if config.identifier == "actualBreed" {
                    textField.autocapitalizationType = .words
                    textField.returnKeyType = .next
                    focusCoordinator.register(textField: textField, for: .actualBreed)
                } else if config.identifier == "age" {
                    textField.keyboardType = .numberPad
                    focusCoordinator.register(textField: textField, for: .age)
                }
            }
            let enabled = (config.identifier == "age") ? (isEnabled && isAgeEnabled) : isEnabled
            formView.setFieldEnabled(enabled, identifier: config.identifier)
        }

        syncAccessibility(in: formView)
        _ = formView.validate()
    }

    private func syncFieldValues(in formView: PPFormEngineView, container: PPFormEngineHostContainerView) {
        switch mode {
        case .portraitName:
            let row = formView.row(forIdentifier: "name")
            if row?.textField?.markedTextRange == nil && formView.value(forIdentifier: "name") != store.name {
                formView.setValue(store.name, forIdentifier: "name")
                _ = formView.validate()
                container.refreshHeight()
            }
        case .details:
            if formView.value(forIdentifier: "species") != store.breed {
                formView.setValue(store.breed, forIdentifier: "species")
            }
            let breedRow = formView.row(forIdentifier: "actualBreed")
            if breedRow?.textField?.markedTextRange == nil && formView.value(forIdentifier: "actualBreed") != store.actualBreed {
                formView.setValue(store.actualBreed, forIdentifier: "actualBreed")
            }
            let ageRow = formView.row(forIdentifier: "age")
            if ageRow?.textField?.markedTextRange == nil && formView.value(forIdentifier: "age") != store.age {
                formView.setValue(store.age, forIdentifier: "age")
                _ = formView.validate()
                container.refreshHeight()
            }
        }
    }

    private func syncAccessibility(in formView: PPFormEngineView) {
        switch mode {
        case .portraitName:
            if let textField = formView.row(forIdentifier: "name")?.textField {
                textField.accessibilityLabel = PPPetLang("pet_field_name")
                textField.accessibilityHint = PPPetLang("pet_editor_name_hint")
                textField.accessibilityIdentifier = "petEditor.name"
            }
        case .details:
            if let speciesButton = formView.row(forIdentifier: "species")?.pickerButton {
                speciesButton.accessibilityLabel = PPPetLang("passport_species")
                speciesButton.accessibilityValue = store.breed.isEmpty ? PPPetLang("passport_species_prompt") : store.breed
                speciesButton.accessibilityHint = PPPetLang("Select")
                speciesButton.accessibilityTraits = .button
                speciesButton.accessibilityIdentifier = "petEditor.species"
            }
            if let breedField = formView.row(forIdentifier: "actualBreed")?.pickerButton {
                breedField.accessibilityValue = store.actualBreed
                breedField.accessibilityLabel = PPPetLang("pet_field_breed")
                breedField.accessibilityHint = PPPetLang("adopt_form_select_breed")
                breedField.accessibilityIdentifier = "petEditor.breed"
            }
            if let ageField = formView.row(forIdentifier: "age")?.textField {
                ageField.accessibilityLabel = PPPetLang("pet_field_age")
                ageField.accessibilityHint = PPPetLang("pet_editor_age_unit")
                ageField.accessibilityIdentifier = "petEditor.age"
            }
        }
    }
}

/// The name is the identity preview and the field itself; there is no second draft.
private struct PPPetEditorPortrait: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let focusCoordinator: PPPetEditorFormFocusCoordinator
    let onPhoto: () -> Void
    let onNameChanged: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var nameFormHeight: CGFloat = 86

    private var hasImage: Bool { store.selectedImage != nil || store.remoteImage != nil }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 16) {
                    photoButton
                    identityFields
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    photoButton
                    identityFields
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var photoButton: some View {
        Button(action: onPhoto) {
            VStack(spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let image = store.selectedImage ?? store.remoteImage {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else if store.isRemoteImageLoading {
                            PPPeekabooPet()
                        } else {
                            ZStack {
                                Color.ppSoftRose
                                Image(systemName: "pawprint.fill")
                                    .font(.system(size: 29, weight: .medium))
                                    .foregroundStyle(Color.ppAccentText)
                            }
                        }
                    }
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Image(systemName: "camera.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 32, height: 32)
                        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.ppSurface, lineWidth: 2))
                }
                Text(PPPetLang(hasImage ? "pet_photo_change" : "pet_editor_add_photo"))
                    .font(PPPetProfileFont.footnote())
                    .foregroundStyle(Color.ppAccentText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: 84, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityLabel(PPPetLang(hasImage ? "pet_photo_change" : "pet_photo_pick"))
        .accessibilityIdentifier("petEditor.photo")
    }

    @ViewBuilder private var nameFormView: some View {
        let representable = PPPetEditorPPFormView(
            mode: .portraitName,
            store: store,
            focusCoordinator: focusCoordinator,
            isEnabled: !(store.isSaving || store.saveSucceeded),
            isAgeEnabled: true,
            onBreedTap: {},
            onNameChanged: onNameChanged,
            onAgeChanged: { _ in },
            measuredHeight: $nameFormHeight
        )
        if #available(iOS 16.0, *) {
            representable
        } else {
            representable.frame(height: nameFormHeight)
        }
    }

    private var identityFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            nameFormView
            Text(PPPetLang("pet_editor_identity_hint"))
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(PPPetEditorField.name)
    }
}

private struct PPPetEditorDefaultSetting: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let onChanged: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var binding: Binding<Bool> {
        Binding(get: { store.isDefault }, set: { value in
            store.isDefault = value
            onChanged(value)
        })
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PPPetLang("pet_default_toggle"))
                .font(PPPetProfileFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
            Text(PPPetLang("pet_editor_default_hint"))
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    copy
                    Toggle(PPPetLang("pet_default_toggle"), isOn: binding)
                        .labelsHidden()
                }
            } else {
                Toggle(isOn: binding) { copy }
            }
        }
        .toggleStyle(SwitchToggleStyle(tint: .ppPrimary))
        .accessibilityIdentifier("petEditor.default")
        .padding(.vertical, 8)
    }
}

private struct PPPetEditorVaccinations: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let onAdd: () -> Void
    let onEdit: (Int) -> Void
    let onDelete: (Int) -> Void
    @State private var deletionID: String?
    @State private var isConfirmingDeletion = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(PPPetLang("pet_section_vaccinations"))
                        .font(PPPetProfileFont.title())
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(PPPetLang("pet_editor_vaccinations_hint"))
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !store.vaccinations.isEmpty {
                    Button(action: onAdd) {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.ppAccentText)
                            .frame(width: 44, height: 44)
                            .background(Color.ppSurface, in: Circle())
                    }
                    .buttonStyle(PPPetProfilePressStyle())
                    .accessibilityLabel(PPPetLang("pet_vaccine_add"))
                }
            }

            if store.vaccinations.isEmpty {
                Button(action: onAdd) {
                    HStack(spacing: 16) {
                        Image(systemName: "cross.case")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(Color.ppCareAccent)
                            .frame(width: 44, height: 44)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(PPPetLang("pet_editor_first_vaccine"))
                                .font(PPPetProfileFont.headline())
                                .foregroundStyle(Color.ppTextPrimary)
                            Text(PPPetLang("pet_editor_vaccine_optional"))
                                .font(PPPetProfileFont.footnote())
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "plus")
                            .foregroundStyle(Color.ppAccentText)
                            .accessibilityHidden(true)
                    }
                    .padding(16)
                    .contentShape(Rectangle())
                    .ppPetSurface(radius: 24, tint: .ppSurface, elevation: false)
                }
                .buttonStyle(PPPetProfilePressStyle())
                .accessibilityIdentifier("petEditor.addVaccination")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(store.vaccinations) { vaccination in
                        HStack(alignment: .top, spacing: 8) {
                            Button {
                                if let index = store.vaccinations.firstIndex(where: { $0.id == vaccination.id }) {
                                    onEdit(index)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(vaccination.name.isEmpty ? PPPetLang("pet_vaccine_name") : vaccination.name)
                                        .font(PPPetProfileFont.headline())
                                        .foregroundStyle(Color.ppTextPrimary)
                                    Text(vaccination.dateSummary)
                                        .font(PPPetProfileFont.footnote())
                                        .foregroundStyle(Color.ppTextSecondary)
                                    if !vaccination.notes.isEmpty {
                                        Text(vaccination.notes)
                                            .font(PPPetProfileFont.footnote())
                                            .foregroundStyle(Color.ppTextSecondary)
                                    }
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityHint(PPPetLang("Edit"))

                            Button(role: .destructive) {
                                deletionID = vaccination.id
                                isConfirmingDeletion = true
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 16))
                                    .foregroundStyle(Color.ppError)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityLabel(String(format: PPPetLang("pet_editor_remove_vaccine_format"), vaccination.name))
                        }
                        .padding(16)
                        if vaccination.id != store.vaccinations.last?.id {
                            Divider().padding(.horizontal, 16)
                        }
                    }
                }
                .ppPetSurface(radius: 24, tint: .ppSurface, elevation: false)
            }
        }
        .confirmationDialog(PPPetLang("pet_editor_remove_vaccine_title"), isPresented: $isConfirmingDeletion, titleVisibility: .visible) {
            Button(PPPetLang("Delete"), role: .destructive) {
                if let id = deletionID, let index = store.vaccinations.firstIndex(where: { $0.id == id }) {
                    onDelete(index)
                }
                deletionID = nil
            }
            Button(PPPetLang("Cancel"), role: .cancel) { deletionID = nil }
        } message: {
            Text(PPPetLang("pet_editor_remove_vaccine_message"))
        }
    }
}

struct PPPetProfileEditorScreen: View {
    @ObservedObject var store: PPPetProfileEditorStore
    let isEditing: Bool
    let onBack: () -> Void
    let onSave: () -> Void
    let onPhoto: () -> Void
    let onBreed: () -> Void
    let onNameChanged: (String) -> Void
    let onAgeChanged: (String) -> Void
    let onDefaultChanged: (Bool) -> Void
    let onAddVaccination: () -> Void
    let onEditVaccination: (Int) -> Void
    let onDeleteVaccination: (Int) -> Void

    @StateObject private var formFocus = PPPetEditorFormFocusCoordinator()
    @State private var detailsFormHeight: CGFloat = 310

    var body: some View {
        VStack(spacing: 0) {
            PPPetEditorNavigationBar(store: store, isEditing: isEditing, onBack: {
                formFocus.resignAll()
                onBack()
            }, onSave: {
                formFocus.resignAll()
                onSave()
            })

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        PPPetEditorPortrait(store: store, focusCoordinator: formFocus, onPhoto: {
                            formFocus.resignAll()
                            onPhoto()
                        }, onNameChanged: onNameChanged)

                        VStack(alignment: .leading, spacing: 12) {
                            Text(PPPetLang("pet_editor_details_title"))
                                .font(PPPetProfileFont.title())
                                .foregroundStyle(Color.ppTextPrimary)
                                .accessibilityAddTraits(.isHeader)
                            details
                        }
                        PPCompanionPassportSection(store: store)
                        PPPetEditorDefaultSetting(store: store, onChanged: onDefaultChanged)
                        Divider()
                        PPPetEditorVaccinations(store: store, onAdd: {
                            formFocus.resignAll()
                            onAddVaccination()
                        }, onEdit: { index in
                            formFocus.resignAll()
                            onEditVaccination(index)
                        }, onDelete: onDeleteVaccination)
                        Text(PPPetLang("passport_vaccine_owner"))
                            .font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary)
                        if isEditing {
                            PPCompanionCareJournalEntry(store: store)
                            PPCompanionPassportConnections(store: store)
                        }
                    }
                    .disabled(store.isSaving || store.saveSucceeded)
                    .padding(.horizontal, PPPetProfileMetrics.screenMargin)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboardCompat()
                .onChange(of: formFocus.activeField) { field in
                    guard let field else { return }
                    let anchorID: PPPetEditorField = (field == .name) ? .name : .age
                    proxy.scrollTo(anchorID, anchor: .center)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !IQKeyboardManager.shared().isEnableAutoToolbar, let activeField = formFocus.activeField {
                HStack(spacing: 16) {
                    Text(PPPetLang(
                        activeField == .age
                            ? "pet_field_age"
                            : (activeField == .actualBreed ? "pet_field_breed" : "pet_field_name")
                    ))
                    .font(PPPetProfileFont.footnote())
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button(PPPetLang("Done")) { formFocus.resignAll() }
                        .font(PPPetProfileFont.headline())
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minWidth: 44, minHeight: 44)
                        .buttonStyle(PPPetProfilePressStyle())
                }
                .padding(.horizontal, PPPetProfileMetrics.screenMargin)
                .background(Color.ppSurface)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .tint(.ppAccentText)
        .multilineTextAlignment(.leading)
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
    }

    @ViewBuilder private var details: some View {
        let isEditorEnabled = !(store.isSaving || store.saveSucceeded)
        let isAgeEditable = PPCompanionPassportDate.date(store.passportFields["birthDate"]) == nil
        let representable = PPPetEditorPPFormView(
            mode: .details,
            store: store,
            focusCoordinator: formFocus,
            isEnabled: isEditorEnabled,
            isAgeEnabled: isAgeEditable,
            onBreedTap: onBreed,
            onNameChanged: onNameChanged,
            onAgeChanged: onAgeChanged,
            measuredHeight: $detailsFormHeight
        )
        Group {
            if #available(iOS 16.0, *) {
                representable
            } else {
                representable.frame(height: detailsFormHeight)
            }
        }
        .id(PPPetEditorField.age)
    }
}

// MARK: - Vaccination sheet

private struct PPPetVaccinationV5Card<Content: View>: View {
    let title: String
    let symbol: String
    let content: () -> Content

    init(
        title: String,
        symbol: String,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.symbol = symbol
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: symbol)
                .font(PPPetProfileFont.medium())
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            content()
        }
        .padding(16)
        .ppPetSurface(radius: 22, tint: Color.ppSurfaceRaised, elevation: false)
    }
}

struct PPPetVaccinationEditorScreen: View {
    let record: PPPetVaccinationRecord
    let isNewRecord: Bool
    let onSaved: () -> Void
    let onCancelled: () -> Void

    @State private var name: String
    @State private var appliedDate: Date
    @State private var notes: String
    @State private var nextDueEnabled: Bool
    @State private var nextDueDate: Date
    @State private var showValidation = false
    @FocusState private var focusedField: PPPetEditorField?

    init(
        record: PPPetVaccinationRecord,
        isNewRecord: Bool,
        onSaved: @escaping () -> Void,
        onCancelled: @escaping () -> Void
    ) {
        self.record = record
        self.isNewRecord = isNewRecord
        self.onSaved = onSaved
        self.onCancelled = onCancelled
        _name = State(initialValue: record.name)
        _appliedDate = State(initialValue: record.appliedAt ?? Date())
        _notes = State(initialValue: record.notes ?? "")
        _nextDueEnabled = State(initialValue: record.nextDueDate != nil)
        _nextDueDate = State(initialValue: record.nextDueDate ?? Date())
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            showValidation = true
            focusedField = .vaccineName
            return
        }

        record.name = trimmedName
        record.appliedAt = appliedDate
        record.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        record.nextDueDate = nextDueEnabled ? nextDueDate : nil
        onSaved()
    }

    var body: some View {
        PPPetProfileCanvas {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button(action: onCancelled) {
                        Text(PPPetLang("Cancel"))
                            .font(PPPetProfileFont.medium())
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(minWidth: PPPetProfileMetrics.minimumHitSize, minHeight: PPPetProfileMetrics.minimumHitSize)
                    }
                    .buttonStyle(PPPetProfilePressStyle())
                    .accessibilityLabel(PPPetLang("Cancel"))

                    Text(isNewRecord ? PPPetLang("pet_vaccine_add") : PPPetLang("pet_vaccine_edit"))
                        .font(PPPetProfileFont.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity)

                    Button(action: save) {
                        Group {
                            if canSave { Text(isNewRecord ? PPPetLang("Add") : PPPetLang("Save")) }
                            else { Text(isNewRecord ? PPPetLang("Add") : PPPetLang("Save")) }
                        }
                        .font(PPPetProfileFont.medium())
                        .foregroundStyle(canSave ? Color.ppPrimary : Color.ppTextSecondary)
                        .frame(minWidth: PPPetProfileMetrics.minimumHitSize, minHeight: PPPetProfileMetrics.minimumHitSize)
                    }
                    .buttonStyle(PPPetProfilePressStyle())
                    .disabled(!canSave)
                    .accessibilityLabel(isNewRecord ? PPPetLang("Add") : PPPetLang("Save"))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background(Color.ppBackground.opacity(0.96))

                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(alignment: .center, spacing: 12) {
                                Image(systemName: "cross.case.fill")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(Color.ppCareAccent)
                                    .frame(width: 48, height: 48)
                                    .background(Color.ppCareAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .accessibilityHidden(true)

                                Text(isNewRecord ? PPPetLang("pet_vaccine_add_subtitle") : PPPetLang("pet_vaccine_edit_subtitle"))
                                    .font(PPPetProfileFont.body())
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(16)
                            .ppPetSurface(radius: 24, tint: Color.ppCareAccent.opacity(0.09), elevation: false)

                            PPPetVaccinationV5Card(
                                title: PPPetLang("pet_section_vaccinations"),
                                symbol: "cross.case.fill"
                            ) {
                                VStack(alignment: .leading, spacing: 8) {
                                    PPPetEditorFieldLabel(title: PPPetLang("pet_vaccine_name"))
                                    TextField(PPPetLang("pet_vaccine_name_prompt"), text: $name)
                                        .font(PPPetProfileFont.body())
                                        .foregroundStyle(Color.ppTextPrimary)
                                        .focused($focusedField, equals: .vaccineName)
                                        .submitLabel(.next)
                                        .onSubmit { focusedField = .notes }
                                        .padding(.horizontal, 15)
                                        .frame(minHeight: 56)
                                        .ppPetSurface(
                                            radius: 16,
                                            tint: showValidation ? Color.ppError.opacity(0.08) : Color.ppSurface,
                                            elevation: false
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(showValidation ? Color.ppError.opacity(0.72) : .clear, lineWidth: 1)
                                        )
                                        .id(PPPetEditorField.vaccineName)

                                    if showValidation {
                                        Text(PPPetLang("pet_vaccine_name_required", fallback: PPPetLang("pet_name_required_msg")))
                                            .font(PPPetProfileFont.footnote())
                                            .foregroundStyle(Color.ppError)
                                    }
                                }

                                Divider().overlay(Color.ppSurfaceBorder.opacity(0.72))

                                PPPetDateField(title: PPPetLang("pet_vaccine_applied"), selection: $appliedDate)
                                .font(PPPetProfileFont.medium())
                                .foregroundStyle(Color.ppTextPrimary)
                                .tint(.ppPrimary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 56)
                                .ppPetSurface(radius: 16, tint: Color.ppSurface, elevation: false)
                            }

                            PPPetVaccinationV5Card(
                                title: PPPetLang("pet_vaccine_notes_label"),
                                symbol: "note.text"
                            ) {
                                TextField(PPPetLang("pet_vaccine_notes_placeholder"), text: $notes)
                                    .font(PPPetProfileFont.body())
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .focused($focusedField, equals: .notes)
                                    .padding(.horizontal, 15)
                                    .frame(minHeight: 56)
                                    .ppPetSurface(radius: 16, tint: Color.ppSurface, elevation: false)
                                    .id(PPPetEditorField.notes)
                            }

                            PPPetVaccinationV5Card(
                                title: PPPetLang("pet_vaccine_remind"),
                                symbol: "bell.badge.fill"
                            ) {
                                Toggle(isOn: $nextDueEnabled) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(PPPetLang("pet_vaccine_next_due"))
                                            .font(PPPetProfileFont.body())
                                            .foregroundStyle(Color.ppTextPrimary)
                                        Text(PPPetLang("pet_vaccine_remind"))
                                            .font(PPPetProfileFont.footnote())
                                            .foregroundStyle(Color.ppTextSecondary)
                                    }
                                }
                                .toggleStyle(SwitchToggleStyle(tint: .ppPrimary))
                                .padding(.horizontal, 2)
                                .frame(minHeight: 52)

                                if nextDueEnabled {
                                    PPPetDateField(title: PPPetLang("pet_vaccine_next_due"), selection: $nextDueDate)
                                    .font(PPPetProfileFont.medium())
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .tint(.ppPrimary)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 56)
                                    .ppPetSurface(radius: 16, tint: Color.ppSoftRose.opacity(0.34), elevation: false)
                                }
                            }
                        }
                        .frame(maxWidth: PPPetProfileMetrics.contentMaxWidth)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, PPPetProfileMetrics.screenMargin)
                        .padding(.top, 14)
                        .padding(.bottom, 36)
                    }
                    .scrollDismissesKeyboardCompat()
                    .onChange(of: focusedField) { field in
                        guard let field else { return }
                        proxy.scrollTo(field, anchor: .center)
                    }
                }
            }
        }
        .onAppear {
            guard isNewRecord else { return }
            DispatchQueue.main.async {
                focusedField = .vaccineName
            }
        }
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
    }
}

// MARK: - Companion Passport
// One owner-only, bounded summary. Clinical record verification is not a client action.
private enum PPCompanionPassportFieldKind {
    case text, note, weight, date, futureDate
    case choice([String])
}

private struct PPCompanionPassportField: Identifiable {
    let id: String
    let kind: PPCompanionPassportFieldKind
    var title: String { PPPetLang("passport_field_" + id) }
}

private struct PPCompanionPassportGroup: Identifiable {
    let id: String
    let symbol: String
    let fields: [PPCompanionPassportField]
    var title: String { PPPetLang("passport_section_" + id) }
    static let guidedIDs = ["nutrition", "lifestyle", "preventive", "identification", "habitat"]
    static var guidedGroups: [Self] { guidedIDs.compactMap { id in groups.first { $0.id == id } } }
    static var standaloneGroups: [Self] { groups.filter { !guidedIDs.contains($0.id) } }
    static let groups: [Self] = [
        .init(id: "identity", symbol: "person.text.rectangle", fields: [
            .init(id: "sex", kind: .choice(["male","female","unknown"])),
            .init(id: "birthDate", kind: .date),
            .init(id: "markings", kind: .text),
            .init(id: "acquiredDate", kind: .date)
        ]),
        .init(id: "physical", symbol: "scalemass", fields: [
            .init(id: "weightKg", kind: .weight),
            .init(id: "bodySize", kind: .choice(["small","medium","large","unknown"])),
            .init(id: "sterilization", kind: .choice(["yes","no","unknown"])),
            .init(id: "weightNotes", kind: .note)
        ]),
        .init(id: "health", symbol: "heart.text.square", fields: [
            .init(id: "allergies", kind: .note),
            .init(id: "conditions", kind: .note),
            .init(id: "medications", kind: .note),
            .init(id: "surgeries", kind: .note),
            .init(id: "medicalHistory", kind: .note),
            .init(id: "preferredVet", kind: .text),
            .init(id: "lastExam", kind: .date)
        ]),
        .init(id: "preventive", symbol: "cross.case", fields: [
            .init(id: "lastDeworming", kind: .date),
            .init(id: "parasitePrevention", kind: .note),
            .init(id: "nextCheckup", kind: .futureDate),
            .init(id: "careNotes", kind: .note)
        ]),
        .init(id: "nutrition", symbol: "fork.knife", fields: [
            .init(id: "foodType", kind: .text),
            .init(id: "foodBrand", kind: .text),
            .init(id: "dietRestrictions", kind: .note),
            .init(id: "foodSensitivities", kind: .note),
            .init(id: "feedingSchedule", kind: .text),
            .init(id: "feedingQuantity", kind: .text)
        ]),
        .init(id: "lifestyle", symbol: "figure.walk", fields: [
            .init(id: "activity", kind: .choice(["low","moderate","high","unknown"])),
            .init(id: "livingEnvironment", kind: .choice(["indoors","outdoors","both","unknown"])),
            .init(id: "temperament", kind: .note),
            .init(id: "animalCompatibility", kind: .note),
            .init(id: "training", kind: .text),
            .init(id: "specialNeeds", kind: .note)
        ]),
        .init(id: "identification", symbol: "number", fields: [
            .init(id: "microchip", kind: .text),
            .init(id: "tag", kind: .text),
            .init(id: "registration", kind: .text),
            .init(id: "passportReference", kind: .text)
        ]),
        .init(id: "habitat", symbol: "leaf", fields: [
            .init(id: "habitat", kind: .text),
            .init(id: "temperature", kind: .text),
            .init(id: "humidity", kind: .text),
            .init(id: "uvb", kind: .text),
            .init(id: "waterType", kind: .choice(["freshwater","saltwater","brackish","unknown"])),
            .init(id: "flightStatus", kind: .text),
            .init(id: "height", kind: .text),
            .init(id: "discipline", kind: .text),
            .init(id: "farrier", kind: .note)
        ])
    ]
}

private enum PPCompanionPassportDate {
    static func formatter() -> DateFormatter {
        let value = DateFormatter()
        value.locale = Locale(identifier: "en_US_POSIX")
        value.calendar = Calendar(identifier: .gregorian)
        value.dateFormat = "yyyy-MM-dd"
        value.isLenient = false
        return value
    }
    static func date(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return formatter().date(from: raw)
    }
    static func age(_ raw: String?) -> String? {
        guard let birth = date(raw), birth <= Date() else { return nil }
        let months = Calendar(identifier: .gregorian).dateComponents([.month], from: birth, to: Date()).month ?? 0
        return String(max(0, months))
    }
}

private struct PPCompanionPassportSection: View {
    @ObservedObject var store: PPPetProfileEditorStore
    @State private var activeGroup: PPCompanionPassportGroup?
    @State private var guided = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "person.text.rectangle")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Color.ppAccentText)
                        .frame(width: 48, height: 48)
                        .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PPPetLang("passportTitle"))
                            .font(PPPetProfileFont.title())
                            .foregroundStyle(Color.ppTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text(PPPetLang("passport_intro"))
                            .font(PPPetProfileFont.body())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                Label(PPPetLang("passport_owner_reported"), systemImage: "person.crop.circle")
                    .font(PPPetProfileFont.footnote())
                    .foregroundStyle(Color.ppTextSecondary)
                Label(PPPetLang("passport_private"), systemImage: "lock.shield")
                    .font(PPPetProfileFont.footnote())
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)

            if store.passportLoadError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(PPPetLang("passport_load_error")).font(PPPetProfileFont.body())
                    Button(PPPetLang("passport_retry")) { store.onPassportRetry() }
                        .font(PPPetProfileFont.headline())
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minHeight: 44)
                }
                .padding(16)
                .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
            } else if !store.passportReady {
                HStack { ProgressView(); Text(PPPetLang("passport_loading")) }
                    .font(PPPetProfileFont.body())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            } else {
                VStack(spacing: 0) {
                    ForEach(PPCompanionPassportGroup.standaloneGroups) { group in
                        Button {
                            activeGroup = group
                        } label: {
                            groupRow(group)
                        }
                        .buttonStyle(PPPetProfilePressStyle())
                        .accessibilityIdentifier("petPassport.section." + group.id)
                        Divider().padding(.leading, 60)
                    }
                }
                .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
                Button { guided = true } label: { guidedEntry }
                    .buttonStyle(PPPetProfilePressStyle())
                    .accessibilityIdentifier("petPassport.guided")
            }
        }
        .onChange(of: store.passportOwnerUID) { if $0.isEmpty { activeGroup = nil; guided = false } }
        .sheet(isPresented: $guided) {
            PPPassportGuidedSheet(initial: store.passportFields) { draft in
                store.applyPassportFields(draft)
                guided = false
            }
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .sheet(item: $activeGroup) { group in
            PPCompanionPassportEditorSheet(group: group, initial: store.passportFields) { draft in
                store.applyPassportFields(draft)
                activeGroup = nil
            }
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
    }

    private var guidedEntry: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 22, weight: .medium)).foregroundStyle(Color.ppAccentText)
                    .frame(width: 44, height: 44)
                    .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(PPPetLang("passport_guided_title")).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
                    Text(PPPetLang("passport_guided_intro")).font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundStyle(Color.ppAccentText).accessibilityHidden(true)
            }
            ForEach(PPCompanionPassportGroup.guidedGroups) { group in
                let count = group.fields.filter { !(store.passportFields[$0.id] ?? "").isEmpty }.count
                HStack {
                    Label(group.title, systemImage: group.symbol).font(PPPetProfileFont.body()).foregroundStyle(Color.ppTextPrimary)
                    Spacer(minLength: 0)
                    Text("\(count)/\(group.fields.count)").font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                }
            }
            Text(PPPetLang("passport_guided_edit")).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppAccentText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(16).ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
    }

    private func groupRow(_ group: PPCompanionPassportGroup) -> some View {
        let count = group.fields.filter { !(store.passportFields[$0.id] ?? "").isEmpty }.count
        return HStack(spacing: 12) {
            Image(systemName: group.symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.ppAccentText)
                .frame(width: 38, height: 38)
                .background(Color.ppSurfaceOverlay, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(group.title).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
                Text(count == 0 ? PPPetLang("passport_no_data") : PPPetLang("passport_ready") + " · " + String(count))
                    .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.ppSurfaceOverlay)
                        Capsule().fill(Color.ppAccentText)
                            .frame(width: geometry.size.width * CGFloat(count) / CGFloat(max(group.fields.count, 1)))
                    }
                }
                .frame(width: 54, height: 3)
                .accessibilityHidden(true)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.forward")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }
}

// Shared passport sheet chrome; bypasses native circular toolbar capsules.
struct PPPetSheetHeader: View {
    let title: String
    let primaryTitle: String
    let onCancel: () -> Void
    let onDone: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                action(PPPetLang("Cancel"), primary: false, onCancel)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize { heading }
                Spacer(minLength: 0)
                action(primaryTitle, primary: true, onDone)
            }
            if typeSize.isAccessibilitySize { heading }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(Color.ppBackground)
    }
    private var heading: some View {
        Text(title).font(PPPetProfileFont.headline())
            .foregroundStyle(Color.ppTextPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
    private func action(_ text: String, primary: Bool, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(text).font(PPPetProfileFont.headline())
                .foregroundStyle(primary ? Color.white : Color.ppAccentText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(minWidth: 64, minHeight: 44)
                .background(primary ? Color.ppPrimary : Color.ppSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder.opacity(0.6), lineWidth: 0.8)
                        .allowsHitTesting(false)
                }
        }
        .buttonStyle(PPPetProfilePressStyle())
    }
}

/// Gregorian date editing math, also used for event timestamps. Retains
/// the existing local timezone and clamps the day before forming a new date.
enum PPPetDateSelection {
    static func replacing(_ date: Date, component: Calendar.Component, value: Int,
                          calendar: Calendar, maximum: Date?) -> Date {
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let oldDay = parts.day ?? 1
        parts.setValue(value, for: component)
        if component == .year || component == .month {
            parts.day = 1
            if let first = calendar.date(from: parts),
               let range = calendar.range(of: .day, in: .month, for: first) {
                parts.day = min(oldDay, range.count)
            }
        }
        let candidate = calendar.date(from: parts) ?? date
        return maximum.map { min(candidate, $0) } ?? candidate
    }
}

/// NextGen date composer: custom labeled month/day/year selectors, explicit
/// commit, optional clearing, and time controls for timestamp-based flows.
struct PPPetDateComposer: View {
    let title: String
    let maximum: Date?
    let includesTime: Bool
    let onCancel: () -> Void
    let onApply: (Date) -> Void
    var onClear: (() -> Void)?
    @State private var draft: Date
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, initial: Date, maximum: Date? = nil, includesTime: Bool = false,
         onCancel: @escaping () -> Void, onApply: @escaping (Date) -> Void, onClear: (() -> Void)? = nil) {
        self.title = title; self.maximum = maximum; self.includesTime = includesTime
        self.onCancel = onCancel; self.onApply = onApply; self.onClear = onClear
        _draft = State(initialValue: maximum.map { min(initial, $0) } ?? initial)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .current
        value.locale = locale
        return value
    }
    private func selected(_ component: Calendar.Component) -> Int { calendar.component(component, from: draft) }
    private var years: [Int] {
        let current = calendar.component(.year, from: Date())
        let last = maximum.map { calendar.component(.year, from: $0) } ?? max(current + 100, selected(.year))
        return Array((min(current - 150, selected(.year))...last).reversed())
    }
    private var months: [Int] {
        if let maximum, selected(.year) == calendar.component(.year, from: maximum) {
            return Array(1...calendar.component(.month, from: maximum))
        }
        return Array(1...12)
    }
    private var days: [Int] {
        let count = calendar.range(of: .day, in: .month, for: draft)?.count ?? 28
        if let maximum, calendar.isDate(draft, equalTo: maximum, toGranularity: .month) {
            return Array(1...min(count, calendar.component(.day, from: maximum)))
        }
        return Array(1...count)
    }
    private var hours: [Int] {
        guard let maximum, calendar.isDate(draft, inSameDayAs: maximum) else { return Array(0...23) }
        return Array(0...calendar.component(.hour, from: maximum))
    }
    private var minutes: [Int] {
        guard let maximum, calendar.isDate(draft, equalTo: maximum, toGranularity: .hour) else { return Array(0...59) }
        return Array(0...calendar.component(.minute, from: maximum))
    }
    private func number(_ value: Int) -> String { value.formatted(.number.grouping(.never).locale(locale)) }
    private func monthName(_ month: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale; formatter.calendar = calendar
        return formatter.shortStandaloneMonthSymbols[month - 1]
    }
    private var summary: String {
        let formatter = DateFormatter()
        formatter.locale = locale; formatter.calendar = calendar
        formatter.dateStyle = .long; formatter.timeStyle = includesTime ? .short : .none
        return formatter.string(from: draft)
    }
    var body: some View {
        VStack(spacing: 0) {
            PPPetSheetHeader(title: title, primaryTitle: PPPetLang("Done"), onCancel: onCancel,
                             onDone: { onApply(draft) })
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(summary, systemImage: "calendar")
                        .font(PPPetProfileFont.title())
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    if typeSize.isAccessibilitySize {
                        VStack(spacing: 12) { dateColumns }
                    } else {
                        HStack(alignment: .top, spacing: 8) { dateColumns }
                    }
                    if includesTime {
                        HStack(alignment: .top, spacing: 8) {
                            column(PPPetLang("passport_date_hour"), .hour, hours, number)
                            column(PPPetLang("passport_date_minute"), .minute, minutes, number)
                        }
                    }
                    if let onClear {
                        Button(action: onClear) {
                            Text(PPPetLang("passport_clear_date")).font(PPPetProfileFont.headline())
                                .foregroundStyle(Color.ppAccentText)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(PPPetProfilePressStyle())
                    }
                }
                .padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
    }
    @ViewBuilder private var dateColumns: some View {
        column(PPPetLang("passport_date_year"), .year, years, number)
        column(PPPetLang("passport_date_month"), .month, months, monthName)
        column(PPPetLang("passport_date_day"), .day, days, number)
    }
    private func column(_ label: String, _ component: Calendar.Component, _ values: [Int],
                        _ text: @escaping (Int) -> String) -> some View {
        VStack(spacing: 6) {
            Text(label).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(values, id: \.self) { value in
                            let isSelected = selected(component) == value
                            Button {
                                draft = PPPetDateSelection.replacing(draft, component: component, value: value,
                                                                       calendar: calendar, maximum: maximum)
                            } label: {
                                Text(text(value)).font(PPPetProfileFont.body())
                                    .foregroundStyle(isSelected ? Color.ppAccentText : Color.ppTextPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(isSelected ? Color.ppSoftRose : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityLabel(label + " " + text(value))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .id(value)
                        }
                    }.padding(4)
                }
                .frame(height: typeSize.isAccessibilitySize ? 210 : 230)
                .onAppear { proxy.scrollTo(selected(component), anchor: .center) }
                .onChange(of: selected(component)) { proxy.scrollTo($0, anchor: .center) }
            }
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }.frame(maxWidth: .infinity)
    }
}

/// Reusable binding adapter for existing date-only and date-time forms.
struct PPPetDateField: View {
    let title: String
    @Binding var selection: Date
    var maximum: Date? = nil
    var includesTime = false
    @State private var presented = false
    @Environment(\.locale) private var locale

    init(title: String, selection: Binding<Date>, maximum: Date? = nil, includesTime: Bool = false) {
        self.title = title
        _selection = selection
        self.maximum = maximum
        self.includesTime = includesTime
    }

    private var display: String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = includesTime ? .short : .none
        return formatter.string(from: selection)
    }
    var body: some View {
        Button { presented = true } label: {
            HStack(spacing: 8) {
                Text(title).font(PPPetProfileFont.medium()).foregroundStyle(Color.ppTextPrimary)
                Spacer(minLength: 8)
                Text(display).font(PPPetProfileFont.body()).foregroundStyle(Color.ppAccentText)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "calendar").foregroundStyle(Color.ppAccentText).accessibilityHidden(true)
            }.frame(minHeight: 44)
        }
        .buttonStyle(PPPetProfilePressStyle())
        .accessibilityLabel(title).accessibilityValue(display)
        .sheet(isPresented: $presented) {
            PPPetDateComposer(title: title, initial: selection, maximum: maximum, includesTime: includesTime,
                              onCancel: { presented = false },
                              onApply: { selection = $0; presented = false })
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
    }
}

private struct PPPassportGroupForm: UIViewRepresentable {
    let group: PPCompanionPassportGroup
    @Binding var draft: [String: String]
    @Binding var height: CGFloat
    var selectionOnly = false
    let onPick: (PPCompanionPassportField) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    final class Coordinator {
        var parent: PPPassportGroupForm
        var key = ""
        init(_ parent: PPPassportGroupForm) { self.parent = parent }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    private var key: String { "\(group.id)-\(scheme)-\(contrast)-\(typeSize)-\(direction)-\(selectionOnly)" }
    private func style() -> PPFormStyle {
        let style = PPPetEditorFormStyleFactory.detailsStyle(colorScheme: scheme, contrast: contrast)
        style.minimumTextViewFieldHeight = typeSize.isAccessibilitySize ? 112 : 76
        return style
    }
    private func display(_ field: PPCompanionPassportField) -> String {
        let value = draft[field.id] ?? ""
        switch field.kind {
        case .choice: return value.isEmpty ? PPPetLang("passport_no_data") : PPPetLang("passport_choice_" + value)
        case .date, .futureDate: return PPCompanionPassportDate.date(value).map(PPPetDateText) ?? PPPetLang("passport_date_set")
        default: return selectionOnly && value.isEmpty ? PPPetLang("passport_no_data") : value
        }
    }
    func makeUIView(context: Context) -> PPFormEngineHostContainerView {
        let container = PPFormEngineHostContainerView(formView: PPFormEngineView(style: style()))
        connect(container, context.coordinator)
        rebuild(container.formView, context.coordinator)
        return container
    }
    func updateUIView(_ container: PPFormEngineHostContainerView, context: Context) {
        let coordinator = context.coordinator
        connect(container, coordinator)
        let form = container.formView
        if coordinator.key != key {
            form.endEditing(true); form.style = style(); rebuild(form, coordinator); container.refreshHeight()
        } else {
            for field in group.fields {
                let row = form.row(forIdentifier: field.id)
                guard row?.textField?.markedTextRange == nil, row?.textView?.markedTextRange == nil else { continue }
                let text = display(field)
                if form.value(forIdentifier: field.id) != text { form.setValue(text, forIdentifier: field.id) }
                row?.pickerButton?.accessibilityValue = text
            }
        }
    }
    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PPFormEngineHostContainerView, context: Context) -> CGSize? {
        guard let width = proposal.width ?? (uiView.bounds.width > 0 ? uiView.bounds.width : nil), width > 0 else { return nil }
        return CGSize(width: width, height: uiView.fittingHeight(forWidth: width))
    }
    private func connect(_ container: PPFormEngineHostContainerView, _ coordinator: Coordinator) {
        coordinator.parent = self
        container.onHeightChange = { [weak coordinator] size in
            guard let coordinator, abs(coordinator.parent.height - size) > 0.5 else { return }
            coordinator.parent.height = size
        }
    }
    private func rebuild(_ form: PPFormEngineView, _ coordinator: Coordinator) {
        coordinator.key = key
        form.validatesOnChange = false
        let configs = group.fields.map { field -> PPFormFieldConfig in
            let type: PPFormInputType
            if selectionOnly { type = .picker } else {
                switch field.kind {
                case .choice, .date, .futureDate: type = .picker
                case .note: type = .textView
                case .weight: type = .number
                case .text: type = .text
                }
            }
            let config = PPFormFieldConfig.field(withIdentifier: field.id, title: field.title,
                                                  placeholder: PPPetLang("passport_optional"), inputType: type)
            config.value = display(field)
            if case .weight = field.kind { config.keyboardType = .decimalPad }
            if type == .picker {
                config.pickerTapBlock = { [weak coordinator, weak form] _, _ in
                    form?.endEditing(true); coordinator?.parent.onPick(field)
                }
            } else {
                config.textChangeBlock = { [weak coordinator] _, text in
                    coordinator?.parent.draft[field.id] = String(text.prefix(800))
                }
            }
            return config
        }
        form.setFields(configs)
        for field in group.fields {
            guard let row = form.row(forIdentifier: field.id) else { continue }
            row.titleLabel.numberOfLines = 0
            row.titleLabel.isAccessibilityElement = false
            row.titleLabel.adjustsFontForContentSizeCategory = true
            row.textField?.adjustsFontForContentSizeCategory = true
            row.textView?.adjustsFontForContentSizeCategory = true
            row.textView?.textAlignment = direction == .rightToLeft ? .right : .left
            if let button = row.pickerButton {
                row.textField?.isAccessibilityElement = false
                button.accessibilityLabel = field.title
                button.accessibilityValue = display(field)
                button.accessibilityIdentifier = "petPassport." + field.id
            } else {
                row.textField?.accessibilityLabel = field.title
                row.textView?.accessibilityLabel = field.title
                row.textField?.accessibilityIdentifier = "petPassport." + field.id
                row.textView?.accessibilityIdentifier = "petPassport." + field.id
            }
        }
    }
}

private struct PPCompanionPassportEditorSheet: View {
    let group: PPCompanionPassportGroup
    let initial: [String: String]
    let onApply: ([String: String]) -> Void
    @State private var draft: [String: String]
    @State private var showDiscard = false
    @State private var invalidWeight = false
    @Environment(\.dismiss) private var dismiss

    init(group: PPCompanionPassportGroup, initial: [String: String], onApply: @escaping ([String: String]) -> Void) {
        self.group = group
        self.initial = initial
        self.onApply = onApply
        _draft = State(initialValue: initial)
    }

    @State private var measuredHeight: CGFloat = 600
    @State private var selectionField: PPCompanionPassportField?

    @ViewBuilder private var engine: some View {
        let form = PPPassportGroupForm(group: group, draft: $draft, height: $measuredHeight,
                                       onPick: { selectionField = $0 })
        if #available(iOS 16.0, *) { form }
        else { form.frame(height: measuredHeight) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PPPetSheetHeader(title: group.title, primaryTitle: PPPetLang("Done"),
                             onCancel: { if draft == initial { dismiss() } else { showDiscard = true } },
                             onDone: apply)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: group.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(Color.ppAccentText)
                            .frame(width: 44, height: 44)
                            .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityHidden(true)
                        Label(PPPetLang("passport_owner_reported"), systemImage: "lock.shield")
                            .font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14))
                    engine
                    if group.fields.contains(where: { $0.id == "nextCheckup" }) {
                        Text(PPPetLang("passport_future_checkup")).font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .font(PPPetProfileFont.body())
        .sheet(item: $selectionField) { field in
            picker(field)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .confirmationDialog(PPPetLang("passport_discard"), isPresented: $showDiscard, titleVisibility: .visible) {
            Button(PPPetLang("passport_discard_action"), role: .destructive) { dismiss() }
            Button(PPPetLang("passport_keep_editing"), role: .cancel) {}
        }
        .alert(PPPetLang("passport_invalid_weight"), isPresented: $invalidWeight) {
            Button(PPPetLang("Done"), role: .cancel) {}
        }
        .interactiveDismissDisabled(draft != initial)
        .tint(.ppAccentText)
    }

    @ViewBuilder private func picker(_ field: PPCompanionPassportField) -> some View {
        switch field.kind {
        case let .choice(options):
            VStack(spacing: 0) {
                PPPetSheetHeader(title: field.title, primaryTitle: PPPetLang("Done"),
                                 onCancel: { selectionField = nil }, onDone: { selectionField = nil })
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach([""] + options, id: \.self) { option in
                            let selected = (draft[field.id] ?? "") == option
                            Button {
                                draft[field.id] = option
                                selectionField = nil
                            } label: {
                                HStack {
                                    Text(option.isEmpty ? PPPetLang("passport_no_data") : PPPetLang("passport_choice_" + option))
                                        .font(PPPetProfileFont.body()).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                                }
                                .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextPrimary)
                                .padding(12).frame(minHeight: 48)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
                }
            }.background(Color.ppBackground.ignoresSafeArea())
        case .date, .futureDate:
            let maxDate: Date? = {
                if case .futureDate = field.kind { return nil }
                return Date()
            }()
            PPPetDateComposer(title: field.title, initial: PPCompanionPassportDate.date(draft[field.id]) ?? Date(),
                              maximum: maxDate, onCancel: { selectionField = nil },
                              onApply: {
                                  draft[field.id] = PPCompanionPassportDate.formatter().string(from: $0)
                                  selectionField = nil
                              }, onClear: {
                                  draft.removeValue(forKey: field.id)
                                  selectionField = nil
                              })
        default: EmptyView()
        }
    }

    private func apply() {
        if group.fields.contains(where: { $0.id == "weightKg" }),
           let raw = draft["weightKg"], !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).map { ch in
                ch.wholeNumberValue.map(String.init) ?? (ch == "٫" || ch == "," ? "." : String(ch))
            }.joined()
            guard let value = Double(normalized), value.isFinite, value > 0, value <= 10_000 else {
                invalidWeight = true; return
            }
            draft["weightKg"] = String(value)
        }
        let clean = draft.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.value.isEmpty }
        onApply(clean)
    }
}

private struct PPPassportGuidedSheet: View {
    let initial: [String: String]
    let onApply: ([String: String]) -> Void
    private let groups = PPCompanionPassportGroup.guidedGroups
    @State private var draft: [String: String]
    @State private var step = 0
    @State private var height: CGFloat = 600
    @State private var selectionField: PPCompanionPassportField?
    @State private var discard = false
    @Environment(\.dismiss) private var dismiss

    init(initial: [String: String], onApply: @escaping ([String: String]) -> Void) {
        self.initial = initial
        self.onApply = onApply
        _draft = State(initialValue: initial)
    }

    private var group: PPCompanionPassportGroup { groups[step] }
    private var stepLabel: String {
        String(format: PPPetLang("passport_guided_step"), step + 1, groups.count)
    }
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button(PPPetLang("Cancel")) {
                        if draft == initial { dismiss() } else { discard = true }
                    }
                    .font(PPPetProfileFont.headline())
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minHeight: 44)
                    Spacer()
                    Text(stepLabel).font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                Text(PPPetLang("passport_guided_title"))
                    .font(PPPetProfileFont.title()).foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 5) {
                    ForEach(groups.indices, id: \.self) { index in
                        Capsule().fill(index <= step ? Color.ppPrimary : Color.ppSurfaceOverlay)
                            .frame(height: 4)
                    }
                }.accessibilityHidden(true)
                Label(PPPetLang("passport_owner_reported"), systemImage: "lock.shield")
                    .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            Image(systemName: group.symbol)
                                .font(.system(size: 23, weight: .semibold))
                                .foregroundStyle(Color.ppAccentText)
                                .frame(width: 48, height: 48)
                                .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 14))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.title).font(PPPetProfileFont.title())
                                    .foregroundStyle(Color.ppTextPrimary).accessibilityAddTraits(.isHeader)
                                Text(PPPetLang("passport_guided_optional")).font(PPPetProfileFont.footnote())
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                            Spacer(minLength: 0)
                        }.id("guidedTop")
                        let form = PPPassportGroupForm(group: group, draft: $draft, height: $height,
                                                      selectionOnly: true, onPick: { selectionField = $0 })
                        if #available(iOS 16.0, *) { form.id(group.id) }
                        else { form.frame(height: height).id(group.id) }
                        if group.id == "preventive" {
                            Text(PPPetLang("passport_future_checkup"))
                                .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    .padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
                }
                .onChange(of: step) { _ in proxy.scrollTo("guidedTop", anchor: .top) }
            }
            HStack(spacing: 12) {
                if step > 0 {
                    Button { step -= 1 } label: {
                        Text(PPPetLang("passport_guided_back"))
                            .font(PPPetProfileFont.headline())
                            .foregroundStyle(Color.ppAccentText)
                            .frame(minWidth: 78, minHeight: 52)
                            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 15))
                    }.buttonStyle(PPPetProfilePressStyle())
                }
                Button(action: advance) {
                    HStack {
                        Spacer(minLength: 0)
                        Text(PPPetLang(step == groups.count - 1 ? "passport_guided_finish" : "passport_guided_next"))
                            .font(PPPetProfileFont.headline())
                        Spacer(minLength: 0)
                        Image(systemName: step == groups.count - 1 ? "checkmark" : "chevron.forward")
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Color.white).padding(.horizontal, 18)
                    .frame(minHeight: 52)
                    .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(PPPetProfilePressStyle())
                .accessibilityIdentifier("petPassport.guided.next")
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(Color.ppBackground)
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .sheet(item: $selectionField) { field in
            picker(field)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .confirmationDialog(PPPetLang("passport_guided_discard"), isPresented: $discard, titleVisibility: .visible) {
            Button(PPPetLang("passport_discard_action"), role: .destructive) { dismiss() }
            Button(PPPetLang("passport_keep_editing"), role: .cancel) {}
        }
        .interactiveDismissDisabled(draft != initial)
        .tint(.ppAccentText)
    }

    private func advance() {
        if step < groups.count - 1 { step += 1 }
        else { onApply(draft) }
    }

    @ViewBuilder private func picker(_ field: PPCompanionPassportField) -> some View {
        switch field.kind {
        case .date, .futureDate:
            let maximum: Date? = { if case .futureDate = field.kind { return nil }; return Date() }()
            PPPetDateComposer(title: field.title, initial: PPCompanionPassportDate.date(draft[field.id]) ?? Date(),
                              maximum: maximum, onCancel: { selectionField = nil },
                              onApply: { draft[field.id] = PPCompanionPassportDate.formatter().string(from: $0); selectionField = nil },
                              onClear: { draft.removeValue(forKey: field.id); selectionField = nil })
        default:
            PPPassportGuidedChoices(field: field, current: draft[field.id] ?? "") { value in
                if value.isEmpty { draft.removeValue(forKey: field.id) }
                else { draft[field.id] = value }
                selectionField = nil
            } onCancel: { selectionField = nil }
        }
    }
}

private struct PPPassportGuidedChoices: View {
    let field: PPCompanionPassportField
    let current: String
    let onSelect: (String) -> Void
    let onCancel: () -> Void
    @State private var pasteError = false
    @State private var pasted: String?
    private var isExactReference: Bool { ["microchip", "tag", "registration", "passportReference"].contains(field.id) }
    private var isRawChoice: Bool { if case .choice = field.kind { return true }; return false }
    private var supportsMultiple: Bool {
        ["foodType", "dietRestrictions", "foodSensitivities", "temperament", "specialNeeds", "parasitePrevention", "careNotes"].contains(field.id)
    }
    @State private var selected: [String] = []
    @State private var modified = false
    private var options: [(String, String)] {
        if case let .choice(values) = field.kind {
            return values.map { ($0, PPPetLang("passport_choice_" + $0)) }
        }
        if field.id == "feedingQuantity" {
            let quantities = [5, 10, 15, 20, 25, 30, 40, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 750, 1000]
            return quantities.map { ("\($0) g", "\($0) " + PPPetLang("passport_guided_unit_g")) }
                + [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4].map { ("\($0) cup", "\($0) " + PPPetLang("passport_guided_unit_cup")) }
        }
        if field.id == "height" {
            return stride(from: 10, through: 200, by: 5).map { ("\($0) cm", "\($0) " + PPPetLang("passport_guided_unit_cm")) }
        }
        return optionKeys.map {
            let label = PPPetLang("passport_guided_option_" + $0)
            return (label, label)
        }
    }
    private var optionKeys: [String] {
        switch field.id {
        case "microchip", "tag", "registration", "passportReference": return []
        case "foodType": return ["dry", "wet", "mixed", "fresh", "seeds", "pellets", "hay", "insects", "live_frozen", "not_known"]
        case "foodBrand": return ["no_brand", "not_known"]
        case "dietRestrictions": return ["none_known", "vet_diet", "limited_ingredient", "grain_free", "not_known"]
        case "foodSensitivities": return ["none_known", "chicken", "beef", "fish", "dairy", "egg", "not_known"]
        case "feedingSchedule": return ["once", "twice", "three", "frequent", "free_feed", "variable"]
        case "temperament": return ["calm", "playful", "shy", "friendly", "reactive", "independent", "not_assessed"]
        case "animalCompatibility": return ["compatible", "gradual", "separate", "not_assessed"]
        case "training": return ["untrained", "basic", "in_progress", "advanced", "not_applicable"]
        case "specialNeeds": return ["none_known", "mobility", "sensory", "behavior", "diet_support", "medical_support", "not_known"]
        case "parasitePrevention": return ["topical", "oral", "collar", "vet_plan", "not_current", "not_known"]
        case "careNotes": return ["routine_monitor", "follow_up", "home_care", "not_known"]
        case "habitat": return ["cage", "aviary", "terrarium", "aquarium", "stable", "indoor_space", "outdoor_enclosure", "not_applicable"]
        case "temperature": return ["controlled", "ambient", "range_vet", "not_applicable", "not_known"]
        case "humidity": return ["controlled", "ambient", "range_vet", "not_applicable", "not_known"]
        case "uvb": return ["uvb_present", "uvb_absent", "range_vet", "not_applicable", "not_known"]
        case "flightStatus": return ["flighted", "limited_flight", "flight_training", "non_flighted", "not_applicable"]
        case "discipline": return ["companion", "leisure", "sport", "working", "not_applicable"]
        case "farrier": return ["regular_farrier", "farrier_due", "not_applicable", "not_known"]
        default: return []
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            PPPetSheetHeader(title: field.title, primaryTitle: PPPetLang("Done"), onCancel: onCancel,
                             onDone: { if supportsMultiple && modified { onSelect(selected.joined(separator: " · ")) } else { onCancel() } })
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if supportsMultiple {
                        Text(PPPetLang("passport_guided_multi_hint")).font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    if !current.isEmpty {
                        choiceRow(PPPetLang("passport_guided_keep") + ": " + (isRawChoice ? PPPetLang("passport_choice_" + current) : current), selected: !modified) { onCancel() }
                    }
                    choiceRow(PPPetLang("passport_guided_clear"), selected: current.isEmpty) { onSelect("") }
                    ForEach(options.indices, id: \.self) { index in
                        let option = options[index]
                        choiceRow(option.1, selected: supportsMultiple ? selected.contains(option.0) : current == option.0) {
                            if supportsMultiple {
                                modified = true
                                if let index = selected.firstIndex(of: option.0) { selected.remove(at: index) }
                                else { selected.append(option.0) }
                            } else { onSelect(option.0) }
                        }
                    }
                    if !isRawChoice {
                        Text(PPPetLang(isExactReference ? "passport_guided_reference_hint" : "passport_guided_paste_hint"))
                            .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        choiceRow(PPPetLang("passport_guided_paste"), selected: false) {
                            guard let value = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                                  !value.isEmpty, value.count <= 800 else { pasteError = true; return }
                            pasted = value
                        }
                        if let pasted {
                            choiceRow(pasted, selected: false) { onSelect(pasted) }
                        }
                    }
                }.padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .onAppear { selected = current.components(separatedBy: " · ").filter { !$0.isEmpty && options.map { $0.0 }.contains($0) } }
        .alert(PPPetLang("passport_guided_paste_error"), isPresented: $pasteError) {
            Button(PPPetLang("Done"), role: .cancel) {}
        }
    }
    private func choiceRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title).font(PPPetProfileFont.body()).fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .padding(12).frame(minHeight: 48)
            .background(selected ? Color.ppSoftRose : Color.ppSurface, in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(PPPetProfilePressStyle())
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct PPCompanionPassportConnections: View {
    @ObservedObject var store: PPPetProfileEditorStore
    private let routes: [(String, String)] = [("lens","camera.viewfinder"),("marketplace","bag"),("care","heart.text.square"),("vets","stethoscope"),("reminders","bell"),("nova","sparkles")]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PPPetLang("passport_connections"))
                .font(PPPetProfileFont.title()).accessibilityAddTraits(.isHeader)
            Text(PPPetLang("passport_connections_hint"))
                .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
            Text(PPPetLang("passport_saved_identity_hint"))
                .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
            VStack(spacing: 0) {
                ForEach(routes, id: \.0) { route in
                    if route.0 != "lens" || lensAvailable {
                        Button {
                            store.onPassportDestination(route.0)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: route.1).foregroundStyle(Color.ppAccentText).frame(width: 32)
                                Text(PPPetLang("passport_" + route.0)).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
                                Spacer()
                                Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(Color.ppTextSecondary)
                            }
                            .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
                        }
                        .buttonStyle(PPPetProfilePressStyle())
                        .accessibilityIdentifier("petPassport.destination." + route.0)
                    }
                }
            }
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
        }
    }
    private var lensAvailable: Bool {
        if #available(iOS 16.0, *) { return true }
        return false
    }
}


// MARK: - Private, independently persisted care records
// Owners can edit their own records. Verified records have a different server-owned collection.
private enum PPCompanionCareKind: String, CaseIterable, Identifiable {
    case weight, vaccination, medication, medical, preventive, document
    var id: String { rawValue }
    var title: String { PPPetLang("passport_record_" + rawValue) }
    var symbol: String {
        switch self {
        case .weight: return "scalemass"
        case .vaccination: return "syringe"
        case .medication: return "pills"
        case .medical: return "stethoscope"
        case .preventive: return "cross.case"
        case .document: return "doc.text"
        }
    }
}

private struct PPCompanionCareRecord: Identifiable, Equatable {
    let id: String
    let kind: PPCompanionCareKind
    let title: String
    let date: Date
    let value: String
    let notes: String
    let verifiedIssuer: String?
    let updatedAt: Timestamp?

    init?(document: QueryDocumentSnapshot, verified: Bool) {
        let data = document.data()
        guard let kindValue = data["kind"] as? String,
              let kind = PPCompanionCareKind(rawValue: kindValue),
              let title = data["title"] as? String, !title.isEmpty,
              let date = (data["occurredAt"] as? Timestamp)?.dateValue() else { return nil }
        if verified {
            guard let issuer = data["issuerName"] as? String, !issuer.isEmpty,
                  data["verifiedAt"] is Timestamp else { return nil }
            verifiedIssuer = issuer
        } else {
            verifiedIssuer = nil
        }
        id = document.documentID
        self.kind = kind
        self.title = title
        self.date = date
        value = data["value"] as? String ?? ""
        notes = data["notes"] as? String ?? ""
        updatedAt = data["updatedAt"] as? Timestamp
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.kind == rhs.kind && lhs.title == rhs.title &&
        lhs.date == rhs.date && lhs.value == rhs.value && lhs.notes == rhs.notes &&
        lhs.verifiedIssuer == rhs.verifiedIssuer && lhs.updatedAt == rhs.updatedAt
    }
}

@MainActor
private final class PPCompanionCareJournalStore: ObservableObject {
    @Published private(set) var records: [PPCompanionCareRecord] = []
    @Published private(set) var verified: [PPCompanionCareRecord] = []
    @Published private(set) var loading = false
    @Published private(set) var verifiedLoading = false
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    @Published private(set) var verifiedFailed = false
    @Published private(set) var sessionValid = true
    private let ownerUID: String
    private let petID: String
    private var generation = 0
    private var authHandle: AuthStateDidChangeListenerHandle?

    init(ownerUID: String, petID: String) {
        self.ownerUID = ownerUID
        self.petID = petID
        sessionValid = !ownerUID.isEmpty && Auth.auth().currentUser?.uid == ownerUID
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                guard let self else { return }
                if user?.uid != self.ownerUID {
                    self.sessionValid = false
                    self.generation += 1
                    self.records = []
                    self.verified = []
                    self.loading = false
                    self.verifiedLoading = false
                    self.busy = false
                }
            }
        }
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
    }

    private var canAccess: Bool {
        sessionValid && !petID.isEmpty && Auth.auth().currentUser?.uid == ownerUID
    }

    private var profileRef: DocumentReference {
        Firestore.firestore().collection("UsersCol").document(ownerUID).collection("petProfiles").document(petID)
    }

    func reload(force: Bool = false) {
        guard canAccess, (!loading || force), !busy else { return }
        loading = true; verifiedLoading = true; failed = false; verifiedFailed = false
        generation += 1
        let request = generation
        profileRef.collection("ownerCareRecords").order(by: "occurredAt", descending: true).limit(to: 100)
            .getDocuments(source: .server) { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self, self.canAccess, self.generation == request else { return }
                    self.loading = false
                    self.failed = error != nil
                    if let snapshot {
                        self.records = snapshot.documents.compactMap { PPCompanionCareRecord(document: $0, verified: false) }
                    }
                }
            }
        profileRef.collection("verifiedCareRecords").order(by: "occurredAt", descending: true).limit(to: 100)
            .getDocuments(source: .server) { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self, self.canAccess, self.generation == request else { return }
                    self.verifiedLoading = false
                    self.verifiedFailed = error != nil
                    if let snapshot {
                        self.verified = snapshot.documents.compactMap { PPCompanionCareRecord(document: $0, verified: true) }
                    }
                }
            }
    }

    func save(record: PPCompanionCareRecord?, kind: PPCompanionCareKind,
              title: String, date: Date, value: String, notes: String, completion: @escaping (Bool) -> Void) {
        guard canAccess, !busy, !loading, record?.verifiedIssuer == nil else { completion(false); return }
        busy = true
        let id = record?.id ?? UUID().uuidString
        let ref = profileRef.collection("ownerCareRecords").document(id)
        let payload: [String: Any] = [
            "recordID": id, "kind": kind.rawValue, "title": title, "occurredAt": Timestamp(date: date),
            "value": value, "notes": notes, "updatedAt": FieldValue.serverTimestamp()
        ]
        // Compare the last server revision before mutating, so another device's edits are not lost.
        Firestore.firestore().runTransaction({ transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(ref)
                if let record {
                    guard snapshot.exists, let updated = snapshot.data()?["updatedAt"] as? Timestamp,
                          updated == record.updatedAt else {
                        errorPointer?.pointee = NSError(domain: "PPCompanionCareJournal", code: 409)
                        return nil
                    }
                } else if snapshot.exists {
                    errorPointer?.pointee = NSError(domain: "PPCompanionCareJournal", code: 409)
                    return nil
                }
                transaction.setData(payload, forDocument: ref)
                return true
            } catch let error as NSError {
                errorPointer?.pointee = error
                return nil
            }
        }) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { completion(false); return }
                self.busy = false
                guard self.canAccess, error == nil else { completion(false); return }
                completion(true)
                self.reload()
            }
        }
    }

    func delete(_ record: PPCompanionCareRecord, completion: @escaping (Bool) -> Void) {
        guard canAccess, !busy, !loading, record.verifiedIssuer == nil else { completion(false); return }
        busy = true
        let ref = profileRef.collection("ownerCareRecords").document(record.id)
        Firestore.firestore().runTransaction({ transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(ref)
                guard snapshot.exists, let updated = snapshot.data()?["updatedAt"] as? Timestamp,
                      updated == record.updatedAt else {
                    errorPointer?.pointee = NSError(domain: "PPCompanionCareJournal", code: 409)
                    return nil
                }
                transaction.deleteDocument(ref)
                return true
            } catch let error as NSError {
                errorPointer?.pointee = error
                return nil
            }
        }) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { completion(false); return }
                self.busy = false
                guard self.canAccess, error == nil else { completion(false); return }
                completion(true); self.reload()
            }
        }
    }
}

private struct PPCompanionCareJournalEntry: View {
    @ObservedObject var store: PPPetProfileEditorStore
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 21, weight: .medium)).foregroundStyle(Color.ppCareAccent)
                    .frame(width: 44, height: 44).background(Color.ppCareAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(PPPetLang("passport_journal_title")).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
                    Text(PPPetLang("passport_journal_hint")).font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundStyle(Color.ppTextSecondary).accessibilityHidden(true)
            }
            .padding(16).frame(minHeight: 64)
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
        }
        .buttonStyle(PPPetProfilePressStyle())
        .disabled(store.passportOwnerUID.isEmpty || store.passportPetID.isEmpty)
        .accessibilityIdentifier("petPassport.journal")
        .sheet(isPresented: $showing) {
            PPCompanionCareJournalView(ownerUID: store.passportOwnerUID, petID: store.passportPetID)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .onChange(of: store.passportOwnerUID) { value in if value.isEmpty { showing = false } }
    }
}

private struct PPCompanionRecordEditTarget: Identifiable {
    let id = UUID()
    var record: PPCompanionCareRecord?
}

private struct PPCompanionCareJournalView: View {
    @StateObject private var journal: PPCompanionCareJournalStore
    @State private var editTarget: PPCompanionRecordEditTarget?
    @State private var deletion: PPCompanionCareRecord?
    @State private var error = false
    @Environment(\.dismiss) private var dismiss

    init(ownerUID: String, petID: String) {
        _journal = StateObject(wrappedValue: PPCompanionCareJournalStore(ownerUID: ownerUID, petID: petID))
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                journalHeader
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(PPPetLang("passport_journal_hint"))
                            .font(PPPetProfileFont.body()).foregroundStyle(Color.ppTextSecondary)
                        sectionTitle("passport_owner_records", symbol: "person.crop.circle")
                        if journal.loading {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if journal.failed {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(PPPetLang("passport_record_error"))
                                    .font(PPPetProfileFont.body())
                                    .foregroundStyle(Color.ppTextSecondary)
                                Button(PPPetLang("passport_retry")) { journal.reload() }
                                    .font(PPPetProfileFont.headline())
                                    .foregroundStyle(Color.ppAccentText)
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 40)
                                    .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .ppPetSurface(radius: 14, tint: .ppSurface, elevation: false)
                        } else if journal.records.isEmpty {
                            journalEmpty("passport_no_data", symbol: "book.closed")
                        }
                        ForEach(journal.records) { record in
                            HStack(spacing: 8) {
                                Button { editTarget = .init(record: record) } label: { recordRow(record) }
                                    .buttonStyle(PPPetProfilePressStyle())
                                Button(role: .destructive) { deletion = record } label: {
                                    Image(systemName: "trash").foregroundStyle(Color.ppError).frame(width: 44, height: 44)
                                }
                                .accessibilityLabel(PPPetLang("Delete"))
                                .buttonStyle(PPPetProfilePressStyle())
                            }
                            .ppPetSurface(radius: 14, tint: .ppSurface, elevation: false)
                        }
                        Button {
                            editTarget = .init(record: nil)
                        } label: {
                            Label(PPPetLang("passport_add_record"), systemImage: "plus.circle")
                                .font(PPPetProfileFont.headline()).foregroundStyle(Color.ppAccentText)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .disabled(journal.loading || journal.busy || journal.failed || !journal.sessionValid)
                        .ppPetSurface(radius: 14, tint: .ppSoftRose, elevation: false)

                        Divider()
                        sectionTitle("passport_verified_records", symbol: "checkmark.shield")
                        Text(PPPetLang("passport_verified_hint")).font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                        if journal.verifiedLoading && journal.verified.isEmpty && !journal.verifiedFailed {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if journal.verifiedFailed {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(PPPetLang("passport_record_error"))
                                    .font(PPPetProfileFont.body())
                                    .foregroundStyle(Color.ppTextSecondary)
                                Button(PPPetLang("passport_retry")) { journal.reload() }
                                    .font(PPPetProfileFont.headline())
                                    .foregroundStyle(Color.ppAccentText)
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 40)
                                    .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .ppPetSurface(radius: 14, tint: .ppSurface, elevation: false)
                        } else if journal.verified.isEmpty {
                            journalEmpty("passport_no_verified_records", symbol: "checkmark.shield")
                        }
                        ForEach(journal.verified) { record in
                            recordRow(record).ppPetSurface(radius: 14, tint: .ppSurface, elevation: false)
                        }
                    }
                    .padding(20).frame(maxWidth: 640).frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .background(Color.ppBackground.ignoresSafeArea())
            .navigationBarHidden(true)
            .sheet(item: $editTarget) { target in
                PPCompanionCareRecordEditor(journal: journal, record: target.record) { editTarget = nil }
                    .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                    .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
            }
            .confirmationDialog(PPPetLang("passport_delete_record"), isPresented: Binding(
                get: { deletion != nil }, set: { if !$0 { deletion = nil } }
            ), titleVisibility: .visible) {
                Button(PPPetLang("Delete"), role: .destructive) {
                    guard let record = deletion else { return }
                    deletion = nil
                    journal.delete(record) { success in error = !success }
                }
                Button(PPPetLang("Cancel"), role: .cancel) { deletion = nil }
            }
            .alert(PPPetLang("passport_record_error"), isPresented: $error) {
                Button(PPPetLang("Done"), role: .cancel) { journal.reload() }
            }
        }
        .navigationViewStyle(.stack)
        .tint(.ppAccentText)
        .onAppear { journal.reload() }
        .onChange(of: journal.sessionValid) { value in if !value { editTarget = nil; dismiss() } }
        .interactiveDismissDisabled(journal.busy)
    }

    private var journalHeader: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Text(PPPetLang("Done"))
                    .font(PPPetProfileFont.headline())
                    .foregroundStyle(Color.ppAccentText)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 16)
                    .frame(minWidth: 56, minHeight: 44)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.ppBorder.opacity(0.75), lineWidth: 0.8)
                    }
            }
            .buttonStyle(PPPetProfilePressStyle())
            .disabled(journal.busy)

            Spacer(minLength: 0)

            Text(PPPetLang("passport_journal_title"))
                .font(PPPetProfileFont.title())
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            Button { journal.reload() } label: {
                Group {
                    if journal.loading {
                        ProgressView()
                            .tint(Color.ppAccentText)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.ppAccentText)
                    }
                }
                .frame(width: 44, height: 44)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.ppBorder.opacity(0.75), lineWidth: 0.8)
                }
            }
            .buttonStyle(PPPetProfilePressStyle())
            .disabled(journal.busy || journal.loading)
            .accessibilityLabel(PPPetLang("passport_retry"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(Color.ppBackground)
    }

    private func journalEmpty(_ key: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(width: 40, height: 40)
                .background(Color.ppSurfaceOverlay, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            Text(PPPetLang(key))
                .font(PPPetProfileFont.body())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ppPetSurface(radius: 14, tint: .ppSurface, elevation: false)
    }

    private func sectionTitle(_ key: String, symbol: String) -> some View {
        Label(PPPetLang(key), systemImage: symbol)
            .font(PPPetProfileFont.title()).foregroundStyle(Color.ppTextPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private func recordRow(_ record: PPCompanionCareRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: record.kind.symbol).foregroundStyle(Color.ppCareAccent)
                .frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.title).font(PPPetProfileFont.headline()).foregroundStyle(Color.ppTextPrimary)
                Text(record.kind.title + " · " + PPPetDateText(record.date))
                    .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppTextSecondary)
                if !record.value.isEmpty { Text(record.value).font(PPPetProfileFont.body()) }
                if !record.notes.isEmpty { Text(record.notes).font(PPPetProfileFont.body()).foregroundStyle(Color.ppTextSecondary) }
                if let issuer = record.verifiedIssuer {
                    Label(issuer, systemImage: "checkmark.shield")
                        .font(PPPetProfileFont.footnote()).foregroundStyle(Color.ppCareAccent)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// The journal shares the profile editor's real UIKit form engine and font tokens.
private struct PPCompanionCareRecordForm: UIViewRepresentable {
    @Binding var kind: PPCompanionCareKind
    @Binding var title: String
    @Binding var date: Date
    @Binding var value: String
    @Binding var notes: String
    @Binding var measuredHeight: CGFloat
    let enabled: Bool
    let onKind: () -> Void
    let onDate: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    final class Coordinator {
        var parent: PPCompanionCareRecordForm
        var structureKey = ""
        var enabled: Bool?
        init(_ parent: PPCompanionCareRecordForm) { self.parent = parent }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private var structureKey: String {
        "\(kind.rawValue)-\(scheme)-\(contrast)-\(typeSize)-\(direction)"
    }

    private func style() -> PPFormStyle {
        let style = PPPetEditorFormStyleFactory.detailsStyle(colorScheme: scheme, contrast: contrast)
        style.minimumTextViewFieldHeight = typeSize.isAccessibilitySize ? 112 : 76
        return style
    }

    func makeUIView(context: Context) -> PPFormEngineHostContainerView {
        let container = PPFormEngineHostContainerView(formView: PPFormEngineView(style: style()))
        connect(container, coordinator: context.coordinator)
        rebuild(container.formView, coordinator: context.coordinator)
        return container
    }

    func updateUIView(_ container: PPFormEngineHostContainerView, context: Context) {
        let coordinator = context.coordinator
        connect(container, coordinator: coordinator)
        let form = container.formView
        if coordinator.structureKey != structureKey {
            form.endEditing(true)
            form.style = style()
            rebuild(form, coordinator: coordinator)
            container.refreshHeight()
        } else {
            for (id, text) in [("kind", kind.title), ("title", title), ("date", PPPetDateText(date)), ("value", value), ("notes", notes)] {
                let row = form.row(forIdentifier: id)
                guard row?.textField?.markedTextRange == nil, row?.textView?.markedTextRange == nil else { continue }
                if form.value(forIdentifier: id) != text {
                    form.setValue(text, forIdentifier: id)
                }
                row?.pickerButton?.accessibilityValue = text
            }
            if coordinator.enabled != enabled {
                coordinator.enabled = enabled
                for field in form.fields { form.setFieldEnabled(enabled, identifier: field.identifier) }
            }
        }
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PPFormEngineHostContainerView, context: Context) -> CGSize? {
        guard let width = proposal.width ?? (uiView.bounds.width > 0 ? uiView.bounds.width : nil), width > 0 else { return nil }
        return CGSize(width: width, height: uiView.fittingHeight(forWidth: width))
    }

    private func connect(_ container: PPFormEngineHostContainerView, coordinator: Coordinator) {
        coordinator.parent = self
        container.onHeightChange = { [weak coordinator] height in
            guard let coordinator, abs(coordinator.parent.measuredHeight - height) > 0.5 else { return }
            coordinator.parent.measuredHeight = height
        }
    }

    private func rebuild(_ form: PPFormEngineView, coordinator: Coordinator) {
        coordinator.structureKey = structureKey
        coordinator.enabled = enabled
        let kindField = PPFormFieldConfig.field(withIdentifier: "kind", title: PPPetLang("passport_record_kind"), placeholder: "", inputType: .picker)
        kindField.value = kind.title
        kindField.pickerTapBlock = { [weak coordinator, weak form] _, _ in
            form?.endEditing(true)
            coordinator?.parent.onKind()
        }
        let titleField = PPFormFieldConfig.field(withIdentifier: "title", title: PPPetLang("passport_record_title"), placeholder: PPPetLang("passport_record_title"), inputType: .text)
        titleField.value = title
        titleField.required = true
        titleField.textChangeBlock = { [weak coordinator] _, text in coordinator?.parent.title = text }
        let dateField = PPFormFieldConfig.field(withIdentifier: "date", title: PPPetLang("passport_record_date"), placeholder: "", inputType: .picker)
        dateField.value = PPPetDateText(date)
        dateField.pickerTapBlock = { [weak coordinator, weak form] _, _ in
            form?.endEditing(true)
            coordinator?.parent.onDate()
        }
        let valueLabel = PPPetLang(kind == .weight ? "passport_field_weightKg" : "passport_record_value")
        let valueField = PPFormFieldConfig.field(withIdentifier: "value", title: valueLabel, placeholder: valueLabel, inputType: kind == .weight ? .number : .text)
        valueField.value = value
        if kind == .weight { valueField.keyboardType = .decimalPad }
        valueField.textChangeBlock = { [weak coordinator] _, text in coordinator?.parent.value = text }
        let notesField = PPFormFieldConfig.field(withIdentifier: "notes", title: PPPetLang("passport_record_notes"), placeholder: PPPetLang("passport_record_notes"), inputType: .textView)
        notesField.value = notes
        notesField.textChangeBlock = { [weak coordinator] _, text in coordinator?.parent.notes = text }
        form.validatesOnChange = false
        form.setFields([kindField, titleField, dateField, valueField, notesField])
        for field in form.fields {
            guard let row = form.row(forIdentifier: field.identifier) else { continue }
            row.titleLabel.numberOfLines = 0
            row.titleLabel.adjustsFontForContentSizeCategory = true
            row.titleLabel.isAccessibilityElement = false
            row.textField?.adjustsFontForContentSizeCategory = true
            row.textView?.adjustsFontForContentSizeCategory = true
            if let button = row.pickerButton {
                row.textField?.isAccessibilityElement = false
                button.accessibilityLabel = field.title
                button.accessibilityValue = field.value
                button.accessibilityIdentifier = "careRecord." + field.identifier
            } else {
                row.textField?.accessibilityLabel = field.title
                row.textField?.accessibilityIdentifier = "careRecord." + field.identifier
                row.textView?.accessibilityLabel = field.title
                row.textView?.accessibilityIdentifier = "careRecord." + field.identifier
            }
            form.setFieldEnabled(enabled, identifier: field.identifier)
        }
    }
}

private struct PPCompanionCareRecordEditor: View {
    @ObservedObject var journal: PPCompanionCareJournalStore
    let record: PPCompanionCareRecord?
    let onClose: () -> Void
    @State private var kind: PPCompanionCareKind
    @State private var title: String
    @State private var date: Date
    @State private var value: String
    @State private var notes: String
    @State private var error = false
    @State private var discard = false

    init(journal: PPCompanionCareJournalStore, record: PPCompanionCareRecord?, onClose: @escaping () -> Void) {
        self.journal = journal; self.record = record; self.onClose = onClose
        _kind = State(initialValue: record?.kind ?? .weight)
        _title = State(initialValue: record?.title ?? "")
        _date = State(initialValue: record?.date ?? Date())
        _value = State(initialValue: record?.value ?? "")
        _notes = State(initialValue: record?.notes ?? "")
    }

    private var dirty: Bool {
        kind != (record?.kind ?? .weight) || title != (record?.title ?? "") ||
        value != (record?.value ?? "") || notes != (record?.notes ?? "") ||
        (record.map { !Calendar.current.isDate($0.date, inSameDayAs: date) } ?? !Calendar.current.isDateInToday(date))
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var measuredHeight: CGFloat = 620
    @State private var activePicker: PickerTarget?

    private enum PickerTarget: String, Identifiable {
        case kind, date
        var id: String { rawValue }
    }

    private var canSave: Bool {
        !journal.busy && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var editorTitle: some View {
        Text(PPPetLang(record == nil ? "passport_add_record" : "passport_edit_record"))
            .font(PPPetProfileFont.headline())
            .foregroundStyle(Color.ppTextPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func headerButton(_ key: String, primary: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(PPPetLang(key))
                .font(PPPetProfileFont.headline())
                .foregroundStyle(primary && enabled ? Color.white : enabled ? Color.ppAccentText : Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minWidth: 68, minHeight: 44)
                .background(primary && enabled ? Color.ppPrimary : Color.ppSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder.opacity(0.6), lineWidth: 0.8)
                        .allowsHitTesting(false)
                }
        }
        .buttonStyle(PPPetProfilePressStyle())
        .disabled(!enabled)
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                headerButton("Cancel", primary: false, enabled: !journal.busy) {
                    if dirty { discard = true } else { onClose() }
                }
                .accessibilityIdentifier("careRecord.cancel")
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize { editorTitle }
                Spacer(minLength: 0)
                headerButton(journal.busy ? "please_wait" : "Save", primary: true, enabled: canSave, action: save)
                    .accessibilityIdentifier("careRecord.save")
            }
            if typeSize.isAccessibilitySize { editorTitle }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color.ppBackground)
    }

    @ViewBuilder private var recordForm: some View {
        let form = PPCompanionCareRecordForm(
            kind: $kind, title: $title, date: $date, value: $value, notes: $notes,
            measuredHeight: $measuredHeight, enabled: !journal.busy,
            onKind: { activePicker = .kind }, onDate: { activePicker = .date }
        )
        if #available(iOS 16.0, *) { form }
        else { form.frame(height: measuredHeight) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(PPPetLang("passport_owner_reported"), systemImage: "person.crop.circle")
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    recordForm
                    if kind == .document {
                        Text(PPPetLang("passport_document_reference_only"))
                            .font(PPPetProfileFont.footnote())
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .font(PPPetProfileFont.body())
        .sheet(item: $activePicker) { target in
            pickerSheet(target)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .alert(PPPetLang("passport_record_error"), isPresented: $error) {
            Button(PPPetLang("Done"), role: .cancel) {}
        }
        .confirmationDialog(PPPetLang("passport_discard"), isPresented: $discard, titleVisibility: .visible) {
            Button(PPPetLang("passport_discard_action"), role: .destructive) { onClose() }
            Button(PPPetLang("passport_keep_editing"), role: .cancel) {}
        }
        .interactiveDismissDisabled(dirty || journal.busy)
        .tint(.ppAccentText)
        .onChange(of: journal.sessionValid) { valid in
            if !valid { activePicker = nil; onClose() }
        }
    }

    @ViewBuilder private func pickerSheet(_ target: PickerTarget) -> some View {
        if target == .date {
            PPPetDateComposer(title: PPPetLang("passport_record_date"), initial: date, maximum: Date(),
                              onCancel: { activePicker = nil },
                              onApply: { date = $0; activePicker = nil })
        } else {
        VStack(spacing: 12) {
            HStack {
                Text(PPPetLang(target == .kind ? "passport_record_kind" : "passport_record_date"))
                    .font(PPPetProfileFont.title())
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                headerButton("Done", primary: false, enabled: true) { activePicker = nil }
            }
            ScrollView {
                VStack(spacing: 8) {
                    if target == .kind {
                        ForEach(PPCompanionCareKind.allCases) { option in
                            Button {
                                kind = option
                                activePicker = nil
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: option.symbol).accessibilityHidden(true)
                                    Text(option.title).font(PPPetProfileFont.body())
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    if kind == option { Image(systemName: "checkmark").accessibilityHidden(true) }
                                }
                                .foregroundStyle(kind == option ? Color.ppAccentText : Color.ppTextPrimary)
                                .padding(14)
                                .frame(minHeight: 48)
                                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(PPPetProfilePressStyle())
                            .accessibilityAddTraits(kind == option ? .isSelected : [])
                        }
                    } else {
                        EmptyView()
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.ppBackground.ignoresSafeArea())
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, cleanTitle.count <= 120, cleanValue.count <= 160, cleanNotes.count <= 1200 else { error = true; return }
        if kind == .weight {
            let normalized = cleanValue.map { character in
                character.wholeNumberValue.map { String($0) } ?? (character == "٫" || character == "," ? "." : String(character))
            }.joined()
            guard let kg = Double(normalized), kg.isFinite, kg > 0, kg <= 10_000 else { error = true; return }
            cleanValue = String(kg)
        }
        journal.save(record: record, kind: kind, title: cleanTitle, date: date, value: cleanValue, notes: cleanNotes) { success in
            if success { onClose() } else { error = true }
        }
    }
}

// MARK: - Pet Passport folio

private enum PPPetPassportPalette {
    static var upper: Color { .ppSurfaceRaised }
    static var lower: Color { .ppSurface }
    static var edge: Color { .ppSurfaceBorder }
    static var divider: Color { .ppTextSecondary.opacity(0.28) }
    static var primaryText: Color { .ppTextPrimary }
    static var secondaryText: Color { .ppTextSecondary }
    static var ownerBadge: Color { .ppSoftRose }
    static var ownerBadgeText: Color { .ppAccentText }
    static var accent: Color { .ppAccentText }
}

private enum PPPetPassportFont {
    static let petName = Font.custom("Beiruti-Bold", size: 31, relativeTo: .largeTitle)
    static let status = Font.custom("Beiruti-Medium", size: 11, relativeTo: .caption)
    static let taxonomy = Font.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline)
    static let rowLabel = Font.custom("Beiruti-Regular", size: 14, relativeTo: .footnote)
    static let rowValue = Font.custom("Beiruti-Medium", size: 15, relativeTo: .body)
    static let scanTitle = Font.custom("Beiruti-Bold", size: 19, relativeTo: .headline)
    static let scanSubtitle = Font.custom("Beiruti-Regular", size: 14, relativeTo: .subheadline)
}

private struct PPPetPassportDividerYKey: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

private struct PPPetPassportTicketShape: Shape {
    let dividerY: CGFloat?

    func path(in rect: CGRect) -> Path {
        let corner = min(26, min(rect.width, rect.height) * 0.075)
        let notch = min(13, rect.width * 0.035)
        let middle = min(max(rect.minY + (dividerY ?? rect.height / 2), rect.minY + corner + notch), rect.maxY - corner - notch)
        var path = Path()

        path.move(to: CGPoint(x: rect.minX + corner, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + corner),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: middle - notch))
        path.addArc(center: CGPoint(x: rect.maxX, y: middle), radius: notch,
                    startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - corner, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - corner),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: middle + notch))
        path.addArc(center: CGPoint(x: rect.minX, y: middle), radius: notch,
                    startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + corner))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + corner, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

private struct PPPetPassportGrain: View {
    var body: some View {
        Canvas { context, size in
            for index in 0..<220 {
                let x = CGFloat((index * 73 + 19) % 997) / 997 * size.width
                let y = CGFloat((index * 193 + 47) % 991) / 991 * size.height
                let diameter: CGFloat = index.isMultiple(of: 7) ? 1.25 : 0.7
                let dot = CGRect(x: x, y: y, width: diameter, height: diameter)
                let opacity = index.isMultiple(of: 5) ? 0.042 : 0.017
                context.fill(Path(ellipseIn: dot), with: .color(PPPetPassportPalette.accent.opacity(opacity)))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private enum PPPetPassportQRCode {
    private static let cache = NSCache<NSString, UIImage>()
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func image(for petID: String) -> UIImage? {
        let identifier = petID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty, !identifier.contains("/") else { return nil }

        let cacheKey = identifier as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }

        var components = URLComponents()
        components.scheme = "purepets"
        components.host = "passport"
        components.path = "/" + identifier
        guard let url = components.url,
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }

        filter.setValue(Data(url.absoluteString.utf8), forKey: "inputMessage")
        filter.setValue("H", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }

        let scaled = output.transformed(by: CGAffineTransform(scaleX: 9, y: 9))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: cacheKey)
        return image
    }
}

/// The folio reads the same private owner document as the editor. It never
/// persists a second copy, and its care pages reuse the existing journal.
@MainActor
private final class PPPetPassportFolioStore: ObservableObject {
    @Published private(set) var fields: [String: String] = [:]
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published private(set) var failed = false
    @Published private(set) var sessionValid: Bool

    private let ownerUID: String
    private let petID: String
    private var generation = 0
    private var authHandle: AuthStateDidChangeListenerHandle?

    init(ownerUID: String, petID: String) {
        self.ownerUID = ownerUID
        self.petID = petID
        sessionValid = !ownerUID.isEmpty && Auth.auth().currentUser?.uid == ownerUID
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                guard let self, user?.uid != self.ownerUID else { return }
                self.sessionValid = false
                self.generation += 1
                self.fields = [:]
                self.loading = false
                self.loaded = false
                self.failed = false
            }
        }
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
    }

    func reload(force: Bool = false) {
        guard sessionValid, (!loading || force), !petID.isEmpty,
              Auth.auth().currentUser?.uid == ownerUID else { return }
        guard PPPetProfileManager.shared().resolvedUID == ownerUID else {
            loaded = true
            failed = true
            return
        }
        generation += 1
        let request = generation
        loading = true
        failed = false
        PPPetProfileManager.shared().fetchOwnerPassport(forPetID: petID) { [weak self] fields, error in
            DispatchQueue.main.async {
                guard let self, self.sessionValid, self.generation == request,
                      Auth.auth().currentUser?.uid == self.ownerUID else { return }
                self.loading = false
                self.loaded = true
                self.failed = error != nil
                if let fields, error == nil { self.fields = fields }
            }
        }
    }
}

private struct PPPetPassportActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// One rendered item keeps the preview and the activity payload identical.
/// Inputs are deliberately limited to the share allowlist and its provenance.

/// One rendered item keeps the preview and the activity payload identical.
/// Inputs are deliberately limited to the share allowlist and its provenance.
private enum PPPetPassportShareCardRenderer {
    static func render(name: String, species: String?, breed: String?, portrait: UIImage?) -> UIImage {
        let width: CGFloat = 960
        let inset: CGFloat = 64
        let portraitSide: CGFloat = 260
        let gap: CGFloat = 48
        let textWidth = width - inset * 2 - portraitSide - gap
        let rtl = Language.isRTL()
        let alignment: NSTextAlignment = rtl ? .right : .left

        let titleFont = UIFont(name: "Beiruti-Medium", size: 34) ?? .systemFont(ofSize: 34, weight: .medium)
        let nameFont = UIFont(name: "Beiruti-Bold", size: 76) ?? .boldSystemFont(ofSize: 76)
        let bodyFont = UIFont(name: "Beiruti-Regular", size: 42) ?? .systemFont(ofSize: 42)
        let sourceFont = UIFont(name: "Beiruti-Medium", size: 34) ?? .systemFont(ofSize: 34)

        func isolate(_ value: String) -> String { "\u{2068}\(value)\u{2069}" }

        let titleText = NSAttributedString(
            string: PPPetLang("passportTitle"),
            attributes: attributes(font: titleFont, color: .ppTextSecondary, alignment: alignment)
        )
        let nameText = NSAttributedString(
            string: isolate(name),
            attributes: attributes(font: nameFont, color: .ppTextPrimary, alignment: alignment)
        )
        var details: [NSAttributedString] = []
        if let species, !species.isEmpty {
            details.append(NSAttributedString(
                string: PPPetLang("passport_species") + ": " + isolate(species),
                attributes: attributes(font: bodyFont, color: .ppTextPrimary, alignment: alignment)
            ))
        }
        if let breed, !breed.isEmpty {
            details.append(NSAttributedString(
                string: PPPetLang("pet_folio_breed") + ": " + isolate(breed),
                attributes: attributes(font: bodyFont, color: .ppTextPrimary, alignment: alignment)
            ))
        }
        let sourceText = NSAttributedString(
            string: PPPetLang("passport_owner_reported"),
            attributes: attributes(font: sourceFont, color: .ppTextSecondary, alignment: alignment)
        )

        let titleHeight = height(titleText, width: width - inset * 2)
        let nameHeight = height(nameText, width: textWidth)
        let detailHeights = details.map { height($0, width: textWidth) }
        let textBlockHeight = nameHeight + 18 + detailHeights.reduce(0, +) + CGFloat(max(0, details.count - 1)) * 12
        let rowHeight = max(portraitSide, textBlockHeight)
        let accentY = inset + titleHeight + 16
        let rowY = accentY + 24
        let dividerY = rowY + rowHeight + 30
        let sourceHeight = height(sourceText, width: width - inset * 2)
        let sourceY = dividerY + 24
        let cardHeight = sourceY + sourceHeight + inset

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: cardHeight), format: format).image { context in
            UIColor.ppWarmPorcelain.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: cardHeight))

            let outerPath = UIBezierPath(
                roundedRect: CGRect(x: 1, y: 1, width: width - 2, height: cardHeight - 2),
                cornerRadius: 48
            )
            UIColor.ppSurfaceBorder.setStroke()
            outerPath.lineWidth = 2
            outerPath.stroke()

            titleText.draw(in: CGRect(x: inset, y: inset, width: width - inset * 2, height: titleHeight))
            let accentX = rtl ? width - inset - 72 : inset
            let accentPath = UIBezierPath(roundedRect: CGRect(x: accentX, y: accentY, width: 72, height: 6), cornerRadius: 3)
            UIColor.ppPrimary.setFill()
            accentPath.fill()

            let portraitX = rtl ? width - inset - portraitSide : inset
            let portraitY = rowY + (rowHeight - portraitSide) / 2
            let portraitRect = CGRect(x: portraitX, y: portraitY, width: portraitSide, height: portraitSide)
            let portraitPath = UIBezierPath(roundedRect: portraitRect, cornerRadius: 42)
            UIColor.ppSecondarySurface.setFill()
            portraitPath.fill()

            if let portrait, portrait.size.width > 0, portrait.size.height > 0 {
                context.cgContext.saveGState()
                portraitPath.addClip()
                let scale = max(portraitSide / portrait.size.width, portraitSide / portrait.size.height)
                let drawn = CGSize(width: portrait.size.width * scale, height: portrait.size.height * scale)
                portrait.draw(in: CGRect(
                    x: portraitRect.midX - drawn.width / 2,
                    y: portraitRect.midY - drawn.height / 2,
                    width: drawn.width,
                    height: drawn.height
                ))
                context.cgContext.restoreGState()
            } else {
                let symbol = UIImage(systemName: "pawprint.fill")?
                    .withTintColor(.ppPrimary, renderingMode: .alwaysOriginal)
                symbol?.draw(in: portraitRect.insetBy(dx: 92, dy: 92))
            }

            let textX = rtl ? inset : inset + portraitSide + gap
            var textY = rowY + (rowHeight - textBlockHeight) / 2
            nameText.draw(in: CGRect(x: textX, y: textY, width: textWidth, height: nameHeight))
            textY += nameHeight + 18
            for (index, line) in details.enumerated() {
                line.draw(in: CGRect(x: textX, y: textY, width: textWidth, height: detailHeights[index]))
                textY += detailHeights[index] + 12
            }

            UIColor.ppSeparator.setFill()
            context.fill(CGRect(x: inset, y: dividerY, width: width - inset * 2, height: 2))
            sourceText.draw(in: CGRect(x: inset, y: sourceY, width: width - inset * 2, height: sourceHeight))
        }
    }

    private static func attributes(font: UIFont, color: UIColor, alignment: NSTextAlignment) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byWordWrapping
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
    }

    private static func height(_ text: NSAttributedString, width: CGFloat) -> CGFloat {
        ceil(text.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).height) + 8
    }
}

final class PPPetPassportPresentationStore: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoadingPortrait = false
    @Published var refreshEpoch = 0

    init(image: UIImage?) { self.image = image }
}

struct PPPetPassportFolioScreen: View {
    let pet: PPPetProfile
    let ownerUID: String
    @ObservedObject var presentation: PPPetPassportPresentationStore
    let onBack: () -> Void
    let onEdit: () -> Void

    @StateObject private var passport: PPPetPassportFolioStore
    @StateObject private var journal: PPCompanionCareJournalStore
    @State private var page: Page = .identity
    @State private var journalPresented = false
    @State private var sharePresented = false
    @State private var shareItems: [Any] = []
    @State private var shareCard: UIImage?
    @State private var passportDividerY: CGFloat?
    @AccessibilityFocusState private var titleFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Page: Hashable { case identity, care, share }

    init(pet: PPPetProfile, ownerUID: String, presentation: PPPetPassportPresentationStore,
         onBack: @escaping () -> Void, onEdit: @escaping () -> Void) {
        self.pet = pet
        self.ownerUID = ownerUID
        self.presentation = presentation
        self.onBack = onBack
        self.onEdit = onEdit
        _passport = StateObject(wrappedValue: PPPetPassportFolioStore(ownerUID: ownerUID, petID: pet.petID))
        _journal = StateObject(wrappedValue: PPCompanionCareJournalStore(ownerUID: ownerUID, petID: pet.petID))
    }

    private var petName: String {
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? PPPetLang("passport_no_data") : name
    }

    private var hasName: Bool {
        !pet.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var taxonomyText: String? {
        let values = [species, breed].compactMap { $0 }.map { bidiIsolate($0) }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }

    private var shareSummaryText: String {
        var values = [bidiIsolate(petName)]
        if let species { values.append(PPPetLang("passport_species") + ": " + bidiIsolate(species)) }
        if let breed { values.append(PPPetLang("pet_folio_breed") + ": " + bidiIsolate(breed)) }
        return values.joined(separator: " · ")
    }

    private func bidiIsolate(_ value: String) -> String {
        "\u{2068}\(value)\u{2069}"
    }

    private func navigate(to nextPage: Page) {
        guard page != nextPage else { return }
        if reduceMotion {
            page = nextPage
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                page = nextPage
            }
        }
    }

    private var species: String? {
        let value = (pet.categoryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private var breed: String? {
        let value = (pet.breed ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == species ? nil : value
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    switch page {
                    case .identity: identityPage
                    case .care: carePage
                    case .share: sharePage
                    }
                }
                .padding(.horizontal, page == .identity ? 16 : 20)
                .padding(.vertical, page == .identity ? 12 : 20)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomAction }
            .id(page)
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .sheet(isPresented: $journalPresented, onDismiss: { journal.reload(force: true) }) {
            PPCompanionCareJournalView(ownerUID: passportOwnerUID, petID: pet.petID)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        }
        .sheet(isPresented: $sharePresented, onDismiss: { shareItems = [] }) {
            PPPetPassportActivitySheet(items: shareItems)
        }
        .onAppear {
            guard passport.sessionValid, journal.sessionValid else { onBack(); return }
            passport.reload()
            journal.reload()
            titleFocused = true
        }
        .onChange(of: page) { _ in titleFocused = true }
        .onChange(of: presentation.refreshEpoch) { _ in
            passport.reload(force: true)
            journal.reload(force: true)
            if page == .share { refreshShareCard(portrait: presentation.image) }
        }
        .onReceive(presentation.$image) { portrait in
            // @Published emits before the stored value changes. Use the incoming real photo.
            if page == .share { refreshShareCard(portrait: portrait) }
        }
        .onChange(of: passport.sessionValid) { valid in
            if !valid {
                journalPresented = false
                sharePresented = false
                shareItems = []
                shareCard = nil
                onBack()
            }
        }
    }

    // The UIKit host supplies the UID captured when this route opened. The
    // journal never reads another account's private collection after a switch.
    private var passportOwnerUID: String { ownerUID }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                if page == .identity { onBack() } else { navigate(to: .identity) }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 13))
            }
            .accessibilityLabel(PPPetLang("Back"))

            if page == .identity {
                Spacer(minLength: 0)
                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label(PPPetLang("passport_profile_edit"), systemImage: "pencil")
                    }
                    Button {
                        refreshShareCard(portrait: presentation.image)
                        navigate(to: .share)
                    } label: {
                        Label(PPPetLang("passport_folio_share_preview"), systemImage: "square.and.arrow.up")
                    }
                    .disabled(!hasName)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 13))
                }
                .accessibilityLabel(PPPetLang("passport_folio_more_actions", fallback: "More passport actions"))
                .disabled(!passport.sessionValid)
            } else {
                Spacer(minLength: 0)
                Text(pageTitle)
                    .font(PPPetProfileFont.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Spacer(minLength: 0)
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .foregroundStyle(Color.ppTextPrimary)
        .buttonStyle(PPPetProfilePressStyle())
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color.ppBackground)
    }

    private var pageTitle: String {
        switch page {
        case .identity: return PPPetLang("passportTitle")
        case .care: return PPPetLang("passport_journal_title")
        case .share: return PPPetLang("passport_folio_share_title")
        }
    }

    private var identityPage: some View {
        passportCard
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private var passportCard: some View {
        let shape = PPPetPassportTicketShape(dividerY: passportDividerY)
        return VStack(spacing: 0) {
            passportBrandHeader
                .padding(.bottom, 38)

            passportHero
                .padding(.bottom, 22)

            passportDivider
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: PPPetPassportDividerYKey.self,
                            value: proxy.frame(in: .named("petPassportTicket")).midY)
                    }
                }
                .padding(.bottom, 16)

            if !passport.loaded || (passport.loading && passport.fields.isEmpty) {
                HStack(spacing: 10) {
                    ProgressView().tint(PPPetPassportPalette.primaryText)
                    Text(PPPetLang("passport_loading"))
                        .font(PPPetProfileFont.body())
                        .foregroundStyle(PPPetPassportPalette.secondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .center)
            } else if passport.failed {
                VStack(alignment: .leading, spacing: 10) {
                    Text(PPPetLang("passport_load_error"))
                        .font(PPPetProfileFont.body())
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        passport.reload(force: true)
                    } label: {
                        Label(PPPetLang("passport_retry"), systemImage: "arrow.clockwise")
                            .font(PPPetProfileFont.headline())
                            .foregroundStyle(PPPetPassportPalette.primaryText)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(PPPetProfilePressStyle())
                }
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
            } else {
                VStack(spacing: 12) {
                    passportDetailRow(
                        symbol: "calendar",
                        titleKey: "passport_folio_date_of_birth",
                        value: PPCompanionPassportDate.date(passport.fields["birthDate"]).map(PPPetDateText)
                    )
                    passportDetailRow(
                        symbol: "cpu",
                        titleKey: "passport_folio_microchip",
                        value: maskedMicrochip
                    )
                    passportDetailRow(
                        symbol: "person.text.rectangle",
                        titleKey: "passport_folio_passport_id",
                        value: passportReference
                    )
                }
            }

            passportDivider
                .padding(.vertical, 18)

            passportScanRow
        }
        .padding(.horizontal, 28)
        .padding(.top, 30)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(name: "petPassportTicket")
        .onPreferenceChange(PPPetPassportDividerYKey.self) { passportDividerY = $0 }
        .background {
            ZStack {
                LinearGradient(
                    colors: [PPPetPassportPalette.upper, PPPetPassportPalette.lower],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                PPPetPassportGrain()
            }
            .clipShape(shape)
        }
        .clipShape(shape)
        .overlay(shape.stroke(PPPetPassportPalette.edge, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 3)
        .accessibilityIdentifier("petPassport.card")
    }

    private var passportBrandHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "pawprint.fill")
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(PPPetPassportPalette.accent)
                .accessibilityHidden(true)
            Text("Pure Pets")
                .font(.system(.title3, design: .rounded).weight(.bold))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(PPPetLang("passport_folio_card_label", fallback: "Pet Passport"))
                .font(PPPetProfileFont.medium())
                .foregroundStyle(PPPetPassportPalette.secondaryText)
                .multilineTextAlignment(.trailing)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
        }
        .foregroundStyle(PPPetPassportPalette.primaryText)
    }

    @ViewBuilder
    private var passportHero: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 18) {
                portrait.frame(width: 156, height: 184)
                passportIdentityText
            }
        } else {
            GeometryReader { geometry in
                let portraitWidth = min(max(geometry.size.width * 0.46, 108), 156)
                HStack(alignment: .center, spacing: 24) {
                    portrait.frame(width: portraitWidth, height: portraitWidth * 1.18)
                        .fixedSize()
                    passportIdentityText
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 204)
        }
    }

    private var passportIdentityText: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(petName)
                .font(PPPetPassportFont.petName)
                .foregroundStyle(PPPetPassportPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Text(PPPetLang("passport_folio_owner_status", fallback: "Owner reported"))
                    .font(PPPetPassportFont.status)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(PPPetPassportPalette.ownerBadgeText)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(PPPetPassportPalette.ownerBadge, in: Capsule())
            .accessibilityLabel(PPPetLang("passport_owner_reported"))
            .accessibilityIdentifier("petPassport.ownerReportedStatus")

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "pawprint")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(PPPetPassportPalette.accent)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text(taxonomyText ?? PPPetLang("passport_no_data"))
                    .font(PPPetPassportFont.taxonomy)
                    .foregroundStyle(PPPetPassportPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var maskedMicrochip: String? {
        guard let raw = passport.fields["microchip"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        return "•••• " + bidiIsolate(String(raw.suffix(4)))
    }

    private var passportReference: String? {
        let value = (passport.fields["passportReference"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : bidiIsolate(value)
    }

    private func passportDetailRow(symbol: String, titleKey: String, value: String?) -> some View {
        let displayValue = value.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        } ?? PPPetLang("passport_no_data")

        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 5) {
                    Label(PPPetLang(titleKey), systemImage: symbol)
                        .font(PPPetPassportFont.rowLabel)
                        .foregroundStyle(PPPetPassportPalette.secondaryText)
                    Text(displayValue)
                        .font(PPPetPassportFont.rowValue)
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                    Text(PPPetLang(titleKey))
                        .font(PPPetPassportFont.rowLabel)
                        .foregroundStyle(PPPetPassportPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(displayValue)
                        .font(PPPetPassportFont.rowValue)
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .frame(maxWidth: .infinity, minHeight: 46)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("petPassport.detail.\(titleKey)")
    }

    private var passportDivider: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 0.5))
            path.addLine(to: CGPoint(x: size.width, y: 0.5))
            context.stroke(
                path,
                with: .color(PPPetPassportPalette.divider),
                style: StrokeStyle(lineWidth: 1, dash: [5, 6])
            )
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }

    private var passportScanRow: some View {
        Button {
            navigate(to: .care)
        } label: {
            HStack(alignment: .center, spacing: 16) {
                if let qrImage = PPPetPassportQRCode.image(for: pet.petID) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityIdentifier("petPassport.qrCode")
                        .padding(7)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .accessibilityLabel(PPPetLang("passport_folio_qr_accessibility", fallback: "QR code to open this passport in Pure Pets"))
                } else {
                    Image(systemName: "qrcode")
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .frame(width: 110, height: 110)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text(PPPetLang("passport_folio_qr_title", fallback: "Scan Passport"))
                        .font(PPPetPassportFont.scanTitle)
                        .foregroundStyle(PPPetPassportPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(PPPetLang("passport_folio_qr_subtitle", fallback: "Open this passport in Pure Pets"))
                        .font(PPPetPassportFont.scanSubtitle)
                        .foregroundStyle(PPPetPassportPalette.secondaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(PPPetPassportPalette.secondaryText)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPPetProfilePressStyle())
        .disabled(!passport.sessionValid || pet.petID.isEmpty)
        .accessibilityLabel(PPPetLang("passport_folio_qr_action_accessibility", fallback: "View this pet care profile"))
        .accessibilityHint(PPPetLang("passport_folio_view_care"))
        .accessibilityIdentifier("petPassport.scanAction")
    }

    private var portrait: some View {
        ZStack {
            PPPetPassportPalette.lower
            if let image = presentation.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if presentation.isLoadingPortrait {
                PPPeekabooPet()
                    .clipShape(Circle())
                    .padding(10)
            } else {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(PPPetPassportPalette.secondaryText.opacity(0.78))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .stroke(Color.white.opacity(0.13), lineWidth: 1)
        }
        .accessibilityLabel(PPPetLang("passport_folio_portrait"))
    }


    private var carePage: some View {
        Group {
            Text(PPPetLang("passport_journal_hint"))
                .font(PPPetProfileFont.body())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            sectionTitle("passport_owner_records", symbol: "person.crop.circle")
            if journal.loading && journal.records.isEmpty {
                loadingRecords
            } else if journal.failed {
                recovery("passport_folio_care_error") { journal.reload(force: true) }
            } else if journal.records.isEmpty {
                emptyRecords("passport_folio_owner_empty")
            }
            ForEach(journal.records) { record in recordRow(record) }

            Button { journalPresented = true } label: {
                Label(PPPetLang("passport_add_record"), systemImage: "plus.circle")
                    .font(PPPetProfileFont.headline())
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(PPPetProfilePressStyle())
            .disabled(!journal.sessionValid || journal.loading || journal.busy)

            sectionTitle("passport_verified_records", symbol: "checkmark.shield")
            Text(PPPetLang("passport_verified_hint"))
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if journal.verifiedLoading && journal.verified.isEmpty {
                loadingRecords
            } else if journal.verifiedFailed {
                recovery("passport_folio_care_error") { journal.reload(force: true) }
            } else if journal.verified.isEmpty {
                emptyRecords("passport_no_verified_records")
            }
            ForEach(journal.verified) { record in recordRow(record) }
        }
    }

    private var loadingRecords: some View {
        HStack(spacing: 10) { ProgressView(); Text(PPPetLang("passport_loading")) }
            .font(PPPetProfileFont.body())
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .padding(.horizontal, 18)
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
    }

    private func recordRow(_ record: PPCompanionCareRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: record.kind.symbol)
                    .foregroundStyle(Color.ppCareAccent)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.title)
                        .font(PPPetProfileFont.headline())
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(record.kind.title + " · " + PPPetDateText(record.date))
                        .font(PPPetProfileFont.footnote())
                        .foregroundStyle(Color.ppTextSecondary)
                }
                Spacer(minLength: 0)
            }
            if !record.value.isEmpty {
                Text(record.value).font(PPPetProfileFont.body()).foregroundStyle(Color.ppTextPrimary)
            }
            if let issuer = record.verifiedIssuer {
                Label(String(format: PPPetLang("passport_folio_issued_by_format"), issuer), systemImage: "checkmark.shield")
                    .font(PPPetProfileFont.medium())
                    .foregroundStyle(Color.ppCareAccent)
            } else {
                Label(PPPetLang("passport_owner_reported"), systemImage: "person.crop.circle")
                    .font(PPPetProfileFont.medium())
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
        .accessibilityElement(children: .combine)
    }


    private var sharePage: some View {
        Group {
            Text(PPPetLang("passport_folio_share_intro"))
                .font(PPPetProfileFont.body())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let shareCard {
                Image(uiImage: shareCard)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(shareAccessibilityText)
                    .ppPetSurface(radius: 22, tint: .ppWarmPorcelain, elevation: false)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(PPPetLang("passport_folio_share_includes"))
                    .font(PPPetProfileFont.title())
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "photo")
                        .foregroundStyle(Color.ppTextSecondary)
                        .accessibilityHidden(true)
                    Text(sharePortraitStatus)
                        .font(PPPetProfileFont.medium())
                        .foregroundStyle(Color.ppTextSecondary)
                }

                Text(shareSummaryText)
                    .font(PPPetProfileFont.body())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(PPPetLang("passport_owner_reported"))
                    .font(PPPetProfileFont.footnote())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)

            VStack(alignment: .leading, spacing: 8) {
                Label(PPPetLang("passport_folio_share_private_title"), systemImage: "lock.shield")
                    .font(PPPetProfileFont.headline())
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                Text(PPPetLang("passport_folio_share_exclusions"))
                    .font(PPPetProfileFont.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppPetSurface(radius: 18, tint: .ppWarmPorcelain, elevation: false)
        }
    }

    private var bottomAction: some View {
        Group {
            if page != .identity {
                Button {
                    switch page {
                    case .identity: break
                    case .care: journalPresented = true
                    case .share: presentShareSheet()
                    }
                } label: {
                    Text(bottomTitle)
                        .font(PPPetProfileFont.headline())
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(PPPetProfilePrimaryButtonStyle())
                .disabled(!passport.sessionValid ||
                          (page == .care && (journal.loading || journal.busy)) ||
                          (page == .share && !hasName))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .background(Color.ppBackground)
            }
        }
    }

    private var bottomTitle: String {
        switch page {
        case .identity: return PPPetLang("passport_folio_view_care")
        case .care: return PPPetLang("passport_add_record")
        case .share: return PPPetLang("passport_folio_share_action")
        }
    }

    private func sectionTitle(_ key: String, symbol: String) -> some View {
        Label(PPPetLang(key), systemImage: symbol)
            .font(PPPetProfileFont.title())
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private func fact(_ key: String, value: String?) -> some View {
        let display = value.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            ?? PPPetLang("passport_no_data")
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(PPPetLang(key)).foregroundStyle(Color.ppTextSecondary)
                    Text(display).foregroundStyle(Color.ppTextPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(PPPetLang(key)).foregroundStyle(Color.ppTextSecondary)
                    Spacer(minLength: 0)
                    Text(display)
                        .foregroundStyle(Color.ppTextPrimary)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(PPPetProfileFont.body())
        .fixedSize(horizontal: false, vertical: true)
    }

    private func recovery(_ key: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PPPetLang(key)).font(PPPetProfileFont.body())
            Button(PPPetLang("passport_retry"), action: action)
                .font(PPPetProfileFont.headline())
                .frame(minHeight: 44)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
    }

    private func emptyRecords(_ key: String) -> some View {
        Text(PPPetLang(key))
            .font(PPPetProfileFont.body())
            .foregroundStyle(Color.ppTextSecondary)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ppPetSurface(radius: 18, tint: .ppSurface, elevation: false)
    }


    private func presentShareSheet() {
        guard passport.sessionValid, hasName,
              Auth.auth().currentUser?.uid == passportOwnerUID else { return }
        if shareCard == nil { refreshShareCard(portrait: presentation.image) }
        guard let currentShareCard = shareCard else { return }
        shareItems = [currentShareCard]
        sharePresented = true
    }

    private var sharePortraitStatus: String {
        if presentation.isLoadingPortrait { return PPPetLang("Loading") }
        return PPPetLang(presentation.image == nil ? "passport_folio_no_photo" : "passport_folio_portrait")
    }

    private var shareAccessibilityText: String {
        var lines = [bidiIsolate(petName)]
        if presentation.image == nil { lines.append(sharePortraitStatus) }
        if let species { lines.append(PPPetLang("passport_species") + ": " + bidiIsolate(species)) }
        if let breed { lines.append(PPPetLang("pet_folio_breed") + ": " + bidiIsolate(breed)) }
        lines.append(PPPetLang("passport_owner_reported"))
        return lines.joined(separator: ", ")
    }

    private func refreshShareCard(portrait: UIImage?) {
        guard hasName, passport.sessionValid else { shareCard = nil; return }
        shareCard = PPPetPassportShareCardRenderer.render(name: petName, species: species,
                                                          breed: breed, portrait: portrait)
    }
}

/// UIKit keeps the navigation stack. The hosted folio owns only local pages
/// and never presents an independent NavigationStack.
@objc(PPPetPassportFolioHostingController)
public final class PPPetPassportFolioHostingController: UIViewController {
    private let pet: PPPetProfile
    private let ownerUID: String
    private let onBack: () -> Void
    private let onEdit: () -> Void
    private let presentation: PPPetPassportPresentationStore
    private var representedImageURL: String
    private var host: UIHostingController<AnyView>?
    private var previousNavigationBarHidden = false

    @objc(initWithPet:image:ownerUID:onBack:onEdit:)
    public init(pet: PPPetProfile, image: UIImage?, ownerUID: String,
                onBack: @escaping () -> Void, onEdit: @escaping () -> Void) {
        self.pet = pet
        self.presentation = PPPetPassportPresentationStore(image: image)
        self.representedImageURL = image == nil ? "" : (pet.imageURL ?? "")
        self.ownerUID = ownerUID
        self.onBack = onBack
        self.onEdit = onEdit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground
        let host = UIHostingController(rootView: makeScreen())
        self.host = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        view.semanticContentAttribute = Language.isRTL() ? .forceRightToLeft : .forceLeftToRight
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
        presentation.refreshEpoch += 1
        let currentURL = pet.imageURL ?? ""
        if currentURL != representedImageURL {
            representedImageURL = currentURL
            presentation.image = nil
            presentation.isLoadingPortrait = !currentURL.isEmpty
            if !currentURL.isEmpty {
                PPImageLoaderManager.shared().fetchImage(withURL: currentURL) { [weak self] loaded in
                    DispatchQueue.main.async {
                        guard let self, self.representedImageURL == currentURL else { return }
                        guard self.pet.imageURL == currentURL, Auth.auth().currentUser?.uid == self.ownerUID,
                              let loaded else {
                            self.presentation.isLoadingPortrait = false
                            return
                        }
                        self.updatePortrait(loaded)
                    }
                }
            }
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    @objc(updatePortrait:)
    public func updatePortrait(_ image: UIImage) {
        presentation.isLoadingPortrait = false
        presentation.image = image
    }

    private func makeScreen() -> AnyView {
        AnyView(PPPetPassportFolioScreen(pet: pet, ownerUID: ownerUID, presentation: presentation,
                                 onBack: onBack, onEdit: onEdit)
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA")))
    }
}
