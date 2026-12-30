"""Static coverage for the adoption discovery surface, separate from device tests."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
FOLDER = ROOT / "MainApp" / "AdoptPet"
SCREEN = (FOLDER / "AdoptPetListScreen.swift").read_text(encoding="utf-8")
STORE = (FOLDER / "AdoptPetSwiftUIStore.swift").read_text(encoding="utf-8").split("// MARK: - Adopt Pet Details Store")[0]
PHONE = SCREEN.split("private struct AdoptPetList_iPhone: View {", 1)[1].split("// MARK: - iPad Dedicated Architecture", 1)[0]
LEAD = SCREEN.split("private struct AdoptPetLeadCard: View {", 1)[1].split("private struct AdoptPetCompanionCard", 1)[0]


class AdoptionDiscoverySourceChecks(unittest.TestCase):
    def test_only_navigation_is_pinned_and_constrained_layout_scrolls(self):
        self.assertEqual(PHONE.count(".safeAreaInset(edge: .top, spacing: 0)"), 1)
        scroll, pinned = PHONE.split(".safeAreaInset(edge: .top, spacing: 0)")
        self.assertIn("if large || verticalSize == .compact { titleRow }", scroll)
        self.assertIn("searchRow", scroll)
        header = pinned.split(".onChange(", 1)[0]
        self.assertNotIn("searchRow", header)
        self.assertIn("if !large && verticalSize != .compact", header)
        self.assertIn("ignoresSafeArea(.container, edges: .top)", header)

    def test_profile_and_discovery_keep_document_identity(self):
        for token in ("onSelectPet(model)", "onAddPet()", "close()", "store.refresh()",
                      "store.clearFilters()", "store.shouldShowCachedBanner", "MainKindsArrayManager.shared()",
                      r"ForEach(pets, id: \.documentID)", "store.loadNextIfNeeded(current: pet)",
                      "$0.documentID == pet.documentID", "store.preserveProfileContext(for: model)"):
            self.assertIn(token, PHONE)
        self.assertIn("model.visibility == 0", STORE)
        self.assertIn("pageIDs.insert(identifier).inserted", STORE)
        self.assertIn("seen.insert($0.documentID).inserted", STORE)
        self.assertIn("TabView(selection: selection)", LEAD)
        self.assertIn(".tag(model.documentID)", LEAD)
        self.assertNotIn("heart.fill", LEAD)

    def test_comparison_is_local_reversible_and_disallows_self(self):
        self.assertIn("otherID != current.documentID", PHONE)
        self.assertIn("current.documentID == selectedID", PHONE)
        self.assertIn("otherMissing = !ids.contains(other)", PHONE)
        self.assertIn("adopt_browse_expired", PHONE)
        self.assertIn("choosing ? pets.filter { $0.documentID != current.documentID } : pets", PHONE)
        self.assertIn("partner.documentID != current.documentID", PHONE)
        self.assertEqual(PHONE.count("comparisonHeader(first, index: 0)"), 2)
        self.assertEqual(PHONE.count("comparisonHeader(second, index: 1)"), 2)
        self.assertIn("adopt_browse_unknown", PHONE)
        self.assertIn("page = .portrait", PHONE)
        self.assertNotIn("PPCommunityService", PHONE)
        self.assertNotIn("UserDefaults", PHONE)
        for key in ("adopt_browse_breed", "adopt_browse_age", "gender", "adopt_browse_place"):
            self.assertIn(f'compareField("{key}"', PHONE)

    def test_saved_results_cannot_masquerade_as_live_availability(self):
        self.assertIn("cached: store.shouldShowCachedBanner", PHONE)
        self.assertIn("adopt_browse_cached", LEAD)
        self.assertIn("else if pet.visibility == 0", LEAD)
        self.assertIn("!hasUnresolvedFilters && (hasStaleConnectionIssue", STORE)
        self.assertIn("!store.hasMore", PHONE)
        self.assertIn("!store.hasActiveFilters", PHONE)

    def test_profile_return_and_cancellation(self):
        self.assertIn("previous.viewer ==", STORE)
        self.assertIn("model.ownerID != viewer", STORE)
        self.assertIn("hasAppendedPages", STORE)
        self.assertIn("store.revalidateAfterAdding()", PHONE)
        for task in ("moreTask", "retryTask", "loadTask", "filterTask"):
            self.assertIn(task + "?.cancel()", STORE.split("func stopObserving()", 1)[1].split("func refresh()", 1)[0])
        self.assertIn("store.filterRevision", PHONE)
        self.assertIn("filterRevision += 1", STORE)
        self.assertIn("self.observationGeneration == expected", STORE)

    def test_filter_sheet_commits_once_and_keeps_query(self):
        sheet = PHONE.split("private var filterSheet:", 1)[1].split("private func choice", 1)[0]
        self.assertEqual(sheet.count("store.setBrowseFilters("), 1)
        self.assertNotIn("store.searchText =", sheet)
        self.assertIn("store.selectedKindID", PHONE)
        self.assertIn("store.selectedGender", PHONE)
        self.assertIn("store.searchText", PHONE)
        apply = STORE.split("func setBrowseFilters", 1)[1].split("func clearFilters()", 1)[0]
        self.assertIn("isClearingFilters = true", apply)
        self.assertEqual(apply.count("scheduleFilterReload("), 1)
        self.assertNotIn("searchText =", apply)
        self.assertLess(STORE.index("observationGeneration += 1", STORE.index("private func scheduleFilterReload")),
                        STORE.index("Task.sleep", STORE.index("private func scheduleFilterReload")))
        self.assertGreaterEqual(STORE.count("guard generation == observationGeneration"), 2)

    def test_recovery_and_authoritative_paging(self):
        for token in ("store.isLoading && store.pets.isEmpty", "store.hasUnresolvedFilters",
                      "store.isOffline", "store.errorMessage", "store.discoveryPaused", "store.isFiltering",
                      "adopt_list_no_results_title", "adopt_list_empty_title", "store.requestRefresh()",
                      "store.requestNextPage()", "store.isLoadingMore"):
            self.assertIn(token, PHONE)
        self.assertIn("page.featureDisabled", STORE)
        self.assertIn("nextCursor != page.nextCursor", STORE)
        self.assertIn("PPCommunityService.shared.browseAdoption(", STORE)
        self.assertIn("cursor: reset ? nil : nextCursor", STORE)
        self.assertIn("limit: 24", STORE)
        for key in ("categoryId", "gender", "cityId"):
            self.assertIn('filters["' + key + '"]', STORE)

    def test_accessibility_scaling_and_direction(self):
        for token in ("@AccessibilityFocusState", "chevron.backward", "large || verticalSize",
                      ".accessibilityAddTraits(active ? .isSelected", "frame(width: 44, height: 44)",
                      "accessibilityReduceMotion", "adopt_detail_media_unavailable"):
            self.assertIn(token, PHONE)
        self.assertIn(".accessibilityAdjustableAction", LEAD)
        self.assertIn("if reduceMotion || pets.count == 1", LEAD)
        self.assertIn("adopt_list_clear_search", SCREEN)
        self.assertIn(".focused(isFocused)", SCREEN)
        self.assertIn("private struct AdoptPetList_iPad", SCREEN)
        self.assertIn("private struct AdoptPetCompanionCard", SCREEN)
        self.assertIn("if scrollActions { filterActions }", PHONE)
        self.assertIn("adoptionThumbnailWidth", PHONE)
        self.assertIn('systemName: "chevron.forward"', PHONE)

    def test_bilingual_strings_and_format_arguments(self):
        references = set(re.findall(r'"(adopt_browse_\w+)"', SCREEN))
        self.assertGreaterEqual(len(references), 20)
        forms = []
        for language in ("ar", "en"):
            strings = (ROOT / f"{language}.lproj" / "Localizable.strings").read_text(encoding="utf-8")
            for key in set(re.findall(r'PPAdoptLang\("([^"]+)"\)', SCREEN)) | {"gender", "adopt_browse_breed"}:
                self.assertRegex(strings, rf'(?m)^"{re.escape(key)}"\s*=', f"{language}: {key}")
            values = re.findall(r'^"(adopt_browse_\w+)"\s*=\s*"([^"]+)";', strings, re.M)
            self.assertEqual(len(values), len(references))
            self.assertSetEqual(set(dict(values)), references)
            forms.append({k: re.findall(r"%(?:ld|@)", v) for k, v in values})
        self.assertEqual(*forms)


if __name__ == "__main__":
    unittest.main()
