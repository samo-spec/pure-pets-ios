"""Static contract checks verifying Marketplace filter/action menus migrated
from custom SwiftUI popovers to the shared native Liquid Glass PPMenuHelper."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
DATA = ROOT / "MainApp/ModrenAppVC/PPDataView"
HELPER = (ROOT / "DesignFiles/PP/PPComponent/PPMenuHelperSwiftUI.swift").read_text(encoding="utf-8")
COMPONENTS = (DATA / "PPMarketplaceDataViewComponents.swift").read_text(encoding="utf-8")
SCREEN = (DATA / "PPMarketplaceDataViewScreen.swift").read_text(encoding="utf-8")


def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]


class MarketplacePPMenuHelperMigrationTests(unittest.TestCase):
    def test_custom_quick_filter_popover_stack_is_removed(self):
        for obsolete in (
            "PPMarketplaceQuickFilterOverlay",
            "PPMarketplaceQuickFilterAnchorKey",
            "PPMarketplaceQuickFilterPopover",
            "PPMarketplaceQuickChoicePopover",
            "PPMarketplaceProviderQuickFilterPopover",
            "PPMarketplacePopoverChromeModifier",
            "PPMarketplacePopoverOptionRow",
            "toggleQuickFilterMenu(",
        ):
            self.assertNotIn(obsolete, COMPONENTS)
            self.assertNotIn(obsolete, SCREEN)

    def test_live_department_and_breed_menus_with_inline_species(self):
        department = region(COMPONENTS, "struct PPMarketplaceDepartmentMenu:", "struct PPMarketplacePetPortrait:")
        picker = region(COMPONENTS, "struct PPMarketplacePetSwitcher:", "struct PPMarketplacePetChoices:")
        self.assertEqual(department.count("PPMenuHelper("), 1)
        self.assertIn("accessibilityTraits: [.button, .header]", department)
        self.assertIn("store.selectSection(section)", department)
        self.assertEqual(picker.count("PPMenuHelper("), 1)
        for token in (
            '.accessibilityIdentifier("pp.marketplace.category.main-kind")',
            'accessibilityIdentifier: "pp.marketplace.category.subkind"',
            "Button(action: togglePets)", "store.beginCategoryEditing",
            "store.subKindChoices.map", "store.applySubKindShortcut(choice)",
            "isSelected: choice.id == store.currentSubKindID",
            "breedMenuOpen = isPresented", 'systemImage: "tag.fill"',
        ):
            self.assertIn(token, picker)
        self.assertIn("store.applyMainKindShortcut(choice)", COMPONENTS)

    def test_dock_filter_provider_and_layout_menus_use_ppmenuhelper(self):
        dock = region(COMPONENTS, "struct PPMarketplaceCurrentDock: View {", "private struct PPMarketplaceRefinementLabel:")
        self.assertEqual(dock.count("PPMenuHelper("), 3)
        for token in (
            'accessibilityIdentifier: "pp.marketplace.provider"',
            'accessibilityIdentifier: "pp.marketplace.layout"',
            'accessibilityIdentifier: "pp.marketplace.filter.\\(filterID)"',
            "store.selectProvider(nil)",
            "store.selectProvider(providerID)",
            "store.selectLayout(layout)",
            "store.applyQuickFilter(groupID: filterID, value: value)",
            "store.quickFilterOptions(for: filterID)",
            'updatePresentedMenu(id: "provider", isPresented: isPresented)',
            'updatePresentedMenu(id: "layout", isPresented: isPresented)',
            "updatePresentedMenu(id: filterID, isPresented: isPresented)",
            ".disabled(store.isReplacingContext)",
        ):
            self.assertIn(token, dock)

    def test_ppmenuhelper_supports_main_actor_lifecycle_and_template_asset_fallback(self):
        for token in (
            "menuTemplateAssetImage(named:",
            "rendered.withRenderingMode(.alwaysTemplate)",
            "onPresentationChange: (@MainActor (Bool) -> Void)?",
            "accessibilityTraits: UIAccessibilityTraits = .button",
            "accessibilityTraits.union(.button)",
            "willDisplayMenuFor configuration: UIContextMenuConfiguration",
            "willEndFor configuration: UIContextMenuConfiguration",
            "button.contextMenuInteraction?.dismissMenu()",
            "static func dismantleUIView(_ button: MenuAnchorButton, coordinator: Coordinator)",
            "MainActor.assumeIsolated",
        ):
            self.assertIn(token, HELPER)
        # Ensure Coordinator stays nonisolated so makeCoordinator() compiles under Swift 6/Xcode 27
        self.assertNotIn("@MainActor\n    final class Coordinator", HELPER)


if __name__ == "__main__":
    unittest.main(verbosity=2)
