import SwiftUI

/// A package-first medicine record. This view never infers dosage, suitability,
/// prescription class, certification, storage conditions, or clinical benefits.
struct PPMedicineViewerScreen: View {
    @ObservedObject var presentation: PPMedicineViewerPresentation
    let onReturnToCare: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var accessibleImageHeight: CGFloat = 140

    private var snapshot: PPMedicineViewerSnapshot { presentation.snapshot }

    // Swiss Precision Health Record tokens (LUMA Round 3).
    private var medicineStudioCanvas: Color {
        colorScheme == .dark ? .ppBackground : .white
    }

    private var medicineStudioSurface: Color {
        colorScheme == .dark ? .ppSurface : .white
    }

    private var medicineStudioCard: Color {
        colorScheme == .dark ? .ppSecondarySurface : Color(red: 0.953, green: 0.969, blue: 0.969)
    }

    var body: some View {
        GeometryReader { geometry in
            let margin: CGFloat = geometry.size.width < 380 ? 14 : 16
            let contentWidth = min(920, max(1, geometry.size.width - 2 * margin))
            let stacked = dynamicTypeSize.isAccessibilitySize || geometry.size.width < 340
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    headerRecordCard(contentWidth: contentWidth, stacked: stacked)
                    priceInstrumentStrip
                    specTilesSection(stacked: stacked)
                    guidanceSection
                    descriptionSection
                }
                .frame(maxWidth: 920, alignment: .leading)
                .padding(.horizontal, margin)
                .padding(.top, 14)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .background(medicineStudioCanvas)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .multilineTextAlignment(.leading)
        .environment(\.layoutDirection, snapshot.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: snapshot.languageCode))
        .accessibilityIdentifier("medicine_record.screen")
    }

    // MARK: - 1. Compact Split Health-Record Header

    private func headerRecordCard(contentWidth: CGFloat, stacked: Bool) -> some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 14) {
                    packageThumbnail(
                        width: max(1, contentWidth - 32),
                        height: max(140, accessibleImageHeight)
                    )
                    identityColumn
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    packageThumbnail(width: 104, height: 126)
                        .frame(width: 104, height: 126)
                    identityColumn
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
    }

    private var identityColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "pills")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.ppCareAccent)
                    .accessibilityHidden(true)
                Text(PPMedicineViewerL10n.text("medicine_record_eyebrow"))
                    .font(medicineFont(12.5, style: .caption, bold: true))
                    .foregroundStyle(Color.ppCareAccent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(
                Color.ppCareAccent.opacity(colorScheme == .dark ? 0.18 : 0.10),
                in: Capsule()
            )

            Text(verbatim: snapshot.title)
                .font(medicineFont(24, style: .title2, bold: true))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("medicine_record.title")

            if !snapshot.category.isEmpty {
                Text(verbatim: snapshot.category)
                    .font(medicineFont(15, style: .callout))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func packageThumbnail(width: CGFloat, height: CGFloat) -> some View {
        Group {
            if snapshot.imageURL.isEmpty {
                imageFallback(retry: false)
            } else {
                AppRemoteImage(
                    urlString: snapshot.imageURL,
                    displaySize: CGSize(width: max(1, width - 16), height: max(1, height - 16)),
                    contentMode: .fit,
                    fadeDuration: 0.18,
                    showsRetryAction: true
                ) {
                    PPPeekabooMedia(kind: .photo)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } failurePlaceholder: {
                    imageFallback(retry: true)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(medicineStudioSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(PPMedicineViewerL10n.format("medicine_record_image_format", snapshot.title))
        .accessibilityIdentifier("medicine_record.package")
    }

    private func imageFallback(retry: Bool) -> some View {
        VStack(spacing: PPSpace.xs) {
            Image(systemName: retry ? "arrow.clockwise" : "pills")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Color.ppCareAccent)
                .accessibilityHidden(true)
            Text(PPMedicineViewerL10n.text(retry ? "medicine_record_image_retry" : "medicine_record_image_missing"))
                .font(medicineFont(12, style: .caption2))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    // MARK: - 2. Price & Live Availability Instrument Strip

    private var priceInstrumentStrip: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                priceBlock
                Spacer(minLength: 8)
                availabilityPill
            }
            VStack(alignment: .leading, spacing: 10) {
                priceBlock
                availabilityPill
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(medicineStudioSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
    }

    private var priceBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(PPMedicineViewerL10n.text("medicine_record_unit_price"))
                .font(medicineFont(12.5, style: .caption, bold: true))
                .foregroundStyle(Color.ppTextSecondary)
            Text(verbatim: PPMedicineViewerL10n.isolated(snapshot.displayPrice))
                .font(medicineFont(25, style: .title2, bold: true))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("medicine_record.price")
        }
        .accessibilityElement(children: .combine)
    }

    private var availabilityPill: some View {
        HStack(spacing: 8) {
            if snapshot.availability == .available {
                Circle()
                    .fill(Color.ppCarePrimaryAction)
                    .frame(width: 8, height: 8)
                    .shadow(color: Color.ppCarePrimaryAction.opacity(0.45), radius: 4)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: availabilitySymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(availabilityTitle)
                    .font(medicineFont(14.5, style: .subheadline, bold: true))
                    .foregroundStyle(Color.ppTextPrimary)
                if !snapshot.cartText.isEmpty {
                    Text(verbatim: snapshot.cartText)
                        .font(medicineFont(12, style: .caption2, bold: true))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("medicine_record.availability")
    }

    // MARK: - 3. Swiss 2×2 Spec Tile Grid

    private struct SpecTileItem: Identifiable {
        let id: String
        let label: String
        let value: String
    }

    private var specTiles: [SpecTileItem] {
        var items: [SpecTileItem] = [
            SpecTileItem(
                id: "category",
                label: PPMedicineViewerL10n.text("pet_care_viewer_category"),
                value: suppliedOrFallback(snapshot.category)
            ),
            SpecTileItem(
                id: "species",
                label: PPMedicineViewerL10n.text("medicine_record_listed_species"),
                value: suppliedOrFallback(snapshot.species)
            ),
            SpecTileItem(
                id: "stock",
                label: availabilityTitle,
                value: availabilityDetail ?? snapshot.stockText
            )
        ]
        if !snapshot.discoveryContext.isEmpty {
            items.append(SpecTileItem(
                id: "discovery",
                label: PPMedicineViewerL10n.text("medicine_record_browsing_for"),
                value: snapshot.discoveryContext
            ))
        }
        if !snapshot.addedDateText.isEmpty {
            items.append(SpecTileItem(
                id: "added_date",
                label: PPMedicineViewerL10n.text("pet_care_viewer_added_date"),
                value: snapshot.addedDateText
            ))
        }
        return items
    }

    private func specTilesSection(stacked: Bool) -> some View {
        let tiles = specTiles
        return Group {
            if stacked {
                VStack(spacing: 9) {
                    ForEach(tiles) { tile in
                        specTileCard(tile)
                    }
                }
            } else {
                let rowIndices = stride(from: 0, to: tiles.count, by: 2).map { $0 }
                VStack(spacing: 9) {
                    ForEach(rowIndices, id: \.self) { index in
                        if index + 1 < tiles.count {
                            HStack(alignment: .top, spacing: 9) {
                                specTileCard(tiles[index])
                                specTileCard(tiles[index + 1])
                            }
                        } else {
                            specTileCard(tiles[index])
                        }
                    }
                }
            }
        }
    }

    private func specTileCard(_ tile: SpecTileItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: tile.label)
                .font(medicineFont(12, style: .caption, bold: true))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: tile.value)
                .font(medicineFont(15.5, style: .callout, bold: true))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 4. Before Use Safety Card

    private var guidanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                Image(systemName: "cross.case")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ppCareAccent)
                    .accessibilityHidden(true)
                sectionTitle("medicine_record_before_use")
            }

            Text(PPMedicineViewerL10n.text("medicine_record_guidance"))
                .font(medicineFont(15.5, style: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if snapshot.canReturnToCare {
                Button(action: onReturnToCare) {
                    HStack(spacing: PPSpace.md) {
                        Text(PPMedicineViewerL10n.text("medicine_record_back_to_care"))
                            .font(medicineFont(16, style: .headline, bold: true))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: PPSpace.sm)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 13.5, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .padding(.horizontal, 14)
                    .padding(.vertical, PPSpace.xs)
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PPMedicineRecordButtonStyle(surfaceColor: medicineStudioSurface, borderColor: separatorColor, increasedContrast: contrast == .increased))
                .accessibilityIdentifier("medicine_record.back_to_care")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.ppCareAccent.opacity(contrast == .increased ? 0.8 : 0.18), lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
    }

    // MARK: - 5. Supplied Description Card

    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeading("medicine_record_description", icon: "text.alignleading")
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
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(medicineStudioCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(separatorColor, lineWidth: contrast == .increased ? 1.5 : 0.75)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Helpers

    private func suppliedOrFallback(_ value: String) -> String {
        value.isEmpty ? PPMedicineViewerL10n.text("medicine_record_not_supplied") : value
    }

    private func sectionHeading(_ key: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppCareAccent)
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

    private var separatorColor: Color {
        contrast == .increased ? Color.ppTextSecondary : Color.ppCareAccent.opacity(0.14)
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
        case .available: return snapshot.stockText
        case .allInCart: return PPMedicineViewerL10n.text("pet_care_viewer_cart_limit_copy")
        case .soldOut, .unavailable: return PPMedicineViewerL10n.text("medicine_record_unavailable_detail")
        }
    }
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
