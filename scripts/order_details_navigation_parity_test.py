from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets" / "MainApp"
def read(path):
    return (ROOT / path).read_text()
def section(s, start, end):
    _, found, rest = s.partition(start)
    body, closed, _ = rest.partition(end)
    if not found or not closed:
        raise AssertionError(f"Missing source boundary between {start!r} and {end!r}")
    return body

class OrderDetailsNavigationParity(unittest.TestCase):
    def test_order_buttons_preserve_hit_area_and_actions(self):
        source = read("PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift")
        button = section(source, "private func navigationHeaderButton(", "private var closeAccessibilityLabel")
        for token in ("size: 17", "Color.ppTextPrimary", "width: 44, height: 44", "cornerRadius: 13",
                      "Color.ppSurfaceElevated", "Color.ppSurfaceBorder", ".buttonStyle(.plain)",
                      "Button(action: action)", ".accessibilityLabel(accessibilityLabel)", ".contentShape("):
            self.assertIn(token, button)
        header = section(source, "private var navigationHeader:", "private func navigationHeaderButton(")
        for command in ("action: store.close", "action: store.share", "store.activeSheet = .support"):
            self.assertIn(command, header)

    def test_hub_command_reflows_without_losing_its_target_or_label(self):
        base = "ModrenAppVC/Helpers/NotificationsHub/"
        source = read(base + "PPNotificationsHubViewController.swift")
        metrics = read(base + "PPNotificationsHubModels.swift")
        target = re.search(r"static let touchTargetMin(?:\s*:\s*CGFloat)?\s*=\s*(\d+(?:\.\d+)?)", metrics)
        self.assertIsNotNone(target)
        self.assertGreaterEqual(float(target.group(1)), 44)
        header = section(source, "private func titleRow(", "// MARK: Content")
        for token in ("if let command = model.selectedTab.headerAction", "PPHubText(descriptor.titleKey)", "Text(action)",
                      "minWidth: PPHubMetrics.touchTargetMin", "minHeight: PPHubMetrics.touchTargetMin",
                      ".contentShape(Rectangle())", ".accessibilityLabel(action)", ".buttonStyle(.plain)",
                      "!dynamicTypeSize.isAccessibilitySize", ".fixedSize(horizontal: false, vertical: true)"):
            self.assertIn(token, header)
        self.assertRegex(header, r"Button\s*\{\s*model\.performPrimaryAction\(\)\s*\}\s*label:\s*\{\s*commandLabel\s*\}")
        branch = section(header, "if available < max(PPHubMetrics.touchTargetMin, actionWidth)", "} else {")
        self.assertRegex(branch, r"VStack[^{]*\{\s*heading\s*command\b")
        self.assertRegex(header, r"else\s*\{\s*HStack[^{]*\{\s*heading\s*command\b")

    def test_hub_actions_match_the_visible_tab(self):
        source = read("ModrenAppVC/Helpers/NotificationsHub/PPNotificationsHubViewController.swift")
        actions = section(source, "func performPrimaryAction()", "// MARK: - UIKit child bridge")
        titles = section(source, "var headerAction:", "// MARK: - Model")
        self.assertIn("switch selectedTab", actions)
        self.assertRegex(actions, r"case \.chats:\s*return\s*case \.reminders:")
        self.assertIn("case .chats: return nil", titles)
        self.assertNotIn("startNewChat", source)
        for tab, command, key in (
            ("reminders", "remindersController.pp_addReminder()", "pet_reminder_add"),
            ("notifications", "inboxStore.reloadNotifications()", "empty_retry_button")
        ):
            with self.subTest(tab=tab):
                self.assertRegex(actions, rf"case \.{tab}:\s*{re.escape(command)}")
                self.assertRegex(titles, rf'case \.{tab}:\s*return \("{key}",')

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
        for token in ("applyNavigationButtonStyleToButton:button", "[PPAuthScaffoldView navigationBackButton]",
                      "standaloneNavigationItemWithButton:leadingBtn", "standaloneNavigationItemWithButton:sav",
                      "self.navigationItem.leftBarButtonItem = self.leadingBarButtonItem", 'kLang(@"Cancel")',
                      "@selector(saveButtonPressed:)", "@selector(pp_handleLeadingAction)", "pp_setSavingState:self.isSaving"):
            self.assertIn(token, nav)
        self.assertNotIn("glassButtonConfiguration", nav)

    def test_cart_edit_and_back_keep_actions(self):
        nav = section(read("PAYMENTS/CartAndOrdersFiles/CartViewController.m"), "- (UIButton *)pp_cartTrailingEditButtonWithTitle:", "Hydrate live petAccessories availability")
        for token in ("applyNavigationButtonStyleToButton:button", "applyNavigationButtonStyleToButton:leadingBtn", "standaloneNavigationItemWithButton:editButton", "standaloneNavigationItemWithButton:leadingBtn", "@selector(pp_toggleCartEditMode)", "@selector(pp_handleLeadingCartNavigation)", '@"house.fill"', "editButton.enabled = hasItems || isEditing"):
            self.assertIn(token, nav)
        self.assertNotIn("glassButtonConfiguration", nav)

    def test_checkout_preserves_header_and_back(self):
        nav = section(read("PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m"), "- (void)pp_applyPaymentHeroNavBar\n{", "- (CGFloat)pp_paymentSectionHeightForKind:")
        for token in ("self.heroBackButton = [PPAuthScaffoldView navigationBackButton]", "@selector(onBack)",
                      "paymentSelection.back", "navTitleSubtitleStack", "heroBackButton.leadingAnchor"):
            self.assertIn(token, nav)

    def test_shared_sheet_button_preserves_payment_style_and_direction(self):
        source = read("UserFiles/SignIn Files/PPAuthScaffoldView.m")
        button = section(source, "+ (UIButton *)navigationBackButton", "+ (UIBarButtonItem *)sheetBackItemWithTarget:")
        for token in ("applyNavigationButtonStyleToButton:button", 'kLang(@"Back")',
                      "Language.semanticAttributeForCurrentLanguage", 'Language.isRTL ? @"chevron.right" : @"chevron.left"'):
            self.assertIn(token, button)
        style = section(source, "+ (void)applyNavigationButtonStyleToButton:", "+ (UIButton *)navigationBackButton")
        for token in ("controlSize = 44.0", "cornerRadius = 13.0", "configurationWithPointSize:17.0",
                      "UIImageSymbolWeightBold", "UIColor.ppSurfaceElevated", "UIColor.ppSurfaceBorder"):
            self.assertIn(token, style)
        item = section(source, "+ (UIBarButtonItem *)sheetBackItemWithTarget:", "+ (UIButton *)installSheetBackButtonInView:")
        for token in ("[self navigationBackButton]", "addTarget:target action:action", "standaloneNavigationItemWithButton:button"):
            self.assertIn(token, item)
        bare = section(source, "+ (UIButton *)installSheetBackButtonInView:", "+ (UIBarButtonItem *)standaloneNavigationItemWithButton:")
        for token in ("[self navigationBackButton]", "addTarget:target action:action", "view.safeAreaLayoutGuide", "safe.leadingAnchor"):
            self.assertIn(token, bare)
        design = read("../DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift")
        swift = section(design, "struct PPSheetBackButton: View", "func ppSheetBackToolbar(")
        for token in ('"chevron.backward"', "size: 17, weight: .bold", "width: 44, height: 44",
                      ".ppNavigationControlSurface()", 'NSLocalizedString("Back"', "Button(action: action)"):
            self.assertIn(token, swift)

    def test_cart_and_checkout_sheets_keep_existing_exit_actions(self):
        cart = read("PAYMENTS/CartAndOrdersFiles/CartViewController.m")
        self.assertIn("leftBarButtonItem = [PPAuthScaffoldView sheetBackItemWithTarget:self action:@selector(doneTapped)]", cart)
        summary = read("../DesignFiles/PP/PPNAV/PPContextAwareCheckoutView.swift")
        self.assertIn("closeButton = PPAuthScaffoldView.navigationBackButton()", summary)
        self.assertIn("closeButton.addTarget(self, action: #selector(closeSheet)", summary)
        self.assertIn("headerStack.addArrangedSubview(closeButton)", summary)
        self.assertIn("headerStack.addArrangedSubview(headerTitleLabel)", summary)
        checkout = read("PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m")
        self.assertIn("UIButton *close = [PPAuthScaffoldView navigationBackButton]", checkout)
        self.assertIn("initWithArrangedSubviews:@[cancelButton, titleLabel]", checkout)
        methods = read("PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC+Helper.m")
        self.assertIn("initWithArrangedSubviews:@[close, title]", methods)
        self.assertIn("[close addTarget:self action:@selector(closeList)", methods)

if __name__ == "__main__":
    unittest.main()

