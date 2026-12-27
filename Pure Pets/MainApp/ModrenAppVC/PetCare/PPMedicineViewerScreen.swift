import SwiftUI

/// A package-first medicine record. This view never infers dosage, suitability,
/// prescription class, certification, storage conditions, or clinical benefits.
struct PPMedicineViewerScreen: View {
    @ObservedObject var presentation: PPMedicineViewerPresentation
    let onReturnToCare: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingPhoto = false
    @State private var titleHasScrolled = false
    @ScaledMetric(relativeTo: .body) private var imageHeight: CGFloat = 220

    private var snapshot: PPMedicineViewerSnapshot { presentation.snapshot }
    private var medicineStudioCanvas: Color { colorScheme == .dark ? .ppBackground : .white }
    private var medicineStudioCard: Color {
        colorScheme == .dark ? .ppSecondarySurface : Color(red: 0.968, green: 0.960, blue: 0.964)
    }
    private var mint: Color {
        colorScheme == .dark
            ? Color(red: 0.09, green: 0.20, blue: 0.20)
            : Color(red: 0.89, green: 0.96, blue: 0.94)
    }

    private var ink: Color {
        if contrast == .increased { return .ppTextPrimary }
        return colorScheme == .dark ? Color(red: 0.60, green: 0.88, blue: 0.84) : .ppCarePrimaryAction
    }

