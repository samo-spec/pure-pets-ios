"""AXIOM OMEGA 1.3.0 source-contract and WCAG contrast verification for the
Living Companion hero bottom destination tray (discoveryQuickActionRail +
discoveryRailLink + HomeHeroRailCellPressStyle). Source-only verification;
physical-device rendering and runtime motion remain separate."""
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
PRESS_STYLE = SURFACE.split("private struct HomeHeroRailCellPressStyle: ButtonStyle {", 1)[1].split(
    "private struct HomeCompanionDestinationPressStyle: ButtonStyle {", 1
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
    def test_luminous_tri_chromatic_ceramic_tray_and_directional_bezel(self):
        for token in (
            "RoundedRectangle(\n            cornerRadius: HomeVisualTokens.quickActionCorner,\n            style: .continuous\n        )",
            "discoveryRailBackground(shape: railShape)",
            "Color.ppElevatedSurface, Color.ppBackground",
            "Color.ppElevatedSurface, Color.ppSurface",
            "Color.white.opacity(scheme == .dark ? 0.08 : 0.90)",
            "if contrast == .increased",
            "shape.fill(Color.ppSecondarySurface)",
            "discoveryRailBorderStyle",
            "Color.ppSeparator.opacity(0.90), Color.ppSurfaceBorder.opacity(0.55)",
            "discoveryRailDivider",
            "colors: [.clear, dividerColor, .clear]",
            ".transaction { $0.animation = nil }",
            ".allowsHitTesting(false)",
            ".accessibilityHidden(true)",
            "home.livingCompanion.quickActionRail",
        ):
            self.assertIn(token, RAIL)
        self.assertNotIn("Color.ppSoftRose.opacity(0.45)", RAIL)

    def test_three_distinct_semantic_hues_and_preserved_routing(self):
        for token in (
            "private func railDestinationAccent(_ action: HomeLivingCompanionAction) -> Color",
            "case .stores:",
            "return .ppAccentText",
            "case .services:",
            "return scheme == .dark ? .ppCareAccent : .ppCarePrimaryAction",
            "case .supplies:",
            "return .ppMenuPetsAccent",
            "onSelect(action)",
            "HomeHeroRailCellPressStyle(",
            "home.livingCompanion.explore.\\(action.rawValue)",
            "accessibilityLabel(Text(verbatim: cta(action)))",
            "accessibilityHint(Text(verbatim: detail(action)))",
        ):
            self.assertIn(token, RAIL)

    def test_frosted_ceramic_medallions_radial_halo_and_accessible_press_motion(self):
        for token in (
            "RoundedRectangle(cornerRadius: 14, style: .continuous)",
            ".fill(Color.ppSurface)",
            "accent.opacity(scheme == .dark ? (pressed ? 0.16 : 0.12) : (pressed ? 0.13 : 0.09))",
            "medallionBorder",
            "RadialGradient(",
            "accent.opacity(scheme == .dark ? 0.12 : 0.055)",
            ".frame(width: 44, height: 44)",
            "Capsule()",
            ".frame(width: pressed && !reduceMotion ? 26 : 18, height: 2.5)",
            ".scaleEffect(pressed && !reduceMotion ? 0.93 : 1)",
            "bayShape.fill(ink.opacity(pressed ? (reduceMotion ? 0.14 : 0.10) : 0))",
            "minHeight: 82",
            "reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78)",
        ):
            self.assertIn(token, PRESS_STYLE)
        # Zero continuous background animation cost
        self.assertNotIn("TimelineView", PRESS_STYLE)
        self.assertNotIn("repeatForever", PRESS_STYLE)

    def test_wcag_aa_contrast_ratios_light_and_dark(self):
        light_block = DESIGN_SYSTEM.split("enum Light {", 1)[1].split("enum Dark {", 1)[0]
        dark_block = DESIGN_SYSTEM.split("enum Dark {", 1)[1].split("// MARK: - Objective-C", 1)[0]

        # Light mode palette (H6 warm-alabaster ceramic tray + 0.055 radial mist + 0.09 medallion glaze)
        l_surf = _hex_to_rgb(_extract_hex(light_block, "surface"))
        l_elev = _hex_to_rgb(_extract_hex(light_block, "elevatedSurface"))
        l_bg = _hex_to_rgb(_extract_hex(light_block, "mainBackground"))
        l_text_primary = _hex_to_rgb(_extract_hex(light_block, "textPrimary"))
        l_crimson = _hex_to_rgb(_extract_hex(light_block, "accentText"))
        l_care_primary = (43.0 / 255.0, 105.0 / 255.0, 113.0 / 255.0)
        l_amber = _hex_to_rgb("9C5729")

        for accent in (l_crimson, l_care_primary, l_amber):
            bay_bg = _blend(accent, l_elev, 0.055)
            med_top = _blend(accent, l_surf, 0.09)
            self.assertGreaterEqual(_contrast_ratio(l_text_primary, bay_bg), 4.5)
            self.assertGreaterEqual(_contrast_ratio(l_text_primary, l_bg), 4.5)
            self.assertGreaterEqual(_contrast_ratio(l_text_primary, _blend(accent, bay_bg, 0.10)), 4.5)
            self.assertGreaterEqual(_contrast_ratio(accent, med_top), 4.5)

        # Dark mode palette (H6 obsidian ceramic tray + 0.12 radial mist + 0.12 medallion glaze)
        d_surf = _hex_to_rgb(_extract_hex(dark_block, "surface"))
        d_elev = _hex_to_rgb(_extract_hex(dark_block, "elevatedSurface"))
        d_text_primary = _hex_to_rgb(_extract_hex(dark_block, "textPrimary"))
        d_crimson = _hex_to_rgb(_extract_hex(dark_block, "accentText"))
        d_care = _hex_to_rgb(_extract_hex(dark_block, "quickActionServices"))
        d_amber = _hex_to_rgb("E8B080")

        for accent in (d_crimson, d_care, d_amber):
            bay_bg = _blend(accent, d_elev, 0.12)
            med_top = _blend(accent, d_surf, 0.12)
            self.assertGreaterEqual(_contrast_ratio(d_text_primary, bay_bg), 4.5)
            self.assertGreaterEqual(_contrast_ratio(d_text_primary, d_surf), 4.5)
            self.assertGreaterEqual(_contrast_ratio(accent, med_top), 4.5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
