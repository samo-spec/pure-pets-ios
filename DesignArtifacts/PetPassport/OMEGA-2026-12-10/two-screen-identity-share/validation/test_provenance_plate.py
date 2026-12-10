from pathlib import Path
import subprocess
import unittest

ROOT = Path("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS")
SOURCE = ROOT / "Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift"
AR = (ROOT / "Pure Pets/ar.lproj/Localizable.strings").read_text()
EN = (ROOT / "Pure Pets/en.lproj/Localizable.strings").read_text()
CURRENT = SOURCE.read_text()
BASELINE = subprocess.check_output(
    ["git", "show", "HEAD:Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift"],
    cwd=ROOT, text=True
)

def section(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class ProvenancePlateContracts(unittest.TestCase):
    def test_share_renderer_remains_allowlisted(self):
        renderer = section(CURRENT, "private enum PPPetPassportShareCardRenderer {", "final class PPPetPassportPresentationStore")
        self.assertIn("render(name: String, species: String?, breed: String?, portrait: UIImage?)", renderer)
        self.assertIn('PPPetLang("passport_owner_reported")', renderer)
        for forbidden in ("ownerPassport", "ownerCareRecords", "verifiedCareRecords", "birthDate", "microchip", "registration", "accountUID", "sex"):
            self.assertNotIn(forbidden, renderer)

    def test_owner_fields_are_visually_separated_from_public_identity(self):
        identity = section(CURRENT, "private var identityPage: some View {", "private var ownerIdentityFacts: some View")
        owner_facts = section(CURRENT, "private var ownerIdentityFacts: some View {", "private func ownerFact")
        self.assertIn('passport_folio_owner_details', identity)
        self.assertIn("ownerIdentityFacts", identity)
        self.assertIn('passport_owner_reported', identity)
        self.assertIn('passport.fields["birthDate"]', owner_facts)
        self.assertIn('passport.fields["sex"]', owner_facts)
        self.assertNotIn('passport.fields["birthDate"]', identity)

    def test_share_sheet_uses_the_current_preview_image(self):
        present = section(CURRENT, "private func presentShareSheet() {", "private var shareAccessibilityText")
        self.assertIn("if shareCard == nil { refreshShareCard() }", present)
        self.assertIn("shareItems = [currentShareCard]", present)
        self.assertNotIn("shareItems = [shareCard]", present)

    def test_dynamic_type_reduce_motion_and_rtl_are_explicit(self):
        screen = section(CURRENT, "struct PPPetPassportFolioScreen: View {", "/// UIKit keeps the navigation stack")
        self.assertIn("@Environment(\\.dynamicTypeSize) private var typeSize", screen)
        self.assertIn("@Environment(\\.accessibilityReduceMotion) private var reduceMotion", screen)
        self.assertIn("if typeSize.isAccessibilitySize", screen)
        self.assertIn("if reduceMotion", screen)
        self.assertIn("bidiIsolate", screen)
        self.assertIn("Language.isRTL()", CURRENT)

    def test_share_scope_and_privacy_copy_are_localized(self):
        for key in ("passport_folio_owner_details", "passport_folio_share_includes", "passport_folio_share_private_title"):
            self.assertIn(f'"{key}"', AR)
            self.assertIn(f'"{key}"', EN)

    def test_care_page_is_byte_identical_to_baseline(self):
        before = section(BASELINE, "private var carePage: some View {", "private var loadingRecords: some View")
        after = section(CURRENT, "private var carePage: some View {", "private var loadingRecords: some View")
        self.assertEqual(before, after)

if __name__ == "__main__":
    unittest.main(verbosity=2)