    var body: some View {
        GeometryReader { bounds in
            let margin: CGFloat = bounds.size.width < 380 ? 14 : 20
            let width = min(920, max(1, bounds.size.width))
            let height = min(320, max(180, min(imageHeight, bounds.size.height * 0.45)))
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        packageGarden(width: width, height: height)
                            .id("medicine-top")
                        VStack(alignment: .leading, spacing: 16) {
                            identity
                                .background {
                                    GeometryReader { frame in
                                        Color.clear.preference(
                                            key: PPMedicineTitleScrolled.self,
                                            value: frame.frame(in: .named("medicine-scroll")).maxY < 48
                                        )
                                    }
                                }
                            priceAndAvailability
                            listedSpecies
                            guidanceSection
                            detailsSection
                            descriptionSection
                            if snapshot.canReturnToCare { backToCare }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, margin)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                    }
                    .frame(maxWidth: 920)
                    .frame(maxWidth: .infinity)
                }
                .coordinateSpace(name: "medicine-scroll")
                .onPreferenceChange(PPMedicineTitleScrolled.self) { titleHasScrolled = $0 }
                .overlay(alignment: .top) {
                    if titleHasScrolled && !dynamicTypeSize.isAccessibilitySize && bounds.size.height > 290 {
                        compactSummary {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
                                reader.scrollTo("medicine-top", anchor: .top)
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: titleHasScrolled)
            }
        }
        .background(medicineStudioCanvas)
        .foregroundStyle(Color.ppTextPrimary)
        .multilineTextAlignment(.leading)
        .sheet(isPresented: $showingPhoto) { photoSheet }
        .environment(\.layoutDirection, snapshot.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: snapshot.languageCode))
        .accessibilityIdentifier("medicine_record.screen")
    }

    // MARK: - Package and identity

    private var identity: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label {
                Text(verbatim: snapshot.category.isEmpty
                     ? PPMedicineViewerL10n.text("pet_care_medicines") : snapshot.category)
            } icon: {
                Image(systemName: "pills").accessibilityHidden(true)
            }
            .font(medicineFont(16, style: .subheadline, bold: true))
            .foregroundStyle(ink)
            Text(verbatim: snapshot.title)
                .font(medicineFont(26, style: .title2, bold: true))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("medicine_record.title")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func packageGarden(width: CGFloat, height: CGFloat) -> some View {
        let photoWidth = min(height * 1.25, width * 0.68)
        return ZStack {
            LinearGradient(colors: [mint, colorScheme == .dark ? medicineStudioCanvas : Color(red: 1, green: 0.98, blue: 0.94)],
                           startPoint: .top, endPoint: .bottom)
            Image("PPCarePackageGarden")
                .resizable()
                .opacity(colorScheme == .dark ? 0.52 : 1)
                .accessibilityHidden(true)
            packageImage(size: CGSize(width: photoWidth, height: height - 30))
                .frame(width: photoWidth, height: height - 30)
                .blendMode(colorScheme == .light && !snapshot.imageURL.isEmpty ? .multiply : .normal)
        }
        .compositingGroup()
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .background(alignment: .top) { mint.frame(height: 32) }
        .overlay(alignment: .bottomTrailing) {
            if !snapshot.imageURL.isEmpty {
                Button { showingPhoto = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(width: 44, height: 44)
                        .background(medicineStudioCanvas, in: Circle())
                }
                .padding(12)
                .accessibilityLabel(PPMedicineViewerL10n.text("care_package_expand"))
                .accessibilityIdentifier("medicine_record.expand")
            }
        }
    }

    private func packageImage(size: CGSize) -> some View {
        Group {
            if snapshot.imageURL.isEmpty {
                imageFallback(retry: false)
            } else {
                AppRemoteImage(
                    urlString: snapshot.imageURL,
                    displaySize: size,
                    contentMode: .fit,
                    fadeDuration: reduceMotion ? 0 : 0.18,
                    showsRetryAction: true
                ) {
                    PPPeekabooMedia(kind: .photo)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } failurePlaceholder: {
                    imageFallback(retry: true)
                }
            }
        }
        .accessibilityLabel(PPMedicineViewerL10n.format("medicine_record_image_format", snapshot.title))
        .accessibilityIdentifier("medicine_record.package")
    }

    private var photoSheet: some View {
        VStack(spacing: 12) {
            HStack {
                Text(verbatim: snapshot.title)
                    .font(medicineFont(19, style: .headline, bold: true))
                    .lineLimit(3)
                Spacer()
                Button { showingPhoto = false } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                        .background(medicineStudioCard, in: Circle())
                }
                .accessibilityLabel(PPMedicineViewerL10n.text("Close"))
                .keyboardShortcut(.cancelAction)
            }
            GeometryReader { bounds in
                packageImage(size: bounds.size)
                    .frame(width: bounds.size.width, height: bounds.size.height)
            }
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(16)
        .background(medicineStudioCanvas)
    }

    private func compactSummary(onTop: @escaping () -> Void) -> some View {
        Button(action: onTop) {
            HStack(spacing: 10) {
                if !snapshot.imageURL.isEmpty {
                    AppRemoteImage(urlString: snapshot.imageURL,
                                   displaySize: CGSize(width: 38, height: 42),
                                   contentMode: .fit, fadeDuration: 0, showsRetryAction: false) {
                        Color.clear
                    } failurePlaceholder: {
                        Image(systemName: "pills")
                    }
                    .frame(width: 38, height: 42)
                    .accessibilityHidden(true)
                }
                Text(verbatim: snapshot.title)
                    .font(medicineFont(16, style: .callout, bold: true))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: PPMedicineViewerL10n.isolated(snapshot.displayPrice))
                    .font(medicineFont(16, style: .callout, bold: true))
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .layoutPriority(1)
                Image(systemName: "chevron.up").font(.footnote.bold())
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 920, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .background(medicineStudioCanvas)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityLabel(PPMedicineViewerL10n.text("care_package_top"))
        .accessibilityValue(Text(verbatim: snapshot.title + " " + snapshot.displayPrice))
        .accessibilityIdentifier("medicine_record.summary")
    }

    private func imageFallback(retry: Bool) -> some View {
        VStack(spacing: PPSpace.xs) {
            Image(systemName: retry ? "arrow.clockwise" : "pills")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(ink)
                .accessibilityHidden(true)
            Text(PPMedicineViewerL10n.text(retry ? "medicine_record_image_retry" : "medicine_record_image_missing"))
                .font(medicineFont(12, style: .caption2))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    // MARK: - Commerce and listing evidence

    private var priceAndAvailability: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    price.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    availability.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    price
                    availability
                }
            }
            if let note = availabilityDetail {
                Text(verbatim: note)
                    .font(medicineFont(15, style: .callout))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
    }

    private var price: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(PPMedicineViewerL10n.text("medicine_record_unit_price"))
                .font(medicineFont(14, style: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
            Text(verbatim: PPMedicineViewerL10n.isolated(snapshot.displayPrice))
                .font(medicineFont(27, style: .title2, bold: true))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("medicine_record.price")
    }

    private var availability: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: availabilitySymbol).accessibilityHidden(true)
                Text(verbatim: snapshot.availability == .available
                     ? availabilityTitle + " · " + snapshot.stockCountText : availabilityTitle)
            }
            .font(medicineFont(16, style: .callout, bold: true))
            .foregroundStyle(snapshot.availability == .available ? ink : Color.ppTextPrimary)
            if !snapshot.cartText.isEmpty {
                Text(verbatim: snapshot.cartText)
                    .font(medicineFont(14, style: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("medicine_record.availability")
    }

    private var listedSpecies: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    speciesLabel.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    speciesValue.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 6) {
                    speciesLabel
                    speciesValue
                }
            }
            if !snapshot.discoveryContext.isEmpty {
                Text(verbatim: PPMedicineViewerL10n.format("care_browsing_context",
                                                           PPMedicineViewerL10n.isolated(snapshot.discoveryContext)))
                    .font(medicineFont(15, style: .callout))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("medicine_record.species")
    }

    private var speciesLabel: some View {
        sectionHeading("medicine_record_listed_species", icon: "pawprint").foregroundStyle(ink)
    }

    private var speciesValue: some View {
        Text(verbatim: suppliedOrFallback(snapshot.species))
            .font(medicineFont(17, style: .body, bold: true))
    }

    private var guidanceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeading("medicine_record_before_use", icon: "stethoscope").foregroundStyle(ink)
            Text(PPMedicineViewerL10n.text("medicine_record_guidance"))
                .font(medicineFont(16, style: .body))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(mint, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionTitle("medicine_record_eyebrow")
            if snapshot.category.isEmpty {
                fact("pet_care_viewer_category", value: suppliedOrFallback(snapshot.category))
                Divider()
            }
            if snapshot.availability != .unavailable {
                fact("care_available_quantity", value: snapshot.stockCountText)
                    .accessibilityLabel(snapshot.stockText)
                Divider()
            }
            fact("pet_care_viewer_added_date", value: suppliedOrFallback(snapshot.addedDateText))
        }
    }

    private func fact(_ key: String, value: String) -> some View {
        let label = Text(PPMedicineViewerL10n.text(key))
            .font(medicineFont(16, style: .body))
            .foregroundStyle(Color.ppTextSecondary)
        let detail = Text(verbatim: PPMedicineViewerL10n.isolated(value))
            .font(medicineFont(16, style: .body, bold: true))
        return ViewThatFits(in: .horizontal) {
            HStack {
                label.fixedSize()
                Spacer(minLength: 8)
                detail.fixedSize()
            }
            VStack(alignment: .leading, spacing: 3) {
                label
                detail
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("medicine_record_description")
            Text(verbatim: snapshot.descriptionText.isEmpty
                 ? PPMedicineViewerL10n.text("medicine_record_description_missing")
                 : snapshot.descriptionText)
                .font(medicineFont(16, style: .body))
                .foregroundStyle(snapshot.descriptionText.isEmpty ? Color.ppTextSecondary : Color.ppTextPrimary)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("medicine_record.description")
            if !snapshot.imageURL.isEmpty {
                Button { showingPhoto = true } label: {
                    Label(PPMedicineViewerL10n.text("care_package_expand"), systemImage: "viewfinder")
                        .font(medicineFont(16, style: .callout, bold: true))
                        .foregroundStyle(ink)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private var backToCare: some View {
        Button(action: onReturnToCare) {
            HStack(spacing: 10) {
                Image(systemName: "pawprint").accessibilityHidden(true)
                Text(PPMedicineViewerL10n.text("medicine_record_back_to_care"))
                    .font(medicineFont(17, style: .body, bold: true))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                Image(systemName: "chevron.forward").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMedicineRecordButtonStyle(surfaceColor: mint,
                                                borderColor: contrast == .increased ? ink : .clear,
                                                increasedContrast: contrast == .increased))
        .accessibilityIdentifier("medicine_record.back_to_care")
    }

    private func suppliedOrFallback(_ value: String) -> String {
        value.isEmpty ? PPMedicineViewerL10n.text("medicine_record_not_supplied") : value
    }

    private func sectionHeading(_ key: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink)
                .accessibilityHidden(true)
            sectionTitle(key)
        }
    }

    private func sectionTitle(_ key: String) -> some View {
        Text(PPMedicineViewerL10n.text(key))
            .font(medicineFont(18, style: .headline, bold: true))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var availabilitySymbol: String {
        switch snapshot.availability {
        case .available: return "checkmark.circle.fill"
        case .allInCart: return "cart.fill"
        case .soldOut, .unavailable: return "minus.circle"
        }
    }

    private var availabilityTitle: String {
        switch snapshot.availability {
        case .available: return PPMedicineViewerL10n.text("pet_care_medicine_available")
        case .allInCart: return PPMedicineViewerL10n.text("medicine_record_all_in_cart")
        case .soldOut: return PPMedicineViewerL10n.text("pet_care_medicine_out_of_stock")
        case .unavailable: return PPMedicineViewerL10n.text("pet_care_medicine_not_available")
        }
    }

    private var availabilityDetail: String? {
        switch snapshot.availability {
        case .available: return nil
        case .allInCart: return PPMedicineViewerL10n.text("pet_care_viewer_cart_limit_copy")
        case .soldOut, .unavailable: return PPMedicineViewerL10n.text("medicine_record_unavailable_detail")
        }
    }
}

private struct PPMedicineTitleScrolled: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private func medicineFont(_ size: CGFloat, style: Font.TextStyle, bold: Bool = false) -> Font {
    .custom(bold ? "Beiruti-Bold" : "Beiruti-Regular", size: size, relativeTo: style)
}

private struct PPMedicineRecordButtonStyle: ButtonStyle {
    let surfaceColor: Color
    let borderColor: Color
    let increasedContrast: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.ppTextPrimary)
            .background(
                configuration.isPressed ? Color.ppSurfaceBorder : surfaceColor,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: increasedContrast ? 1.5 : 0.75)
                    .allowsHitTesting(false)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion && scenePhase == .active ? 0.985 : 1)
            .animation(reduceMotion || scenePhase != .active ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
