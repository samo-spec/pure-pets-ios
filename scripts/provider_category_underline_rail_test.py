from pathlib import Path

source = (Path(__file__).resolve().parents[1] /
          "Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift").read_text()

store = source.split("@MainActor\nfinal class PPProviderCompaniesStore", 1)[1].split("// MARK: - Screen View", 1)[0]
screen = source.split("struct PPProviderCompaniesScreen: View", 1)[1].split("// MARK: - Provider atlas", 1)[0]
hero = screen.split("private var discoveryHeader: some View", 1)[1].split("private var discoveryControls", 1)[0]
controls = screen.split("private var discoveryControls: some View", 1)[1].split("private var providerSearchField", 1)[0]
results = screen.split("private var resultsHeader: some View", 1)[1].split("private var resultsTitle", 1)[0]
sort_menu = screen.split("private var discoverySortMenu: some View", 1)[1].split("@ViewBuilder\n    private var content", 1)[0]
rail = source.split("private struct PPProviderBrowseCategoryRail: View", 1)[1].split("// MARK: - Provider atlas", 1)[0]
state = screen.split("private func state(", 1)[1]
card = source.split("private struct PPProviderCompanySwiftUICard: View", 1)[1].split("// MARK: - View Controller Wrapper", 1)[0]

checks = {
    "Pet species is the first discovery refinement": controls.index("discoverySuggestions") < controls.index("providerSearchField"),
    "All Pets maps to the existing nil category": 'id: 0' in screen and "guard categoryID != 0" in store and "selectedBrowseCategoryID = nil" in store,
    "Pet selection is echoed in results heading": 'provider_companies_results_for_pet_format' in screen and 'selectedBrowseCategoryID' in screen,
    "Search remains provider-only and accessible": 'providerCompanies.searchField' in screen and 'provider_companies_search_hint' in screen,
    "Search has a clear action with a 44pt target": '.frame(width: 44, height: 44)' in screen and 'store.searchQuery = ""' in screen,
    "One compact sort menu replaces the large sort rail": "private var discoverySortMenu" in screen and "providerCompanies.sortMenu" in screen and "PPProviderDiscoveryFilterRail" not in source,
    "All four existing sort modes remain store-owned": "DiscoveryMode.allCases" in sort_menu and "store.discoveryMode = mode" in sort_menu,
    "Sort copy matches verified/catalog semantics in Arabic and English": all(
        value in Path(__file__).resolve().parents[1].joinpath(f"Pure Pets/{language}.lproj/Localizable.strings").read_text()
        for language, value in [
            ("ar", '"provider_companies_discovery_featured" = "المزودون الموثقون";'),
            ("en", '"provider_companies_discovery_featured" = "Verified";'),
            ("ar", '"provider_companies_discovery_top_sellers" = "أكبر كتالوج";'),
            ("en", '"provider_companies_discovery_top_sellers" = "Largest catalog";'),
        ]
    ),
    "All Pets and species results copy localized in both languages": all(
        f'"{key}" =' in Path(__file__).resolve().parents[1].joinpath(f"Pure Pets/{language}.lproj/Localizable.strings").read_text()
        for language in ("ar", "en")
        for key in ("provider_companies_all_pets", "provider_companies_choose_pet", "provider_companies_results_for_pet_format")
    ),
    "Accessibility-size results toolbar reflows vertically": "if dynamicTypeSize.isAccessibilitySize" in results,
    "Clear action does not duplicate the no-results recovery action": "if store.hasActiveFilter && !store.visibleRecords.isEmpty" in results,
    "Active modes, category and query all expose recovery": "discoveryMode != .recommended" in store and "store.clearDiscovery()" in results,
    "Category chips expose selected state and stable IDs": ".accessibilityAddTraits(selected ? .isSelected : [])" in rail and 'providerCompanies.browseCategory.' in rail,
    "Category chips meet the 44pt touch target": ".frame(minWidth: 44, minHeight: 44)" in rail,
    "Search focus and category motion respect Reduce Motion": "reduceMotion ? nil : .easeOut(duration: 0.18)" in screen,
    "Loading, error, empty and no-results states remain distinct": all(key in screen for key in ["provider_companies_loading_title", "provider_companies_error_title", "provider_companies_empty_title_marketplace", "provider_companies_no_results_title"]),
    "State actions meet the 44pt target": ".frame(minWidth: 132, minHeight: 48)" in state,
    "Provider card implementation is retained": "private struct PPProviderCompanySwiftUICard: View" in source and "providerCompanyCard_" in card,
    "RTL-safe logical layout is used": ".leading" in hero and ".horizontal" in rail,
}
failed = [name for name, passed in checks.items() if not passed]
for name, passed in checks.items():
    print(("PASS " if passed else "FAIL ") + name)
print(f"{len(checks) - len(failed)}/{len(checks)} source checks passed")
if failed:
    raise SystemExit(1)
