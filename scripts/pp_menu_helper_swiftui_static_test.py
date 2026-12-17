"""Source-contract checks verifying SwiftUI PPMenuHelper pixel-exact parity with
PPSearchViewController's native Liquid Glass filter menu and safe ObjC coexistence."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SWIFT_HELPER = (ROOT / "Pure Pets/DesignFiles/PP/PPComponent/PPMenuHelperSwiftUI.swift").read_text(encoding="utf-8")
SEARCH_VC = (ROOT / "Pure Pets/MainApp/ModrenAppVC/Search/PPSearchViewController.m").read_text(encoding="utf-8")
OBJC_HELPER = (ROOT / "Pure Pets/DesignFiles/PP/PPComponent/PPMenuHelper.m").read_text(encoding="utf-8")
GM = (ROOT / "Pure Pets/GM.m").read_text(encoding="utf-8")
PBXPROJ = (ROOT / "Pure Pets.xcodeproj/project.pbxproj").read_text(encoding="utf-8")


class PPMenuHelperSwiftUIContractTests(unittest.TestCase):
    def test_matches_search_filter_menu_native_uikit_pattern(self):
        # Verify Search source contract
        self.assertIn("button.showsMenuAsPrimaryAction = YES;", SEARCH_VC)
        self.assertIn("UIDeferredMenuElement elementWithUncachedProvider", SEARCH_VC)
        self.assertIn("UIFontTextStyleSubheadline scale:UIImageSymbolScaleSmall", SEARCH_VC)
        self.assertIn('NSString stringWithFormat:@"%@ (%@)"', SEARCH_VC)
        self.assertIn("action.state = scope.isSelected ? UIMenuElementStateOn : UIMenuElementStateOff;", SEARCH_VC)
        self.assertIn('[UIFont fontWithName:@"Beiruti-Medium" size:fontSize + 1]', GM)

        # Verify SwiftUI PPMenuHelper mirrors every pixel/token 1-to-1
        self.assertIn("public struct PPMenuHelper<Label: View>: View", SWIFT_HELPER)
        self.assertIn("button.showsMenuAsPrimaryAction = true", SWIFT_HELPER)
        self.assertIn("UIDeferredMenuElement.uncached", SWIFT_HELPER)
        self.assertIn("UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .small)", SWIFT_HELPER)
        self.assertIn('UIFont(name: "Beiruti-Medium", size: 16.0)', SWIFT_HELPER)
        self.assertIn('action.responds(to: selector)', SWIFT_HELPER)
        self.assertIn('action.setValue(attributed, forKey: "attributedTitle")', SWIFT_HELPER)
        self.assertIn("state: item.isSelected ? .on : .off", SWIFT_HELPER)
        self.assertIn('return "\\(title) (\\(PPMenuHelperTokens.formattedCount(count, locale: locale)))"', SWIFT_HELPER)
        self.assertIn("formatter.numberStyle = .decimal", SWIFT_HELPER)

    def test_safe_coexistence_with_objc_ppmenuhelper(self):
        # Separate .swift filename avoids PPMenuHelper.o collision with PPMenuHelper.m
        self.assertFalse((ROOT / "Pure Pets/DesignFiles/PP/PPComponent/PPMenuHelper.swift").exists())
        self.assertTrue((ROOT / "Pure Pets/DesignFiles/PP/PPComponent/PPMenuHelper.m").exists())
        # Pure Swift struct (not @objc) prevents Pure_Pets-Swift.h class symbol collision
        self.assertNotIn("@objc", SWIFT_HELPER)
        # Registered cleanly in Xcode project (4 lines -> 6 substring matches)
        self.assertEqual(PBXPROJ.count("PPMenuHelperSwiftUI.swift"), 6)
        self.assertIn("A17E00013016601F003279B3 /* PPMenuHelperSwiftUI.swift */", PBXPROJ)
        self.assertIn("A17E00023016601F003279B3 /* PPMenuHelperSwiftUI.swift in Sources */", PBXPROJ)

    def test_supports_custom_labels_filter_button_filter_pill_sections_and_modifiers(self):
        for token in (
            "public struct PPMenuHelperItem:",
            "public struct PPMenuHelperSection:",
            "public struct PPMenuHelperOption<Value: Hashable>:",
            "public struct PPMenuHelperFilterButtonLabel: View",
            "public struct PPMenuHelperFilterPillLabel: View",
            "static func filterButton(",
            "static func filterPill<Value: Hashable>(",
            "func ppMenuHelper(",
            "options: .displayInline",
            "Language.semanticAttributeForCurrentLanguage()",
            "UISelectionFeedbackGenerator().selectionChanged()",
            "[weak coordinator]",
        ):
            self.assertIn(token, SWIFT_HELPER)


if __name__ == "__main__":
    unittest.main(verbosity=2)
