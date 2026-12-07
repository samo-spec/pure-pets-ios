from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets" / "MainApp"
def read(path):
    return (ROOT / path).read_text()
def section(s, start, end):
    return s.split(start, 1)[1].split(end, 1)[0]

class OrderDetailsNavigationParity(unittest.TestCase):
    def test_reference_and_hub_use_same_icon_geometry(self):
        reference = section(read("PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift"), "private func navigationHeaderButton(", "private var closeAccessibilityLabel")
        hub = section(read("ModrenAppVC/Helpers/NotificationsHub/PPNotificationsHubViewController.swift"), "private var actionButton:", "// MARK: Content")
        for token in ("size: 17", "Color.ppTextPrimary", "width: 44, height: 44", "cornerRadius: 13", "Color.ppSurfaceElevated", "Color.ppSurfaceBorder", ".buttonStyle(.plain)"):
            self.assertIn(token, reference)
            self.assertIn(token, hub)
        self.assertIn("model.performPrimaryAction()", hub)
        self.assertIn("model.selectedTab.actionAccessibilityKey", hub)
        self.assertNotIn("in: Circle()", hub)

    def test_profile_back_save_and_logout(self):
        nav = section(read("UserFiles/ProfileVC.m"), "#pragma mark - Nav Bar", "#pragma mark - Header")
        for name, action in (("backButton", "onBack"), ("saveButton", "updateUserData"), ("logoutButton", "logoutTapped")):
            self.assertIn("applyNavigationButtonStyleToButton:" + name, nav)
            self.assertIn("action:@selector(" + action + ")", nav)
        self.assertIn("key:kPPKeyBaseBack", nav)
        self.assertIn("showBack:NO", nav)
        self.assertIn("pp_refreshRightNavSaveState", nav)

    def test_address_buttons_preserve_save_and_close(self):
        nav = section(read("UserFiles/Adressess/AddressFormVC.m"), "- (UIButton *)pp_semiSquareSaveNavButtonWithTitle:", "- (void)pp_handleLeadingAction")
        for token in ("applyNavigationButtonStyleToButton:button", "applyNavigationButtonStyleToButton:leadingBtn", "standaloneNavigationItemWithButton:leadingBtn", "standaloneNavigationItemWithButton:sav", "@selector(saveButtonPressed:)", "@selector(pp_handleLeadingAction)", '@"xmark"', '@"chevron.right"', '@"chevron.left"', "pp_setSavingState:self.isSaving"):
            self.assertIn(token, nav)
        self.assertNotIn("glassButtonConfiguration", nav)

    def test_cart_edit_and_back_keep_actions(self):
        nav = section(read("PAYMENTS/CartAndOrdersFiles/CartViewController.m"), "- (UIButton *)pp_cartTrailingEditButtonWithTitle:", "Hydrate live petAccessories availability")
        for token in ("applyNavigationButtonStyleToButton:button", "applyNavigationButtonStyleToButton:leadingBtn", "standaloneNavigationItemWithButton:editButton", "standaloneNavigationItemWithButton:leadingBtn", "@selector(pp_toggleCartEditMode)", "@selector(pp_handleLeadingCartNavigation)", '@"house.fill"', "editButton.enabled = hasItems || isEditing"):
            self.assertIn(token, nav)
        self.assertNotIn("glassButtonConfiguration", nav)

    def test_checkout_preserves_header_and_back(self):
        nav = section(read("PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m"), "- (void)pp_applyPaymentHeroNavBar\n{", "- (CGFloat)pp_paymentSectionHeightForKind:")
        for token in ("applyNavigationButtonStyleToButton:self.heroBackButton", "@selector(onBack)", "paymentSelection.back", "navTitleSubtitleStack", "heroBackButton.leadingAnchor", '@"chevron.right"', '@"chevron.left"'):
            self.assertIn(token, nav)

if __name__ == "__main__":
    unittest.main()

