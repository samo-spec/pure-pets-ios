"""Home Community gateway: source contracts, not runtime UI proof."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
HOME = ROOT / "MainApp/ModrenAppVC/SwiftUIHome"
class CommunityGatewayContract(unittest.TestCase):
    def test_gateway_is_a_single_configured_row(self):
        source = (HOME / "Views/HomeView.swift").read_text()
        plan = (HOME / "Presentation/PPHomePresentationPlan.swift").read_text()
        self.assertNotIn('id: "community-gateway"', source)
        self.assertEqual(plan.count("case PPHomeSectionRegistry.community:"), 1)
        self.assertIn("kind = .communityGateway; zone = .commerceDiscovery", plan)
        self.assertIn("case .communityGateway:", source)
        self.assertIn("guard section.isVisible else", plan)
        self.assertIn("HomeCommunityGateway(action: store.openCommunity)", source)
        self.assertIn("publishedModulesInOrder(store.state.config.orderedSectionIDs)", source)
    def test_route_uses_existing_hub_and_safe_push(self):
        router = (HOME / "Routing/HomeRouter.swift").read_text()
        store = (HOME / "State/HomeStore.swift").read_text()
        owner = (ROOT / "MainApp/ModrenAppVC/PPHomeViewController.m").read_text()
        self.assertIn('performOnce("community")', router)
        self.assertIn("router.openCommunity()", store)
        route = owner.split("- (void)pp_homeOpenCommunity", 1)[1].split("- (void)", 1)[0]
        self.assertIn("PPCommunityViewController", route)
        self.assertIn("pushViewControllerSafely", route)
    def test_copy_localized_and_accessible(self):
        source = (HOME / "Views/HomeView.swift").read_text()
        card = source.split("private struct HomeCommunityGateway: View", 1)[1].split("private struct HomeAdoptionSection", 1)[0]
        self.assertIn('accessibilityIdentifier("home.community")', card)
        self.assertIn("isAccessibilitySize", card)
        for key in ("home_community_gateway_title", "home_community_gateway_detail", "home_community_gateway_action"):
            self.assertIn(key, card)
            for lang in ("ar", "en"):
                strings = (ROOT / (lang + ".lproj") / "Localizable.strings").read_text()
                self.assertEqual(strings.count('"' + key + '" ='), 1)
if __name__ == "__main__":
    unittest.main()
