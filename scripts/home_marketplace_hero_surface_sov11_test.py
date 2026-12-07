from pathlib import Path
import unittest

source = (Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift').read_text()

class MarketplaceSurfaceContract(unittest.TestCase):
    def setUp(self):
        self.hero = source.split('private func hero(_ page: HomeHeroPage)',1)[1].split('private var heroShape',1)[0]
        self.surface = source.split('// MARK: - Hero porcelain surface',1)[1].split('// MARK: - Living Species Dock',1)[0]

    def test_shared_marketplace_and_companion_surface(self):
        self.assertIn('page.kind == .marketplace || page.kind == .pet', self.hero)
        self.assertIn('HomeHeroPorcelainSurface(', self.hero)
        self.assertIn('if page.kind != .marketplace && page.kind != .pet', self.hero)
        self.assertIn('colorScheme == .dark ? 0.10 : 0.045', self.hero)

    def test_white_top_fades_to_existing_porcelain_tone_at_bottom(self):
        for token in [
            'LinearGradient(',
            '.init(color: .white, location: 0)',
            '.init(color: .white, location: 0.28)',
            '.init(color: .homeRaisedSurface, location: 1)',
            'startPoint: .top',
            'endPoint: .bottom',
            'Color.homeRaisedSurface'
        ]:
            self.assertIn(token, self.surface)
        self.assertIn('if isDark || increasedContrast || reduceTransparency', self.surface)
        self.assertIn('shape.fill(isDark ? Color.ppSurfaceElevated : Color.homeRaisedSurface)', self.surface)
        self.assertIn('Color.ppSurfaceBorder', self.surface)
        self.assertIn('displayScale', self.surface)
        self.assertIn('lineWidth: increasedContrast ? 1.5 : 1 / max(displayScale, 2)', self.surface)
        self.assertNotIn('sourceAccent(page)', self.hero.split('HomeHeroPorcelainSurface(',1)[1].split(')',1)[0])
        self.assertEqual(self.surface.count('strokeBorder('), 1)
        self.assertNotIn('shape.inset', self.surface)

    def test_static_accessible_surface(self):
        for token in ['allowsHitTesting(false)', 'accessibilityHidden(true)', 'reduceTransparency', 'increasedContrast']:
            self.assertIn(token, self.surface)
        for token in ['repeatForever', 'TimelineView', '.blur(', 'GeometryReader', '.glassEffect(', '@State']:
            self.assertNotIn(token, self.surface)
        self.assertEqual(self.surface.count('.shadow('), 1)

    def test_shadow_is_quiet(self):
        self.assertIn('isDark ? 0.06 : 0.015', self.surface)
        self.assertIn('radius: 2, x: 0, y: 1', self.surface)

    def test_existing_page_behavior_stays_intact(self):
        for token in ['heroCopy(page)', 'heroActions(page)', 'artwork(page)', 'PPHomePageControl', 'HomeHeroV2PagingGestureModifier', 'HomeHeroV2PagingAccessibilityModifier']:
            self.assertIn(token, self.hero)

if __name__ == '__main__':
    unittest.main()
