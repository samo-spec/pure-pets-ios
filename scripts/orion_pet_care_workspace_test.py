#!/usr/bin/env python3
"""Source guards; rendered geometry and frame pacing require physical-device evidence."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]/"Pure Pets"
CARE=ROOT/"MainApp/ModrenAppVC/PetCare"
HOME=ROOT/"MainApp/ModrenAppVC/SwiftUIHome"
class CareWorkspace(unittest.TestCase):
    def test_generic_care_gateway_opens_medicines_not_doctors(self):
        home=(HOME/"Views/HomeView.swift").read_text()
        store=(HOME/"State/HomeStore.swift").read_text()
        self.assertIn("open: store.openPetCareDirectory",home)
        self.assertIn("action: store.openPetCareDirectory",home)
        self.assertIn("func openPetCareDirectory()",store)
        self.assertIn("router.openPharmacy(mainKind: selectedMainKind)",store.split("func openPetCareDirectory()",1)[1].split("}",1)[0])
        self.assertIn("router.openVeterinaryCare(mainKind: selectedMainKind)",store)
    def test_workspace_and_recovery_have_one_container(self):
        s=(CARE/"PPPetCareDiscoveryView.m").read_text()
        self.assertIn("petCare.workspace",s)
        self.assertIn("petCare.sectionRail",s)
        self.assertIn("[_finderStack addArrangedSubview:intro]",s)
        self.assertIn("[_stateStack addArrangedSubview:_alternateButton]",s)
        self.assertIn("[_stateIcon.centerXAnchor constraintEqualToAnchor:iconLine.centerXAnchor]",s)
    def test_motion_is_interruptible_and_accessible(self):
        s=(CARE/"PPPetCareDiscoveryView.m").read_text()
        self.assertIn("pp_updateSectionIndicatorAnimated:",s)
        self.assertIn("UIViewAnimationOptionBeginFromCurrentState",s)
        self.assertIn("UIAccessibilityIsReduceMotionEnabled()",s)
    def test_care_grid_keeps_real_data_and_measures_same_layout(self):
        s=(CARE/"PPPetCareViewController.m").read_text()
        self.assertIn("vm.preferredAspectRatio = 1.0",s)
        self.assertIn("PPPetCareCanvasColor()",s)
        self.assertIn("cell.usesCarePalette = YES",s)
        self.assertIn("discoveryFittingHeightForViewModel:vm",s)
        self.assertIn("pp_universalViewModelForMedicine:",s)
    def test_medicine_card_specific_layout_and_measurement(self):
        s=(ROOT/"MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
        self.assertIn("private var careMedicineInformation: some View",s)
        self.assertIn("measurementStore.usesCarePalette = isCareMedicine",s)
        self.assertIn("palette: isCareMedicine ? .petCare : .purePets",s)
        self.assertIn("isCareMedicine ? 44",s)
if __name__=="__main__":unittest.main(verbosity=2)
