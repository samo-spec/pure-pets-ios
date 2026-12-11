"""Source-contract regression for Add Adopt Pet parity with Add New Ad."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Pure Pets/MainApp/AdoptPet/AddAdoptPetScreen.swift").read_text()
DESIGN_SYSTEM = (ROOT / "Pure Pets/DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text()
COMMUNITY_SOURCE = (ROOT / "Pure Pets/MainApp/AdoptPet/PPCommunityScreens.swift").read_text()


def between(start: str, end: str, source: str = SOURCE) -> str:
    a = source.index(start)
    b = source.index(end, a + len(start))
    return source[a:b]


def check(name: str, condition: bool) -> None:
    assert condition, name
    print("PASS", name)


def palette_token(group: str, name: str) -> str:
    block = DESIGN_SYSTEM.split(f"enum {group} {{", 1)[1]
    if group == "Light":
        block = block.split("    enum Dark {", 1)[0]
    else:
        block = block.split("\n    }\n}", 1)[0]
    line = next((line for line in block.splitlines() if line.strip().startswith(f"static let {name}")), None)
    assert line is not None, f"Missing {group}.{name} palette token"
    return line.split('"')[1]


def luminance(hex_value: str) -> float:
    channels = [int(hex_value[index:index + 2], 16) / 255 for index in (0, 2, 4)]
    linear = [value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4 for value in channels]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def contrast_ratio(first: str, second: str) -> float:
    high, low = sorted((luminance(first), luminance(second)), reverse=True)
    return (high + 0.05) / (low + 0.05)


iphone = between("private struct iPhoneAddAdoptPetDeck: View {", "private struct iPadAddAdoptPetCockpit: View {")
body = between("    var body: some View {", "    private func communityUnavailableNoticeCard", iphone)
header = between("    private var adoptHeader: some View {", "    private func adoptSectionHeader", iphone)
workspace = between("    private var adoptComposerWorkspace: some View {", "    private var mediaStudioSection", iphone)
media = between("    private var mediaStudioSection: some View {", "    private var identitySection", iphone)
identity = between("    private var identitySection: some View {", "    private var demographicsSection", iphone)
demographics = between("    private var demographicsSection: some View {", "    private func agePresetChip", iphone)
story = between("    private var storySection: some View {", "    private var floatingActionDock", iphone)
dock = between("    private var floatingActionDock: some View {", "    private func formattedAge", iphone)
picker = between("private struct AdoptFormPickerRow: View {", "// MARK: - iPhone Architecture")

check(
    "The adoption header is fixed above the independently scrolling form",
    body.index("adoptHeader") < body.index("ScrollView(showsIndicators: false)")
    and 'accessibilityIdentifier("adoptPet.formScroll")' in body,
)
check(
    "The header follows Add New Ad title, close, subtitle and progress hierarchy",
    'Image(systemName: "xmark")' in header
    and 'AdoptFont.bold(24, relativeTo: .title2)' in header
    and 'PPAdoptLang("ad_progress_title")' in header
    and "store.readinessFraction" in header
    and 'accessibilityIdentifier("adoptPet.completenessProgress")' in header,
)
check(
    "The progress meter is dynamically localized and respects Reduce Motion",
    "NumberFormatter()" in iphone
    and 'formatter.locale = Locale(identifier: Language.isRTL() ? "ar" : "en")' in iphone
    and "reduceMotion ? nil" in header
    and 'adopt_form_progress_format' in iphone
    and "store.totalCheckpointsCount" in iphone,
)
check(
    "The form is one continuous PP surface with section separators",
    'accessibilityIdentifier("adoptPet.composerWorkspace")' in workspace
    and workspace.count('Rectangle()') == 3
    and all(x in workspace for x in ["mediaStudioSection", "identitySection", "demographicsSection", "storySection"]),
)
check(
    "Media upload, cover selection, deletion and eight-item limit remain intact",
    'store.mediaItems.count < 8' in media
    and "showMediaPickerSheet = true" in media
    and "store.setCoverPhoto(at: idx)" in media
    and "store.removeMedia(at: idx)" in media,
)
check(
    "Pet identity retains name, species and breed field ownership",
    "$store.name" in identity
    and 'showSpeciesPicker = true' in identity
    and "showBreedPicker = true" in identity,
)
check(
    "Demographics retain age, gender, city and area actions",
    "store.ageMonths -= 1" in demographics
    and "store.ageMonths += 1" in demographics
    and "showGenderPicker = true" in demographics
    and "showCityPicker = true" in demographics
    and "showAreaPicker = true" in demographics,
)
check(
    "Story and adoption reason remain editable and accessible",
    "$store.details" in story
    and "$store.adoptionReason" in story
    and 'accessibilityIdentifier("adoptPet.storyField")' in story
    and 'accessibilityIdentifier("adoptPet.adoptionReasonField")' in story,
)
check(
    "Picker fields use the shared 48pt PP muted surface and border treatment",
    ".frame(maxWidth: .infinity, minHeight: 48)" in picker
    and "AdoptFormChrome.field" in picker
    and "AdoptFormChrome.border" in picker
    and "Language.isRTL() ? \"chevron.left\" : \"chevron.right\"" in picker
    and "maxHeight: 48" not in picker,
)
check(
    "Save draft remains available beside the single full-width primary dock action",
    "store.saveDraft()" in dock
    and 'accessibilityIdentifier("adoptPet.saveDraftButton")' in dock
    and 'accessibilityIdentifier("adoptPet.publishButton")' in dock
    and "minHeight: 54, maxHeight: 54" in dock
    and "frame(minHeight: 44)" in dock,
)
check(
    "Submission still completes through the existing store callback",
    "store.submitForm { success in" in dock and "if success {" in dock and "onSuccess()" in dock,
)
check(
    "iPad cockpit remains present and legacy picker arguments remain source-compatible",
    "private struct iPadAddAdoptPetCockpit: View" in SOURCE
    and "var icon: String? = nil" in picker
    and "var iconTint: Color = AdoptFormChrome.accentInk" in picker,
)
check(
    "Adoption persistence contracts remain in the existing store",
    "PPCommunityService.shared.submitAdoptionListing(payload: payload)" in SOURCE
    and "PPCommunityService.shared.updateAdoptionListing(payload: payload)" in SOURCE,
)
check(
    "Add Adopt Pet uses the dedicated adoption accent and adaptive adoption ink",
    "static let accent = Color.ppAdoptionAccent" in SOURCE
    and "static let accentInk = Color.ppAdoptionInk" in SOURCE
    and "static let accent = Color.ppAdoptionPrimary" not in SOURCE
    and "static let accent = Color.ppPrimary" not in SOURCE,
)
check(
    "Community adoption primary remains purple in both appearances",
    'dynamicHex(light: "6854A4", dark: "6854A4")' in between(
        "@objc static var ppAdoptionPrimary: UIColor {",
        "@objc static var ppAdoptionInk",
        DESIGN_SYSTEM,
    ),
)
light_accent = palette_token("Light", "quickActionAdoption")
dark_accent = palette_token("Dark", "quickActionAdoption")
check(
    "Dark text on the terracotta adoption action meets WCAG AA 4.5:1 in both appearances",
    "static let onAccent = Color(hex: 0x1B1B1B)" in SOURCE
    and "foregroundColor(AdoptFormChrome.onAccent)" in SOURCE
    and contrast_ratio("1B1B1B", light_accent) >= 4.5
    and contrast_ratio("1B1B1B", dark_accent) >= 4.5,
)
light_surface = palette_token("Light", "surface")
dark_surface = palette_token("Dark", "surface")
check(
    "Community adoption ink remains adaptive and meets WCAG AA on both surfaces",
    "static let accentInk = Color.ppAdoptionInk" in SOURCE
    and 'dynamicHex(light: "6854A4", dark: "B9A8F2")' in between(
        "@objc static var ppAdoptionInk: UIColor {",
        "@objc static var ppAdoptionSoftSurface",
        DESIGN_SYSTEM,
    )
    and contrast_ratio("6854A4", light_surface) >= 4.5
    and contrast_ratio("B9A8F2", dark_surface) >= 4.5,
)
check(
    "Terracotta progress accent meets 3:1 contrast against the surface track in both appearances",
    contrast_ratio(light_accent, light_surface) >= 3.0
    and contrast_ratio(dark_accent, dark_surface) >= 3.0,
)
check(
    "Progress rail uses the surface track for reliable contrast",
    "Capsule().fill(AdoptFormChrome.surface)" in SOURCE
    and ".fill(store.isFormReadyToSubmit ? AdoptFormChrome.success : AdoptFormChrome.accent)" in SOURCE,
)

print("20/20 Add Adopt Pet form parity and adoption accent checks passed")
