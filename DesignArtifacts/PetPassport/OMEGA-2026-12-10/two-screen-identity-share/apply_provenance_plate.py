from pathlib import Path

repo = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS")
source = repo / "Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift"
text = source.read_text()

def replace_between(s, start, end, replacement):
    a = s.index(start)
    b = s.index(end, a)
    return s[:a] + replacement + s[b:]

renderer = r'''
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
            string: name,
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
'''

text = replace_between(text, "private enum PPPetPassportShareCardRenderer {", "final class PPPetPassportPresentationStore", renderer + "\n")

# Add Reduce Motion environment and source-aware display helpers.
text = text.replace(
    '    @Environment(\\.dynamicTypeSize) private var typeSize\n',
    '    @Environment(\\.dynamicTypeSize) private var typeSize\n    @Environment(\\.accessibilityReduceMotion) private var reduceMotion\n'
)

needle = '''    private var hasName: Bool {
        !pet.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
'''
addition = needle + r'''

    private var taxonomyText: String? {
        let values = [species, breed].compactMap { $0 }.map { bidiIsolate($0) }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }

    private var ageText: String? {
        let value = pet.displayAgeText().trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == PPPetLang("passport_no_data") ? nil : value
    }

    private var shareSummaryText: String {
        var values = [petName]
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
'''
if needle not in text:
    raise SystemExit("hasName insertion point not found")
text = text.replace(needle, addition, 1)

identity = r'''
    private var identityPage: some View {
        Group {
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 16) {
                            portrait
                            identityText
                        }
                    } else {
                        HStack(alignment: .center, spacing: 18) {
                            portrait
                            identityText
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ppPetSurface(radius: 24, tint: .ppWarmPorcelain, elevation: false)

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(PPPetLang("passport_folio_owner_details"))
                                .font(PPPetProfileFont.title())
                                .foregroundStyle(Color.ppTextPrimary)
                                .accessibilityAddTraits(.isHeader)
                            Text(PPPetLang("passport_owner_reported"))
                                .font(PPPetProfileFont.footnote())
                                .foregroundStyle(Color.ppTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Color.ppTextSecondary)
                            .accessibilityHidden(true)
                    }

                    if passport.loading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(PPPetLang("passport_loading"))
                        }
                        .font(PPPetProfileFont.body())
                        .frame(minHeight: 52, alignment: .leading)
                    } else if passport.failed {
                        recovery("passport_load_error") { passport.reload(force: true) }
                    } else {
                        ownerIdentityFacts
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ppPetSurface(radius: 20, tint: .ppSurface, elevation: false)

                if typeSize.isAccessibilitySize {
                    VStack(spacing: 12) {
                        identitySecondaryAction("passport_profile_edit", symbol: "pencil") { onEdit() }
                        identitySecondaryAction("passport_folio_share_preview", symbol: "square.and.arrow.up") {
                            refreshShareCard()
                            navigate(to: .share)
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        identitySecondaryAction("passport_profile_edit", symbol: "pencil") { onEdit() }
                        identitySecondaryAction("passport_folio_share_preview", symbol: "square.and.arrow.up") {
                            refreshShareCard()
                            navigate(to: .share)
                        }
                    }
                }
            }
        }
    }

    private var ownerIdentityFacts: some View {
        let birthDate = PPCompanionPassportDate.date(passport.fields["birthDate"]).map(PPPetDateText)
        let sex = passport.fields["sex"].flatMap {
            ["male", "female", "unknown"].contains($0) ? PPPetLang("passport_choice_" + $0) : nil
        }
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    ownerFact("passport_field_birthDate", value: birthDate)
                    Divider().overlay(Color.ppBorder)
                    ownerFact("passport_field_sex", value: sex)
                }
            } else {
                HStack(alignment: .top, spacing: 16) {
                    ownerFact("passport_field_birthDate", value: birthDate)
                    Rectangle()
                        .fill(Color.ppBorder)
                        .frame(width: 1, height: 48)
                    ownerFact("passport_field_sex", value: sex)
                }
            }
        }
    }

    private func ownerFact(_ key: String, value: String?) -> some View {
        let display = value.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        } ?? PPPetLang("passport_no_data")
        return VStack(alignment: .leading, spacing: 5) {
            Text(PPPetLang(key))
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
            Text(display)
                .font(PPPetProfileFont.body())
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func identitySecondaryAction(
        _ titleKey: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(PPPetLang(titleKey), systemImage: symbol)
                .font(PPPetProfileFont.headline())
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .padding(.horizontal, 12)
                .background(
                    Color.ppSurface,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.ppSurfaceBorder, lineWidth: 1)
                }
        }
        .buttonStyle(PPPetProfilePressStyle())
        .disabled(!passport.sessionValid || (titleKey == "passport_folio_share_preview" && !hasName))
    }
'''
text = replace_between(text, "    private var identityPage: some View {", "    private var portrait: some View", identity + "\n")

