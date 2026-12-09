from pathlib import Path
root = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/PetCare"
view = (root / "PPPetCareDiscoveryView.m").read_text()
controller = (root / "PPPetCareViewController.m").read_text()
assert "pp_presentCareKindPicker" in controller
assert "pp_presentCareFilterPicker" in controller
assert "PPSelectOptionPresentationSheet" in controller
assert "MKM.MainKindsArray" in controller
assert "self.selectedSection != menuSection" in controller
assert "pp_applyFiltersAndReload" in controller
assert "PPPetCareCareStudioSurface" in view
assert "_finderConsoleSurface.layer.shadowOpacity = 0.0" in view
assert "fittingHeightForWidth:" in view
assert "UIAccessibilityIsReduceMotionEnabled()" in view
print("Pet Care discovery source contracts passed")

assert "_sectionBaseline" in view
assert "target.size.height = 3.0" in view
assert "PPPetCareSurfaceColor()" in view
assert "[_finderStack addArrangedSubview:_resultStack]" in view
print("Pet Care Deck UI contracts passed")
