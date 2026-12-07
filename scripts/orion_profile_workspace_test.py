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
        for t in ['self.addresses.count','self.didLoadPetCount','self.profilePetsShortcut.configuration','rectForHeaderInSection:section','didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:section]']:
            self.assertIn(t,S)
    def test_save_button_retains_one_owner(self):
        for t in ['if (!self.profileSaveAction) [self pp_showSaveButton]','self.profileSaveAction = saveButton','hidden:NO animated:NO','self.isSavingProfile']:
            self.assertIn(t,S)
    def test_forms_share_single_field_surface(self):
        address=(B/'MainApp/UserFiles/Adressess/AddressFormVC.m').read_text()
        for text in [S,address]:
            for t in ['style.groupedMode = NO','style.hideAccentStrip = YES','style.cardBackgroundColor = UIColor.clearColor','style.fieldCornerRadius = 12','style.minimumSingleLineFieldHeight = 48','style.fieldLeading = 0']:
                self.assertIn(t,text)
        for t in ['pp_useCurrentLocation','pp_openLocationPicker','pp_defaultSwitchChanged:','showDeleteConfirmation']:
            self.assertIn(t,address)
    def test_pet_screens_preserve_actions_and_adaptation(self):
        folio=(B/'MainApp/UserFiles/PetsProfiles/PPPetProfilesSwiftUI.swift').read_text()
        editor=(B/'MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift').read_text()
        for t in ['dynamicTypeSize.isAccessibilitySize || availableWidth < 300','onEdit','onMakeDefault','onDelete','onReminders','refreshable']:
            self.assertIn(t,folio)
        for t in ['PPCompanionPassportSection(store: store)','onAddVaccination','onEditVaccination','onDeleteVaccination','formFocus.resignAll()','style.fieldCornerRadius = 12']:
            self.assertIn(t,editor)
if __name__=='__main__':unittest.main(verbosity=2)
