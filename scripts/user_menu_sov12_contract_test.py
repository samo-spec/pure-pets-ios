"""Source regression contract for the Users menu redesign."""
import re
import unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
SOURCE = (ROOT / "UserFiles/PPUserMenuScreen.swift").read_text()
PHONE = SOURCE.split("struct PPUserMenuPhoneView: View",1)[1].split("struct PPUserMenuPadView: View",1)[0]
PAD = SOURCE.split("struct PPUserMenuPadView: View",1)[1].split("public struct PPUserMenuRootView: View",1)[0]
CONTROLLER = (ROOT / "UserFiles/PPUserMenuViewController.m").read_text()
PROFILE = (ROOT / "UserFiles/ProfileVC.m").read_text()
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
        self.assertIn("typeSize >= .xxLarge",PHONE)
        self.assertIn("menuGroupedSurface",PHONE)
        self.assertIn("grouped: true",PHONE)
        self.assertIn("state.notificationsAuthorized",PHONE)
        self.assertIn("accessibilityReduceMotion",SOURCE)
    def test_phone_menu_prioritizes_account_and_activity(self):
        body = PHONE.split("var body: some View", 1)[1].split("private var heroProfileVitrine", 1)[0]
        self.assertLess(body.index("heroProfileVitrine"), body.index("activitySection"))
        self.assertLess(body.index("activitySection"), body.index("quickAccessMatrix"))
        self.assertIn('Text(loc("profile_overview_title"))', PHONE)
        self.assertNotIn("LazyVGrid", PHONE)
        self.assertEqual(PHONE.count("PPUserMenuPreferenceRow("), 4)
        self.assertIn("phonePresentation: true", PHONE)
        self.assertNotIn("phonePresentation: true", PAD)

    def test_preference_rows_reflow_and_explain_next_action(self):
        row = SOURCE.split("private struct PPUserMenuPreferenceRow: View", 1)[1].split("struct PPUserMenuPhoneView:", 1)[0]
        self.assertIn("typeSize >= .xxLarge", row)
        self.assertIn(".frame(minHeight: 64)", row)
        self.assertIn(".accessibilityLabel(title)", row)
        self.assertIn(".accessibilityValue(value)", row)
        self.assertEqual(PHONE.count('loc("user_menu_switch_to_format")'), 2)
        for strings in (EN, AR):
            self.assertIn('"user_menu_switch_to_format"', strings)
        self.assertIn("getNotificationSettings", SOURCE)
        self.assertIn("UIApplication.didBecomeActiveNotification", SOURCE)
        self.assertNotIn("requestAuthorization(", SOURCE)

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

    def test_profile_overview_matches_approved_reference_and_uses_live_account_data(self):
        for view in (
            "profileHeaderBar",
            "profileTitleBlock",
            "heroProfileVitrine",
            "profileQuickActions",
            "personalInformationCard",
            "communicationPreferencesCard",
        ):
            self.assertIn(view, PHONE)

        for source_token in (
            "PPProfileOverviewAvatar(",
            "PPProfileOverviewActionTile(",
            "PPProfileOverviewInfoRow(",
            "PPProfileOverviewPreferenceRow(",
            "PPProfileOverviewProgressBar(",
            "CountryModel.safeUser()",
            "countryModel?.name ??",
            "countryID > 0",
            "user.mobileNo",
            "user.userImageUrl",
            "user.value(forKey: \"FirstName\")",
            "user.value(forKey: \"LastName\")",
            "clean(username).count >= 3",
            "!clean(firstName).isEmpty",
            "!clean(lastName).isEmpty",
            "hasValidEmail",
            "!clean(phone).isEmpty",
            "Double(total - missingProfileFields.count) / Double(total) * 100",
            "NSPredicate(format: \"SELF MATCHES[c] %@\", emailPattern)",
            "state.profileCompletion",
        ):
            self.assertIn(source_token, SOURCE)

        self.assertNotIn("+974", PHONE)
        self.assertNotIn("90%", PHONE)
        self.assertNotIn("PPRootDock", PHONE)

        keys = (
            "profile_overview_title",
            "profile_overview_subtitle",
            "profile_overview_edit_profile",
            "profile_overview_saved_addresses",
            "profile_overview_my_pets",
            "profile_overview_personal_info",
            "profile_overview_communication",
            "profile_overview_notification_settings",
            "profile_overview_profile_completion",
            "profile_overview_avatar_action",
        )
        for strings in (EN, AR):
            for key in keys:
                self.assertIn('"' + key + '"', strings)

    def test_menu_tab_header_is_title_led_without_back_or_brand(self):
        header = PHONE.split("private var profileHeaderBar: some View {", 1)[1].split("private func profileHeaderButton(", 1)[0]
        title = PHONE.split("private var profileTitleBlock: some View {", 1)[1].split("private var profileHeroAvatar:", 1)[0]
        body = PHONE.split("var body: some View {", 1)[1].split("private var profileHeaderBar:", 1)[0]
        self.assertNotIn('symbol: "arrow.left"', header)
        self.assertNotIn("onAction(.home)", header)
        self.assertNotIn('Image("newlogo")', header)
        self.assertNotIn('Text(verbatim: "Pure Pets")', header)
        self.assertIn("profileTitleBlock", header)
        self.assertLess(header.index("profileTitleBlock"), header.index('symbol: "bell"'))
        self.assertIn("showsBadge: true", header)
        self.assertIn("state.isLoggedIn ? .notificationsInbox : .login", header)
        self.assertNotIn("profileTitleBlock", body)
        self.assertIn('loc("profile_overview_title")', title)
        self.assertIn('loc("profile_overview_subtitle")', title)
        self.assertIn(".fixedSize(horizontal: false, vertical: true)", title)
        self.assertNotIn(".frame(height: 58)", header)

    def test_country_lookup_uses_imported_optional_safe_api(self):
        self.assertIn("CountryModel.safeUser()", SOURCE)
        self.assertNotIn("CountryModel.safeUserCountryModel()", SOURCE)
        self.assertIn('(countryModel?.name ?? "")', SOURCE)
        self.assertIn("countryID > 0", SOURCE)

    def test_completion_checklist_and_existing_brand_background(self):
        self.assertIn("state.missingProfileFields = completion.missing", SOURCE)
        self.assertIn("PPMenuCompletionChecklist(fields: state.missingProfileFields", PHONE)
        self.assertIn("PPMenuCompletionChecklist(fields: state.missingProfileFields", PAD)
        self.assertIn(".background(Color.homeCanvas.ignoresSafeArea())", SOURCE)
        self.assertEqual(CONTROLLER.count("self.view.backgroundColor = UIColor.ppSurfaceBase;"), 2)
        self.assertNotIn("PPBackgroundView *menuBackground", CONTROLLER)
        self.assertIn("ppMenuCardSurface", SOURCE)
        for key in ("username", "firstName", "lastName", "email", "phone", "country",
                    "done", "remaining", "missing_title", "action"):
            for strings in (EN, AR):
                self.assertIn('"user_menu_completion_' + key + '"', strings)

    def test_profile_menu_uses_coherent_visual_tokens_and_large_text_reflow(self):
        for token in (
            "static let card: CGFloat = PPCorner.card",
            "static let hero: CGFloat = PPCorner.card",
            "static let section: CGFloat = PPCorner.card",
            "static let nested: CGFloat = PPCorner.medium",
            "static let action: CGFloat = PPCorner.small",
            "static let headerControl: CGFloat = PPCorner.small",
            "static let pageTitle: CGFloat = 29",
            "static let sectionTitle: CGFloat = 19",
            "static let screenSpacing: CGFloat = PPSpace.base",
            "static let sectionSpacing: CGFloat = PPSpace.md",
        ):
            self.assertIn(token, SOURCE)
        tile = SOURCE.split("private struct PPProfileOverviewActionTile: View", 1)[1].split("private struct PPProfileOverviewInfoRow:", 1)[0]
        self.assertIn(".font(.system(size: 17, weight: .semibold))", tile)
        self.assertIn(".frame(width: 30, height: 30)", tile)
        self.assertIn("minHeight: 76", tile)
        self.assertIn(".frame(maxWidth: .infinity, alignment: .topLeading)", tile)
        self.assertIn(".frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)", tile)
        self.assertNotIn("minHeight: 30", tile)
        compact = tile.split("} else {", 1)[1].split(".padding(.horizontal, 11)", 1)[0]
        self.assertIn("HStack(spacing: 6)", compact)
        self.assertIn("Spacer(minLength: 0)", compact)
        self.assertLess(compact.index("icon"), compact.index('Image(systemName: "chevron.forward")'))
        self.assertIn("VStack(alignment: .leading, spacing: 7)", compact)
        self.assertIn("PPMenuIconMetrics.section", SOURCE)
        self.assertIn("profileIdentityLayout", PHONE)
        self.assertIn("profileCompletionLayout", PHONE)
        self.assertIn("typeSize >= .xxLarge", PHONE)
        self.assertIn(".accessibilityLabel(title)", SOURCE)
        self.assertIn('.accessibilityValue(Text(verbatim: subtitle))', SOURCE)

    def test_phone_sections_reduce_nested_card_chrome(self):
        personal = PHONE.split("private var personalInformationCard: some View {", 1)[1].split("private var communicationPreferencesCard:", 1)[0]
        communication = PHONE.split("private var communicationPreferencesCard: some View {", 1)[1].split("private var heroProfileVitrine:", 1)[0]
        preference = SOURCE.split("private struct PPProfileOverviewPreferenceRow: View", 1)[1].split("private struct PPProfileOverviewProgressBar:", 1)[0]
        self.assertNotIn(".background(Color.ppSurface.opacity(0.55)", personal)
        self.assertNotIn(".stroke(Color.ppSurfaceBorder.opacity(0.62)", personal)
        self.assertNotIn(".background(Color.ppSurface,", preference)
        self.assertIn("profileCardSurface", personal)
        self.assertIn("profileCardSurface", communication)

    def test_phone_tools_separate_destructive_sign_out(self):
        tools = PHONE.split("private var toolsSection: some View {", 1)[1].split("private var menuRowDivider:", 1)[0]
        self.assertIn("onAction(.settings)", tools)
        self.assertIn("onAction(.support)", tools)
        self.assertIn("onAction(.logout)", tools)
        self.assertIn("isDestructive: true", tools)
        self.assertIn("grouped: false", tools)

    def test_phone_color_mode_keeps_single_global_selection_owner(self):
        phone = SOURCE.split("private var phoneBody: some View {", 1)[1].split("private var regularBody: some View {", 1)[0]
        self.assertIn("phoneOption(isCategory: false)", phone)
        self.assertIn("phoneOption(isCategory: true)", phone)
        self.assertIn("animation(reduceMotion ? nil", phone)
        option = SOURCE.split("private func phoneOption(isCategory: Bool)", 1)[1].split("private var phoneCategorySwatches:", 1)[0]
        self.assertIn("guard !selected else { return }", option)
        self.assertIn(".accessibilityValue(selected", option)
        self.assertIn(".accessibilityAddTraits(selected ? .isSelected : [])", option)
        self.assertIn("phoneCategorySwatches", option)

    def test_phone_rows_remain_comfortable_and_iPad_row_density_is_unchanged(self):
        activity = SOURCE.split("struct PPActivityMenuRow: View", 1)[1].split("// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━", 1)[0]
        self.assertIn("phonePresentation ? 64 : 56", activity)
        self.assertIn("phonePresentation ? 34 : 36", activity)
        self.assertIn("phonePresentation ? 16.5 : 16", activity)
        preference = SOURCE.split("private struct PPUserMenuPreferenceRow: View", 1)[1].split("private struct PPProfileOverviewAvatar:", 1)[0]
        self.assertIn(".frame(minHeight: 60)", preference)
        self.assertIn(".frame(width: 34, height: 34)", preference)

    def test_profile_overview_routes_to_existing_native_owners(self):
        for route in (
            "PPUserMenuActionTypeSavedAddresses",
            "PPUserMenuActionTypePets",
            "PPUserMenuActionTypeNotificationsInbox",
            "PPUserMenuActionTypeHome",
        ):
            self.assertIn(route, CONTROLLER)

        self.assertIn("pp_openNotificationsInboxAnimated:YES", CONTROLLER)
        self.assertIn("PPPetProfilesViewController *vc", CONTROLLER)
        self.assertIn("shouldFocusSavedAddressesSection = YES", CONTROLLER)
        self.assertIn("pp_scrollToProfileSection:PPProfileSectionAddresses", PROFILE)

if __name__ == "__main__":
    unittest.main()
