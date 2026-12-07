"""Focused Home-only presentation checks; native visual testing remains separate."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
HOME = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome"
VIEW = (HOME / "Views/HomeView.swift").read_text()
COMPONENTS = (HOME / "Views/HomeComponents.swift").read_text()
STORE = (HOME / "State/HomeStore.swift").read_text()
CARD = (HOME / "Views/HomeUniversalCard.swift").read_text()
DIRECT = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()

class HomeRefinements(unittest.TestCase):
    def test_compact_only_confirmed_empty_discovery(self):
        eligibility = COMPONENTS.split("private var usesCompactDirectory: Bool", 1)[1].split("@ViewBuilder", 1)[0]
        self.assertIn("case .advertisements, .nearbyAdvertisements, .services:", eligibility)
        self.assertIn("case let .empty", eligibility)
        self.assertIn("action != nil || section.seeAllTitle != nil", eligibility)
        self.assertIn("Button { store.seeAll(section.kind) }", COMPONENTS)
        self.assertIn("case let .failed(title, message, retryTitle):", COMPONENTS)
    def test_scope_and_truthful_copy(self):
        self.assertIn("let name = personalizedPetName", STORE)
        self.assertIn("guard case let .content(cards) = state, !cards.isEmpty", STORE)
        self.assertIn("guard case let .content(items) = baseSection.state, !items.isEmpty", STORE)
        self.assertIn("subtitle: feed.subtitle,", VIEW)
        self.assertIn("The adoption card owns its headline", VIEW)
        self.assertIn("restoreContextTitle: resolvedPlan.containsModule", VIEW)
    def test_localization(self):
        for locale in ("ar", "en"):
            strings = (ROOT / f"Pure Pets/{locale}.lproj/Localizable.strings").read_text()
            for key in ("home_discovery_no_preview", "home_shelf_pet_picks_format",
                        "home_shelf_new_arrivals", "home_context_browsing_all"):
                self.assertEqual(strings.count(f'"{key}"'), 1)
    def test_media_is_home_only_and_bounded(self):
        self.assertIn("fixedMediaHeight: isHomeFeedShelf ? homeMediaHeight + homeMediaCredit : nil", DIRECT)
        self.assertIn("isHomeFeedShelf && !isMeasuring && !isAdsMode", DIRECT)
        self.assertIn("!dynamicTypeSize.isAccessibilitySize", DIRECT)
        self.assertIn("body - ownBody", CARD)
        self.assertIn("heights[region].map { max(0, $0 - mediaCredit) }", CARD)
    def test_media_credit_executes_real_production_policy(self):
        policy = CARD.split("enum HomeProductMediaCredit {", 1)[1].split("/// Loaded product rails", 1)[0]
        swift = "import Foundation\n enum HomeProductMediaCredit {" + policy + r'''
func credit(_ title: CGFloat, _ maxTitle: CGFloat?, _ body: CGFloat?, _ own: CGFloat, _ line: CGFloat = 20) -> CGFloat {
    HomeProductMediaCredit.resolve(title: title, maximum: maxTitle, body: body, ownBody: own, oneLine: line)
}
precondition(credit(20, 40, 100, 80) == 20)
precondition(credit(20, 60, 120, 80) == 20)
precondition(credit(20, 40, 100, 94) == 6)
precondition(credit(20, 40, 100, 100) == 0)
precondition(credit(40, 40, 100, 80) == 0)
precondition(credit(0, 40, 100, 80) == 0)
precondition(credit(20, nil, 100, 80) == 0)
precondition(credit(20, 40, 100, 0) == 0)
precondition(credit(20, 40, 100, 80) + (100-credit(20,40,100,80)) == 100)
print("Nine media credit cases passed")
'''
        proc = subprocess.run(["xcrun", "swift", "-"], input=swift, text=True, capture_output=True, timeout=60)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        print(proc.stdout.strip())

if __name__ == "__main__":
    unittest.main()
