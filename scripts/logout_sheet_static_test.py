from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Pure Pets"
s=(root/"MainApp/UserFiles/LeaveFeedbackViewController.m").read_text()
assert '#import "PPFormEngine.h"' in s
assert 'PPFormInputTypeTextView' in s and 'feedbackForm' in s
assert 'SadFace.json' not in s and 'UITableView' not in s
assert 'cancelTapped' in s and 'logoutTapped' in s
assert 'UIAccessibilityTraitSelected' in s
assert 'selectedReasonIndex = -1' in s and 'typedReason.length > 0 ? typedReason : selectedReason' in s
assert 'signOutCurrentUserWithCompletion:' in s and 'stopAllListener' in s and 'self.onLogout()' in s
assert 'if (error)' in s and 'self.isSigningOut = NO' in s
assert 'keyboardLayoutGuide' in s
for lang in ('ar','en'):
    t=(root/f'{lang}.lproj/Localizable.strings').read_text()
    for key in ('logout_feedback_heading','logout_feedback_optional','logout_feedback_field'):
        assert f'"{key}" =' in t
assert 'customDetentWithIdentifier:@"pp.logout.content"' in s and 'invalidateDetents' in s
assert 'self.feedbackToggle, self.errorLabel' in s
assert 'insertArrangedSubview:self.feedbackStack atIndex:2' in s
assert 'removeArrangedSubview:self.feedbackStack' in s
assert 'self.selectedReasonIndex == sender.tag ? -1 : sender.tag' in s
assert 'self.feedbackToggle.enabled = !self.isSigningOut' in s
assert 'if (self.isSigningOut || self.dismissing) return;' in s
assert 'field.required = NO' in s
assert 'logout_feedback_local_only' in s
for name in ('PPUserMenuViewController.m','ProfileVC.m'):
    assert '[feedbackVC pp_presentFrom:self]' in (root/'MainApp/UserFiles'/name).read_text()
print('PASS: logout sheet source and progressive disclosure contracts')
