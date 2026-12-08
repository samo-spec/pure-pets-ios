"""Source-level regression tests for onboarding email identity boundaries."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
USER = ROOT / "Pure Pets/MainApp/UserFiles"
SOURCE = (USER / "SignIn Files/PPCompleteProfileVC.m").read_text()
MANAGER = (USER / "UsesHelpers/UserManager.m").read_text()

def method(source, name, occurrence=0):
    matches = list(re.finditer(r"^[-+] \([^\n]+\)" + re.escape(name) + r"(?=[:\s{])", source, re.M))
    if len(matches) <= occurrence:
        raise AssertionError(f"{name} occurrence {occurrence}")
    start = matches[occurrence]
    end = re.search(r"^[-+] \(", source[start.end():], re.M)
    return source[start.start():start.end()+end.start()] if end else source[start.start():]

class OnboardingEmailContract(unittest.TestCase):
    def test_auth_identity_is_source_of_draft(self):
        self.assertIn("[FIRAuth auth].currentUser.email", method(SOURCE, "pp_prepareDraftState"))
        self.assertNotIn("editingUser.UserEmail", method(SOURCE, "pp_prepareDraftState"))

    def test_first_email_and_changed_email_require_verification(self):
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        self.assertIn("userEmail.length > 0 && [userEmail caseInsensitiveCompare:currentAuthEmail] != NSOrderedSame", save)
        self.assertIn("currentEmailNeedsVerification", save)
        self.assertIn("self.keepProfileOpenAfterEmailSave = YES", save)
        self.assertIn("[self pp_saveProfileIgnoringEmail:YES]", save)
        self.assertIn('updates[@"CountryID"] = @(country.ID)', save)

    def test_general_save_never_writes_email_identity(self):
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        self.assertNotIn('updates[@"UserEmail"]', save)
        self.assertNotIn("FUUpdateKeyEmail", save)
        self.assertNotIn('updates[@"emailVerified"]', save)
        self.assertIn("profile_email_verify_title", method(MANAGER, "updateCurrentUserProfileWithValues"))

    def test_verification_and_resend_use_firebase(self):
        send = method(SOURCE, "pp_sendOnboardingEmail", occurrence=1)
        self.assertIn("sendEmailVerificationBeforeUpdatingEmail:email", send)
        self.assertIn("self.pendingVerificationEmail = email", send)
        self.assertIn("self.pendingVerificationUID = uid", send)
        self.assertIn("pp_presentOnboardingEmailError", send)
        self.assertIn("profile_email_resend", method(SOURCE, "pp_presentEmailVerificationSheetWithMessage"))

    def test_verified_address_and_refreshed_token_precede_save(self):
        check = method(SOURCE, "pp_checkOnboardingEmail")
        self.assertIn("!current.emailVerified", check)
        self.assertIn("[current.email caseInsensitiveCompare:email] != NSOrderedSame", check)
        self.assertLess(check.index("current.emailVerified"), check.index("getIDTokenForcingRefresh:YES"))
        self.assertLess(check.index("getIDTokenForcingRefresh:YES"), check.index("pp_saveProfileIgnoringEmail:NO"))
        self.assertIn("if (tokenError)", check)

    def test_optional_email_never_blocks_other_fields(self):
        sheet = method(SOURCE, "pp_presentEmailVerificationSheetWithMessage")
        action = method(SOURCE, "pp_handleEmailVerificationAction")
        error = method(SOURCE, "pp_presentOnboardingEmailError")
        self.assertIn("auth_profile_save_without_email", sheet)
        self.assertIn("pp_saveProfileIgnoringEmail:YES", action)
        self.assertIn("auth_profile_save_without_email", error)
        self.assertIn("pp_saveProfileIgnoringEmail:YES", error)

    def test_session_binding(self):
        self.assertIn("[uid isEqualToString:user.uid]", method(SOURCE, "pp_sendOnboardingEmail", occurrence=1))
        self.assertIn("[uid isEqualToString:user.uid]", method(SOURCE, "pp_checkOnboardingEmail"))
        self.assertIn("[authUID isEqualToString:[FIRAuth auth].currentUser.uid]", method(SOURCE, "pp_commitProfileUpdates"))

    def test_progress_counts_verified_email_only(self):
        progress = method(SOURCE, "pp_updateProfileProgressUI")
        self.assertIn("authUser.emailVerified", progress)
        self.assertIn("[draftEmail isEqualToString:authUser.email.lowercaseString]", progress)


    def test_email_choice_uses_hierarchical_custom_sheet(self):
        choice = method(SOURCE, "pp_presentEmailChoice")
        sheet = method(SOURCE, "pp_presentEmailVerificationSheetWithMessage")
        self.assertIn("pp_presentEmailVerificationSheetWithMessage", choice)
        self.assertNotIn("UIAlertController", choice)
        for key in ("profile_email_check", "profile_email_resend",
                    "auth_profile_save_without_email", "profile_email_later"):
            self.assertIn(key, sheet)
        self.assertIn("pp.emailVerification.primary", sheet)
        self.assertIn("pp.emailVerification.alternative.save", sheet)
        self.assertIn("pp.emailVerification.quiet.later", sheet)

    def test_email_sheet_preserves_ltr_address_and_modal_focus(self):
        sheet = method(SOURCE, "pp_presentEmailVerificationSheetWithMessage")
        self.assertIn("UISemanticContentAttributeForceLeftToRight", sheet)
        self.assertIn("accessibilityViewIsModal", sheet)
        self.assertIn("UIAccessibilityScreenChangedNotification", sheet)
        self.assertIn("isModalInPresentation", sheet)

    def test_email_sheet_actions_keep_existing_firebase_owners(self):
        actions = method(SOURCE, "pp_handleEmailVerificationAction")
        self.assertIn("pp_checkOnboardingEmail:email uid:uid", actions)
        self.assertIn("pp_sendOnboardingEmail:email uid:uid", actions)
        self.assertIn("pp_saveProfileIgnoringEmail:YES", actions)
        self.assertIn("PPEmailVerificationSheetActionLater", actions)

    def test_email_sheet_supports_reduce_motion_and_scroll_reflow(self):
        present = method(SOURCE, "pp_presentEmailVerificationSheetWithMessage")
        dismiss = method(SOURCE, "pp_dismissEmailVerificationSheetWithCompletion")
        self.assertIn("UIAccessibilityIsReduceMotionEnabled", present)
        self.assertIn("UIAccessibilityIsReduceMotionEnabled", dismiss)
        self.assertIn("UIScrollView", present)
        self.assertIn("UIFontMetrics", present)

    def test_email_sheet_localization_is_complete(self):
        ar = (ROOT / "Pure Pets/ar.lproj/Localizable.strings").read_text()
        en = (ROOT / "Pure Pets/en.lproj/Localizable.strings").read_text()
        keys = (
            "auth_profile_email_address",
            "auth_profile_email_sheet_pending_message",
            "auth_profile_email_sheet_new_message",
            "auth_profile_email_sheet_check_hint",
            "auth_profile_email_sheet_resend_hint",
            "auth_profile_email_sheet_send_hint",
            "auth_profile_email_sheet_save_hint",
            "auth_profile_email_sheet_later_hint",
        )
        for key in keys:
            self.assertIn(f'"{key}"', ar)
            self.assertIn(f'"{key}"', en)


    def test_country_is_saved_before_onboarding_email_prompt(self):
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        commit = method(SOURCE, "pp_commitProfileUpdates")
        self.assertLess(save.index("self.emailToVerifyAfterProfileSave ="),
                        save.index("[self pp_saveProfileIgnoringEmail:YES]"))
        self.assertIn('updates[@"CountryID"] = @(country.ID)', save)
        self.assertIn("CountryCodeModel *phoneCountry = self.selectedPhoneCountry ?: country", save)
        self.assertIn("updates[@\"CountryID\"] = @(country.ID)", save)
        self.assertIn("pp_presentEmailChoice:emailToVerify uid:authUID", commit)
        self.assertIn("self.editingUser = resolvedUser", commit)

    def test_existing_unverified_email_uses_regular_verification(self):
        send = method(SOURCE, "pp_sendOnboardingEmail", occurrence=1)
        self.assertIn("sendEmailVerificationWithCompletion:handleSendResult", send)
        self.assertIn("sendEmailVerificationBeforeUpdatingEmail:email completion:handleSendResult", send)
        self.assertIn("didReauthenticate:YES", send)

    def test_residence_country_and_phone_country_are_independent(self):
        prepare = method(SOURCE, "pp_prepareDraftState")
        self.assertIn("self.selectedPhoneCountry = [self pp_countryFromStoredMobileNumber:effectiveMobile] ?: self.selectedCountry", prepare)
        picker = method(SOURCE, "pp_presentCountryPicker")
        self.assertIn("self.selectedCountry = country", picker)
        self.assertIn("if (!hasExistingMobile)", picker)
        phone_start = SOURCE.index("PPProfilePhoneCell *cell")
        cell = SOURCE[phone_start:SOURCE.index("return cell;", phone_start)]
        self.assertIn("(self.selectedPhoneCountry ?: self.selectedCountry).phoneCode", cell)
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        self.assertIn("phoneDialCode", save)
        self.assertIn('updates[@"CountryID"] = @(country.ID)', save)
        self.assertIn('updates[@"MobileNo"] = normalizedMobile', save)
        self.assertNotIn("self.selectedCountry = mobileCountry", save)

    def test_profile_country_restores_from_persisted_country_id_before_phone(self):
        resolver = method(SOURCE, "pp_resolveAutomaticCountryFromMobile")
        self.assertLess(resolver.index("pp_countryWithID:self.editingUser.CountryID"),
                        resolver.index("pp_countryFromStoredMobileNumber:mobile"))
        mapper = (ROOT / "MyFrames/PurePetsUserLayerApple/Sources/PurePetsUserKit/Mapping/PPUserMapper.swift").read_text()
        store = (ROOT / "MyFrames/PurePetsUserLayerApple/Integration/Firebase/PPFirebaseUserStore.swift").read_text()
        self.assertIn('profile.ppInt(["CountryID", "countryID"])', mapper)
        self.assertIn('key: "CountryID"', store)

    def test_profile_country_commit_is_not_blocked_by_email_change(self):
        profile = (USER / "ProfileVC.m").read_text()
        save = method(profile, "updateUserData")
        self.assertIn('updates[@"CountryID"] = @(country.ID)', save)
        self.assertIn("emailToVerifyAfterSave", save)
        self.assertLess(save.index("updateCurrentUserProfileWithValues:updates"),
                        save.index("pp_requestVerifiedProfileEmail:emailToVerifyAfterSave"))
        self.assertNotIn("return; // Email verification is independent", save)

    def test_shared_reauthentication_supports_phone_and_password(self):
        bridge = (ROOT / "Pure Pets/MainApp/Helpers/PPFirebaseSessionBridge.m").read_text()
        reauth = method(bridge, "reauthenticateCurrentUserFromViewController")
        self.assertIn('isEqualToString:@"password"', reauth)
        self.assertIn('isEqualToString:@"phone"', reauth)
        self.assertIn("FIREmailAuthProvider credentialWithEmail", reauth)
        self.assertIn("credentialWithVerificationID:verificationID verificationCode:code", reauth)
        self.assertIn("reauthenticateWithCredential", reauth)

    def test_country_field_is_allowed_by_owner_firestore_rule(self):
        rules = (ROOT.parent / "Pure Pets Infra/firestore.rules")
        if not rules.exists():
            self.skipTest("Infra rules repository is not adjacent to this iOS repo")
        content = rules.read_text()
        owner_changes = content[content.index("function hasOnlySafeOwnerProfileChanges"):content.index("function ", content.index("function hasOnlySafeOwnerProfileChanges") + 10)]
        for key in ("CountryID", "CountryName", "CountryDialCode", "CountryIsoCode"):
            self.assertIn(f"'{key}'", owner_changes)

    def test_login_phone_country_does_not_use_residence_country_as_primary(self):
        login = (ROOT / "Pure Pets/MainApp/UserFiles/SignIn Files/PPUserSigningController.m").read_text()
        resolver = method(login, "pp_resolveAutomaticCountryFromCountries")
        self.assertLess(resolver.index("pp_countryFromE164MobileNumber:currentUserMobile"),
                        resolver.index("pp_countryWithID:currentUserCountryID"))
        self.assertLess(resolver.index("pp_countryWithPhoneCode:savedPhoneDialCode"),
                        resolver.index("pp_countryWithID:currentUserCountryID"))
        self.assertIn("kPPAuthLastPhoneCountryDialCodeDefaultsKey", login)
        self.assertIn("setObject:safePhoneCode", method(login, "showPickerSheetWithData"))

    def test_profile_and_email_async_operations_have_bounded_timeouts(self):
        profile = (USER / "ProfileVC.m").read_text()
        onboarding = SOURCE
        for body in (
            method(profile, "updateUserData"),
            method(profile, "pp_requestVerifiedProfileEmail", occurrence=1),
            method(profile, "pp_checkVerifiedProfileEmail"),
            method(onboarding, "pp_commitProfileUpdates"),
            method(onboarding, "pp_sendOnboardingEmail", occurrence=1),
            method(onboarding, "pp_checkOnboardingEmail"),
        ):
            self.assertIn("25.0 * NSEC_PER_SEC", body)

    def test_reauthentication_copy_is_localized(self):
        ar = (ROOT / "Pure Pets/ar.lproj/Localizable.strings").read_text()
        en = (ROOT / "Pure Pets/en.lproj/Localizable.strings").read_text()
        keys = (
            "profile_email_reauth_title",
            "profile_email_reauth_password_message",
            "profile_email_reauth_password_placeholder",
            "profile_email_reauth_phone_message",
            "profile_email_reauth_code_placeholder",
            "profile_email_reauth_invalid_input",
            "profile_email_reauth_cancelled",
            "profile_email_reauth_unavailable",
            "profile_email_reauth_failed",
            "profile_email_send_timeout",
            "profile_email_check_timeout",
            "profile_email_reauth_continue",
            "profile_email_reauth_cancel",
        )
        for key in keys:
            self.assertIn(f'"{key}"', ar)
            self.assertIn(f'"{key}"', en)

if __name__ == "__main__":
    unittest.main()
