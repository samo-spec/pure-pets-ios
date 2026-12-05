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
if __name__=='__main__':unittest.main(verbosity=2)
