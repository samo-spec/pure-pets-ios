from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
VIEWS = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
HOME = (VIEWS / "HomeView.swift").read_text()
HERO = (VIEWS / "HomeHeroV2View.swift").read_text()


class PetCategoryMismatchArtwork(unittest.TestCase):
    def test_only_a_signed_in_active_pet_and_concrete_mismatch_enable_it(self):
        state = HOME.split("private var shouldEnlargeCategoryArtworkForPetMismatch", 1)[1].split("@ViewBuilder", 1)[0]
        for token in (
            "store.state.isUserLoggedIn",
            "store.selectedPriorityPet",
            "store.state.selectedMainKindID",
            "selectedPet.categoryID > 0",
            "selectedPet.categoryID != selectedCategoryID",
            "HomeModelAdapter.mainKindID($0.raw) == selectedPet.categoryID",
            "HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID",
        ):
            self.assertIn(token, state)
        self.assertIn("else { return false }", state)

    def test_state_is_forwarded_to_v2_and_only_marketplace_artwork(self):
        self.assertIn("expandsCategoryArtworkForPetMismatch: shouldEnlargeCategoryArtworkForPetMismatch", HOME)
        self.assertIn("expandsCategoryArtworkForPetMismatch: expandsCategoryArtworkForPetMismatch", HOME)
        self.assertIn("categoryArtworkExpansionProgress: page.kind == .marketplace", HERO)
        self.assertIn("? resolvedPetMismatchArtworkExpansionProgress : 0", HERO)

    def test_artwork_and_plate_scale_as_one_top_anchored_composition(self):
        artwork = HERO.split("struct HomeHeroV2PageArtwork: View", 1)[1].split("private func heroArtworkAsset", 1)[0]
        self.assertIn(".background(HomeHeroV2LivingPlate(accent: accent))", artwork)
        self.assertIn(".scaleEffect(categoryArtworkScale, anchor: .top)", artwork)
        self.assertIn(".frame(width: side, height: side, alignment: .top)", artwork)
        self.assertIn("petCategoryMismatchArtworkScale: CGFloat = 1.34", HERO)
        self.assertIn("petCategoryMismatchArtworkMaxSide: CGFloat = 128", HERO)

    def test_animation_is_interruptible_and_respects_accessibility_and_scroll(self):
        artwork = HERO.split("struct HomeHeroV2PageArtwork: View", 1)[1].split("private func heroArtworkAsset", 1)[0]
        hero = HERO.split("struct HomeHeroV2View: View", 1)[1].split("struct HomeHeroV2PageArtwork: View", 1)[0]
        self.assertIn("@State private var petMismatchArtworkExpansionProgress: CGFloat? = nil", hero)
        self.assertIn("withAnimation(.spring(response: 0.34, dampingFraction: 0.90))", hero)
        self.assertIn("!reduceMotion && !verticalScrollActive", hero)
        self.assertIn("setPetMismatchArtworkExpansion", hero)
        self.assertIn("categoryArtworkExpansionProgress: page.kind == .marketplace", hero)
        self.assertIn("categoryArtworkExpansionProgress: CGFloat = 0", artwork)
        self.assertIn("min(max(categoryArtworkExpansionProgress, 0), 1)", artwork)

    def test_matching_pet_tint_and_other_artwork_contracts_remain_separate(self):
        tint = HOME.split("private var activeHeroPetCategoryAccent", 1)[1].split("private var shouldEnlargeCategoryArtworkForPetMismatch", 1)[0]
        self.assertIn("selectedPet.categoryID == selectedCategoryID", tint)
        self.assertIn("return category.accent", tint)
        self.assertIn("if page.kind == .pet", HERO.split("struct HomeHeroV2PageArtwork: View", 1)[1])


if __name__ == "__main__":
    unittest.main(verbosity=2)
