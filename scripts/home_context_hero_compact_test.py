from pathlib import Path
import unittest
views=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views'
source=(views/'HomeHeroV2View.swift').read_text()
hero=source.split('struct HomeHeroV2View: View',1)[1].split('struct HomeHeroV2PageArtwork: View',1)[0]
art=source.split('struct HomeHeroV2PageArtwork: View',1)[1].split('private func heroArtworkAsset',1)[0]
class CompactContextHero(unittest.TestCase):
    def test_category_artwork_restores_living_plate(self):
        self.assertIn('HomeHeroV2PageArtwork(',hero)
        self.assertIn('HomeHeroV2PageArtwork(', (views/'HomeCompanionIndexPages.swift').read_text())
        self.assertIn('.background(HomeHeroV2LivingPlate(accent: accent))',art)
        self.assertIn('HomeCompanionPortrait(urlString:',art)
        self.assertNotIn('Circle()',art)
    def test_temporary_bill_visibility_excludes_it_from_shared_sizing(self):
        self.assertIn('private var showsContextSmartBill: Bool { false }',hero)
        self.assertIn('showsContextSmartBill && onCompanionSignal != nil',hero)
        self.assertIn('if showsContextSignal(page)',hero)
        self.assertIn('if hasContextSignal, page.kind == .pet, let signal = page.companionSignal',hero)
        self.assertIn('contextPage(page, measuring: true)',hero)
    def test_indicator_and_routes_unchanged(self):
        self.assertIn('PPHomePageControl',hero.split('ZStack { contextStageSizing }',1)[0])
        self.assertIn('HomeHeroV2PagingGestureModifier',hero)
        self.assertIn('onCompanionSignal(page)',hero)
if __name__=='__main__': unittest.main()
