"""Source and asset checks for Home links and Shop. Native interaction requires an iPhone."""
import json
import xml.etree.ElementTree as ET
from pathlib import Path
import re
import unittest

IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
HOME_VIEW = (IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")

SURFACE = HOME_VIEW.split("private struct HomeLivingCompanionSurface", 1)[1].split(
    "// MARK: - Sovereign V12 contextual shortcut deck", 1
)[0]
RAIL = SURFACE.split("private func discoveryQuickActionRail(", 1)[1].split(
    "private func discoveryLink(", 1
)[0]
ZONES = (IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome/Views/PPHomeZoneComponents.swift").read_text()
PRESS_STYLE = ZONES.split("struct HomeQuickActionPressStyle: ButtonStyle {", 1)[1].split(
    "private struct HomeDestinationLine: View", 1
)[0]


def _hex_to_rgb(hex_code: str) -> tuple[float, float, float]:
    hex_code = hex_code.strip().lstrip("#")
    return tuple(int(hex_code[i : i + 2], 16) / 255.0 for i in (0, 2, 4))


def _blend(fg: tuple[float, float, float], bg: tuple[float, float, float], alpha: float) -> tuple[float, float, float]:
    return tuple(fg[i] * alpha + bg[i] * (1.0 - alpha) for i in range(3))


def _relative_luminance(rgb: tuple[float, float, float]) -> float:
    def lin(c: float) -> float:
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4

    r, g, b = (lin(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def _contrast_ratio(c1: tuple[float, float, float], c2: tuple[float, float, float]) -> float:
    l1, l2 = sorted((_relative_luminance(c1), _relative_luminance(c2)), reverse=True)
    return (l1 + 0.05) / (l2 + 0.05)


def _extract_hex(block: str, name: str) -> str:
    match = re.search(rf'static let {name}\s*=\s*"([0-9A-Fa-f]{{6}})"', block)
    assert match, f"Missing hex token {name}"
    return match.group(1)


class AxiomHeroLastSectionTests(unittest.TestCase):
    def test_compact_and_expanded_links_use_local_outline_symbols(self):
        for asset, intent, box, side in (
            ("homeQuickStoresLine", "template", 24, 24),
            ("homeQuickServicesLine", "template", 24, 24),
            ("homeQuickCareLine", "template", 24, 24),
        ):
            self.assertIn(f'"{asset}"', RAIL)
            folder = IOS_ROOT / "Assets.xcassets/HomeHero" / f"{asset}.imageset"
            manifest = json.loads((folder / "Contents.json").read_text())
            self.assertTrue(manifest["properties"]["preserves-vector-representation"])
            self.assertEqual(manifest["properties"]["template-rendering-intent"], intent)
            svg = ET.parse(folder / manifest["images"][0]["filename"]).getroot()
            self.assertEqual(svg.attrib["viewBox"], f"0 0 {box} {box}")
            self.assertEqual((svg.attrib["width"], svg.attrib["height"]), (str(side), str(side)))
        self.assertNotIn('Image(decorative: "homeQuickStores")', RAIL)
        compact = RAIL.split("if expanded {", 2)[2].split("} else {", 1)[1].split(".buttonStyle(", 1)[0]
        self.assertIn("Image(decorative: quickActionGlyph(action))", compact)
        self.assertIn(".frame(width: 20, height: 20)", compact)
        self.assertIn(".renderingMode(.template)", compact)
        self.assertIn("destinationName(action)", compact)
        self.assertNotIn("quickActionArrow(", compact)
        guest = RAIL.split("} else if !signedIn {", 1)[1].split("} else {", 1)[0]
        self.assertIn("VStack(spacing: PPSpace.xs)", guest)
        self.assertIn(".frame(width: 22, height: 22)", guest)
        self.assertIn("destinationName(action)", guest)
        self.assertIn("minHeight: 64", guest)
        self.assertEqual(RAIL.count("Image(decorative: quickActionGlyph(action))"), 3)
        self.assertIn('case .careDirectory: return "homeQuickCareLine"', RAIL)
        self.assertIn('case .services: return "homeQuickServicesLine"', RAIL)
        self.assertNotIn(".renderingMode(.original)", RAIL)
        self.assertIn(".renderingMode(.template)", RAIL)
        self.assertIn("HomeFont.bold(16.5)", RAIL)
        for removed in ("RadialGradient(", "LinearGradient(", "medallion", "Capsule()", ".shadow("):
            self.assertNotIn(removed, RAIL + PRESS_STYLE)

    def test_directory_is_independent_of_account_reminders_and_shop(self):
        home = IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome"
        policy = (home / "Presentation/PPHomePresentationPlan.swift").read_text()
        store = (home / "State/HomeStore.swift").read_text()
        routing = store.split("func performLivingCompanionAction(", 1)[1].split("func openSelectedPetCare", 1)[0]
        self.assertIn("[.stores, .services, .careDirectory]", policy)
        self.assertIn("action == .careDirectory", routing.split("switch action", 1)[0])
        self.assertIn("guard state.selectedMainKindID == categoryID", routing)
        self.assertIn("case .careDirectory: openPetCareDirectory()", routing)
        self.assertIn("router.openPharmacy(mainKind: selectedMainKind)", store.split("func openPetCareDirectory()", 1)[1].split("}", 1)[0])
        self.assertIn("let pet = selectedPet, pet.id == petID", routing)
        self.assertIn("router.editPet(pet)", routing)
        # The guest's main Shop button may open the marketplace. The directory cannot.
        self.assertNotIn("exploreMarketplace()", routing.replace("case .shop: exploreMarketplace()", ""))
        for language, name in (("ar", "الرعاية"), ("en", "Care")):
            strings = (IOS_ROOT / f"{language}.lproj/Localizable.strings").read_text()
            self.assertIn(f'"home_living_destination_care" = "{name}";', strings)
            for key in ("home_pet_care_card_action", "home_pet_care_card_summary"):
                self.assertIn(f'"{key}"', strings)
                self.assertIn(f'case .careDirectory: return copy("{key}"', SURFACE)

    def test_accessible_direct_buttons_and_finite_press_feedback(self):
        for token in ("Button { onSelect(action) }", "HomeQuickActionPressStyle(",
                      r"home.livingCompanion.explore.\(action.rawValue)", "accessibilityLabel(Text(verbatim: cta(action)))",
                      "accessibilityHint(Text(verbatim: detail(action)))", "typeSize >= .xxLarge",
                      "destinationText(action, featured: false, expanded: true)", "chevron.forward"):
            self.assertIn(token, RAIL)
        for token in ("configuration.isPressed", "pressed && !reduceMotion ? 0.972 : 1",
                      "reduceMotion ? nil", "pressed ? 0.08 : 0.14", ".contentShape(Rectangle())",
                      "Color.ppTextPrimary.opacity(pressed ? shade : 0)"):
            self.assertIn(token, PRESS_STYLE)
        for token in ("TimelineView", "repeatForever", "onTapGesture"):
            self.assertNotIn(token, RAIL + PRESS_STYLE)
        self.assertLess(PRESS_STYLE.index("shape.fill(Color(hex:"), PRESS_STYLE.index("pressed ? shade : 0"))
        self.assertIn("placement == .shop && contrast == .increased", PRESS_STYLE)

    def test_text_contrast_on_surface_and_press(self):
        for section in ("Light", "Dark"):
            palette = DESIGN_SYSTEM.split(f"enum {section} {{", 1)[1].split("\n    }", 1)[0]
            ink = _hex_to_rgb(_extract_hex(palette, "textPrimary"))
            secondary = _hex_to_rgb(_extract_hex(palette, "textSecondary"))
            surface = _hex_to_rgb(_extract_hex(palette, "surface"))
            normal = 0.12 if section == "Dark" else 0.06
            fills = re.findall(r"scheme == \.dark \? 0x([A-F0-9]{6}) : 0x([A-F0-9]{6})", PRESS_STYLE)
            self.assertEqual(len(fills), 1)
            tiles = [_hex_to_rgb(dark if section == "Dark" else light) for dark, light in fills]
            for background in [surface, *tiles]:
                for alpha in (0.0, normal, 0.18):
                    self.assertGreaterEqual(_contrast_ratio(ink, _blend(ink, background, alpha)), 4.5)
            self.assertGreaterEqual(_contrast_ratio(secondary, surface), 4.5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
