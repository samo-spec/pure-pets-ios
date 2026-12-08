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
assert 'self.preferredDetentHeight = 220.0' in s
assert 'MAX(204.0, desired)' in s
assert 'safeAreaInsets.top + self.view.safeAreaInsets.bottom' in s
assert 'actionSize = [self.actionStack systemLayoutSizeFittingSize:' in s
assert 'self.view.bounds.size.width < 360.0' in s
assert 'performWithoutAnimation:selectContentDetent' in s
for name in ('PPUserMenuViewController.m','ProfileVC.m'):
    assert '[feedbackVC pp_presentFrom:self]' in (root/'MainApp/UserFiles'/name).read_text()
profile = (root/'MainApp/UserFiles/ProfileVC.m').read_text()
logout = profile.split('- (void)logoutTapped', 1)[1].split('- (void)pp_proceedWithLogout', 1)[0]
assert '[self pp_proceedWithLogout];' in logout
assert 'UIAlertControllerStyleActionSheet' not in logout
print('PASS: compact adaptive logout sheet and single-confirmation contracts')


# ORION logout decision hierarchy, disclosure restraint, and accessible action ordering.
assert 'logout_sheet_title' in s and 'logout_sheet_message' in s
assert 'self.reasonSurface.layer.borderColor = [UIColor.ppSurfaceBorder resolvedColorWithTraitCollection:self.traitCollection].CGColor' in s
assert 'self.symbolPlate' not in s
assert 'self.indicator.image = selected ? [UIImage systemImageNamed:@"checkmark"] : nil' in s
assert 'config.background.backgroundColor = UIColor.clearColor' in s
assert 'self.feedbackToggle.accessibilityHint' in s
assert 'self.logoutButton.accessibilityHint' in s and 'self.cancelButton.accessibilityHint' in s
assert 'self.feedbackExpanded ? self.reasonControls.firstObject : self.feedbackToggle' in s
assert 'NSArray<UIView *> *desiredOrder = stacked' in s
assert '? @[self.logoutButton, self.cancelButton]' in s
assert ': @[self.cancelButton, self.logoutButton]' in s
assert 'self.reasonSurface.layer.borderColor' in s
for lang in ('ar','en'):
    t=(root/f'{lang}.lproj/Localizable.strings').read_text()
    for key in (
        'logout_sheet_title','logout_sheet_message','logout_confirm_hint','logout_cancel_hint',
        'logout_feedback_expand_hint','logout_feedback_collapse_hint','logout_feedback_reason_hint'
    ):
        assert t.count(f'"{key}" =') == 1, f'{lang}: missing or duplicate {key}'
print('PASS: ORION decision-first hierarchy, progressive disclosure, RTL action ordering and bilingual accessibility')
