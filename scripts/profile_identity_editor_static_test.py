import re
import unittest
from pathlib import Path
APP = Path(__file__).resolve().parents[1] / 'Pure Pets'
OWNER = APP / 'MainApp/UserFiles'
SOURCE = (OWNER / 'ProfileVC.m').read_text()
SHEET = (OWNER / 'UsesHelpers/ProfileCells/PPProfileDraftSheet.m').read_text()
VIEWS = (OWNER / 'UsesHelpers/ProfileCells/PPProfilePortraitViews.m').read_text()
class ProfileIdentityEditor(unittest.TestCase):
 def test_form_sections_have_one_surface_without_losing_validation_layout(self):
  style=SOURCE.split('- (PPFormStyle *)pp_profileFormStyle',1)[1].split('- (void)pp_rebuildFormEngineFields',1)[0]
  self.assertIn('style.hideAccentStrip = YES',style)
  self.assertIn('style.cardBackgroundColor = UIColor.clearColor',style)
  self.assertIn('style.groupedMode = NO',style)
  self.assertIn('style.fieldBackgroundColor = [self pp_profileFieldSurfaceColor]',style)
  self.assertIn('initWithConfig:input style:style', SOURCE)
  self.assertIn('input.textChangeBlock = nil', SOURCE)
  self.assertIn('sheet.canConfirm', SOURCE)
  self.assertIn('[row setErrorText:message]', SOURCE)
  self.assertIn('[self finishWithAction:nil]', SHEET)
  self.assertIn('dismissViewControllerAnimated:!UIAccessibilityIsReduceMotionEnabled() completion:action', SHEET)
 def test_identity_header_has_no_perpetual_animation_and_accessible_edit(self):
  header=SOURCE.split('- (void)setupHeaderUI',1)[1].split('- (void)pp_refreshProfileHeaderContent',1)[0]
  self.assertNotIn('PPWaveCardBGHostingController',header)
  for axis in ('width', 'height'):
   self.assertIn(f'[photo.{axis}Anchor constraintEqualToConstant:44]',header)
  self.assertIn('name.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitHeader', header)
  self.assertIn('@selector(didTapAddPhoto)',header)
  self.assertIn('UIStackView',header)
 def test_accessibility_layout_reflows(self):
  self.assertIn("UIContentSizeCategoryIsAccessibilityCategory",SOURCE)
  self.assertIn("self.profileWorkspaceShortcuts.axis = axis",SOURCE)
  self.assertIn("self.draftActions.axis = axis",SOURCE)
  self.assertIn("self.saveWidth.active = !stacked",SOURCE)
  self.assertIn("self.view.keyboardLayoutGuide.topAnchor",SHEET)
  self.assertIn("label.adjustsFontForContentSizeCategory = YES",VIEWS)
  self.assertIn("return UITableViewAutomaticDimension;",SOURCE)
 def test_existing_field_contract(self):
  for key in ('username','firstname','lastname','country','mobile','email','about'):
   self.assertIn('fieldWithIdentifier:@"'+key+'"',SOURCE)
  for token in ('@selector(updateUserData)','openAddressFormForNew','logoutTapped','PPPetProfilesViewController'):
   self.assertIn(token,SOURCE)
 def test_portrait_keys_match_in_both_languages(self):
  keys = set(re.findall(r'@"(profile_portrait_[a-z_]+)"', SOURCE + SHEET + VIEWS))
  self.assertIn("profile_portrait_from_to", keys)
  for lang in ("ar", "en"):
   strings = (APP / f"{lang}.lproj/Localizable.strings").read_text()
   for key in keys:
    entries = re.findall(rf'^"{key}"\s*=\s*"([^"]+)";', strings, re.MULTILINE)
    self.assertEqual(len(entries), 1, (lang, key))
    if key == "profile_portrait_from_to":
     self.assertEqual(sorted(re.findall(r'%[12]\$@', entries[0])), ['%1$@', '%2$@'])
if __name__=='__main__': unittest.main()
