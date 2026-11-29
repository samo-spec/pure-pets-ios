from pathlib import Path
r=Path(__file__).resolve().parents[1]/"Pure Pets"
s=(r/"MainApp/UserFiles/PetsProfiles/PPReminderEditorViewController.m").read_text()
d=(r/"MainApp/ModrenAppVC/SwiftUIRoot/Views/ PPCommandDeckTabBar.swift").read_text()
assert '#import "PPFormEngine.h"' in s
assert 'PPFormInputTypeTextView' in s and s.count('PPFormInputTypePicker') >= 2
assert 'PPRemEdTitleView' not in s
assert 'UIButtonConfigurationCornerStyleCapsule' not in s
assert 'static let tileCornerRadius: CGFloat = PPCorner.small' in d
assert 'UIDatePickerStyleCompact' in s and 'UISwitch new' in s
assert 'PPRemEdMatchesOwner' in s and 'savePetReminder:savedReminder' in s
assert 'scheduleNotificationForReminder:savedReminder' in s
assert 'reminderEditor.title' in s and 'reminderEditor.pet' in s and 'reminderEditor.repeat' in s
e=(r/"DesignFiles/PP/PPFormEngine/PPFormEngine.m").read_text()
assert 'return [self.externalTextViewDelegate textView:textView shouldChangeTextInRange:range replacementText:text];' in e
print("PASS: reminder editor form-engine and navigation source contract")
