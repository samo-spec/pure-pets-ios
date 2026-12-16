"""Focused source checks for the home hero discovery deck; not device proof."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
HOME = (ROOT / 'Views/HomeView.swift').read_text()
POLICY = (ROOT / 'Presentation/PPHomePresentationPlan.swift').read_text()
SURFACE = HOME.split('private struct HomeLivingCompanionSurface', 1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck', 1)[0]
DECK = SURFACE.split('// MARK: - Discovery deck', 1)[1].split('private func destinationName', 1)[0]
STYLE = SURFACE.split('private struct HomeCompanionDestinationPressStyle', 1)[1]

class DiscoveryDeckTests(unittest.TestCase):
    def test_discovery_scope_and_existing_routing(self):
        self.assertIn('scopeLine()', DECK)
        self.assertIn('Button { onSelect(action) }', DECK)
        self.assertIn('home.livingCompanion.explore.', DECK)
        self.assertIn('cta(action)', DECK)
        self.assertIn('detail(action)', DECK)
        self.assertIn('discovery: discovery.filter { $0 != primary }', POLICY)

    def test_featured_action_and_marketplace_tiles_follow_plan(self):
        self.assertIn('let hasCompanionPass = visibleDiscovery.first == .pets', DECK)
        self.assertIn('let marketplace = visibleDiscovery.filter { $0 != .pets }', DECK)
        self.assertIn('if hasCompanionPass {', DECK)
        self.assertIn('discoveryLink(.pets, stacked: true, featured: true)', DECK)
        self.assertIn('ForEach(marketplace)', DECK)
        self.assertIn('discoveryLink(action, stacked: false)', DECK)

    def test_dynamic_type_and_unfamiliar_plan_fallback(self):
        self.assertIn('typeSize >= .xxLarge || !supported || marketplace.count > 3', DECK)
        self.assertIn('visibleDiscovery.contains(.pets) && !hasCompanionPass', DECK)
        self.assertIn('ForEach(visibleDiscovery)', DECK)
        self.assertIn('discoveryLink(action, stacked: true, featured: action == .pets)', DECK)
        stacked_link = SURFACE.split('private func discoveryLink(', 1)[1].split('private func destinationAccent', 1)[0]
        self.assertNotIn('.lineLimit(1)', stacked_link)
        self.assertIn('.fixedSize(horizontal: false, vertical: true)', stacked_link)

    def test_brand_and_accessibility(self):
        for token in ('Color.ppSoftRose', 'Color.ppSecondarySurface', 'HomeVisualTokens.minimumTouchTarget', 'HomeVisualTokens.cardBorder'):
            self.assertIn(token, STYLE)
        self.assertIn('HomeFont.bold(20)', DECK)
        self.assertIn('HomeFont.semiBold(16)', DECK)
        self.assertIn('chevron.forward', STYLE)
        self.assertIn('reduceMotion ? nil', STYLE)
        self.assertIn('configuration.isPressed', STYLE)
        self.assertNotIn('repeatForever', STYLE)

    def test_order_and_identity_still_precede_discovery_deck(self):
        body = SURFACE.split('var body: some View', 1)[1].split('private var primaryFill:', 1)[0]
        self.assertLess(body.index('identity()'), body.index('primaryAction'))
        self.assertLess(body.index('primaryAction'), body.index('discoveryDeck'))
        self.assertIn('if hasPet {', body)
        self.assertIn('.padding(.top, hasPet ? 0 : primaryPanelInset)', body)

if __name__ == '__main__':
    unittest.main()
