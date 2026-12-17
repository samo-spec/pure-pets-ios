"""Source-contract and WCAG contrast checks for the User Menu 3-action tray
matching Admin Command Center's 3-column compartment tray pattern."""
from pathlib import Path
import re
import unittest

WORKSPACE = Path(__file__).resolve().parents[2]
IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
MENU = (IOS_ROOT / "MainApp/UserFiles/PPUserMenuScreen.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")
ADMIN = (
    WORKSPACE / "Pure Pets Admin/PurePetsAdmin/Features/CommandCenter/AdminCommandCenterScreen.swift"
).read_text(encoding="utf-8")

PHONE = MENU.split("struct PPUserMenuPhoneView: View", 1)[1].split("struct PPUserMenuPadView: View", 1)[0]
RAIL = PHONE.split("private var profileActionRail: some View", 1)[1].split(
    "private func profileSectionHeader(", 1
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
    def test_tray_matches_admin_three_column_container_and_full_height_dividers(self):
        admin_tray = ADMIN.split("private struct CommandLaunchpadKPITray: View", 1)[1].split(
            "private struct CommandPaymentsDeliveryLaunchpad:", 1
        )[0]
        self.assertIn(".frame(width: 0.75)", admin_tray)
        self.assertIn(".frame(height: 0.75)", admin_tray)
        self.assertIn(".clipShape(RoundedRectangle(cornerRadius:", admin_tray)

        self.assertIn("Color.ppSurface, in: RoundedRectangle(cornerRadius: trayCorner, style: .continuous)", RAIL)
        self.assertIn(".clipShape(RoundedRectangle(cornerRadius: trayCorner, style: .continuous))", RAIL)
        self.assertIn(".strokeBorder(", RAIL)
        self.assertIn(".frame(width: 0.75)", RAIL)
        self.assertIn(".frame(height: 0.75)", RAIL)
        self.assertNotIn(".frame(width: 1, height: 36)", RAIL)
        self.assertIn("menu.hero.actionTray", RAIL)

    def test_cells_use_tinted_squircle_badge_bottom_accent_bar_and_compartment_press_style(self):
        self.assertIn("private struct PPMenuActionTrayCellPressStyle: ButtonStyle", MENU)
        self.assertIn("accent.opacity(0.08)", MENU.split("private struct PPMenuActionTrayCellPressStyle", 1)[1].split("// ━", 1)[0])
        self.assertIn(".buttonStyle(PPMenuActionTrayCellPressStyle(accent: tint))", RAIL)
        self.assertIn("RoundedRectangle(cornerRadius: 13, style: .continuous)", RAIL)
        self.assertIn("tint.opacity(colorScheme == .dark ? 0.18 : 0.12)", RAIL)
        self.assertIn("tint.opacity(contrast == .increased ? 0.65 : (colorScheme == .dark ? 0.28 : 0.16))", RAIL)
        self.assertIn("let accentBar = Capsule()", RAIL)
        self.assertIn(".frame(width: stacked ? 18 : 26, height: 3.5)", RAIL)
        self.assertIn("Spacer(minLength: 2)", RAIL)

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
            "if usesStackedLayout {",
            "ViewThatFits(in: .horizontal)",
            "minHeight: 64",
        ):
            self.assertIn(token, RAIL)

    def test_wcag_contrast_ratios_for_all_three_icon_badges_and_labels(self):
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
            l_plate = _blend(l_accent, l_surface, 0.12)
            d_plate = _blend(d_accent, d_surface, 0.18)
            self.assertGreaterEqual(_contrast_ratio(l_accent, l_plate), 4.5, f"Light contrast failed for {token}")
            self.assertGreaterEqual(_contrast_ratio(d_accent, d_plate), 4.5, f"Dark contrast failed for {token}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
