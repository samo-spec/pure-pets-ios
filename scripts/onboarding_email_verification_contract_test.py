"""Source-level regression tests for onboarding email identity boundaries."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
USER = ROOT / "Pure Pets/MainApp/UserFiles"
SOURCE = (USER / "SignIn Files/PPCompleteProfileVC.m").read_text()
MANAGER = (USER / "UsesHelpers/UserManager.m").read_text()

def method(source, name):
    start = re.search(r"^- \([^\n]+\)" + re.escape(name) + r"(?=[:\s{])", source, re.M)
    if not start:
        raise AssertionError(name)
    end = re.search(r"^[-+] \(", source[start.end():], re.M)
    return source[start.start():start.end()+end.start()] if end else source[start.start():]

class OnboardingEmailContract(unittest.TestCase):
    def test_auth_identity_is_source_of_draft(self):
        self.assertIn("[FIRAuth auth].currentUser.email", method(SOURCE, "pp_prepareDraftState"))
        self.assertNotIn("editingUser.UserEmail", method(SOURCE, "pp_prepareDraftState"))

    def test_first_email_and_changed_email_require_verification(self):
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        self.assertIn("userEmail.length > 0 && ![userEmail isEqualToString:currentAuthEmail]", save)
        self.assertIn("if (!ignoreEmail && emailDiffersFromAuth)", save)
        self.assertIn("pp_presentEmailChoice:userEmail uid:authUser.uid", save)

    def test_general_save_never_writes_email_identity(self):
        save = method(SOURCE, "pp_saveProfileIgnoringEmail")
        self.assertNotIn('updates[@"UserEmail"]', save)
        self.assertNotIn("FUUpdateKeyEmail", save)
        self.assertNotIn('updates[@"emailVerified"]', save)
        self.assertIn("profile_email_verify_title", method(MANAGER, "updateCurrentUserProfileWithValues"))

    def test_verification_and_resend_use_firebase(self):
        send = method(SOURCE, "pp_sendOnboardingEmail")
        self.assertIn("sendEmailVerificationBeforeUpdatingEmail:email", send)
        self.assertIn("self.pendingVerificationEmail = email", send)
        self.assertIn("self.pendingVerificationUID = uid", send)
        self.assertIn("pp_presentOnboardingEmailError", send)
        self.assertIn("profile_email_resend", method(SOURCE, "pp_presentEmailChoice"))

    def test_verified_address_and_refreshed_token_precede_save(self):
        check = method(SOURCE, "pp_checkOnboardingEmail")
        self.assertIn("!current.emailVerified", check)
        self.assertIn("[current.email.lowercaseString isEqualToString:email.lowercaseString]", check)
        self.assertLess(check.index("current.emailVerified"), check.index("getIDTokenForcingRefresh:YES"))
        self.assertLess(check.index("getIDTokenForcingRefresh:YES"), check.index("pp_saveProfileIgnoringEmail:NO"))
        self.assertIn("if (tokenError)", check)

    def test_optional_email_never_blocks_other_fields(self):
        for name in ("pp_presentEmailChoice", "pp_presentOnboardingEmailError"):
            body = method(SOURCE, name)
            self.assertIn("auth_profile_save_without_email", body)
            self.assertIn("pp_saveProfileIgnoringEmail:YES", body)

    def test_session_binding(self):
        for name in ("pp_sendOnboardingEmail", "pp_checkOnboardingEmail"):
            self.assertIn("[uid isEqualToString:user.uid]", method(SOURCE, name))
        self.assertIn("[authUID isEqualToString:[FIRAuth auth].currentUser.uid]", method(SOURCE, "pp_commitProfileUpdates"))

    def test_progress_counts_verified_email_only(self):
        progress = method(SOURCE, "pp_updateProfileProgressUI")
        self.assertIn("authUser.emailVerified", progress)
        self.assertIn("[draftEmail isEqualToString:authUser.email.lowercaseString]", progress)

if __name__ == "__main__":
    unittest.main()
