"""Source regression contract for the Users menu redesign."""
import re
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
SOURCE = (ROOT / "UserFiles/PPUserMenuScreen.swift").read_text()
PHONE = SOURCE.split("struct PPUserMenuPhoneView: View",1)[1].split("struct PPUserMenuPadView: View",1)[0]
PAD = SOURCE.split("struct PPUserMenuPadView: View",1)[1].split("public struct PPUserMenuRootView: View",1)[0]
CONTROLLER = (ROOT / "UserFiles/PPUserMenuViewController.m").read_text()
MARKETPLACE_STORE = (ROOT / "ModrenAppVC/PPDataView/PPMarketplaceDataViewStore.swift").read_text()
MARKETPLACE_INPUT = (ROOT / "ModrenAppVC/PPDataView/PPDataViewInput.h").read_text()
MARKETPLACE_INPUT_IMPL = (ROOT / "ModrenAppVC/PPDataView/PPDataViewInput.m").read_text()
HOME_STORE = (ROOT / "ModrenAppVC/SwiftUIHome/State/HomeStore.swift").read_text()
ROOT_STORE = (ROOT / "ModrenAppVC/SwiftUIRoot/Coordinator/PPRootStore.swift").read_text()
MAIN_KIND_CELLS = (ROOT / "ModrenAppVC/HomeCells/MainKindsCellV2.swift").read_text()
EN = (ROOT.parent / "en.lproj/Localizable.strings").read_text()
AR = (ROOT.parent / "ar.lproj/Localizable.strings").read_text()
class MenuContract(unittest.TestCase):
    def test_lens_absent_from_both_menu_layouts_only(self):
        for section in (PHONE,PAD):
            self.assertNotIn("PPPureLensVanguardCard(",section)
            self.assertNotIn("onAction(.pureLens)",section)
        self.assertIn("case pureLens", SOURCE)
    def test_actions_and_counts_preserved(self):
        for action in ("toggleAppearance","switchLanguage","requestNotifications","requestLocation","cart","orders","favorites","myAds","purchased","production","settings","support","logout"):
            self.assertIn("onAction(."+action+")",PHONE)
            self.assertIn("onAction(."+action+")",PAD)
        for count in ("cartCount","activeOrdersCount","favoritesCount","myAdsCount"):
            self.assertIn("badgeCount: state."+count,PHONE)
        self.assertIn("state.isLoggedIn ? .profile : .login",SOURCE)
        self.assertIn("state.isProductionActive",PHONE)
    def test_compact_adaptive_menu(self):
        self.assertIn("PPMenuSurfaceTokens",SOURCE)
        self.assertIn("typeSize.isAccessibilitySize",PHONE)
        self.assertIn("menuGroupedSurface",PHONE)
        self.assertIn("grouped: true",PHONE)
        self.assertIn("state.notificationsAuthorized",PHONE)
        self.assertIn("accessibilityReduceMotion",SOURCE)
    def test_shared_color_system_control_is_present_on_phone_and_ipad(self):
        self.assertIn("PPMarketplaceAccentModeControl(",PHONE)
        self.assertIn("PPMarketplaceAccentModeControl(",PAD)
        self.assertIn("state.usesCategoryAccentColors",PHONE)
        self.assertIn("state.usesCategoryAccentColors",PAD)
        self.assertIn(".setBrandAccentColors",PHONE)
        self.assertIn(".setCategoryAccentColors",PHONE)
        self.assertIn(".setBrandAccentColors",PAD)
        self.assertIn(".setCategoryAccentColors",PAD)

    def test_color_choice_uses_existing_global_preference_and_notification(self):
        self.assertIn('"pp.marketplace.usesMainKindAccentColors"',SOURCE)
        self.assertIn("PPMarketplaceUsesMainKindAccentColorsPreferenceKey",CONTROLLER)
        self.assertIn("PPMarketplaceAccentColorPreferenceDidChangeNotification",CONTROLLER)
        self.assertIn("PPMarketplaceUsesMainKindAccentColorsPreferenceKey",MARKETPLACE_INPUT)
        self.assertIn('"pp.marketplace.usesMainKindAccentColors"',MARKETPLACE_INPUT_IMPL)
        self.assertIn("PPUserMenuActionTypeSetBrandAccentColors",CONTROLLER)
        self.assertIn("PPUserMenuActionTypeSetCategoryAccentColors",CONTROLLER)
        self.assertIn("state.usesCategoryAccentColors = UserDefaults.standard.bool",SOURCE)

    def test_marketplace_palette_refreshes_when_mode_changes(self):
        self.assertIn('"PPMarketplaceAccentColorPreferenceDidChangeNotification"',MARKETPLACE_STORE)
        self.assertIn("bridge.refreshPresentationState()",MARKETPLACE_STORE)

    def test_home_root_and_category_navigation_share_the_same_mode(self):
        for source in (HOME_STORE, ROOT_STORE, MAIN_KIND_CELLS):
            self.assertIn("PPMarketplaceAccentColorPreferenceDidChangeNotification",source)
            self.assertIn("pp.marketplace.usesMainKindAccentColors",source)

    def test_color_control_has_bilingual_accessible_copy(self):
        for key in ("user_menu_color_system_title", "user_menu_color_system_scope", "user_menu_color_system_hint", "user_menu_color_system_selected"):
            self.assertIn('"'+key+'"',EN)
            self.assertIn('"'+key+'"',AR)
        self.assertIn("accessibilityValue(selected",SOURCE)
        self.assertIn("accessibilityHint",SOURCE)
if __name__ == "__main__":
    unittest.main()
