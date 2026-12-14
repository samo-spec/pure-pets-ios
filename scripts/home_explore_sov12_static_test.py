"""Source contracts for the Home storefront. Native layout needs device review."""
import json
import re
import unittest
from pathlib import Path
from xml.etree import ElementTree

APP = Path(__file__).resolve().parents[1] / "Pure Pets"
VIEWS = APP / "MainApp/ModrenAppVC/SwiftUIHome/Views"
SOURCE = (VIEWS / "PPHomeZoneComponents.swift").read_text()
SECTION = SOURCE.split("struct PPHomeEcosystemLauncher: View", 1)[1].split(
    "private struct HomeDestinationLine: View", 1
)[0]


class ExploreContract(unittest.TestCase):
    def test_routes_and_companion(self):
        self.assertIn('["shop", "food", "vet", "pharmacy", "services"]', SECTION)
        for token in (
            'actions.first { $0.id == id }',
            'featuredAction.id == "pet"',
            'actions.first { $0.id == "pet" }',
            "if let petAction",
            "row(petAction,",
            "featuredPet?.name",
            "featuredPet?.breedOrCategory",
            "onSelect(shop)",
            "onSelect(action)",
        ):
            self.assertIn(token, SECTION)
        self.assertNotIn("HomePriorityAction(", SECTION)
        self.assertNotIn("router.", SECTION)

    def test_split_and_full_width_fallback(self):
        for token in (
            "viewportWidth >= Metrics.minimumSplitWidth",
            "dynamicTypeSize < .xxLarge",
            "visible.count == 5",
            'shop.id == "shop"',
            "shopPanel(shop)",
            "rows(Array(visible.dropFirst()), split: true)",
            "rows(visible, split: false)",
            "ForEach(items)",
            "if !visible.isEmpty || petAction != nil",
        ):
            self.assertIn(token, SECTION)
        for obsolete in ("LazyVGrid(", "TimelineView", "items.indices", "minimumScaleFactor", ".lineLimit("):
            self.assertNotIn(obsolete, SECTION)

    def test_controls_and_accessibility(self):
        for token in (
            "home_launcher_provisions",
            r"home_launcher_\(action.id)",
            "home.launcher.careActions",
            ".accessibilityLabel(",
            ".accessibilityValue(",
            "accessibilityReduceMotion",
            "PPHomeSurfacePressStyle",
            "configuration.isPressed && !reduceMotion",
            ".disabled(loading)",
            ".accessibilityHidden(loading)",
            '"arrow.forward"',
            '"chevron.forward"',
        ):
            self.assertIn(token, SECTION)

    def test_storefront_artwork_is_bundled(self):
        names = set(re.findall(r'Image\("(homeStorefront\w+)"\)', SECTION))
        self.assertEqual(names, {"homeStorefront" + suffix for suffix in (
            "Bag", "Shop", "Vet", "Services", "Pharmacy", "Pet"
        )})
        for name in names:
            with self.subTest(name=name):
                folder = APP / "Assets.xcassets" / (name + ".imageset")
                metadata = json.loads((folder / "Contents.json").read_text())
                images = metadata["images"]
                self.assertTrue(images)
                if name == "homeStorefrontBag":
                    self.assertTrue(any("appearances" not in item for item in images))
                    self.assertTrue(any(
                        {"appearance": "luminosity", "value": "dark"} in item.get("appearances", [])
                        for item in images
                    ))
                for image in images:
                    svg = ElementTree.parse(folder / image["filename"]).getroot()
                    self.assertEqual(svg.tag, "{http://www.w3.org/2000/svg}svg")

    def test_home_control_wiring(self):
        home = (VIEWS / "HomeView.swift").read_text()
        for token in (
            "case .ecosystemLauncher:",
            "ecosystemLauncherActions(",
            "ecosystemLauncherFeaturedAction(",
            "onSelect: store.performPriorityAction",
            "featuredPet: store.selectedPriorityPet",
            r".environment(\.homeShelfViewportWidth, viewportWidth)",
        ):
            self.assertIn(token, home)


if __name__ == "__main__":
    unittest.main()
