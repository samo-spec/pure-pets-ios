"""Source contracts for the profile workspace; not UIKit runtime verification."""
import unittest
from pathlib import Path
B=Path(__file__).resolve().parents[1]/'Pure Pets'
S=(B/'MainApp/UserFiles/ProfileVC.m').read_text()
class Workspace(unittest.TestCase):
    def test_identity_has_real_navigation_and_draft_status(self):
        for t in ['profileWorkspaceShortcuts','pp_jumpToProfileSection:','PPProfileSectionAddresses','PPProfileSectionPets','profile_workspace_unsaved','profile_workspace_no_changes','self.headerDraftStatusLabel.text']:
            self.assertIn(t,S)
    def test_form_reflows_without_changing_shared_engine(self):
        for t in ['pp_applyProfileFieldAccessibility','row.titleLabel.numberOfLines = 0','row.textView.textAlignment = Language.alignmentForCurrentLanguage','row.textField.adjustsFontForContentSizeCategory = YES']:
            self.assertIn(t,S)
    def test_no_replayed_entrance(self):
        body=S.split('- (void)viewDidAppear:(BOOL)animated',1)[1].split('- (void)viewWillDisappear:',1)[0]
        self.assertNotIn('pp_runProfileEntranceAnimationIfNeeded',body)
    def test_draft_and_action_contract(self):
        for k in ['username','firstname','lastname','country','mobile','email','about']:
            self.assertIn('fieldWithIdentifier:@"'+k+'"',S)
        for t in ['pp_hasPendingProfileChanges','updateUserData','pp_presentPhoneVerificationForProfileMobileChange','openAddressFormForNew','openAddressFormFor:','logoutTapped','didTapAddPhoto']:
            self.assertIn(t,S)
    def test_localization(self):
        for lang in ['ar','en']:
            t=(B/(lang+'.lproj')/'Localizable.strings').read_text()
            for k in ['profile_workspace_unsaved','profile_workspace_no_changes','profile_workspace_addresses','profile_workspace_pets']:
                self.assertIn('"'+k+'"',t)
    def test_canvas_identity_not_nested_hero(self):
        header=S.split('- (void)setupHeaderUI',1)[1].split('- (void)pp_refreshProfileHeaderContent',1)[0]
        self.assertNotIn('CAGradientLayer',header)
        self.assertNotIn('contactRibbon',header)
        self.assertNotIn('signatureTrack',header)
        self.assertIn('profile.photo',header)
        self.assertIn('constraintEqualToConstant:44',header)
        self.assertIn('profile.savedAddresses',header)
        self.assertIn('profile.myPets',header)
    def test_account_action_count_and_direct_pet_route(self):
        for t in ['self.addresses.count','self.didLoadPetCount','[self.profilePetsShortcut setTitle:self.pp_petTitle detail:self.pp_petDetail]','rectForHeaderInSection:section','didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section]']:
            self.assertIn(t,S)
    def test_save_button_retains_one_owner(self):
        for t in ['self.draftBar.hidden = !hasChanges','self.profileSaveAction = saveButton','self.profileSaveAction.enabled = hasChanges && !self.isSavingProfile','[weakSelf updateUserData]']:
            self.assertIn(t,S)
        self.assertEqual(S.count('@selector(updateUserData)'), 1)
        self.assertEqual(S.count('updateCurrentUserProfileWithValues:updates'), 1)
        self.assertNotIn('@"saveOrLogout"', S)
    def test_review_compares_staged_values_and_real_photo_without_writes(self):
        review = S.split('- (void)pp_reviewChanges', 1)[1].split('- (void)pp_buildDraftBar', 1)[0]
        for t in ['pp_changedKeys', 'pp_storedAvatarURL', 'addPhotoFrom:original to:self.pendingAvatarImage',
                  'pp_valueForKey:key baseline:YES', 'pp_valueForKey:key baseline:NO',
                  'pp_editField:key error:nil', 'pp_undoEdit']:
            self.assertIn(t, review)
        for t in ['updateCurrentUserProfileWithValues:', 'deleteUserAvatar', 'uploadAvatar:']:
            self.assertNotIn(t, review)
    def test_forms_share_single_field_surface(self):
        address=(B/'MainApp/UserFiles/Adressess/AddressFormVC.m').read_text()
        for text in [S,address]:
            for t in ['style.groupedMode = NO','style.hideAccentStrip = YES','style.cardBackgroundColor = UIColor.clearColor','style.fieldCornerRadius = 12','style.minimumSingleLineFieldHeight = 48','style.fieldLeading = 0']:
                self.assertIn(t,text)
        for t in ['pp_useCurrentLocation','pp_openLocationPicker','pp_defaultSwitchChanged:','showDeleteConfirmation']:
            self.assertIn(t,address)
    def test_pet_list_background_reaches_the_bottom_edge(self):
        pets = B / 'MainApp/UserFiles/PetsProfiles'
        owner = (pets / 'PPPetProfilesViewController.m').read_text()
        host = (pets / 'PPPetProfilesHostingControllers.swift').read_text().split('// MARK: - Add/edit host', 1)[0]
        self.assertIn('hostedView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor', owner)
        self.assertIn('host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)', host)

    def test_pet_list_reserves_only_the_overlap_inside_the_parent_safe_area(self):
        owner = (B / 'MainApp/UserFiles/PetsProfiles/PPPetProfilesViewController.m').read_text()
        layout = owner.split('- (void)viewDidLayoutSubviews', 1)[1].split('- (void)dealloc', 1)[0]
        self.assertIn('pp_novaAmbientBottomNavigationAnchorView', layout)
        self.assertIn('convertRect:dock.bounds toView:self.view', layout)
        self.assertIn('CGRectIntersection(self.view.safeAreaLayoutGuide.layoutFrame, dockFrame)', layout)
        self.assertIn('MAX(0.0, measured - self.view.safeAreaInsets.bottom)', layout)
        self.assertIn('self.swiftUIHost.additionalSafeAreaInsets = insets', layout)
        self.assertNotIn('self.additionalSafeAreaInsets =', layout)

    def test_pet_screens_preserve_actions_and_adaptation(self):
        folio=(B/'MainApp/UserFiles/PetsProfiles/PPPetProfilesSwiftUI.swift').read_text()
        editor=(B/'MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift').read_text()
        self.assertIn('typeSize >= .xxxLarge || width < 310', folio)
        self.assertIn('if layout.above', folio)
        self.assertIn('stackActions: Bool { typeSize.isAccessibilitySize', folio)
        for t in ['onEdit','onMakeDefault','onDelete','onReminders','refreshable']:
            self.assertIn(t,folio)
        for t in ['PPCompanionPassportSection(store: store)','onAddVaccination','onEditVaccination','onDeleteVaccination','formFocus.resignAll()','style.fieldCornerRadius = 12']:
            self.assertIn(t,editor)
if __name__=='__main__':unittest.main(verbosity=2)