identity_text = r'''
    private var identityText: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(petName)
                .font(PPPetProfileFont.largeTitle())
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let taxonomyText {
                Text(taxonomyText)
                    .font(PPPetProfileFont.body())
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let ageText {
                HStack(spacing: 6) {
                    Text(PPPetLang("pet_folio_age"))
                    Text(ageText)
                }
                .font(PPPetProfileFont.footnote())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
'''
text = replace_between(text, "    private var identityText: some View {", "    private var carePage: some View", identity_text + "\n")

share = r'''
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
                    Text(PPPetLang("passport_folio_portrait"))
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
'''
text = replace_between(text, "    private var sharePage: some View {", "    private var bottomAction: some View", share + "\n")

# Make page navigation consistent and respect Reduce Motion.
text = text.replace(
'''                if page == .identity { onBack() } else { page = .identity }''',
'''                if page == .identity { onBack() } else { navigate(to: .identity) }'''
)
text = text.replace(
'''            case .identity: page = .care''',
'''            case .identity: navigate(to: .care)'''
)

# Use the currently displayed preview UIImage as the activity payload.
present = r'''
    private func presentShareSheet() {
        guard passport.sessionValid, hasName,
              Auth.auth().currentUser?.uid == passportOwnerUID else { return }
        if shareCard == nil { refreshShareCard() }
        guard let currentShareCard = shareCard else { return }
        shareItems = [currentShareCard]
        sharePresented = true
    }
'''
text = replace_between(text, "    private func presentShareSheet() {", "    private var shareAccessibilityText: String", present + "\n")

# Isolate mixed-script taxonomy values in the accessible description too.
text = text.replace(
'''        if let species { lines.append(PPPetLang("passport_species") + ": " + species) }
        if let breed { lines.append(PPPetLang("pet_folio_breed") + ": " + breed) }''',
'''        if let species { lines.append(PPPetLang("passport_species") + ": " + bidiIsolate(species)) }
        if let breed { lines.append(PPPetLang("pet_folio_breed") + ": " + bidiIsolate(breed)) }'''
)

source.write_text(text)

# Add only the three new copy keys required by the two redesigned screens.
arabic = repo / "Pure Pets/ar.lproj/Localizable.strings"
english = repo / "Pure Pets/en.lproj/Localizable.strings"
def add_after(path, anchor, addition):
    value = path.read_text()
    if addition.splitlines()[0].split('"')[1] in value:
        return
    if anchor not in value:
        raise SystemExit(f"Localization anchor missing in {path}")
    path.write_text(value.replace(anchor, anchor + addition, 1))

add_after(
    arabic,
    '"passport_folio_share_intro" = "راجع هذه البيانات قبل فتح خيارات المشاركة.";\n',
    '"passport_folio_owner_details" = "تفاصيل أضافها المالك";\n'
    '"passport_folio_share_includes" = "سيظهر في المشاركة";\n'
    '"passport_folio_share_private_title" = "يبقى خاصًا";\n'
)
add_after(
    english,
    '"passport_folio_share_intro" = "Review these pet details before opening the share sheet.";\n',
    '"passport_folio_owner_details" = "Owner-reported details";\n'
    '"passport_folio_share_includes" = "Included in this share";\n'
    '"passport_folio_share_private_title" = "Stays private";\n'
)

print("Updated passport identity/share UI, share renderer, and ar/en copy.")

