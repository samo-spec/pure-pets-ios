"""AXIOM OMEGA source-contract & WCAG contrast verification for the Living Companion
hero middle card (Admin POS Today's Gross Sales design parity) and greeting trailing
live-area instrument. Source-only verification; physical-device rendering remains separate."""
from pathlib import Path
import re
import unittest

WORKSPACE = Path(__file__).resolve().parents[2]
IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
HOME_VIEW = (IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")
ADMIN_SCREEN = (
    WORKSPACE / "Pure Pets Admin/PurePetsAdmin/Features/CommandCenter/AdminCommandCenterScreen.swift"
).read_text(encoding="utf-8")

SURFACE = HOME_VIEW.split("private struct HomeLivingCompanionSurface", 1)[1].split(
    "// MARK: - Sovereign V12 contextual shortcut deck", 1
)[0]
CALL_SITE = HOME_VIEW.split("private var livingCompanionIndex: some View", 1)[1].split(
    "private var companionIndexSurfaceGradient", 1
)[0]
PRIMARY = SURFACE.split("private var primaryAction:", 1)[1].split("private func primaryDetail", 1)[0]
BACKGROUND = SURFACE.split("private var primaryPanelBackground:", 1)[1].split("private let primaryEmblemSide", 1)[0]
GREETING = SURFACE.split("private var greetingLocationTitle:", 1)[1].split("private var primaryPanelShape:", 1)[0]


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


class AxiomLivingHeroPosSurfaceTests(unittest.TestCase):
    def test_middle_card_matches_admin_pos_gross_sales_background_formula(self):
        admin_ledger = ADMIN_SCREEN.split("private var registerLedger: some View", 1)[1].split(
            "private var posAccessBadge", 1
        )[0]
        self.assertIn("AdminSurface.control", admin_ledger)
        self.assertIn("CommandPOSHomeShortcutTheme.accent.opacity(0.09), .clear", admin_ledger)
        self.assertIn("startPoint: .topLeading, endPoint: .bottomTrailing", admin_ledger)

        self.assertIn("Color.ppElevatedSurface", SURFACE.split("private var primaryFill:", 1)[1].split("private var primaryInk:", 1)[0])
        self.assertIn("Color.ppAccentText.opacity(0.09), .clear", BACKGROUND)
        self.assertIn("startPoint: .topLeading", BACKGROUND)
        self.assertIn("endPoint: .bottomTrailing", BACKGROUND)
        self.assertIn("if contrast != .increased", BACKGROUND)
        self.assertIn(".transaction { $0.animation = nil }", BACKGROUND)
        self.assertIn(".allowsHitTesting(false)", BACKGROUND)
        self.assertIn(".accessibilityHidden(true)", BACKGROUND)

    def test_middle_card_foreground_emblem_and_order_rail_adapt_to_light_and_dark_surfaces(self):
        self.assertIn("private var primaryInk: Color {\n        Color.ppTextPrimary\n    }", SURFACE)
        self.assertIn("contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText", SURFACE)
        self.assertIn(".foregroundStyle(primaryAccentInk)", PRIMARY)
        self.assertIn(".foregroundStyle(secondaryInk)", PRIMARY)
        # White squircle emblem echoing Admin POS disclosureIcon
        emblem = PRIMARY.split("private func primaryEmblem(", 1)[1]
        self.assertIn("RoundedRectangle(cornerRadius: primaryEmblemCorner, style: .continuous)", emblem)
        self.assertIn("Color.ppSurface", SURFACE.split("private var primaryEmblemPlateFill:", 1)[1].split("private func primaryEmblem(", 1)[0])
        self.assertIn(".foregroundStyle(primaryAccentInk)", emblem)

    def test_home_rail_uses_the_status_accent_and_adaptive_neutral_track(self):
        rail_call = PRIMARY.split("PPOrderLivingHandoffRail(", 1)[1].split(".id(order.id)", 1)[0]
        self.assertIn("accent: Color(uiColor: PPOrderStatusAccentColorForKey(order.statusKey))", rail_call)
        self.assertIn("companionForeground: secondaryInk", rail_call)

    def test_greeting_trailing_location_instrument_uses_real_home_store_owner_and_handles_all_states(self):
        self.assertIn("location: state.location", CALL_SITE)
        self.assertIn("onLocationTap: store.locationTapped", CALL_SITE)
        self.assertIn("HomeModelAdapter.isolated(trimmed)", GREETING)
        for state_case in ("case .loading:", "case .denied, .restricted:", "case .failed:", "case .notDetermined, .ready:"):
            self.assertIn(state_case, GREETING)
        self.assertIn("home.hero.greetingLocation", GREETING)
        self.assertIn("home.hero.gentleGreeting", GREETING)
        # Separate button accessibility from non-interactive greeting combine container
        self.assertIn(".accessibilityElement(children: .combine)", GREETING)
        self.assertIn(".accessibilityElement(children: .contain)", GREETING)
        self.assertIn("minHeight: HomeVisualTokens.minimumTouchTarget", GREETING)
        # Dynamic Type AX reflow & horizontal ViewThatFits protection
        self.assertIn("if typeSize >= .xxLarge", GREETING)
        self.assertIn("ViewThatFits(in: .horizontal)", GREETING)
        self.assertIn("greetingLocationControl(stacked: true)", GREETING)
        self.assertIn("greetingLocationControl(stacked: false)", GREETING)

    def test_location_localization_keys_exist_in_arabic_and_english(self):
        keys = (
            "home_pulse_location_label",
            "home_pulse_location_loading",
            "home_pulse_location_denied",
            "home_pulse_location_failed",
            "home_pulse_choose_area",
            "home_location_sheet_subtitle",
        )
        for lang in ("ar", "en"):
            strings = (IOS_ROOT / f"{lang}.lproj/Localizable.strings").read_text(encoding="utf-8")
            for key in keys:
                self.assertIn(f'"{key}"', strings, f"Missing {key} in {lang}")

    def test_wcag_aa_contrast_ratios_on_blush_panel_and_location_capsule(self):
        light_block = DESIGN_SYSTEM.split("enum Light {", 1)[1].split("enum Dark {", 1)[0]
        dark_block = DESIGN_SYSTEM.split("enum Dark {", 1)[1].split("// MARK: - Objective-C", 1)[0]

        # Light mode checks
        l_elev = _hex_to_rgb(_extract_hex(light_block, "elevatedSurface"))
        l_accent = _hex_to_rgb(_extract_hex(light_block, "accentText"))
        l_primary = _hex_to_rgb(_extract_hex(light_block, "textPrimary"))
        l_secondary = _hex_to_rgb(_extract_hex(light_block, "textSecondary"))
        l_sec_surf = _hex_to_rgb(_extract_hex(light_block, "secondarySurface"))
        l_surf = _hex_to_rgb(_extract_hex(light_block, "surface"))

        l_top_blush = _blend(l_accent, l_elev, 0.09)
        l_mid_blush = _blend(l_accent, l_elev, 0.045)

        self.assertGreaterEqual(_contrast_ratio(l_primary, l_top_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_secondary, l_top_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_accent, l_top_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_accent, l_mid_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_accent, l_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_primary, l_sec_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(l_accent, l_sec_surf), 4.5)

        # Dark mode checks
        d_elev = _hex_to_rgb(_extract_hex(dark_block, "elevatedSurface"))
        d_accent = _hex_to_rgb(_extract_hex(dark_block, "accentText"))
        d_primary = _hex_to_rgb(_extract_hex(dark_block, "textPrimary"))
        d_secondary = _hex_to_rgb(_extract_hex(dark_block, "textSecondary"))
        d_sec_surf = _hex_to_rgb(_extract_hex(dark_block, "secondarySurface"))
        d_surf = _hex_to_rgb(_extract_hex(dark_block, "surface"))

        d_top_blush = _blend(d_accent, d_elev, 0.09)
        d_mid_blush = _blend(d_accent, d_elev, 0.045)

        self.assertGreaterEqual(_contrast_ratio(d_primary, d_top_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_secondary, d_top_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_accent, d_mid_blush), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_accent, d_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_primary, d_sec_surf), 4.5)
        self.assertGreaterEqual(_contrast_ratio(d_accent, d_sec_surf), 3.0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
