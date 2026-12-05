"""Source contracts for the provider species rail; not rendered-device proof."""
from pathlib import Path

source = (Path(__file__).resolve().parents[1] /
          "Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift").read_text()
suggestions = source.split("private var discoverySuggestions: some View", 1)[1].split("var body: some View", 1)[0]
rail = source.split("private struct PPProviderBrowseCategoryRail: View", 1)[1].split("// MARK: - Unified discovery filter", 1)[0]
checks = {
    "Full-width viewport independent of page inset": ".padding(.horizontal, -PPSpace.base)" in suggestions,
    "Only logical leading content inset": ".padding(.leading, PPSpace.base)" in rail and ".padding(.trailing," not in rail,
    "One horizontal scrolling rail": rail.count("ScrollView(.horizontal, showsIndicators: false)") == 1,
    "One moving selection underline": rail.count("Capsule(style: .continuous)") == 1 and "anchors[selection]" in rail and "bounds.midX" in rail,
    "Stable label geometry and minimum touch area": ".frame(minWidth: 44, minHeight: 44)" in rail and ".fixedSize(horizontal: true, vertical: false)" in rail,
    "No selected pill backgrounds or checkmark duplication": ".strokeBorder(" not in rail and 'systemName: "checkmark"' not in rail,
    "Motion accessibility and RTL-safe layout": "reduceMotion ? nil : .spring" in rail and "reduceMotion ? nil : .easeOut" in rail and '.rightToLeft : .leftToRight' in source,
    "State owner and tap-again clearing preserved": "onSelect: { store.selectBrowseCategory($0) }" in suggestions and "selectedBrowseCategoryID == categoryID ? nil : categoryID" in source,
    "Accessible selected state and stable identifiers": ".accessibilityAddTraits(selected ? .isSelected : [])" in rail and "providerCompanies.browseCategory." in rail,
    "Search and sort control remain present": "$store.searchQuery" in source and "PPProviderDiscoveryFilterRail(selection: $store.discoveryMode)" in source,
}
for name, passed in checks.items():
    assert passed, name
    print("PASS", name)
print(f"{len(checks)}/{len(checks)} source checks passed")
