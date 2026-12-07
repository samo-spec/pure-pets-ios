from pathlib import Path
r=Path(__file__).resolve().parents[1]/"Pure Pets"
s=(r/"MainApp/UserFiles/PetsProfiles/PPReminderEditorViewController.m").read_text()
d=(r/"MainApp/ModrenAppVC/SwiftUIRoot/Views/ PPCommandDeckTabBar.swift").read_text()
assert '#import "PPFormEngine.h"' not in s
assert 'PPRemEdActionRow *petRow' in s and 'PPRemEdActionRow *repeatRow' in s
assert 'PPRemEdTitleView' not in s
assert 'UIButtonConfigurationCornerStyleCapsule' not in s
assert 'hostBottomInset: CGFloat =' in d and 'PPCommandDeckMetrics.floatingBottomBreathingInset' in d
assert 'UIDatePickerStyleCompact' in s and 'UISwitch new' in s
assert 'scheduleColumns.axis = stackDates ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal' in s
assert 'textViewDidChange:' in s and 'titlePlaceholderLabel.hidden' in s
assert 'reminderEditor.title' in s and 'reminderEditor.pet' in s and 'reminderEditor.repeat' in s
assert 'PPRemEdMatchesOwner' in s and 'savePetReminder:savedReminder' in s
assert 'scheduleNotificationForReminder:savedReminder' in s
assert 'reminder_editor_pets_error' in s and 'reminder_editor_add_pet' in s
assert 'reminder_editor_notifications_setup' in s and 'reminder_editor_future_date' in s
print("PASS: care reminder composer source and behavior contract")
