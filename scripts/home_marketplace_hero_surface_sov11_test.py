from pathlib import Path
import unittest
source = (Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift').read_text()
class MarketplaceSurfaceContract(unittest.TestCase):
    def test_surface_is_only_for_marketplace(self):
        hero = source.split('private func hero(_ page: HomeHeroPage)',1)[1].split('private var heroShape',1)[0]
        self.assertIn('if page.kind == .marketplace {', hero)
        self.assertIn('HomeMarketplaceHeroSurface(', hero)
        self.assertIn('HomeMarketplaceHeroPerimeter(', hero)
        self.assertIn('colorScheme == .dark ? 0.10 : 0.045', hero)
        self.assertIn('HomeHeroV2PagingGestureModifier', hero)
        self.assertIn('HomeHeroV2PagingAccessibilityModifier', hero)
    def test_surface_is_static_and_noninteractive(self):
        section = source.split('private struct HomeMarketplaceHeroSurface:',1)[1].split('// MARK: - Living Species Dock',1)[0]
        for token in ['LinearGradient', 'strokeBorder', 'allowsHitTesting(false)', 'accessibilityHidden(true)', 'reduceTransparency', 'increasedContrast', 'HomeHeroV2Palette.blend', 'Color.ppSurfaceElevated']:
            self.assertIn(token, section)
        for token in ['repeatForever', 'TimelineView', '.blur(', '.shadow(', 'GeometryReader', '.glassEffect(', '@State']:
            self.assertNotIn(token, section)
    def test_category_identity_has_a_visible_edge(self):
        self.assertIn('ratio: isDark ? 0.34 : 0.38', source)
        self.assertIn('lineWidth: increasedContrast ? 1.5 : 1', source)
        self.assertIn('HomeHeroV2Palette.sourceAccent', source)
if __name__ == '__main__':
    unittest.main()
