"""Source contracts for the live Marketplace pet switcher, navigation and tools."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DATA = ROOT / "MainApp/ModrenAppVC/PPDataView"
SCREEN = (DATA / "PPMarketplaceDataViewScreen.swift").read_text(encoding="utf-8")
COMPONENTS = (DATA / "PPMarketplaceDataViewComponents.swift").read_text(encoding="utf-8")
STORE = (DATA / "PPMarketplaceDataViewStore.swift").read_text(encoding="utf-8")
BRIDGE_H = (DATA / "PPMarketplaceDataViewBridge.h").read_text(encoding="utf-8")
BRIDGE_M = (DATA / "PPMarketplaceDataViewBridge.m").read_text(encoding="utf-8")


def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class MarketplaceDeckRestorationTests(unittest.TestCase):
    def test_live_screen_uses_the_reference_composition(self):
        self.assertIn("PPMarketplaceHero(", SCREEN)
        self.assertIn("PPMarketplaceCurrentDock(", SCREEN)
        self.assertNotIn("PPMarketplaceIdentityHeaderV3(", SCREEN)
        self.assertNotIn("PPMarketplaceCommandDockV3(", SCREEN)

    def test_header_preserves_context_and_navigation(self):
        hero = region(COMPONENTS, "struct PPMarketplaceHero: View {", "private struct PPMarketplaceDepartmentMenu:")
        for token in ("store.beginFilterEditing", "store.navigationContext.accessibilityLabel",
                      "PPMarketplaceDepartmentMenu(store: store, compact: false)",
                      "PPMarketplaceBackControl(", "PPMarketplaceSearchControl(",
                      ".accessibilityHidden(!showsBackControl)", ".allowsHitTesting(showsBackControl)"):
            self.assertIn(token, hero)
        self.assertIn("Button(action: store.openSearch)", COMPONENTS)
        self.assertIn("store.goBack", hero)
        self.assertIn("PPMarketplaceHeroControlLayoutPolicy.metrics(", hero)

    def test_section_and_refinement_actions(self):
        menu = region(COMPONENTS, "struct PPMarketplaceDepartmentMenu:", "struct PPMarketplacePetPortrait:")
        for token in ("store.sections.map", "store.selectSection(section)",
                      "section.rawValue == store.currentSection.rawValue", "store.currentSectionDescriptor.titleKey"):
            self.assertIn(token, menu)
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        for token in (
            "PPMarketplaceDepartmentMenu(store: store, compact: true)", "actionRail",
            "store.currentFilterState.groups", "store.applyQuickFilter(", "store.beginFilterEditing",
            "store.selectProvider(providerID)", "store.selectProvider(nil)", "sectionSupportsProviderFilter",
            "store.selectLayout(layout)", "store.resultCountText", "store.isRefreshing",
            "revealActiveRefinement", "store.clearAllFilters", "store.beginCategoryEditing",
        ):
            self.assertIn(token, dock)

    def test_inline_pet_choices_keep_live_identity_and_selection(self):
        choices = region(COMPONENTS, "struct PPMarketplacePetChoices:", "struct PPMarketplaceNavigationCircle:")
        for token in ("ForEach(store.mainKindChoices)", "store.applyMainKindShortcut(choice)",
                      "choice.id == store.currentMainKindID", "proxy.scrollTo(selected",
                      ".accessibilityAddTraits(selected ? .isSelected : [])", ".id(choice.id)",
                      ".disabled(store.isReplacingContext)", "ScrollView(.horizontal", "motionDisabled"):
            self.assertIn(token, choices)
        self.assertIn("PPMarketplacePetChoices(", COMPONENTS)
        self.assertIn("PPMarketplacePetSwitcher(", COMPONENTS)
        self.assertIn("HomeHeroPetArt(rawValue: kindID)", COMPONENTS)
        self.assertIn("return art.fallbackAsset", COMPONENTS)

    def test_assets_and_localized_copy_are_complete(self):
        for suffix in ("Pair", "Cat", "Dog", "Bird", "Rabbit"):
            name = "PPMarketplacePet" + suffix
            self.assertIn(name, COMPONENTS)
            folder = ROOT / "Assets.xcassets" / (name + ".imageset")
            entry = json.loads((folder / "Contents.json").read_text())["images"][0]
            self.assertEqual(entry["idiom"], "universal")
            self.assertTrue((folder / entry["filename"]).read_bytes().startswith(bytes.fromhex("89504e470d0a1a0a")))
        import re
        keys = set(re.findall(r'"(marketplace_switcher_[a-z_]+)"', COMPONENTS))
        self.assertIn("marketplace_switcher_all_pets", keys)
        self.assertIn("marketplace_switcher_all_breeds", keys)
        for language in ("ar", "en"):
            strings = (ROOT / (language + ".lproj") / "Localizable.strings").read_text()
            for key in keys:
                self.assertEqual(strings.count('"' + key + '" = '), 1, key)

    def test_top_deck_canopy_unifies_status_area_and_dock_background(self):
        for token in (
            "PPMarketplaceTopDeckBoundsPreferenceKey.self",
            "anchorPreference(",
            "backgroundPreferenceValue(",
            "PPMarketplaceTopDeckCanopyView(",
            "proxy.safeAreaInsets.top",
            ".offset(y: -topInset)"
        ):
            self.assertIn(token, SCREEN)
        self.assertNotIn("PPMarketplaceUnifiedDeckSurface", SCREEN)

    def test_back_control_has_one_expanded_and_one_pinned_owner(self):
        self.assertIn("@State private var dockIsPinned = false", SCREEN)
        self.assertIn("showsBackControl: !dockIsPinned", SCREEN)
        self.assertIn("showsPinnedBackControl: dockIsPinned", SCREEN)
        self.assertIn("let pinThreshold: CGFloat = dockIsPinned ? 4 : 1", SCREEN)
        self.assertIn("dockIsPinned = false", SCREEN)
        self.assertIn("if showsPetChoices && !showsPinnedBackControl", COMPONENTS)
        self.assertIn("if !showsPinnedBackControl", COMPONENTS)
        self.assertNotIn("if pinned { showsPetChoices = false }", COMPONENTS)
        self.assertIn("Button(action: store.beginCategoryEditing)", COMPONENTS)

    def test_scroll_stability_and_content_owners_are_preserved(self):
        for token in (
            "pinnedViews: [.sectionHeaders]",
            "PPMarketplaceScrollStabilityController(",
            "PPMarketplaceDockMinYPreferenceKey.self",
            "PPMarketplaceScrollStackMinYPreferenceKey.self",
            "PPMarketplaceScrollContentHeightPreferenceKey.self",
            "seamDriver.update(dockMinY: minY)",
            "seamDriver.update(stackMinY: stackMinY)",
            "scrollProxy.scrollTo(\"pp.marketplace.top.anchor\", anchor: .top)",
            "PPMarketplaceContent(",
            "store.contentRevision"
        ):
            self.assertIn(token, SCREEN)

    def test_polish_stays_token_based_and_legible(self):
        hero = region(COMPONENTS, "struct PPMarketplaceHero: View {", "struct PPMarketplaceBackControl: View")
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        self.assertIn("PPSpace.screenMargin", hero)
        self.assertIn("PPSpace.xs", dock)
        self.assertIn("HomeFont.bold(16)", COMPONENTS)
        self.assertIn("HomeFont.black(", hero)
        self.assertIn("marketplace_switcher_layout", dock)
        self.assertIn("marketplace_switcher_store", dock)
        self.assertIn("@ScaledMetric", dock)
        self.assertIn("dynamicTypeSize", dock)

    def test_motion_and_accessibility_have_static_fallbacks(self):
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")
        for token in (
            "reduceMotion", "switchControlEnabled", "voiceOverEnabled",
            "scenePhase != .active", "interactionMotionIsDisabled",
            ".accessibilityLabel(", "? 92 : 52)", "minHeight: 44"
        ):
            self.assertIn(token, dock)
        self.assertIn("PPMarketplacePressStyle", COMPONENTS)

    def test_hero_illustration_anchor_and_rail_persistence_and_motion(self):
        switcher = region(COMPONENTS, "struct PPMarketplacePetSwitcher:", "struct PPMarketplacePetChoices:")
        choices = region(COMPONENTS, "struct PPMarketplacePetChoices:", "struct PPMarketplaceNavigationCircle:")
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel: View")

        # 1. Hero illustration Y-anchor stays fixed across expand/collapse, with RTL/LTR facing & change motion
        portrait = region(COMPONENTS, "private struct PPMarketplacePetPortrait:", "private struct PPMarketplacePetSwitcher:")
        self.assertIn("authoredForRTL: Bool", portrait)
        self.assertIn("return isRightToLeft ? 1 : -1", portrait)
        self.assertIn("return isRightToLeft ? -1 : 1", portrait)
        self.assertIn(".scaleEffect(x: horizontalScale, y: 1)", portrait)
        self.assertIn("let barOverlap = showsPinnedBackControl ? 0 : PPSpace.sm", dock)
        self.assertNotIn("showsPinnedBackControl || showsPetChoices", dock)
        self.assertIn(".offset(y: bodyInset - barOverlap)", switcher)
        self.assertNotIn("expanded ? 0 : bodyInset - barOverlap", switcher)
        self.assertIn("portraitChangeTransition", switcher)
        self.assertIn("PPMarketplaceMenuMotion.portraitChange", switcher)
        self.assertIn("displayedMainKindID", switcher)

        # 2. Expanded/collapsed user selection persists and is not auto-reset
        self.assertIn("enum PPMarketplacePetRailPreference", STORE)
        self.assertIn('"PPMarketplaceMainKindsRailExpanded"', STORE)
        self.assertIn("PPMarketplacePetRailPreference.isExpanded()", dock)
        self.assertIn("PPMarketplacePetRailPreference.setExpanded(isExpanded)", dock)
        self.assertNotIn("expanded = false", switcher)
        self.assertNotIn("if pinned { showsPetChoices = false }", dock)
        self.assertNotIn("showsPetChoices = false", dock)
        # Only accessibility escape inside choices may explicitly collapse
        self.assertEqual(choices.count("expanded = false"), 2)
        self.assertIn(".accessibilityAction(.escape)", choices)

        # 3. Categories rail visibility motion + UIKit hosting foreground gate + Reduce Motion static path
        self.assertIn("enum PPMarketplaceRuntimeMotion", SCREEN)
        self.assertIn("UIApplication.shared.applicationState != .active", SCREEN)
        self.assertIn("UIApplication.shared.applicationState != .active", dock)
        self.assertIn("PPMarketplaceMenuMotion.railVisibility", COMPONENTS)
        self.assertIn("struct PPMarketplaceRailApertureModifier: AnimatableModifier", COMPONENTS)
        self.assertIn("struct PPMarketplaceRailItemRevealModifier: AnimatableModifier", COMPONENTS)
        self.assertIn("isRightToLeft ? -12 : 12", COMPONENTS)
        self.assertIn("setPetChoicesExpanded(", dock)
        self.assertIn("railRevealProgress", dock)
        self.assertIn("var animatableData: CGFloat", COMPONENTS)

        # 4. Collection top inset, opaque filters bar (no bottom dock fade), & leading/trailing faded rail separator
        self.assertIn(".padding(.top, PPSpace.base)", SCREEN)
        self.assertNotIn("dockFadeHeight", COMPONENTS)
        dock_bg = region(COMPONENTS, "private struct PPMarketplaceLiveDockBackgroundContent: View {", "// MARK: - Reusable Top Deck Horizon Separator")
        self.assertIn("Color.ppSurface\n                    .clipShape(canopyClip)", dock_bg)
        self.assertNotIn("Color.ppSurface.opacity(0)", dock_bg)
        self.assertIn("struct PPMarketplaceRailsFadedSeparator: View", COMPONENTS)
        self.assertIn("PPMarketplaceRailsFadedSeparator()", dock)
        separator = region(COMPONENTS, "struct PPMarketplaceRailsFadedSeparator: View", "private enum PPMarketplaceMenuMotion")
        for token in ("LinearGradient(", ".init(color: .clear, location: 0.00)",
                      ".init(color: .clear, location: 1.00)", "startPoint: .leading", "endPoint: .trailing"):
            self.assertIn(token, separator)

        # 5. Categories rail uses Home screen Main Kinds pet image pipeline
        self.assertIn("PPHomeDataBridge categoryPresentationForObject:mainKind", BRIDGE_M)
        self.assertIn("imageURL", BRIDGE_H)
        self.assertIn("localImage", BRIDGE_H)
        self.assertIn("imageURL: option.imageURL", STORE)
        self.assertIn("localImage: option.localImage", STORE)
        self.assertIn("PPMarketplaceHomeMainKindAvatar(", choices)
        self.assertNotIn("PPMarketplacePetPortrait(kindID: choice.id, isShortcut: true)", choices)
        self.assertIn("AppRemoteImage(", COMPONENTS)
        self.assertIn("marketplaceRailBackdrop", COMPONENTS)
        self.assertIn("marketplaceRailScale", COMPONENTS)


if __name__ == "__main__":
    unittest.main()
