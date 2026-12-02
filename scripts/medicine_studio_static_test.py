from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Pure Pets"
care=root/"MainApp/ModrenAppVC/PetCare"
screen=(care/"PPMedicineViewerScreen.swift").read_text()
vc=(care/"PPPetCareViewerVC.m").read_text()
bar=(root/"DesignFiles/PP/PPNAV/PPBottomBar.m").read_text()
assert "medicineStudioCanvas" in screen
assert "medicineStudioCard" in screen
assert "snapshot.descriptionText" in screen and ".textSelection(.enabled)" in screen
assert "snapshot.species" in screen and "snapshot.discoveryContext" in screen
assert "snapshot.canReturnToCare" in screen and "AppRemoteImage(" in screen
assert "PPBBCartMedicineAccent" in bar
assert "PPPetCareCartQuantityForMedicine" in vc and "safeQuantity = MIN" in vc
assert "medicineHost.view.bottomAnchor constraintEqualToAnchor:self.dockViewport.topAnchor" in vc
assert "preferredHeightForWidth" in bar and "UIContentSizeCategoryIsAccessibilityCategory" in bar
print("Medicine studio source contracts passed")
