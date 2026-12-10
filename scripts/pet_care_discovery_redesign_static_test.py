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

# The deck's visual surface must continue behind the status-bar safe area,
# while the scrollable content itself remains pinned below that safe area.
controller_helpers = (root / "PetCareHelpers.h").read_text()
assert "deckSafeAreaBackgroundView" in controller
assert "deckSafeAreaTintLayer" in controller
assert "constraintEqualToAnchor:self.view.topAnchor" in controller
assert "constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor" in controller
assert "PPPetCareApplyDeckTintLayer" in controller
assert "PPPetCareApplyDeckTintLayer" in view
assert "PPPetCareApplyDeckTintLayer" in controller_helpers
assert "self.deckSafeAreaBackgroundView.backgroundColor = PPPetCareSurfaceColor()" in controller
assert "self.deckSafeAreaTintLayer.frame = self.deckSafeAreaBackgroundView.bounds" in controller
assert "UIAccessibilityReduceTransparencyStatusDidChangeNotification" in controller
assert "self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast" in controller
assert "[self.collectionView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor]" in controller
print("Pet Care top-deck safe-area background contracts passed")
