from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
SCREEN = (ROOT / "MainApp/AdoptPet/AdoptPetListScreen.swift").read_text(encoding="utf-8")
PHONE = SCREEN.split("private struct AdoptPetList_iPhone: View {", 1)[1].split("// MARK: - iPad Dedicated Architecture", 1)[0]
DECK = PHONE.split("// MARK: - Source-Bound Unified Adoption Discovery Deck", 1)[1].split("// MARK: - iPhone Content States", 1)[0]
SEARCH = SCREEN.split("private struct AdoptSearchField: View {", 1)[1].split("// MARK: - Components: Adoption Guidance Tips", 1)[0]

class ApexAdoptionUnifiedDeckTests(unittest.TestCase):
    def test_one_discovery_deck_owns_header_hero_and_filter_area(self):
        self.assertIn("discoveryDeck", PHONE)
        self.assertIn("navigationHeader", DECK)
        self.assertIn("editorialHeroDeck", DECK)
        self.assertIn("discoveryCockpit", DECK)
        self.assertIn("activeStateContent", PHONE)
        self.assertIn("RoundedRectangle(cornerRadius: PPCorner.hero", DECK)
        self.assertNotIn("navigationHeader\n                .zIndex", PHONE)

    def test_all_original_data_bindings_and_routes_survive(self):
        for token in (
            "onClose()", "onAddPet()", "onSelectPet(leadPet)",
            "store.searchText", "store.selectedKindID", "store.selectedGender",
            "MainKindsArrayManager.shared()", "store.clearFilters()",
            "store.filteredPets", "$0.visibility == 0",
            "store.loadNextIfNeeded(current: pet)", "store.refresh()",
            "store.shouldShowCachedBanner"
        ):
            self.assertIn(token, PHONE, token)

    def test_loading_error_offline_empty_and_filtered_zero_survive(self):
        for token in (
            "store.isLoading && store.pets.isEmpty",
            "store.isOffline && store.pets.isEmpty",
            "let error = store.errorMessage",
            "} else if store.pets.isEmpty {",
            "} else if store.filteredPets.isEmpty {",
            "populatedContent"
        ):
            self.assertIn(token, PHONE)

    def test_accessibility_dynamic_type_and_rtl(self):
        self.assertIn("dynamicTypeSize.isAccessibilitySize", DECK)
        self.assertIn("layoutDirection == .rightToLeft", DECK)
        self.assertIn('AdoptFont.bold(31, relativeTo: .largeTitle)', DECK)
        self.assertIn("adoptionAccentInk", DECK)
        self.assertIn("frame(minHeight: 44)", DECK)
        self.assertIn(".accessibilityAddTraits(isSelected", DECK)
        self.assertIn("embeddedInDeck: true", DECK)
        self.assertIn(".focused(isFocused)", SEARCH)
        self.assertIn("frame(width: 44, height: 44)", SEARCH)
        self.assertIn('accessibilityLabel(PPAdoptLang("adopt_list_clear_search"))', SEARCH)

    def test_visible_localized_strings_exist_in_arabic_and_english(self):
        references = set(re.findall(r'PPAdoptLang\("([^"]+)"\)', DECK))
        for language in ("ar", "en"):
            strings = (ROOT / f"{language}.lproj/Localizable.strings").read_text(encoding="utf-8")
            for key in references:
                self.assertIn(f'"{key}" =', strings, f"{language}: {key}")

    def test_ipad_card_detail_and_search_shared(self):
        self.assertIn("private struct AdoptPetList_iPad: View", SCREEN)
        self.assertIn("private struct AdoptPetLeadCard: View", SCREEN)
        self.assertIn("private struct AdoptPetCompanionCard: View", SCREEN)
        self.assertIn("private struct AdoptPetStatePanel: View", SCREEN)
        self.assertIn("private struct AdoptSearchField: View", SCREEN)
        self.assertIn("var embeddedInDeck: Bool = false", SEARCH)

if __name__ == "__main__":
    unittest.main()
