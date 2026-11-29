"""Source-level companion passport integration contracts; not runtime proof."""
from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / "Pure Pets/MainApp/UserFiles/PetsProfiles"
M = ROOT / "Pure Pets/MainApp/UserFiles/UsesHelpers"
class PassportContract(unittest.TestCase):
    def test_species_is_not_written_to_breed(self):
        editor = (D / "PPPetProfileEditorViewController.m").read_text()
        self.assertNotIn("ws.pet.breed = kind.KindName", editor)
        self.assertIn("actualBreed", editor)
        self.assertIn("result > 3600", editor)
    def test_private_owner_data_is_not_serialized_into_shared_profile(self):
        model = (D / "PPPetProfile.m").read_text()
        manager = (M / "PPPetProfileManager.m").read_text()
        self.assertNotIn('@"ownerPassport"', model)
        self.assertIn("privatePassport", manager)
        self.assertIn("ownerReportedFields", manager)
        self.assertIn("fetchOwnerPassportForPetID", manager)
    def test_editor_routes_and_privacy(self):
        editor = (D / "PPPetProfileEditorSwiftUI.swift").read_text()
        self.assertIn("PPCompanionPassportSection", editor)
        self.assertIn("passport_owner_reported", editor)
        self.assertIn("passportTitle", editor)
if __name__ == "__main__": unittest.main()
