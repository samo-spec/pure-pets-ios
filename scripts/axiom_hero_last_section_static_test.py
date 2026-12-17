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
    def test_luminous_rose_porcelain_tray_surface_and_tapered_dividers(self):
        for token in (
            "RoundedRectangle(\n            cornerRadius: HomeVisualTokens.quickActionCorner,\n            style: .continuous\n        )",
            "discoveryRailBackground(shape: railShape)",
            "Color.ppSurfaceOverlay, Color.ppWarmPorcelain",
            "Color.ppElevatedSurface, Color.ppSecondarySurface",
            "Color.ppSoftRose.opacity(0.45), .clear",
            "Color.ppAccentText.opacity(0.08), .clear",
            "startPoint: .topLeading",
            "endPoint: .bottomTrailing",
            "if contrast == .increased",
            "shape.fill(Color.ppSecondarySurface)",
            "discoveryRailBorderColor",
            "discoveryRailDivider",
            "colors: [.clear, dividerColor, .clear]",
            ".transaction { $0.animation = nil }",
            ".allowsHitTesting(false)",
            ".accessibilityHidden(true)",
            "home.livingCompanion.quickActionRail",
        ):
            self.assertIn(token, RAIL)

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

    def test_porcelain_medallions_accent_capsule_and_accessible_press_motion(self):
        for token in (
            "RoundedRectangle(cornerRadius: 14, style: .continuous)",
            ".fill(Color.ppSurface)",
            ".fill(accent.opacity(pressed ? 0.14 : 0.10))",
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

        # Light mode palette
        l_surf = _hex_to_rgb(_extract_hex(light_block, "surface"))
        l_overlay = _hex_to_rgb(_extract_hex(light_block, "surfaceOverlay"))
        l_soft_rose = _hex_to_rgb(_extract_hex(light_block, "softRose"))
        l_porcelain = _hex_to_rgb(_extract_hex(light_block, "warmPorcelain"))
        l_text_primary = _hex_to_rgb(_extract_hex(light_block, "textPrimary"))
        l_crimson = _hex_to_rgb(_extract_hex(light_block, "accentText"))
        l_care_primary = (43.0 / 255.0, 105.0 / 255.0, 113.0 / 255.0)
        l_amber = _hex_to_rgb("9C5729")

        l_tray_top = _blend(l_soft_rose, l_overlay, 0.45)

        self.assertGreaterEqual(_contrast_ratio(l_text_primary, l_tray_top), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_text_primary, l_porcelain), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_text_primary, _blend(l_crimson, l_tray_top, 0.10)), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_crimson, l_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_care_primary, l_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_amber, l_surf), 4.5)

        # Dark mode palette
        d_surf = _hex_to_rgb(_extract_hex(dark_block, "surface"))
        d_elev = _hex_to_rgb(_extract_hex(dark_block, "elevatedSurface"))
        d_sec = _hex_to_rgb(_extract_hex(dark_block, "secondarySurface"))
        d_text_primary = _hex_to_rgb(_extract_hex(dark_block, "textPrimary"))
        d_crimson = _hex_to_rgb(_extract_hex(dark_block, "accentText"))
        d_care = _hex_to_rgb(_extract_hex(dark_block, "quickActionServices"))
        d_amber = _hex_to_rgb("E8B080")

        self.assertGreaterEqual(_contrast_ratio(d_text_primary, d_elev), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_text_primary, d_sec), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_crimson, _blend(d_crimson, d_surf, 0.10)), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_care, _blend(d_care, d_surf, 0.10)), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_amber, _blend(d_amber, d_surf, 0.10)), 4.5)


if __name__ == "__main__":
    unittest.main(verbosity=2)
