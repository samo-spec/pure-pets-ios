import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
PETS = ROOT / "MainApp/UserFiles/PetsProfiles"
class AgendaContract(unittest.TestCase):
    def test_date_sections_and_identity(self):
        source = (PETS / "PPPetRemindersViewController.m").read_text()
        self.assertIn("pp_rebuildAgendaSections", source)
        self.assertIn("pp_reminderAtIndexPath:", source)
        self.assertIn("pp_indexForReminder:", source)
        self.assertIn("titleForHeaderInSection:", source)
    def test_quick_start_routes(self):
        source = (PETS / "PPPetRemindersViewController.m").read_text()
        editor = (PETS / "PPReminderEditorViewController.m").read_text()
        self.assertIn("initWithNewReminderType:", source)
        self.assertIn("initWithNewReminderType:", editor)
        self.assertIn("initWithReminder:nil", editor)
    def test_firebase_auth_module_import(self):
        source = (PETS / "PPPetRemindersViewController.m").read_text()
        self.assertIn("@import FirebaseAuth;", source)
        self.assertNotIn("FIRAuth.auth.", source)
    def test_localizations(self):
        for lang in ("ar", "en"):
            source = (ROOT / f"{lang}.lproj/Localizable.strings").read_text()
            for key in ("pet_agenda_title", "pet_agenda_empty_title", "pet_agenda_empty_detail", "pet_agenda_start"):
                self.assertIn(f'"{key}" =', source)
if __name__ == "__main__":
    unittest.main()
