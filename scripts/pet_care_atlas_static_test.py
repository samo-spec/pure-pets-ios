from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pure Pets/MainApp/ModrenAppVC/PetCare/PPPetCareDiscoveryView.m"
s=p.read_text()
assert "pp_updateCareAtlasMark" in s
assert "petCare.atlas" in s
assert "fetchLottieJSONFromFirebasePath" not in s
assert "NSURLSession" not in s
assert "[_stack addArrangedSubview:_resultStack]" in s
assert "_finderConsoleSurface.layer.borderWidth = 0.0" in s
assert "UIAccessibilityIsReduceMotionEnabled()" in s
assert "fittingHeightForWidth:" in s
print("Care Atlas presentation contracts passed")
