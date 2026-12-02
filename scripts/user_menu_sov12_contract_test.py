"""Source regression contract for the Users menu redesign."""
import re
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
SOURCE = (ROOT / "UserFiles/PPUserMenuScreen.swift").read_text()
PHONE = SOURCE.split("struct PPUserMenuPhoneView: View",1)[1].split("struct PPUserMenuPadView: View",1)[0]
PAD = SOURCE.split("struct PPUserMenuPadView: View",1)[1].split("public struct PPUserMenuRootView: View",1)[0]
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
if __name__ == "__main__":
    unittest.main()
