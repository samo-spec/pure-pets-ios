"""Source-contract regression for Add Adopt Pet parity with Add New Ad."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Pure Pets/MainApp/AdoptPet/AddAdoptPetScreen.swift").read_text()


def between(start: str, end: str, source: str = SOURCE) -> str:
    a = source.index(start)
    b = source.index(end, a + len(start))
    return source[a:b]


def check(name: str, condition: bool) -> None:
    assert condition, name
    print("PASS", name)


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
    and "var iconTint: Color = AdoptFormChrome.accent" in picker,
)
check(
    "Adoption persistence contracts remain in the existing store",
    "PPCommunityService.shared.submitAdoptionListing(payload: payload)" in SOURCE
    and "PPCommunityService.shared.updateAdoptionListing(payload: payload)" in SOURCE,
)
check(
    "Adoption composer uses only the scoped adoption accent instead of global brand primary",
    "static let accent = Color(uiColor: UIColor.ppAdoptionAccent)" in SOURCE
    and "static let accent = Color(uiColor: UIColor.ppPrimary)" not in SOURCE,
)

print("14/14 Add Adopt Pet form parity source-contract checks passed")
