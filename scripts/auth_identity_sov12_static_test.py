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
    def test_order_details_navigation_parity(self):
        reference = (ROOT / 'Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift').read_text()
        reference = reference.split('private func navigationHeaderButton(', 1)[1].split('private var closeAccessibilityLabel', 1)[0]
        for token in ('Color.ppSurfaceElevated', 'Color.ppSurfaceBorder', 'Color.ppTextPrimary',
                      'width: 44, height: 44', 'cornerRadius: 13', 'size: 17', '.buttonStyle(.plain)'):
            self.assertIn(token, reference)
        scaffold = read('PPAuthScaffoldView')
        style = scaffold.split('+ (void)applyNavigationButtonStyleToButton:', 1)[1].split('+ (UIBarButtonItem *)standaloneNavigationItemWithButton:', 1)[0]
        for token in ('controlSize = 44.0', 'cornerRadius = 13.0', 'UIColor.ppTextPrimary',
                      'UIColor.ppSurfaceElevated', 'UIColor.ppSurfaceBorder', 'kCACornerCurveContinuous',
                      'borderWidth = 1.0', 'shadowOpacity = 0.0', 'configuration = nil',
                      'configurationWithPointSize:17.0', 'UIImageSymbolWeightBold'):
            self.assertIn(token, style)
        self.assertNotIn('glassButtonConfiguration', style)
        wrapper = scaffold.split('+ (UIBarButtonItem *)standaloneNavigationItemWithButton:', 1)[1].split('+ (void)applyInputStyleToView:', 1)[0]
        self.assertIn('item.hidesSharedBackground = YES', wrapper)
        self.assertIn('item.sharesBackground = NO', wrapper)
        for name, button, selector in (
            ('PPUserSigningController', 'laterButton', 'handleClose'),
            ('PPVerificationCodeViewController', 'backBtn', 'didTapBack'),
            ('PPCompleteProfileVC', 'skipButton', 'onDismiss'),
        ):
            chrome = method(read(name), 'pp_configureNavigationChrome')
            self.assertIn('applyNavigationButtonStyleToButton:' + button, chrome)
            self.assertIn('standaloneNavigationItemWithButton:' + button, chrome)
            self.assertIn('@selector(' + selector + ')', chrome)
        profile = read('PPCompleteProfileVC')
        self.assertIn('standaloneNavigationItemWithButton:cancelButton', profile)
        self.assertIn('self.skipBTN.enabled = !isSaving', method(profile, 'pp_setSaving'))
    def test_unified_beiruti_title_typography_across_auth_steps(self):
        scaffold = read('PPAuthScaffoldView')
        self.assertIn('+ (UIFont *)titleFontWithSize:', scaffold)
        self.assertIn('fontWithName:@"Beiruti-Bold"', (ROOT / 'Pure Pets/GM.m').read_text())
        self.assertIn('applyNavigationTitleTypographyToBar:', scaffold)
        for token in ('UIFontTextStyleLargeTitle', 'UIFontTextStyleHeadline',
                      'UIFontMetrics', 'NSFontAttributeName'):
            self.assertIn(token, scaffold)
        self.assertIn('titleFontWithSize:30.0 textStyle:UIFontTextStyleLargeTitle', scaffold)
        otp = read('PPVerificationCodeViewController')
        profile = read('PPCompleteProfileVC')
        step = read('PPAuthStepIndicatorView')
        sign_in = read('PPUserSigningController')
        for source in (otp, profile, step, sign_in):
            self.assertIn('titleFontWithSize:', source)
        for source in (otp, profile, sign_in):
            self.assertIn('applyNavigationTitleTypographyToBar:', source)
        self.assertIn('titleFontWithSize:20.0 textStyle:UIFontTextStyleTitle2', profile)
        self.assertIn('UIFontTextStyleTitle3', profile)
        self.assertIn('titleFontWithSize:17.0 textStyle:UIFontTextStyleHeadline', profile)
        self.assertIn('titleFontWithSize:15.0 textStyle:UIFontTextStyleSubheadline', step)

    def test_profile_email_sheet_uses_writable_modal_property(self):
        profile = read('PPCompleteProfileVC')
        self.assertIn('self.modalInPresentation = YES;', profile)
        self.assertIn('self.modalInPresentation = self.emailSheetPreviousModalLock;', profile)
        self.assertNotIn('self.isModalInPresentation =', profile)

    def test_phone_verification_not_assumed(self):
        source = read('PPCompleteProfileVC')
        status = method(source,'pp_applyVerifiedPhonePresentationToCell')
        self.assertIn('[FIRAuth auth].currentUser.phoneNumber',status)
        self.assertIn('[authenticated isEqualToString:candidate]',status)
        self.assertIn('authenticated.length > 0',status)
if __name__ == '__main__':
    unittest.main()
