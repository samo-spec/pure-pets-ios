#!/usr/bin/env python3
"""Static contract & WCAG contrast verification for the Pure Pets product details
preview screen color system integration (`pp.marketplace.usesMainKindAccentColors`).
"""

from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
ACCESS = ROOT / "Pure Pets/MainApp/Accessories/AccessFiles"

BRIDGE_H = (ACCESS / "PPAccessoryViewerLegacyBridge.h").read_text(encoding="utf-8")
BRIDGE_M = (ACCESS / "PPAccessoryViewerLegacyBridge.m").read_text(encoding="utf-8")
STORE = (ACCESS / "PPAccessoryViewerStore.swift").read_text(encoding="utf-8")
SCREEN = (ACCESS / "PPAccessoryViewerScreen.swift").read_text(encoding="utf-8")
COMPONENTS = (ACCESS / "PPAccessoryViewerComponents.swift").read_text(encoding="utf-8")
MEDIA = (ACCESS / "PPAccessoryViewerMedia.swift").read_text(encoding="utf-8")


def _linearize(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _luminance(rgb: tuple[float, float, float]) -> float:
    r, g, b = rgb
    return 0.2126 * _linearize(r) + 0.7152 * _linearize(g) + 0.0722 * _linearize(b)


def _contrast(a: tuple[float, float, float], b: tuple[float, float, float]) -> float:
    l1, l2 = _luminance(a), _luminance(b)
    return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)


def _blend(
    a: tuple[float, float, float],
    b: tuple[float, float, float],
    amount: float,
) -> tuple[float, float, float]:
    t = min(max(amount, 0.0), 1.0)
    return (
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    )


def _hex_rgb(hex_str: str) -> tuple[float, float, float]:
    h = hex_str.lstrip("#")
    return (
        int(h[0:2], 16) / 255.0,
        int(h[2:4], 16) / 255.0,
        int(h[4:6], 16) / 255.0,
    )


