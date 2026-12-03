from pathlib import Path
import unittest
S=(Path(__file__).resolve().parents[1]/"Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift").read_text()
class GuidedFlow(unittest.TestCase):
    def test_single_entry_and_step_order(self):
        self.assertIn('guidedIDs = ["nutrition", "lifestyle", "preventive", "identification", "habitat"]',S)
        self.assertIn('PPPassportGuidedSheet(initial: store.passportFields',S)
    def test_all_guided_rows_are_pickers(self):
        self.assertIn('if selectionOnly { type = .picker }',S)
        self.assertIn('selectionOnly: true',S)
    def test_next_does_not_require_answers(self):
        self.assertIn('if step < groups.count - 1 { step += 1 }',S)
        self.assertIn('onApply(draft)',S)
    def test_exact_references_never_get_fake_options(self):
        self.assertIn('case "microchip", "tag", "registration", "passportReference": return []',S)
        self.assertIn('UIPasteboard.general.string',S)
if __name__ == '__main__': unittest.main()
