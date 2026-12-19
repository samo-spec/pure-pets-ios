"""Source-contract and WCAG contrast checks for the User Menu 3-action tray
using the AXIOM OMEGA H6 Luminous Tri-Chromatic Ceramic Tray nested inside the Hero."""
from pathlib import Path
import re
import unittest

IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
MENU = (IOS_ROOT / "MainApp/UserFiles/PPUserMenuScreen.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")

HERO = MENU.split("private struct PPUserMenuIdentityHeader: View", 1)[1].split(
    "private struct PPUserMenuPreferenceRow: View", 1
)[0]
PHONE = MENU.split("struct PPUserMenuPhoneView: View", 1)[1].split("struct PPUserMenuPadView: View", 1)[0]
PRESS_STYLE = MENU.split("private struct PPMenuActionTrayCellPressStyle: ButtonStyle", 1)[1].split(
    "// ━", 1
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


def _extract_dynamic_hex(name: str) -> tuple[str, str]:
    match = re.search(
        rf'static var {name}: UIColor \{{\s*dynamicHex\(light: "([0-9A-Fa-f]{{6}})", dark: "([0-9A-Fa-f]{{6}})"\)',
        DESIGN_SYSTEM,
    )
    assert match, f"Missing dynamicHex token {name}"
    return match.group(1), match.group(2)


def _extract_palette_hex(block: str, name: str) -> str:
    match = re.search(rf'static let {name}\s*=\s*"([0-9A-Fa-f]{{6}})"', block)
    assert match, f"Missing palette hex {name}"
    return match.group(1)


class UserMenuActionTrayPatternTests(unittest.TestCase):
    def test_tray_is_nested_inside_hero_with_h6_ceramic_surface_and_tapered_dividers(self):
        self.assertIn("heroActionTray", HERO)
        self.assertNotIn("profileActionRail", PHONE)
        self.assertIn("RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)", HERO)
        self.assertIn("[Color.ppElevatedSurface, Color.ppBackground]", HERO)
        self.assertIn("[Color.ppElevatedSurface, Color.ppSurface]", HERO)
        self.assertIn("Color.white.opacity(colorScheme == .dark ? 0.08 : 0.90)", HERO)
        self.assertIn(".frame(width: 1, height: 44)", HERO)
        self.assertIn("colors: [.clear, dividerColor, .clear]", HERO)
        self.assertIn("menu.hero.actionTray", HERO)

    def test_cells_use_h6_frosted_medallion_radial_mist_and_accent_capsule(self):
        self.assertIn("PPMenuActionTrayCellPressStyle(", HERO)
        self.assertIn("RoundedRectangle(cornerRadius: 14, style: .continuous)", PRESS_STYLE)
        self.assertIn("RadialGradient(", PRESS_STYLE)
        self.assertIn(".frame(width: 44, height: 44)", PRESS_STYLE)
        self.assertIn("height: 2.5", PRESS_STYLE)
        self.assertIn("pressed && !reduceMotion ? 0.93 : 1", PRESS_STYLE)
        self.assertIn(".spring(response: 0.22, dampingFraction: 0.78)", PRESS_STYLE)

    def test_three_existing_routes_identifiers_and_adaptive_ax_reflow_preserved(self):
        for token in (
            'loc("profile_overview_edit_profile")',
            'loc("profile_overview_saved_addresses")',
            'loc("profile_overview_my_pets")',
            "Color.ppMenuProfileAccent",
            "Color.ppMenuAddressAccent",
            "Color.ppMenuPetsAccent",
            "menu.hero.shortcut.profile",
            "menu.hero.shortcut.addresses",
            "menu.hero.shortcut.pets",
            "onAction(state.isLoggedIn ? .profile : .login)",
            "onAction(state.isLoggedIn ? .savedAddresses : .login)",
            "onAction(state.isLoggedIn ? .pets : .login)",
            "if usesStackedTray {",
            "ViewThatFits(in: .horizontal)",
        ):
            self.assertIn(token, HERO)
        self.assertIn("minHeight: 64", PRESS_STYLE)

    def test_wcag_contrast_ratios_for_all_three_h6_medallions_and_labels(self):
        light_block = DESIGN_SYSTEM.split("enum Light {", 1)[1].split("enum Dark {", 1)[0]
        dark_block = DESIGN_SYSTEM.split("enum Dark {", 1)[1].split("// MARK: - Objective-C", 1)[0]

        l_surface = _hex_to_rgb(_extract_palette_hex(light_block, "surface"))
        d_surface = _hex_to_rgb(_extract_palette_hex(dark_block, "surface"))
        l_text = _hex_to_rgb(_extract_palette_hex(light_block, "textPrimary"))
        d_text = _hex_to_rgb(_extract_palette_hex(dark_block, "textPrimary"))

        self.assertGreaterEqual(_contrast_ratio(l_text, l_surface), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_text, d_surface), 4.5)

        for token in ("ppMenuProfileAccent", "ppMenuAddressAccent", "ppMenuPetsAccent"):
            l_hex, d_hex = _extract_dynamic_hex(token)
            l_accent = _hex_to_rgb(l_hex)
            d_accent = _hex_to_rgb(d_hex)
            # H6 medallion top tint: 9% light, 12% dark over Color.ppSurface
            l_plate = _blend(l_accent, l_surface, 0.09)
            d_plate = _blend(d_accent, d_surface, 0.12)
            self.assertGreaterEqual(_contrast_ratio(l_accent, l_plate), 4.5, f"Light contrast failed for {token}")
            self.assertGreaterEqual(_contrast_ratio(d_accent, d_plate), 4.5, f"Dark contrast failed for {token}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
