"""Static regression checks for the native authentication presentation contract."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUTH = ROOT / 'Pure Pets/MainApp/UserFiles/SignIn Files'
def read(name):
    return (AUTH / (name + '.m')).read_text()
def method(source, name):
    match = re.search(r'^- \([^\n]+\)' + re.escape(name) + r'(?=[:\s{])', source, re.M)
    if not match:
        raise AssertionError(name)
    end = re.search(r'^[-+] \(', source[match.end():], re.M)
    return source[match.start():match.end()+end.start()] if end else source[match.start():]

class AuthIdentityContract(unittest.TestCase):
    def test_shared_rail_and_canvas(self):
        rail = method(read('PPAuthStepIndicatorView'), 'layoutSubviews')
        self.assertIn('pp_visualIndexForLogicalIndex', rail)
        self.assertIn('UIAccessibilityTraitSelected', rail)
        self.assertNotIn('pp_applyCurrentMotionToDot:', rail)
        self.assertIn('identityCanvasColor', read('PPAuthScaffoldView'))
        for name in ('PPUserSigningController','PPVerificationCodeViewController','PPCompleteProfileVC'):
            self.assertIn('constraintEqualToConstant:38.0', read(name))
            self.assertIn('PPAuthScaffoldView defaultStepTitles', read(name))
    def test_six_visible_otp_cells_and_autofill(self):
        source = read('PPVerificationCodeViewController')
        setup = method(source,'setupOTPField')
        self.assertIn('index < 6', setup)
        self.assertIn('UIStackViewDistributionFillEqually', setup)
        self.assertIn('UISemanticContentAttributeForceLeftToRight', setup)
        self.assertIn('UITextContentTypeOneTimeCode', setup)
        self.assertIn('UIColor.separatorColor', method(source,'refreshDigitBoxesAnimated'))
        self.assertIn('UIAccessibilityIsReduceMotionEnabled()', method(source,'refreshDigitBoxesAnimated'))
    def test_sign_in_actions_and_header(self):
        source = read('PPUserSigningController')
        for selector in ('handlePhoneSignIn','handleAppleSignIn','handleGoogleSignIn','handleClose','showCountries'):
            self.assertIn('@selector('+selector+')',source)
        self.assertIn('addArrangedSubview:headerStack', method(source,'setupHeader'))
        self.assertNotIn('addLiquidGlassBorderToView:',source)
    def test_profile_real_save_and_progress(self):
        source = read('PPCompleteProfileVC')
        layout = method(source,'pp_buildTableView')
        self.assertIn('UITableViewStyleGrouped',layout)
        self.assertIn('self.saveBTN = saveAction',layout)
        self.assertIn('@selector(saveTapped)',layout)
        self.assertIn('keyboardLayoutGuide.topAnchor',layout)
        self.assertIn('constraintEqualToAnchor:footer.topAnchor',layout)
        self.assertIn('setProgress:(float)completed / (float)total',method(source,'pp_updateProfileProgressUI'))
        self.assertIn('self.saveBTN.enabled = !isSaving',method(source,'pp_setSaving'))
    def test_phone_verification_not_assumed(self):
        source = read('PPCompleteProfileVC')
        status = method(source,'pp_applyVerifiedPhonePresentationToCell')
        self.assertIn('[FIRAuth auth].currentUser.phoneNumber',status)
        self.assertIn('[authenticated isEqualToString:candidate]',status)
        self.assertIn('authenticated.length > 0',status)
if __name__ == '__main__':
    unittest.main()
