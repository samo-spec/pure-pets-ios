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
    def test_suitability_and_options_share_a_fact_row(self):
        facts = DIRECT.split("private var commerceFactItems:", 1)[1].split("private var commerceFactsRegion:", 1)[0]
        self.assertIn("boundHomeFacts?.compatibility", facts)
        self.assertIn("store.model.variantInfoText", facts)
        self.assertEqual(facts.count("discoveryFact("), 2)
        self.assertIn('symbol: "pawprint"', facts)
        self.assertEqual(facts.count("maximumLines: 2"), 2)
        row = DIRECT.split("struct PPUniversalDiscoveryFact: View {", 1)[1].split("\n}", 1)[0]
        self.assertIn("dynamicTypeSize.isAccessibilitySize ? nil : maximumLines", row)
        self.assertIn(".firstTextBaseline", row)
        self.assertIn(".accessibilityHidden(true)", row)
        legacy = CARD.split("private var availability: some View", 1)[1].split("private var actionHeight", 1)[0]
        self.assertEqual(legacy.count("PPUniversalDiscoveryFact("), 2)
        self.assertIn('symbol: "pawprint"', legacy)

    def test_media_is_home_only_and_bounded(self):
        self.assertIn("fixedMediaHeight: (isHomeFeedShelf || store.isNovaPresentation) ? homeMediaHeight + homeMediaCredit : nil", DIRECT)
        self.assertIn("guard allowsAdaptiveHomeMedia else { return 0 }", DIRECT)
        self.assertIn("isHomeFeedShelf && !isMeasuring && !isAdsMode", DIRECT)
        self.assertIn("guard usesProductMedia, !dynamicTypeSize.isAccessibilitySize", CARD)
        self.assertIn("heights[region].map { max(0, $0 - mediaCredit) }", CARD)
        for source in (DIRECT, CARD):
            self.assertIn("!dynamicTypeSize.isAccessibilitySize", source)
            self.assertIn("HomeProductMediaCredit.resolve(", source)
            self.assertIn("[.commerceBody]", source)
            self.assertIn("alignment: .bottomLeading", source.split(".homeProductInformationRegion(.commerceBody", 1)[1].split("onMeasure:", 1)[0])

    def test_media_credit_executes_real_production_policy(self):
        policy = CARD.split("enum HomeProductMediaCredit {", 1)[1].split("/// Loaded product rails", 1)[0]
        swift = "import Foundation\n enum HomeProductMediaCredit {" + policy + r'''
func credit(_ body: CGFloat?, _ own: CGFloat, _ photo: CGFloat = 134) -> CGFloat {
    HomeProductMediaCredit.resolve(body: body, ownBody: own, mediaHeight: photo)
}
// Same title with a missing fact, shorter title, both differences, and a tall outlier.
precondition(credit(108, 80) == 28)
precondition(credit(108, 88) == 20)
precondition(credit(108, 60) == 48)
precondition(credit(180, 60) == 67)
precondition(credit(108, 108) == 0 && credit(108, 120) == 0)
precondition(credit(nil, 80) == 0 && credit(108, 0) == 0)
precondition(credit(.infinity, 80) == 0 && credit(108, .nan) == 0)
precondition(credit(108, 80, 0) == 0 && credit(108, 80, .infinity) == 0)
// Re-measuring the same shelf, then removing its tallest item, never adds height.
for bodies: [CGFloat] in [[60, 80, 88, 108], [60, 80, 88], [60, 60], [60, 180]] {
    let tallest = bodies.max()!
    for own in bodies {
        let growth = credit(tallest, own)
        let reserved = max(own, tallest - growth)
        precondition(134 + growth + reserved == 134 + tallest)
        if tallest - own <= 67 { precondition(reserved == own) }
    }
}
print("Mixed product rows, resizing, growth limit and invalid measurements passed")
'''
        proc = subprocess.run(["xcrun", "swift", "-"], input=swift, text=True, capture_output=True, timeout=60)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        print(proc.stdout.strip())

if __name__ == "__main__":
    unittest.main()