class AccessoryViewerColorSystemContractTest(unittest.TestCase):
    def test_bridge_reads_shared_preference_and_resolves_category_color(self):
        self.assertIn("usesCategoryAccentColors", BRIDGE_H)
        self.assertIn("categoryAccentColorForAccessory:", BRIDGE_H)
        self.assertIn("resolvedAccentColorForAccessory:", BRIDGE_H)

        self.assertIn('#import "PPDataViewInput.h"', BRIDGE_M)
        self.assertIn("PPMarketplaceUsesMainKindAccentColorsPreferenceKey", BRIDGE_M)
        self.assertIn("accessory.isAllCategories", BRIDGE_M)
        self.assertIn("[MainKindsModel mainKindModelForID:targetCategoryID]", BRIDGE_M)
        self.assertIn("[model kindColor]", BRIDGE_M)
        # Guards against MainKindsModel.kindColor's invalid "#" -> clearColor fallback.
        self.assertIn("alpha < 0.12", BRIDGE_M)
        # Multi-category items stay on Pure Pets brand accent.
        self.assertIn("if (uniqueCategoryIDs.count > 1)", BRIDGE_M)

    def test_store_publishes_and_observes_color_system_preference(self):
        self.assertIn("@Published private(set) var accentColor: UIColor = .ppPrimary", STORE)
        self.assertIn("@Published private(set) var isUsingBrandAccent = true", STORE)
        self.assertIn("PPMarketplaceAccentColorPreferenceDidChangeNotification", STORE)
        self.assertIn("NotificationCenter.default.removeObserver(accentPreferenceObserver)", STORE)
        self.assertIn("func refreshAccentColor()", STORE)
        # Synchronous init + resume + variant switch + live update coverage.
        self.assertGreaterEqual(STORE.count("refreshAccentColor()"), 5)

    def test_screen_injects_theme_environment_and_tint(self):
        self.assertIn("PPAccessoryAccentTheme(", SCREEN)
        self.assertIn("accent: store.accentColor", SCREEN)
        self.assertIn("isUsingBrandAccent: store.isUsingBrandAccent", SCREEN)
        self.assertIn(".environment(\\.ppAccessoryAccentTheme, accentTheme)", SCREEN)
        self.assertIn(".tint(accentTheme.ink)", SCREEN)

    def test_viewer_components_and_media_have_zero_stray_static_brand_accents(self):
        # Split after PPAccessoryAccentTheme / PPAccessorySubviewBackground definitions.
        views_section = COMPONENTS.split("private struct PPAccessoryBottomFaceSurface: View {", 1)[1]

        # Exclude PPAccessoryViewerDetailTone's legacy property block (which is preserved for API safety
        # while all call sites use `resolvedColor(with: accentTheme)`).
        tone_start = views_section.index("private extension PPAccessoryViewerDetailTone {")
        tone_end = views_section.index("func resolvedColor(with theme: PPAccessoryAccentTheme)", tone_start)
        cleaned_views = views_section[:tone_start] + views_section[tone_end:]

        forbidden_tokens = (
            "PPAccessoryPalette.brand",
            "PPAccessoryPalette.brandDarker",
            "PPAccessoryPalette.brandShine",
            "PPAccessoryPalette.accent",
            "PPAccessoryPalette.sea",
            "Color.ppPrimary",
            "Color.ppAccent",
            "Color.ppSoftRose",
            "Color.ppSurfaceOverlay",
            "PPAccessorySubviewBackground.quietFill",
            "PPAccessorySubviewBackground.iconFill",
        )
        for token in forbidden_tokens:
            self.assertNotIn(
                token,
                cleaned_views,
                f"Found hardcoded brand token `{token}` inside viewer component views.",
            )
            self.assertNotIn(
                token,
                MEDIA,
                f"Found hardcoded brand token `{token}` inside PPAccessoryViewerMedia.swift.",
            )

        # Ensure key surfaces actively consume accentTheme.
        for expected in (
            "accentTheme.canvasWash",
            "accentTheme.softFill",
            "accentTheme.ink",
            "accentTheme.fill",
            "accentTheme.onFill",
            "accentTheme.accent",
            "accentTheme.darker",
            "accentTheme.quietFill",
            "accentTheme.iconFill",
        ):
            self.assertIn(expected, views_section)

    def test_contrast_algorithm_satisfies_wcag_aa_for_all_main_kind_colors(self):
        # Mirrors MainKindsModel.kindColor built-in palette (IDs 1..11) plus an extreme pastel.
        kind_colors = {
            "dogs_teal": (0.08, 0.68, 0.68),
            "kind_2_amber": _hex_rgb("#D57E3C"),
            "kind_3_espresso": _hex_rgb("#491708"),
            "kind_4_sand": _hex_rgb("#A49179"),
            "cats_blue": (0.25, 0.55, 0.95),
            "kind_6_orange": (0.95, 0.55, 0.25),
            "kind_7_sea_blue": _hex_rgb("#0077BE"),
            "kind_8_coral": _hex_rgb("#D7606E"),
            "kind_10_taupe": _hex_rgb("#B49F80"),
            "kind_11_stone": _hex_rgb("#A4937B"),
            "extreme_pastel": _hex_rgb("#F7E89A"),
        }

        white = (1.0, 1.0, 1.0)
        black = (0.0, 0.0, 0.0)
        dark_ink = (0.165, 0.114, 0.129)

        appearances = [
            ("light_standard", False, _hex_rgb("#FFFFFF"), _hex_rgb("#2A1D21"), 4.5),
            ("light_high_contrast", False, _hex_rgb("#FFFFFF"), _hex_rgb("#2A1D21"), 5.5),
            ("dark_standard", True, _hex_rgb("#171214"), _hex_rgb("#FFF8FA"), 4.5),
            ("dark_high_contrast", True, _hex_rgb("#171214"), _hex_rgb("#FFF8FA"), 5.5),
        ]

        ink_steps = (0.0, 0.14, 0.24, 0.34, 0.45, 0.58, 0.72, 0.85)
        btn_steps = (0.0, 0.12, 0.20, 0.28, 0.36, 0.44)

        for name, base in kind_colors.items():
            for mode, is_dark, surface, text, required in appearances:
                # 1. Verify resolvedInk
                resolved_ink = text
                for amount in ink_steps:
                    cand = base if amount == 0 else _blend(base, text, amount)
                    if _contrast(cand, surface) >= required:
                        resolved_ink = cand
                        break
                self.assertGreaterEqual(
                    _contrast(resolved_ink, surface),
                    required,
                    f"Ink contrast failed for {name} in {mode}",
                )

                # 2. Verify resolvedButtonColors
                adjusted = _blend(base, white, 0.14) if (is_dark and _luminance(base) < 0.04) else base
                btn_fill, btn_fg = None, None
                for amount in btn_steps:
                    cand = adjusted if amount == 0 else _blend(adjusted, black, amount)
                    if _contrast(cand, white) >= required:
                        btn_fill, btn_fg = cand, white
                        break
                if btn_fill is None:
                    if _contrast(adjusted, dark_ink) >= required:
                        btn_fill, btn_fg = adjusted, dark_ink
                    else:
                        btn_fill, btn_fg = _blend(adjusted, black, 0.56), white

                self.assertGreaterEqual(
                    _contrast(btn_fill, btn_fg),
                    required,
                    f"Button fill contrast failed for {name} in {mode}",
                )


if __name__ == "__main__":
    unittest.main(verbosity=2)
