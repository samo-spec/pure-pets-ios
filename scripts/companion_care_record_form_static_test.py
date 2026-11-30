"""Source contracts for the companion care editor."""
from pathlib import Path
import unittest
S = (Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift").read_text()
E = S.split("private struct PPCompanionCareRecordEditor: View", 1)[1]
class CareRecordForm(unittest.TestCase):
    def test_engine_owns_five_fields(self):
        self.assertIn("PPCompanionCareRecordForm: UIViewRepresentable", S)
        self.assertIn("PPCompanionCareRecordForm(", E)
        self.assertNotIn("TextField(", E)
        self.assertNotIn("TextEditor(", E)
        for field in ("kind", "title", "date", "value", "notes"):
            self.assertIn('withIdentifier: "' + field + '"', S)
    def test_custom_header_and_font(self):
        self.assertNotIn(".toolbar {", E)
        self.assertIn("PPPetProfileFont.headline()", E)
        self.assertIn("RoundedRectangle(cornerRadius: 12", E)
        self.assertIn("PPPetEditorFormStyleFactory.detailsStyle", S)
    def test_save_and_privacy_preserved(self):
        for token in ("passport_owner_reported", "passport_document_reference_only", "journal.save(record: record", "kg.isFinite", "cleanTitle.count <= 120", "cleanValue.count <= 160", "cleanNotes.count <= 1200", "interactiveDismissDisabled", "journal.sessionValid"):
            self.assertIn(token, E)
if __name__ == "__main__": unittest.main()
