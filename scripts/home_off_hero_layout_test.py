"""Source-contract checks for the Living-Companion-OFF Home hero layout."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
VIEWS = ROOT / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
INDEX = (VIEWS / "HomeCompanionIndexPages.swift").read_text(encoding="utf-8")
HOME = (VIEWS / "HomeView.swift").read_text(encoding="utf-8")
COMPONENTS = (VIEWS / "HomeComponents.swift").read_text(encoding="utf-8")


class OffHeroLayoutContractTests(unittest.TestCase):
    def test_off_hero_routes_only_through_unified_companion_index(self):
        switcher = HOME.split("if store.state.config.useLivingCompanion {", 1)[1].split(
            ".padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)", 1
        )[0]
        self.assertIn("livingCompanionIndex", switcher)
        self.assertIn("unifiedCompanionIndex", switcher)

        unified = HOME.split("private var unifiedCompanionIndex: some View", 1)[1].split(
            "private var offHeroCardWash", 1
        )[0]
        self.assertIn("referenceLayout: true", unified)
        self.assertIn("offHeroCardWash", unified)
        self.assertIn("offHeroDiscoveryWash", unified)

    def test_pet_profile_plate_and_category_plate_share_equal_size_and_live_as_independent_subview(self):
        plate_method = INDEX.split("private func referencePlate(", 1)[1].split(
            "private func referenceSpreadText(", 1
        )[0]
        self.assertEqual(plate_method.count("HomeOffHeroPhotoStack(side: plateSide"), 2)

        top_section = INDEX.split("private func referenceTopSection(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private func offHeroHairline(", 1
        )[0]
        self.assertIn("let plateSide = referencePlateSide", top_section)
        self.assertIn("let cardSide = OffHeroMetrics.stackCardSide(for: plateSide)", top_section)
        self.assertIn(".overlay(alignment: .trailing)", top_section)
        self.assertIn("referencePlate(for: page, plateSide: plateSide, cardSide: cardSide)", top_section)

        text_stage = INDEX.split("private func referenceSpreadTextStage(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private func referencePlate(", 1
        )[0]
        self.assertIn("ZStack(alignment: .topLeading)", text_stage)
        self.assertIn("ForEach(pages) { candidate in", text_stage)
        self.assertNotIn("referencePlate(", text_stage)
        self.assertNotIn(".padding(.top, page.kind == .marketplace ? -PPSpace.xs : 0)", text_stage)

    def test_top_section_uses_app_foreground_color_and_tight_vertical_rhythm(self):
        self.assertIn('UIColor(named: "AppForegroundColor") ?? .ppForeground', INDEX)
        self.assertNotIn("HomePetHeroHeaderWave", INDEX)

        top_section = INDEX.split("private func referenceTopSection(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private func offHeroHairline(", 1
        )[0]
        self.assertLess(top_section.index("scopeHeader"), top_section.index("pageIndex(active: page)"))
        self.assertLess(top_section.index("pageIndex(active: page)"), top_section.index("referenceSpreadTextStage(page)"))
        self.assertIn(".padding(.vertical, OffHeroMetrics.topSectionVerticalPadding)", top_section)
        self.assertIn(".background(appForegroundColor)", top_section)

        body = INDEX.split("private func referenceBody(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private func referenceMiddleSection(", 1
        )[0]
        self.assertLess(body.index("referenceTopSection(page)"), body.index("referenceMiddleSection(page)"))
        self.assertLess(body.index("referenceMiddleSection(page)"), body.index("HomeCompanionIdentity("))
        self.assertIn(".padding(.vertical, OffHeroMetrics.footerVerticalPadding)", body)

        middle = INDEX.split("private func referenceMiddleSection(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private func referenceTopSection(", 1
        )[0]
        self.assertIn("RoundedRectangle", INDEX.split("private var middleSectionShape:", 1)[1].split("private func referenceMiddleSection", 1)[0])
        self.assertIn("OffHeroMetrics.middleSectionCornerRadius", INDEX)
        self.assertIn("PPCorner.small", INDEX)
        self.assertIn("offHeroBrandBandBackground", middle)
        self.assertIn(".clipShape(shape)", middle)
        self.assertIn(".contentShape(shape)", middle)
        self.assertIn(".padding(.horizontal, OffHeroMetrics.middleSectionHorizontalInset)", middle)
        self.assertIn(".padding(.vertical, OffHeroMetrics.middleSectionOuterVerticalPadding)", middle)
        self.assertIn("Color.ppPrimary", middle)
        self.assertIn("Color.ppPrimaryDarker", middle)

        route = INDEX.split("private func routeLine(_ page: HomeHeroPage) -> some View", 1)[1].split(
            "private struct HomeIndexMoreMenu", 1
        )[0]
        self.assertIn("referenceLayout ? Color.white : Color.ppAccentText", route)
        self.assertIn("tintColor: referenceLayout ? .white : .ppTextPrimary", route)

        scope = INDEX.split("private var scopeHeader: some View", 1)[1].split(
            "private func referenceSpreadTextStage(", 1
        )[0]
        self.assertIn(".multilineTextAlignment(.leading)", scope)
        self.assertNotIn(".multilineTextAlignment(.trailing)", scope)

    def test_off_hero_companion_footer_is_scoped_only_to_off_hero_compact(self):
        identity = COMPONENTS.split("struct HomeCompanionIdentity: View", 1)[1].split(
            "struct HomeCompanionTag: View", 1
        )[0]
        self.assertIn("private var isOffHeroCompact: Bool {", identity)
        self.assertIn("offHeroLayout && compact", identity)
        self.assertIn("if isOffHeroCompact {", identity)
        self.assertIn("isOffHeroCompact ? HomeFont.bold(15) : HomeFont.medium(15)", identity)

        living_call = HOME.split("private var livingCompanionIndex: some View", 1)[1].split(
            "private var companionIndexSurfaceGradient", 1
        )[0]
        self.assertNotIn("offHeroLayout", living_call)
        self.assertNotIn("compact: true", living_call)


if __name__ == "__main__":
    unittest.main(verbosity=2)
