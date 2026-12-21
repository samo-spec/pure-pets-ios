"""Source and contrast checks for Living Companion, its guest cover and order focus."""
from pathlib import Path
import re
import unittest

IOS_ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
HOME_VIEW = (IOS_ROOT / "MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift").read_text(encoding="utf-8")
DESIGN_SYSTEM = (IOS_ROOT / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text(encoding="utf-8")
ORDER_RAIL = (IOS_ROOT / "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift").read_text(encoding="utf-8")
DIAL = HOME_VIEW.split("private struct HomeCompanionOrderDial:", 1)[1].split("private struct HomeLivingCompanionSurface", 1)[0]
SURFACE = HOME_VIEW.split("private struct HomeLivingCompanionSurface", 1)[1].split(
    "// MARK: - Sovereign V12 contextual shortcut deck", 1
)[0]
CALL_SITE = HOME_VIEW.split("private var livingCompanionIndex: some View", 1)[1].split(
    "private var companionIndexSurfaceGradient", 1
)[0]
PRIMARY = SURFACE.split("private var primaryAction:", 1)[1].split("private func primaryDetail", 1)[0]
COVER = SURFACE.split("private var guestCover:", 1)[1].split("private func portrait(", 1)[0]
GREETING = SURFACE.split("private var greetingLocationTitle:", 1)[1].split("private let primaryPanelInset", 1)[0]


def _hex_to_rgb(hex_code: str) -> tuple[float, float, float]:
    hex_code = hex_code.strip().lstrip("#")
    return tuple(int(hex_code[i : i + 2], 16) / 255.0 for i in (0, 2, 4))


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
    def test_current_activity_is_the_only_panel(self):
        self.assertIn(".background(Color.ppSurface)", SURFACE)
        self.assertIn(".background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 14", PRIMARY)
        self.assertIn("contrast == .increased ? Color.ppSurface : Color.ppWarmPorcelain", COVER)
        self.assertIn("if let journey, wide", PRIMARY)
        self.assertIn("if let journey, expandedOrderID == order.id", PRIMARY)
        self.assertIn("action == .care || action == .cart", PRIMARY)
        self.assertIn("order.includesReview { reviewSummary(order.statusHint) }", PRIMARY)
        self.assertIn('summary.components(separatedBy: " · ")', PRIMARY)
        self.assertIn('parts.filter { $0.hasPrefix(revised) } + parts.filter { !$0.hasPrefix(revised) }', PRIMARY)
        self.assertNotIn("LinearGradient(", PRIMARY)
        self.assertNotIn(".lineLimit(1)", PRIMARY)

    def test_disclosure_uses_real_localized_stages_and_never_invents_exception_progress(self):
        self.assertIn("contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText", SURFACE)
        self.assertIn(".foregroundStyle(primaryAccentInk)", PRIMARY)
        self.assertIn(".foregroundStyle(secondaryInk)", PRIMARY)
        self.assertIn("guard let index = journeySteps.firstIndex(where: { $0.key == key }) else { return nil }", ORDER_RAIL)
        self.assertIn("let title = copy(step.titleKey, step.fallbackTitle)", PRIMARY)
        self.assertIn("journey.steps[journey.current].key", DIAL)
        self.assertNotIn("order.progress", PRIMARY)
        catalog = ORDER_RAIL.split("private static let journeySteps:", 1)[1].split("private static func normalizedKey", 1)[0]
        keys = re.findall(r'titleKey: "([^"]+)"', catalog)
        self.assertEqual(len(set(keys)), 7)
        for lang in ("ar", "en"):
            strings = (IOS_ROOT / (lang + ".lproj") / "Localizable.strings").read_text()
            for key in keys + ["home_living_order_stage_format", "order_tracking_toggle_expanded",
                               "order_tracking_toggle_collapsed", "home_living_order_progress", "order_review_revised"]:
                self.assertIn('"' + key + '"', strings)

    def test_dial_and_compact_rail_share_status_accent(self):
        self.assertIn("HomeCompanionOrderDial(journey: journey, accent: railAccent", PRIMARY)
        self.assertIn('normalizedStatus != "delivered" && normalizedStatus != "completed"', PRIMARY)
        self.assertIn("PPOrderStatusAccentColorForKey(order.statusKey)", PRIMARY)
        self.assertIn("let railForeground: Color = isRunningOrder ? .ppPrimary : secondaryInk", PRIMARY)
        rail_call = PRIMARY.split("PPOrderLivingHandoffRail(", 1)[1].split(".id(order.id)", 1)[0]
        self.assertIn("accent: railAccent", rail_call)
        self.assertIn("companionForeground: railForeground", rail_call)
        self.assertIn("direction == .rightToLeft", rail_call)
        self.assertIn("contrast == .increased ? Color.ppTextSecondary", DIAL)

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

    def test_wcag_aa_on_the_hero_and_location_controls(self):
        def rgb_literals(heading):
            block = DESIGN_SYSTEM.split("static var "+heading+": UIColor", 1)[1].split("\n    }", 1)[0]
            return [tuple(int(c) / 255.0 for c in triplet) for triplet in re.findall(
                r"red: (\d+)\.0 / 255\.0, green: (\d+)\.0 / 255\.0, blue: (\d+)\.0 / 255\.0", block)]
        for i, scheme in enumerate(("Light", "Dark")):
            palette = DESIGN_SYSTEM.split("enum "+scheme+" {", 1)[1].split("\n    }", 1)[0]
            def color(name):
                return _hex_to_rgb(_extract_hex(palette, name))
            greeting = rgb_literals("ppCarePrimaryAction")[-1] if not i else color("quickActionServices")
            action = color("action" if i else "brandPrimary")
            self.assertGreaterEqual(_contrast_ratio((1, 1, 1), action), 4.5)
            for ink in (color("textPrimary"), color("textSecondary"), color("accentText"), greeting):
                self.assertGreaterEqual(_contrast_ratio(ink, color("surface")), 4.5)
            for ink in (color("textPrimary"), color("textSecondary"), greeting):
                self.assertGreaterEqual(_contrast_ratio(ink, color("warmPorcelain")), 4.5)
            self.assertGreaterEqual(_contrast_ratio(color("textPrimary"), color("secondarySurface")), 4.5)
            for background in (color("warmPorcelain"), color("secondarySurface")):
                self.assertGreaterEqual(_contrast_ratio(color("accentText"), background), 3.0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
