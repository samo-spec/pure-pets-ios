from pathlib import Path
root = Path(__file__).resolve().parents[1]
d = root / 'Pure Pets/MainApp/ModrenAppVC'
home = d / 'SwiftUIHome'
bar = (home / 'Views/HomeComponents.swift').read_text().split('struct HomeCommandBar: View',1)[1].split('struct HomeLocationContextButton:',1)[0]
view = (home / 'Views/HomeView.swift').read_text()
store = (home / 'State/HomeStore.swift').read_text()
router = (home / 'Routing/HomeRouter.swift').read_text()
owner = (d / 'PPHomeViewController.m').read_text().split('- (void)pp_homeOpenNotifications',1)[1].split('- (void)pp_homeOpenObject:',1)[0]
inbox = (d / 'Helpers/NotificationsHub/PPNotificationsInboxStore.swift').read_text()
badge = inbox.split('final class HomeNotificationBadgeStore:',1)[1]
checks = {
 'bell replaces location in both layouts': bar.count('notificationButton') == 3 and 'locationButton(' not in bar and 'commandGlyph("bell")' in bar,
 'location remains in menu': 'Button(action: locationAction)' in bar,
 'existing route with debounce': 'notificationsAction: store.router.openNotifications' in view and 'performOnce("notifications")' in router,
 'sign-in and existing inbox route': '[PPFunc PPUserCheck]' in owner and 'pp_openNotificationsInboxAnimated:YES' in owner,
 'one bounded listener for current account': '.collection("UsersCol").document(uid).collection("inbox")' in badge and '.limit(to: 50)' in badge,
 'server snapshot and account generation guards': '!snapshot.metadata.isFromCache' in badge and 'self.generation == requestGeneration' in badge and 'Auth.auth().currentUser?.uid == uid' in badge,
 'matching consumer filters': 'PPHubPayload.isProviderOnlyNotification(payload)' in badge and all('PPHubPayload.boolean(payload["'+k+'"])' in badge for k in ['isRead','read']),
 'lifecycle cleanup': store.count('notificationBadge.setActive(visible && sceneActive)') == 2 and 'listener?.remove()' in badge and 'removeStateDidChangeListener' in badge,
 'read-only signal': '.httpsCallable(' not in badge and '.setData(' not in badge and '.updateData(' not in badge,
 'existing ack callable and session guard': 'httpsCallable("userNotificationInboxReadAck")' in inbox and 'self.observedUID == uid' in inbox,
 'localized services and badge': all(('"home_pulse_section_services" = "'+value+'";') in (root / ('Pure Pets/'+lang+'.lproj/Localizable.strings')).read_text() and '"home_notifications_unread"' in (root / ('Pure Pets/'+lang+'.lproj/Localizable.strings')).read_text() for lang,value in [('ar','الخدمات'),('en','Services')]),
 'accessible bell': 'home.notifications.open' in bar and 'notifications_inbox_tab' in bar and 'home_notifications_unread' in bar,
}
for name,ok in checks.items():
 print(('PASS ' if ok else 'FAIL ')+name)
assert all(checks.values())
print(f'{len(checks)}/{len(checks)} notification entry checks passed')
