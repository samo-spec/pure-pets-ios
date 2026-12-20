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

    def test_featured_action_and_text_links_follow_plan(self):
        self.assertIn('let hasCompanionPass = actions.first == .pets', DECK)
        self.assertIn('let destinations = actions.filter { $0 != .pets }', DECK)
        self.assertIn('if hasCompanionPass {', DECK)
        self.assertIn('discoveryLink(.pets, featured: true)', DECK)
        self.assertIn('if !destinations.isEmpty', DECK)
        self.assertIn('discoveryQuickActionRail(destinations)', DECK)
        self.assertIn('discoveryRailLink(action, expanded: false)', DECK)
        self.assertIn('discoveryRailLink(action, expanded: true)', DECK)
        self.assertIn('Text(verbatim: destinationName(action))', DECK)
        self.assertNotIn('Image(decorative: "homeQuickStores")', DECK)

    def test_dynamic_type_and_unfamiliar_plan_fallback(self):
        self.assertIn('typeSize >= .xxLarge', DECK)
        self.assertIn('destinations == [.stores, .services, .careDirectory]', DECK)
        self.assertIn('destinations == [.services, .careDirectory]', DECK)
        self.assertIn('if !supported ||', DECK)
        self.assertIn('actions.contains(.pets) && !hasCompanionPass', DECK)
        self.assertIn('ForEach(actions)', DECK)
        self.assertIn('discoveryLink(action, featured: action == .pets)', DECK)
        stacked_link = SURFACE.split('private func destinationText(', 1)[1].split('private func discoveryLink', 1)[0]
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
        body = SURFACE.split('var body: some View', 1)[1].split('private var primaryAccentInk:', 1)[0]
        self.assertLess(body.index('identity()'), body.index('primaryAction'))
        self.assertLess(body.index('primaryAction'), body.index('discoveryDeck'))
        self.assertIn('if hasPet {', body)
        guest = body.split('gentleGreeting', 1)[1].split('primaryAction', 1)[0]
        self.assertIn('.padding(.trailing, primaryPanelInset)', guest)
        self.assertIn('.padding(.top, PPSpace.md)', guest)
        self.assertIn('.padding(.top, PPSpace.xs)', body.split('discoveryDeck', 1)[1])

if __name__ == '__main__':
    unittest.main()
