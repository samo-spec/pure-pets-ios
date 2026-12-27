"""Source contracts and token contrast for the Stitch account shortcuts."""
from pathlib import Path
import re
import unittest

IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
MENU = (IOS_ROOT / "MainApp/UserFiles/PPUserMenuScreen.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")

PICKER = (IOS_ROOT / "MainApp/UserFiles/PPUserAvatarPickerController.swift").read_text(encoding="utf-8")
HERO = MENU.split("private struct PPUserMenuIdentityHeader: View", 1)[1].split(
    "private struct PPMenuCompletionSheet: View", 1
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
    def test_shortcuts_follow_the_shared_embroidered_header(self):
        self.assertIn("PPUserMenuIdentityHeader(", PHONE)
        self.assertNotIn("profileActionRail", PHONE)
        self.assertLess(HERO.index("PPMenuStitchArtwork(artwork: .fabric)"), HERO.index("heroActionTray"))
        self.assertIn("menu.hero.actionTray", HERO)
        self.assertEqual(HERO.count("shortcutDivider(stacked)"), 2)
        self.assertIn("Divider().frame(height: 34)", HERO)
        self.assertIn("PPAccountStitchView(.fabric)", PICKER)
        self.assertIn("seam.setLineDash", PICKER)
        self.assertIn("PPMenuCompletionField.allCases.count * 2", PICKER)
        self.assertIn(".portrait(progress: CGFloat(state.profileCompletion) / 100)", MENU)

    def test_controls_have_quiet_tinted_symbols_and_reduce_motion_feedback(self):
        self.assertIn("PPMenuActionTrayCellPressStyle(", HERO)
        self.assertIn("RoundedRectangle(cornerRadius: 14, style: .continuous)", PRESS_STYLE)
        self.assertIn("accent.opacity(configuration.isPressed ? 0.20 : 0.09)", PRESS_STYLE)
        self.assertIn(".frame(width: 42, height: 40)", PRESS_STYLE)
        self.assertIn(".contentShape(Rectangle())", PRESS_STYLE)
        self.assertIn("contrast == .increased ? Color.ppTextPrimary : accent", PRESS_STYLE)
        self.assertIn("configuration.isPressed && !reduceMotion", PRESS_STYLE)
        self.assertIn(".animation(reduceMotion ? nil", PRESS_STYLE)
        self.assertNotIn("RadialGradient(", PRESS_STYLE)

    def test_three_existing_routes_identifiers_and_adaptive_ax_reflow_preserved(self):
        routes = (
            ("profile_overview_edit_profile", "PPAccountStitchView.threadColor", "profile", "profile"),
            ("stitch_addresses", ".ppMenuAddressAccent", "savedAddresses", "addresses"),
            ("profile_overview_my_pets", ".ppMenuPetsAccent", "pets", "pets"),
        )
        for title, tint, route, identifier in routes:
            cell = HERO.split(f'shortcut("{title}"', 1)[1].split(", stacked)", 1)[0]
            self.assertIn(tint, cell)
            self.assertIn(f'.{route}, "menu.hero.shortcut.{identifier}"', cell)
        self.assertIn("onAction(state.isLoggedIn ? action : .login)", HERO)
        self.assertIn("if typeSize >= .xxLarge", HERO)
        self.assertIn("heroShortcutButtons(stacked: false)", HERO)
        self.assertIn("heroShortcutButtons(stacked: true)", HERO)
        self.assertIn("minHeight: 68", PRESS_STYLE)
        self.assertIn("minHeight: 56", PRESS_STYLE)
        self.assertIn(".accessibilityIdentifier(identifier)", HERO)

    def test_wcag_contrast_for_current_shortcut_plates_labels_and_completion(self):
        light_block = DESIGN_SYSTEM.split("enum Light {", 1)[1].split("enum Dark {", 1)[0]
        dark_block = DESIGN_SYSTEM.split("enum Dark {", 1)[1].split("// MARK: - Objective-C", 1)[0]

        l_surface = _hex_to_rgb(_extract_palette_hex(light_block, "elevatedSurface"))
        d_surface = _hex_to_rgb(_extract_palette_hex(dark_block, "elevatedSurface"))
        l_text = _hex_to_rgb(_extract_palette_hex(light_block, "textPrimary"))
        d_text = _hex_to_rgb(_extract_palette_hex(dark_block, "textPrimary"))
        self.assertGreaterEqual(_contrast_ratio(l_text, l_surface), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_text, d_surface), 4.5)

        self.assertIn("traits.userInterfaceStyle == .dark ? .ppQuickActionShopping : .ppAccentText", PICKER)
        rose = (_extract_palette_hex(light_block, "accentText"),
                _extract_palette_hex(dark_block, "quickActionShopping"))
        for ink, linen in zip(rose, ("FFF2DF", "32241F")):
            self.assertGreaterEqual(_contrast_ratio(_hex_to_rgb(ink), _hex_to_rgb(linen)), 4.5)
        for token, pair in (
            ("edit", rose),
            ("addresses", _extract_dynamic_hex("ppMenuAddressAccent")),
            ("pets", _extract_dynamic_hex("ppMenuPetsAccent")),
        ):
            for hex_code, surface in zip(pair, (l_surface, d_surface)):
                ink = _hex_to_rgb(hex_code)
                normal = _blend(ink, surface, 0.09)
                pressed = _blend(ink, surface, 0.20)
                self.assertGreaterEqual(_contrast_ratio(ink, normal), 4.5, token)
                self.assertGreaterEqual(_contrast_ratio(ink, pressed), 3.0, token)


if __name__ == "__main__":
    unittest.main(verbosity=2)
