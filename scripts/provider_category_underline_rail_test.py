from pathlib import Path
import re

source = (Path(__file__).resolve().parents[1] /
          "Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift").read_text()

store = source.split("@MainActor\nfinal class PPProviderCompaniesStore", 1)[1].split("// MARK: - Screen View", 1)[0]
screen = source.split("struct PPProviderCompaniesScreen: View", 1)[1].split("// MARK: - Provider atlas", 1)[0]
hero = screen.split("private func discoveryHeader(", 1)[1].split("private func discoveryControls(", 1)[0]
controls = screen.split("private func discoveryControls(", 1)[1].split("private var providerSearchField", 1)[0]
results = screen.split("private func resultsHeader(", 1)[1].split("private var resultsTitle", 1)[0]
sort_menu = screen.split("private var discoverySortMenu: some View", 1)[1].split("@ViewBuilder\n    private func content", 1)[0]
rail = source.split("private struct PPProviderBrowseCategoryRail: View", 1)[1].split("// MARK: - Provider atlas", 1)[0]
state = screen.split("private func state(", 1)[1]
card = source.split("private struct PPProviderCompanySwiftUICard: View", 1)[1].split("// MARK: - View Controller Wrapper", 1)[0]

app = Path(__file__).resolve().parents[1] / "Pure Pets"
artwork = source.split("private struct PPProviderSpotlightArtwork: View", 1)[1].split("private struct PPProviderBrowseCategoryRail", 1)[0]
spotlight_keys = set(re.findall(r'"(provider_spotlight_[a-z_]+)"', source))
localizations = [(app / f"{lang}.lproj/Localizable.strings").read_text() for lang in ("ar", "en")]

checks = {
    "Hero and grid use the same filtered results": (
        screen.count("store.visibleRecords") == 1
        and "discoveryHeader(selected, count: providers.count)" in screen
        and "content(providers)" in screen and "ForEach(providers," in screen
    ),
    "All pets uses the cat and dog pair, individual tabs use their own artwork": (
        'portrait("homeHeroCat")' in artwork and 'portrait("homeHeroDog")' in artwork
        and "PPProviderSpotlightArtwork(asset: selected.artwork)" in hero
        and all(f'artwork: "homeHero{pet}"' in source for pet in ("Cat", "Dog", "Bird", "Fish", "Rabbit"))
    ),
    "Decorative artwork mirrors with language and yields to larger text": (
        "direction == .leftToRight" in artwork and "!dynamicTypeSize.isAccessibilitySize" in hero
        and ".accessibilityHidden(true)" in hero
    ),
    "Pet tabs have a non-color selection indicator and overflow horizontally": (
        ".overlay(alignment: .bottom)" in rail and ".opacity(selected ? 1 : 0)" in rail
        and "ScrollView(.horizontal" in rail and "proxy.scrollTo(targetID" in rail
    ),
    "An empty query with no matches offers filter-specific guidance": (
        'hasQuery ? "provider_companies_no_results_subtitle" : "provider_spotlight_no_filter_matches"' in screen
    ),
    "Every spotlight label has exactly one translation per language": (
        bool(spotlight_keys) and all(table.count(f'"{key}" =') == 1 for key in spotlight_keys for table in localizations)
    ),
    "Search uses appropriate store and pharmacy placeholders": (
        "provider_spotlight_search_store" in screen and "provider_spotlight_search_pharmacy" in screen
        and "record.displayName, record.aboutText, record.cityText" in store
    ),
    "Pet species is the first discovery refinement": controls.index("PPProviderBrowseCategoryRail(") < controls.index("providerSearchField"),
    "All Pets maps to the existing nil category": (
        'static let all = Self(id: 0,' in source and "PPProviderBrowseSuggestion.all" in screen
        and "selected = suggestion.id == (selection ?? 0)" in rail
        and "guard categoryID != 0" in store and "selectedBrowseCategoryID = nil" in store
    ),
    "Tabs follow available products and retain the active filter": (
        "kinds.insert(item.petMainCategoryID)" in store and "store.availableBrowseKinds" in screen
        and "suggestion.id == store.selectedBrowseCategoryID" in screen
        and "return [1, 11]" in store and "return [8, 12]" in store
    ),
    "Pet selection is reflected in the spotlight heading": 'provider_companies_results_for_pet_format' in hero and 'store.selectedBrowseCategoryID' in screen and 'spotlightTitle(for: selected)' in hero,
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
    "Clear action does not duplicate the no-results recovery action": "if store.hasActiveFilter && hasResults" in results and "resultsHeader(hasResults: !providers.isEmpty)" in screen,
    "Active modes, category and query all expose recovery": "discoveryMode != .recommended" in store and "store.clearDiscovery()" in results,
    "Pet tabs expose selected state and stable IDs": ".accessibilityAddTraits(selected ? .isSelected : [])" in rail and 'providerCompanies.browseCategory.' in rail,
    "Pet tabs meet the 44pt touch target": ".frame(minWidth: 44, minHeight: 44)" in rail,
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
