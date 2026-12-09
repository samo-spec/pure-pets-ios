from pathlib import Path

repo = Path(__file__).resolve().parents[1]
app = repo / "Pure Pets"
source = app / "MainApp/UserFiles/LeaveFeedbackViewController.m"
s = source.read_text(encoding="utf-8")

# Shared controller and existing optional feedback flow.
assert '#import "PPFormEngine.h"' in s
assert 'PPFormInputTypeTextView' in s and 'feedbackForm' in s
assert 'SadFace.json' not in s and 'UITableView' not in s
assert 'cancelTapped' in s and 'logoutTapped' in s
assert 'UIAccessibilityTraitSelected' in s
assert 'selectedReasonIndex = -1' in s
assert 'typedReason.length > 0 ? typedReason : selectedReason' in s
assert 'field.required = NO' in s
assert 'logout_feedback_local_only' in s

# Authentication ownership and completion ordering remain unchanged.
assert 'signOutCurrentUserWithCompletion:' in s
assert 'stopAllListener' in s and 'self.onLogout()' in s
assert 'if (error)' in s and 'self.isSigningOut = NO' in s
assert 'self.isSigningOut = YES' in s
assert 'if (self.isSigningOut || self.dismissing) return;' in s
success = s.split('if (error)', 1)[1]
assert success.index('postNotificationName:@"stopAllListener"') < success.index('self.onLogout()')
assert 'NSLog(@"User logout feedback provided: %@", finalReason.length ? @"YES" : @"NO");' in s
assert 'NSLog(@"User logout feedback provided: %@", finalReason);' not in s

# New ORION composition: persistent safe action, centered context, anchored destructive action.
assert 'self.cancelButton = [self pp_cancelButton];' in s
assert 'self.topBar = PPExitStack(@[self.cancelButton, topBarSpacer], 0.0);' in s
assert '[self.topBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor]' in s
assert 'self.logoutButton = [self pp_buttonWithTitle:kLang(@"logout") destructive:YES action:@selector(logoutTapped)];' in s
assert 'self.actionStack = PPExitStack(@[self.logoutButton], 0.0);' in s
assert '[self.actionStack.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor' in s
assert 'config.baseForegroundColor = destructive ? UIColor.ppError' in s
assert 'config.background.strokeColor = destructive ? UIColor.ppError' in s
assert 'config.background.backgroundColor = UIColor.ppSurface' in s
assert 'self.preferredDetentHeight = 320.0' in s
assert 'self.preferredDetentHeight = desired' in s
assert 'topBarHeight + PPSpaceSM * 3.0' in s
assert 'pp_adaptActions' not in s
assert 'self.cancelButton.enabled = !self.isSigningOut' in s
assert 'self.modalInPresentation = self.isSigningOut' in s
assert 'config.showsActivityIndicator = self.isSigningOut' in s
assert 'kLang(self.isSigningOut ? @"logging_out" : @"logout")' in s

# Progressive disclosure, keyboard behavior, and Reduce Motion.
assert 'self.feedbackIcon' in s and 'systemImageNamed:@"text.bubble"' in s
assert 'self.feedbackChevron' in s
assert 'self.feedbackToggle.accessibilityValue' in s
assert 'self.feedbackToggle.accessibilityHint' in s
assert 'insertArrangedSubview:self.feedbackStack atIndex:2' in s
assert 'removeArrangedSubview:self.feedbackStack' in s
assert 'self.feedbackExpanded ? self.reasonControls.firstObject : self.feedbackToggle' in s
assert 'keyboardLayoutGuide' in s
assert 'performWithoutAnimation:selectContentDetent' in s
assert 'self.errorStack.hidden = YES' in s
assert 'self.errorStack.hidden = NO' in s
assert 'self.errorLabel.text = kLang(@"logout_failed_message")' in s
assert 'self.errorStack convertRect:self.errorStack.bounds toView:self.scrollView' in s
assert 'UIAccessibilityAnnouncementNotification' in s
assert 'self.errorLabel.accessibilityIdentifier = @"logout.error"' in s

# Native sheet support and accessibility.
assert 'customDetentWithIdentifier:@"pp.logout.content"' in s
assert 'invalidateDetents' in s
assert 'UISheetPresentationControllerDetent.mediumDetent' in s
assert 'sheet.prefersGrabberVisible = YES' in s
assert 'PPTouchTargetMin' in s and 'PPButtonHeightLG' in s
assert 'UIFontMetrics metricsForTextStyle:style' in s
assert 'Language.semanticAttributeForCurrentLanguage' in s
assert 'self.reasonSurface.layer.borderColor = border' in s
assert 'self.feedbackToggle.layer.borderColor = border' in s
assert 'self.errorStack.layer.borderColor = border' in s

# Both existing entry points still route to the shared controller.
for name in ("PPUserMenuViewController.m", "ProfileVC.m"):
    assert '[feedbackVC pp_presentFrom:self]' in (app / "MainApp/UserFiles" / name).read_text(encoding="utf-8")
profile = (app / "MainApp/UserFiles/ProfileVC.m").read_text(encoding="utf-8")
logout = profile.split("- (void)logoutTapped", 1)[1].split("- (void)pp_proceedWithLogout", 1)[0]
assert '[self pp_proceedWithLogout];' in logout
assert 'UIAlertControllerStyleActionSheet' not in logout

# Every string used by the sheet is present once in both languages.
required_keys = (
    "logout_sheet_title", "logout_sheet_message", "logout", "logging_out",
    "logout_failed_message", "logout_stay_signed_in", "logout_confirm_hint",
    "logout_cancel_hint", "logout_feedback_expand", "logout_feedback_expanded",
    "logout_feedback_collapsed", "logout_feedback_expand_hint",
    "logout_feedback_collapse_hint", "logout_feedback_reason_hint",
    "logout_feedback_local_only", "logout_feedback_field",
    "logout_feedback_heading", "logout_feedback_optional"
)
for language in ("ar", "en"):
    strings = (app / f"{language}.lproj/Localizable.strings").read_text(encoding="utf-8")
    for key in required_keys:
        assert strings.count(f'"{key}" =') == 1, f"{language}: missing or duplicate {key}"

print("PASS: ORION safe-first logout hierarchy, shared auth flow, optional feedback, recovery, RTL/LTR, and accessibility contracts")
