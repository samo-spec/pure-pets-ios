"""Regression guards for the shared passport group editor and date composer."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
S=(ROOT/"Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift").read_text()
E=S.split("private struct PPCompanionPassportEditorSheet: View",1)[1].split("private struct PPCompanionPassportConnections:",1)[0]
class PassportFormEngine(unittest.TestCase):
    def test_all_groups_share_engine_and_header(self):
        self.assertIn("PPPassportGroupForm: UIViewRepresentable", S)
        self.assertIn("PPPassportGroupForm(", E)
        self.assertIn("PPPetSheetHeader(", E)
        for native in (".toolbar {","TextField(","TextEditor(","DatePicker(",".pickerStyle("):
            self.assertNotIn(native,E)
    def test_custom_options_and_dates(self):
        self.assertIn("PPPetDateComposer(", E)
        self.assertIn("passport_choice_",E)
        self.assertIn("PPPetProfileFont.body()", E)
        self.assertIn("passport_clear_date", S)
        self.assertIn("PPPetDateField", S)
    def test_preserve_private_draft_validation(self):
        self.assertIn("prefix(800)", S)
        for token in ( "value.isFinite", "value <= 10_000", "onApply(clean)", "interactiveDismissDisabled", "passport_owner_reported"):
            self.assertIn(token,E)
if __name__=="__main__": unittest.main()
