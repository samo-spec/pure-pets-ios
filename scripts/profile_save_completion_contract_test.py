#!/usr/bin/env python3
"""Static regression checks for the profile-save completion contract."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
PROFILE = (ROOT / "Pure Pets/MainApp/UserFiles/ProfileVC.m").read_text()
MANAGER = (ROOT / "Pure Pets/MainApp/UserFiles/UsesHelpers/UserManager.m").read_text()


def method_body(source: str, start: str, end: str) -> str:
    assert start in source, f"missing method start: {start}"
    body = source.split(start, 1)[1]
    assert end in body, f"missing method end: {end}"
    return body.split(end, 1)[0]


class ProfileSaveCompletionContractTests(unittest.TestCase):
    def test_user_manager_does_not_wait_for_secondary_model_reload(self):
        body = method_body(
            MANAGER,
            "- (void)updateCurrentUserProfileWithValues:",
            "- (void)updateUserProfileForUID:",
        )
        self.assertNotIn("loadCurrentUserModelWithCompletion", body)
        self.assertIn("if (completion) completion(finalError);", body)

    def test_committed_country_is_applied_to_current_user_cache(self):
        body = method_body(
            MANAGER,
            "- (void)updateCurrentUserProfileWithValues:",
            "- (void)updateUserProfileForUID:",
        )
        self.assertIn('!finalFirestoreError && updatedUser', body)
        self.assertIn('@"CountryID"', body)
        self.assertIn("[self cacheUser:updatedUser]", body)

    def test_profile_save_watchdog_covers_avatar_and_firestore_stages(self):
        body = method_body(
            PROFILE,
            "- (void)updateUserData",
            "- (void)pp_requestVerifiedProfileEmail:",
        )
        watchdog = body.index("dispatch_after(dispatch_time(DISPATCH_TIME_NOW")
        avatar = body.index("if (self.pendingAvatarImage)")
        self.assertLess(watchdog, avatar)
        self.assertIn("if (didCompleteSave) return;", body)
        self.assertIn("[self pp_setProfileSaving:NO];", body)
        self.assertIn("[PPHUD dismiss];", body)

    def test_avatar_completion_returns_to_main_queue_and_respects_timeout(self):
        body = method_body(
            PROFILE,
            "- (void)updateUserData",
            "- (void)pp_requestVerifiedProfileEmail:",
        )
        avatar_body = body.split("if (self.pendingAvatarImage)", 1)[1].split("}];", 1)[0]
        self.assertIn("dispatch_async(dispatch_get_main_queue()", avatar_body)
        self.assertIn("if (!self || didCompleteSave) return;", avatar_body)

    def test_avatar_upload_failure_aborts_the_profile_save(self):
        body = method_body(
            PROFILE,
            "- (void)updateUserData",
            "- (void)pp_requestVerifiedProfileEmail:",
        )
        failure = body.split("// An avatar is part of this save.", 1)[1].split("return;", 1)[0]
        self.assertIn("didCompleteSave = YES;", failure)
        self.assertIn("[self pp_setProfileSaving:NO];", failure)
        self.assertIn("[PPHUD dismiss];", failure)
        self.assertIn('kLang(@"profile_photo_upload_failed")', failure)
        self.assertNotIn("commitUpdates();", failure)


if __name__ == "__main__":
    unittest.main(verbosity=2)
