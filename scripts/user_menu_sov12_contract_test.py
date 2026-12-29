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
HEADER = SOURCE.split("private struct PPUserMenuIdentityHeader: View", 1)[1].split("private struct PPMenuCompletionSheet:", 1)[0]
PORTRAIT = SOURCE.split("private struct PPStitchPortrait:", 1)[1].split("private struct PPUserMenuIdentityHeader:", 1)[0]
ROW = SOURCE.split("private struct PPStitchMenuLabel:", 1)[1].split("private struct PPProfileOverviewProgressBar:", 1)[0]
PICKER = (ROOT / "UserFiles/PPUserAvatarPickerController.swift").read_text()
SETUP = (ROOT / "UserFiles/SignIn Files/PPCompleteProfileVC.m").read_text()


class MenuContract(unittest.TestCase):
    def test_lens_absent_from_both_menu_layouts_only(self):
        for section in (PHONE,PAD):
            self.assertNotIn("PPPureLensVanguardCard(",section)
            self.assertNotIn("onAction(.pureLens)",section)
        self.assertIn("case pureLens", SOURCE)
    def test_actions_and_counts_preserved(self):
        for action in ("switchLanguage", "requestNotifications", "requestLocation", "cart", "orders",
                       "favorites", "myAds", "purchased", "production", "settings", "support", "logout"):
            self.assertRegex(PHONE, rf"(?:onAction|row|commerceButton)\(\.{action}\b")
            self.assertIn(f"onAction(.{action})", PAD)
        self.assertIn("onAction(.toggleAppearance)", PAD)
        for count in ("cartCount", "activeOrdersCount", "favoritesCount", "myAdsCount"):
            self.assertIn("state." + count, PHONE)
        self.assertIn("state.isLoggedIn ? .profile : .login", HEADER)
        self.assertRegex(PHONE, r"if state\.isProductionActive \{\s*separator\s*row\(\.production,")

    def test_compact_adaptive_menu(self):
        self.assertIn("PPMenuSurfaceTokens", SOURCE)
        self.assertIn("typeSize >= .xxLarge", PHONE)
        self.assertIn("state.notificationsAuthorized", PHONE)
        self.assertIn("accessibilityReduceMotion", SOURCE)
        self.assertIn("PPConnectivityDidChangeNotification", CONTROLLER)
        self.assertIn("updateMenuConnectivity:", CONTROLLER)
        self.assertIn("if connected { state.retryPortrait() }", SOURCE)
        self.assertIn("Button(action: state.retryPortrait)", PHONE)
        self.assertIn(".id(state.portraitRevision)", PORTRAIT)

    def test_phone_menu_prioritizes_account_and_activity(self):
        body = PHONE.split("var body: some View", 1)[1].split("private var offlineStatusBanner:", 1)[0]
        ordered = ["PPUserMenuIdentityHeader(", "offlineStatusBanner", "accountSummarySection",
                   "activitySection", "preferencesSection", "toolsSection"]
        positions = [body.index(item) for item in ordered]
        self.assertEqual(positions, sorted(positions))
        self.assertIn("Self.temporarilyHidesPersonalInformationSection", body)
        self.assertIn("phonePresentation: true", PHONE)
        self.assertNotIn("phonePresentation: true", PAD)
        self.assertNotIn("communicationPreferencesCard", PHONE)
        self.assertNotIn("PPProfileOverviewActionTile(", PHONE)
        self.assertLess(PHONE.index('heading("stitch_activity")'), PHONE.index("row(.favorites"))
        self.assertIn(".accessibilityLabel(loc(title))", PHONE)
        self.assertIn(".accessibilityValue(countText(count))", PHONE)
        self.assertIn(".accessibilityHint(loc(hint))", PHONE)

    def test_profile_shortcut_titles_wrap_in_both_layouts(self):
        shortcut = HEADER.split("private func shortcut(", 1)[1]
        self.assertNotIn(".offset(y:", shortcut)
        self.assertNotIn(".lineLimit(1)", shortcut)
        self.assertIn(".multilineTextAlignment(stacked ? .leading : .center)", shortcut)
        self.assertIn(".fixedSize(horizontal: false, vertical: true)", shortcut)
        self.assertIn(".accessibilityIdentifier(identifier)", shortcut)

    def test_preference_rows_expose_the_current_value_and_choose_explicitly(self):
        self.assertIn("typeSize >= .xxLarge", ROW)
        self.assertIn(".accessibilityLabel(loc(titleKey))", ROW)
        self.assertIn(".accessibilityValue(value)", ROW)
        self.assertIn("state.currentAppearance = currentTheme", SOURCE)
        self.assertIn("get: { state.currentAppearance }", PHONE)
        self.assertIn("get: { state.isArabic }", PHONE)
        self.assertIn("if $0 != state.isArabic", PHONE)
        self.assertNotIn("state.languageTitleKey", PHONE)
        self.assertNotIn("state.appearanceTitleKey", PHONE)
        for suffix in ("System", "Light", "Dark"):
            self.assertIn(f"onAction(.appearance{suffix})", PHONE)
            self.assertIn(f"case PPUserMenuActionTypeAppearance{suffix}:", CONTROLLER)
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
        for view in ("PPUserMenuIdentityHeader(", "accountSummarySection", "activitySection",
                     "preferencesSection", "toolsSection"):
            self.assertIn(view, PHONE)

        for source_token in (
            "PPStitchPortrait(",
            "PPStitchIdentityText(",
            "PPMenuCompletionSheet(",
            "PPProfileOverviewProgressBar(",
            "CountryModel.safeUser()",
            "countryModel?.name ??",
            "countryID > 0",
            "user.mobileNo",
            "PPRootLegacyAdapter.currentUserImageURL()",
            "AppRemoteImage(url: url",
            "user.value(forKey: \"FirstName\")",
            "user.value(forKey: \"LastName\")",
            "case username, firstName, lastName, phone, country",
            "clean(username).count >= 3",
            "!clean(firstName).isEmpty",
            "!clean(lastName).isEmpty",
            "!clean(phone).isEmpty",
            "Double(total - missingProfileFields.count) / Double(total) * 100",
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
        self.assertNotIn('symbol: "arrow.left"', HEADER)
        self.assertNotIn("onAction(.home)", HEADER)
        self.assertNotIn('Image("newlogo")', HEADER)
        self.assertNotIn('Text(verbatim: "Pure Pets")', HEADER)
        self.assertLess(HEADER.index('loc("stitch_my_profile")'), HEADER.index("notifications"))
        self.assertIn('Image(systemName: "bell")', HEADER)
        self.assertIn("state.notificationBadgeCount", HEADER)
        self.assertIn("state.isLoggedIn ? .notificationsInbox : .login", HEADER)
        self.assertNotIn(".frame(height: 58)", HEADER)

    def test_identity_masks_phone_and_uses_only_matching_country_data(self):
        self.assertIn("digits.suffix(4)", PORTRAIT)
        self.assertIn("digits.hasPrefix(code)", PORTRAIT)
        self.assertNotIn("+974", PORTRAIT)
        self.assertNotIn("state.metaInfo", PORTRAIT)
        self.assertIn("savedCountryID > 0 && countryModel?.countryID == savedCountryID", SOURCE)
        self.assertIn('row(.profileCountry, "profile_overview_country"', PHONE)
        self.assertIn("state.countryName", PHONE)
        self.assertIn("temporarilyHidesPersonalInformationSection = true", PHONE)

    def test_country_lookup_uses_imported_optional_safe_api(self):
        self.assertIn("CountryModel.safeUser()", SOURCE)
        self.assertNotIn("CountryModel.safeUserCountryModel()", SOURCE)
        self.assertIn('(countryModel?.name ?? "")', SOURCE)
        self.assertIn("countryID > 0", SOURCE)

    def test_email_is_excluded_from_completion_but_retained_as_account_data(self):
        completion_fields = SOURCE.split("enum PPMenuCompletionField: String, CaseIterable {", 1)[1].split("struct PPMenuCompletionAssessment {", 1)[0]
        assessment = SOURCE.split("struct PPMenuCompletionAssessment {", 1)[1].split("public final class PPUserMenuState", 1)[0]
        state = SOURCE.split("public final class PPUserMenuState: ObservableObject {", 1)[1].split("// ━", 1)[0]
        refresh = SOURCE.split("@objc public func refreshState()", 1)[1].split("public override func traitCollectionDidChange", 1)[0]

        self.assertNotIn("email", completion_fields)
        self.assertNotIn("email", assessment)
        self.assertIn("let total = PPMenuCompletionField.allCases.count", state)
        self.assertIn("PPMenuCompletionField.allCases", state)
        self.assertIn("phone: phone, countryID: savedCountryID", refresh)
        self.assertNotIn("email:", refresh.split("let completion = PPMenuCompletionAssessment(", 1)[1].split(")", 1)[0])

        # Email remains available to account/profile features; it is not a completion requirement.
        self.assertIn("let storedEmail = user.userEmail", refresh)
        self.assertIn("Auth.auth().currentUser?.email", refresh)
        self.assertIn("state.metaInfo = !email.isEmpty ? email : phone", refresh)

    def test_completion_checklist_and_existing_brand_background(self):
        self.assertIn("state.missingProfileFields = completion.missing", SOURCE)
        self.assertIn("PPMenuCompletionSheet(state: state)", HEADER)
        self.assertIn("onDismiss:", HEADER)
        self.assertIn("guard editAfterDismiss else { return }", HEADER)
        self.assertIn("PPMenuCompletionField.allCases, id:", SOURCE)
        self.assertIn("state.missingProfileFields.contains(field)", SOURCE)
        self.assertIn("PPMenuCompletionChecklist(fields: state.missingProfileFields", PAD)
        self.assertIn(".background(Color.homeCanvas.ignoresSafeArea())", SOURCE)
        self.assertEqual(CONTROLLER.count("self.view.backgroundColor = UIColor.ppSurfaceBase;"), 2)
        self.assertNotIn("PPBackgroundView *menuBackground", CONTROLLER)
        self.assertIn("ppMenuCardSurface", SOURCE)
        for key in ("username", "firstName", "lastName", "phone", "country",
                    "avatar", "done", "remaining", "missing_title", "action"):
            for strings in (EN, AR):
                self.assertIn('"user_menu_completion_' + key + '"', strings)

    def test_profile_menu_uses_coherent_visual_tokens_and_large_text_reflow(self):
        self.assertIn("PPCorner.medium", PHONE)
        self.assertIn("PPSpace.lg", PHONE)
        self.assertIn("Color.ppElevatedSurface.ignoresSafeArea()", PHONE)
        self.assertIn(".frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)", PHONE)
        self.assertIn("VStack(spacing: PPSpace.md) { commerce }", PHONE)
        self.assertIn("HStack(alignment: .top, spacing: PPSpace.md) { commerce }", PHONE)
        self.assertIn("typeSize >= .xxLarge", HEADER)
        self.assertIn("typeSize >= .xxLarge", ROW)
        self.assertIn(".fixedSize(horizontal: false, vertical: true)", ROW)

    def test_phone_sections_reduce_nested_card_chrome(self):
        self.assertNotIn("profileCardSurface", PHONE)
        self.assertNotIn("communicationPreferencesCard", PHONE)
        self.assertIn("Divider().padding(.leading", PHONE)
        self.assertIn("PPStitchMenuLabel(", PHONE)
        self.assertNotIn(".background(", ROW)

    def test_phone_tools_separate_destructive_sign_out(self):
        tools = PHONE.split("private var toolsSection: some View {", 1)[1]
        self.assertLess(tools.index("row(.settings"), tools.index("row(.support"))
        self.assertRegex(tools, r"if state\.isLoggedIn \{\s*separator\s*row\(\.logout,")
        self.assertIn("destructive: action == .logout", PHONE)
        self.assertIn("destructive ? Color.ppError", ROW)

    def test_phone_color_mode_keeps_single_global_selection_owner(self):
        phone = SOURCE.split("private var phoneBody: some View {", 1)[1].split("private var regularBody: some View {", 1)[0]
        self.assertIn('Picker(loc("stitch_colors")', phone)
        self.assertIn("get: { usesCategoryColors }", phone)
        self.assertIn("if $0 != usesCategoryColors { onSelect($0) }", phone)
        self.assertIn('Text(loc("stitch_color_brand")).tag(false)', phone)
        self.assertIn('Text(loc("stitch_color_category")).tag(true)', phone)
        self.assertNotIn("UserDefaults", phone)

    def test_phone_rows_remain_comfortable_and_ipad_row_density_is_unchanged(self):
        activity = SOURCE.split("struct PPActivityMenuRow: View", 1)[1].split("// ━", 1)[0]
        self.assertIn(".frame(minHeight: 56)", activity)
        self.assertIn("phonePresentation ? 34 : 36", activity)
        self.assertIn("phonePresentation ? 16.5 : 16", activity)
        self.assertIn(".frame(maxWidth: .infinity, minHeight: 52)", ROW)
        self.assertIn(".contentShape(Rectangle())", ROW)

    def test_avatar_picker_requires_one_resolved_image_for_both_previews_and_return(self):
        finish = PICKER.split("private func finishPreview(", 1)[1].split("private func updateDecision", 1)[0]
        self.assertIn("portrait.image = image", finish)
        self.assertIn("menuPortrait.image = image", finish)
        self.assertIn("resolvedSelection = (item.id, image)", finish)
        self.assertIn("self.previewGeneration == generation", PICKER)
        self.assertIn("item.id == resolvedSelection?.id, item.url != currentURL", PICKER)
        self.assertIn("actionPortrait.image = ready ? resolvedSelection?.image : nil", PICKER)
        self.assertIn("selected.id == resolvedSelection.id, selected.url != currentURL", PICKER)
        confirm = PICKER.split("private func useAvatar()", 1)[1]
        self.assertIn("guard isOwner", confirm)
        self.assertIn("account.uid == originalOwner, !account.isAnonymous", confirm)
        self.assertLess(confirm.index("onChoose = nil"), confirm.index("callback(resolvedSelection.image"))
        self.assertEqual(PICKER.count("callback(resolvedSelection.image, selected.url)"), 1)
        for editor in (PROFILE, SETUP):
            self.assertIn("[PPUserAvatarPickerController presentFrom:self", editor)
            self.assertIn("[self pp_stageAvatar:image presetURL:presetURL]", editor)
        self.assertNotIn("updateData(", PICKER)

    def test_avatar_picker_selected_and_deselected_motion_contracts(self):
        cell = PICKER.split("private final class AccountAvatarCell:", 1)[1].split("final class PPUserAvatarPickerController:", 1)[0]
        controller = PICKER.split("final class PPUserAvatarPickerController:", 1)[1]

        # Asymmetric selected / deselected cell choreography + tactile press
        self.assertIn("private let selectionRing = CAShapeLayer()", cell)
        self.assertIn("private let selectionHalo = UIView()", cell)
        self.assertIn("override var isHighlighted: Bool", cell)
        self.assertIn("animateHighlight(isHighlighted)", cell)
        self.assertIn("func mark(_ selected: Bool, animated: Bool = false)", cell)
        self.assertIn('"avatar.ring.draw"', cell)
        self.assertIn('"avatar.ring.release"', cell)
        self.assertIn("UISpringTimingParameters(dampingRatio: 0.78", cell)
        self.assertIn("UISpringTimingParameters(dampingRatio: 0.92", cell)
        self.assertIn("UIAccessibility.isReduceMotionEnabled", cell)
        self.assertIn("stopMotionImmediately()", cell.split("override func prepareForReuse()", 1)[1].split("func showPlaceholder()", 1)[0])
        self.assertIn("mark(false, animated: false)", cell.split("override func prepareForReuse()", 1)[1].split("func showPlaceholder()", 1)[0])

        # Tap-to-deselect draft toggle + coordinated preview & CTA transitions
        self.assertIn("deselectCurrentChoice()", controller)
        self.assertIn("if item.url != currentURL", controller)
        self.assertIn("isSelecting: true", controller)
        self.assertIn("isSelecting: false", controller)
        self.assertIn("updateDecision(animated: true)", controller)
        self.assertIn("previewAnimator?.stopAnimation(true)", controller.split("private func stopRequests()", 1)[1].split("private func loadGallery()", 1)[0])
        self.assertIn("decisionAnimator?.stopAnimation(true)", controller.split("private func stopRequests()", 1)[1].split("private func loadGallery()", 1)[0])
        self.assertIn("buttonPressAnimator?.stopAnimation(true)", controller.split("private func stopRequests()", 1)[1].split("private func loadGallery()", 1)[0])

    def test_stitch_strings_are_bilingual_and_preserve_format_arguments(self):
        keys = set(re.findall(r'"((?:stitch_|profile_avatar_)[A-Za-z_]+)"', SOURCE + PICKER))
        self.assertIn("stitch_complete_format", keys)
        self.assertIn("profile_avatar_use_named", keys)
        for key in keys:
            for catalog in (EN, AR):
                entries = re.findall(rf'^"{key}"\s*=\s*"([^"]+)";', catalog, re.MULTILINE)
                self.assertEqual(len(entries), 1, key)
                expected = 1 if key in ("stitch_complete_format", "profile_avatar_use_named") else 0
                self.assertEqual(entries[0].count("%@"), expected, key)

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
