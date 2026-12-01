import unittest
from pathlib import Path
SOURCE=(Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/UserFiles/ProfileVC.m').read_text()
class ProfileIdentityEditor(unittest.TestCase):
 def test_form_sections_have_one_surface_without_losing_validation_layout(self):
  style=SOURCE.split('- (PPFormStyle *)pp_profileFormStyle',1)[1].split('- (void)pp_initFormEngineViews',1)[0]
  self.assertIn('style.hideAccentStrip = YES',style)
  self.assertIn('style.cardBackgroundColor = UIColor.clearColor',style)
  self.assertIn('style.groupedMode = NO',style)
  self.assertIn('formEngineView.backgroundColor = AppForgroundColr',SOURCE)
 def test_identity_header_has_no_perpetual_animation_and_accessible_edit(self):
  header=SOURCE.split('- (void)setupHeaderUI',1)[1].split('- (void)pp_refreshProfileHeaderContent',1)[0]
  self.assertNotIn('PPWaveCardBGHostingController',header)
  self.assertIn('constraintEqualToConstant:PPTouchTargetMin',header)
  self.assertIn('@selector(didTapAddPhoto)',header)
  self.assertIn('UIStackView',header)
 def test_accessibility_layout_reflows(self):
  self.assertIn("UIContentSizeCategoryIsAccessibilityCategory",SOURCE)
  self.assertIn("self.headerIdentityFullWidth.active = stackVertically",SOURCE)
  self.assertIn("return UITableViewAutomaticDimension;",SOURCE)
 def test_existing_field_contract(self):
  for key in ('username','firstname','lastname','country','mobile','email','about'):
   self.assertIn('fieldWithIdentifier:@"'+key+'"',SOURCE)
  for token in ('@selector(updateUserData)','openAddressFormForNew','logoutTapped','PPPetProfilesViewController'):
   self.assertIn(token,SOURCE)
if __name__=='__main__': unittest.main()
