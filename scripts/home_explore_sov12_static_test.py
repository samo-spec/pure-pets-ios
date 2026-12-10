"""Static scope and behavior checks for Explore Pure Pets."""
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
VIEWS = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
SOURCE = (VIEWS / "PPHomeZoneComponents.swift").read_text()
SECTION = SOURCE.split("struct PPHomeEcosystemLauncher: View",1)[1].split("private struct HomeDestinationLine: View",1)[0]
class ExploreContract(unittest.TestCase):
    def test_routes_and_companion(self):
        self.assertIn('["shop", "food", "pharmacy", "vet", "services"]',SECTION)
        for token in ('onSelect(shop)', 'onSelect(action)', 'onSelect(companion)', 'featuredPet?.name', 'home_launcher_provisions'):
            self.assertIn(token,SECTION)
    def test_native_discovery_composition(self):
        for token in ('PPExploreDestinationTile', 'PPExploreShopArtwork', 'PPUnifiedCareActionPanel', 'careDestinations', 'Color.ppSurfaceElevated', 'PPHomeSurfacePressStyle', 'dynamicTypeSize', 'accessibilityReduceMotion'):
            self.assertIn(token,SECTION)
        self.assertNotIn('Divider()', SECTION)
        self.assertNotIn('TimelineView', SECTION)

    def test_four_care_destinations_share_one_surface_with_centered_separators(self):
        self.assertIn('[\"food\", \"vet\", \"pharmacy\", \"services\"]', SECTION)
        panel = SECTION.split('private struct PPUnifiedCareActionPanel: View', 1)[1]
        self.assertIn('LazyVGrid(', panel)
        self.assertIn('.padding(.vertical, 12)', panel)
        self.assertIn('.padding(.horizontal, 12)', panel)
        self.assertIn('home.launcher.careActions', panel)
        self.assertIn('actions.count != 4', panel)
        self.assertIn('accessibilityIdentifier(\"home_launcher_\\(action.id)\")', panel)
        self.assertNotIn('PPExploreDestinationTile(', panel)
    def test_home_control_wiring(self):
        home = (VIEWS / "HomeView.swift").read_text()
        for token in ('case .ecosystemLauncher:', 'ecosystemLauncherActions(', 'onSelect: store.performPriorityAction'):
            self.assertIn(token,home)
if __name__ == "__main__":
    unittest.main()
