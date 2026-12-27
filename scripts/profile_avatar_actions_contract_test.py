"""Source-only regression contracts for the shared account and pet photo menu."""
from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets"
S = (APP / "MainApp/UserFiles/ProfileVC.m").read_text()
SHEET = (APP / "MainApp/UserFiles/UsesHelpers/PPAvatarPhotoActionSheet.m").read_text()
PET = (APP / "MainApp/UserFiles/PetsProfiles/PPPetProfileEditorViewController.m").read_text()
PET_PHOTO = PET.split("#pragma mark - Photo Picker", 1)[1].split("#pragma mark - UITableViewDataSource", 1)[0]
M = (APP / "MainApp/UserFiles/UsesHelpers/UserManager.m").read_text()
ROOT_TAB = (APP / "MainApp/ModrenAppVC/PPRootTabBarController.m").read_text()
MENU = S.split("- (void)didTapAddPhoto\n{", 1)[1].split("- (BOOL)pp_isRenderableAvatarImage:", 1)[0]
REMOVE = M.split("- (void)deleteUserAvatarWithCompletion:", 1)[1].split("- (void)fetchUserAvatarURLForUID:", 1)[0]
UPLOAD = S.split("- (void)uploadAvatar:", 1)[1].split("- (void)pp_presentPhoneVerificationForProfileMobileChange:", 1)[0]
AVATAR_HELPER = M.split("- (void)uploadUserAvatar:", 1)[1].split("- (void)updateUserAvatarWithURL:", 1)[0]
FETCH_AVATAR = M.split("- (void)fetchUserAvatarURLForUID:", 1)[1].split("#pragma mark - Firestore User Document Management", 1)[0]
class AvatarActions(unittest.TestCase):
    def test_native_sheet_and_real_picker_routes(self):
        for x in ("UIModalPresentationPageSheet", "mediumDetent", "largeDetent", "openCameraFrom:", "openPhotoPickerFrom:", "isSourceTypeAvailable", "PPProfileCurrentSemanticAttribute",
                  "requestCameraPermissionFromViewController:", "UIImagePickerControllerSourceTypeCamera",
                  "PHPickerFilter imagesFilter", "selectionLimit = 1"):
            self.assertIn(x, SHEET)
        self.assertNotIn("UIAlertControllerStyleActionSheet", SHEET)
        self.assertNotIn("UIAlertControllerStyleActionSheet", MENU)
        self.assertIn("PPAvatarPhotoActionSheet presentFrom:self", MENU)
        self.assertIn("PPAvatarPhotoSubjectUser", MENU)
        self.assertIn("self.avatarSelectionID++", MENU)
        self.assertIn("selectionID == self.avatarSelectionID", S)
    def test_conditional_destructive_confirmation(self):
        for x in (
            "remove.enabled = hasPhoto",
            "profile.photo.actions.remove",
            "[content addArrangedSubview:remove]",
            "pp_confirmAvatarRemoval",
            "PPPeekabooAvatarView *peekabooPreview",
        ):
            self.assertIn(x, SHEET)
        for x in ("pp_confirmAvatarRemoval", "UIAlertActionStyleDestructive", "pp_removeCurrentAvatar"):
            self.assertIn(x, MENU)
        self.assertNotIn("PPModernAvatarRenderer avatarImageForName:", S)
    def test_pet_camera_and_library_use_the_same_cropper_as_the_account(self):
        self.assertIn("onPhoto:^{ [weakSelf pp_pickPhoto]; }", PET)
        self.assertIn("PPAvatarPhotoActionSheet presentFrom:self", PET_PHOTO)
        self.assertIn("PPAvatarPhotoSubjectPet", PET_PHOTO)
        for source in (S, PET_PHOTO):
            self.assertIn("[UIImage pp_presentCircularCropperWithImage:image fromController:self]", source)
        self.assertIn("pp_cropPetPhoto:image", PET_PHOTO)
        self.assertIn("pp_cropPetPhoto:error ? nil : image", PET_PHOTO)
        self.assertIn("requestID != self.photoRequestID", PET_PHOTO)
        self.assertIn("PPEditorMatchesOwner(self.ownerUID)", PET_PHOTO)
        done = PET_PHOTO.split("didCropToImage:", 1)[1].split("- (void)imagePickerControllerDidCancel:", 1)[0]
        self.assertIn("[self pp_updatePhotoDraft:image]", done)
        pickers = PET_PHOTO.split("- (void)imagePickerControllerDidCancel:", 1)[1]
        self.assertNotIn("pp_updatePhotoDraft:", pickers)
        self.assertNotIn("self.selectedImage =", pickers)
    def test_pet_photo_download_can_be_cancelled_without_leaving_the_editor(self):
        form = (APP / "MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift").read_text()
        host = (APP / "MainApp/UserFiles/PetsProfiles/PPPetProfilesHostingControllers.swift").read_text()
        self.assertIn("Button(action: store.cancelPhotoLoad ?? onBack)", form)
        self.assertIn("@objc(setPhotoLoadCancellation:)", host)
        self.assertIn("setPhotoLoadCancellation:nil", PET_PHOTO)
        cancel = PET_PHOTO.split("- (void)pp_cancelPetPhotoLoad {", 1)[1].split("- (void)pp_loadPetPhotoFromProvider:", 1)[0]
        self.assertLess(cancel.index("self.photoRequestID++"), cancel.index("[self.photoLoadProgress cancel]"))
        self.assertIn("[self pp_finishPetPhotoLoad]", cancel)
        self.assertNotIn("pp_leavePassportEditor", cancel)
    def test_pet_removal_and_replacement_are_local_until_save(self):
        self.assertIn("UIAlertActionStyleDestructive", PET_PHOTO)
        self.assertIn('self.pet.imageURL = @""', PET_PHOTO)
        self.assertIn("[self pp_updatePhotoDraft:nil]", PET_PHOTO)
        self.assertIn("[self.pet.imageURL isEqualToString:urlString]", PET)
        for x in ("deleteUserAvatar", "uploadUserAvatar", "uploadPetImage:", "savePetProfile:"):
            self.assertNotIn(x, PET_PHOTO)
            self.assertNotIn(x, SHEET)
        save = PET.split("- (void)pp_save {", 1)[1]
        self.assertIn("uploadPetImage:self.selectedImage petID:petID", save)
        self.assertIn("savePetProfile:savedPet", save)
    def test_pending_photo_can_be_discarded_without_network(self):
        draft = MENU.split("if (!hasStoredPhoto)", 1)[1].split("NSString *uid", 1)[0]
        self.assertIn("self.pendingAvatarImage = nil", draft)
        self.assertIn("return;", draft)
    def test_private_and_public_atomic_clear_after_auth(self):
        self.assertLess(REMOVE.index("changeReq.photoURL = nil"), REMOVE.index("runTransactionWithBlock"))
        for x in ('@"UsersCol"', '@"PublicUserProfiles"', '@"UserImageUrl": @""', '@"photoURL": @""', '@"photoUrl": @""', "transaction setData:privateFields", "transaction setData:publicFields", "snapshot.exists"):
            self.assertIn(x, REMOVE)
        self.assertNotIn("deleteWithCompletion:", REMOVE)
    def test_owner_cache_and_success_boundary(self):
        self.assertIn("currentUser.ID isEqualToString:uid", REMOVE)
        self.assertLess(REMOVE.index("if (writeError)"), REMOVE.index("self.currentUser.UserImageUrl = nil"))
        self.assertIn("[self cacheUser:self.currentUser]", REMOVE)
        self.assertIn("removeObjectForKey", REMOVE)
    def test_explicit_clear_does_not_fallback_to_old_photo(self):
        self.assertIn("id explicitPhoto = fields", M)
        self.assertIn("explicitPhoto != nil || photoURL.length > 0", M)
    def test_no_other_draft_reset(self):
        self.assertNotIn("pp_syncDraftStateFromCurrentUser", MENU)
        self.assertIn("markFormAsEdited", MENU)
        self.assertIn("refereshAvatar", MENU)
        self.assertIn("profile_photo_remove_failed", MENU)
    def test_image_requests_cancelled(self):
        self.assertGreaterEqual(S.count("[self.avatarIMV.imageView cancelCurrentImageRequest]"), 2)
    def test_profile_avatar_upload_uses_owner_scoped_storage_path(self):
        self.assertIn('UsersImages/%@/%@', UPLOAD)
        self.assertIn('sourcePixelWidth = image.size.width * image.scale', UPLOAD)
        self.assertIn('maxUploadBytes = 9 * 1024 * 1024', UPLOAD)
        self.assertIn('meta.contentType = @"image/jpeg"', UPLOAD)
        self.assertNotIn('users/%@/%@.jpg', UPLOAD)
        self.assertIn('UsersImages/%@/%@', AVATAR_HELPER)
        self.assertIn('metadata.contentType = @"image/jpeg"', AVATAR_HELPER)
        self.assertIn('UsersImages/%@/avatar.jpg', FETCH_AVATAR)
    def test_root_tab_fetches_uncached_avatar_and_refreshes_safely(self):
        self.assertIn('SDWebImageManager sharedManager', ROOT_TAB)
        self.assertIn('pp_loadProfileTabAvatarAtURLString', ROOT_TAB)
        self.assertIn('SDWebImageScaleDownLargeImages', ROOT_TAB)
        self.assertIn('currentURL isEqualToString:urlString', ROOT_TAB)
        self.assertIn('[self pp_refreshProfileTabPresentation]', ROOT_TAB)
    def test_localized_photo_strings(self):
        for lang in ("en", "ar"):
            text=(APP / (lang+".lproj") / "Localizable.strings").read_text()
            for key in ("profile_photo_actions_title", "profile_photo_actions_subtitle", "profile_photo_remove", "profile_photo_remove_confirm", "profile_photo_discard_confirm", "profile_photo_remove_failed", "profile_photo_upload_failed", "profile_photo_removed"):
                self.assertEqual(text.count('"'+key+'" ='), 1)
            for key in ("pet_photo_actions_title", "pet_photo_actions_subtitle", "pet_photo_remove", "pet_photo_remove_confirm",
                        "pet_editor_loading_photo", "pet_editor_cancel_photo_load", "pet_editor_photo_timeout"):
                self.assertEqual(text.count('"'+key+'" ='), 1)
if __name__ == "__main__":
    unittest.main(verbosity=2)
